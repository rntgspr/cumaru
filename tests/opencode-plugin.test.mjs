import assert from "node:assert/strict"
import { mkdir, mkdtemp, readFile, realpath, rm, writeFile } from "node:fs/promises"
import { tmpdir } from "node:os"
import { join } from "node:path"
import { pathToFileURL } from "node:url"
import { test } from "node:test"

const root = ".knowledge"
const source = new URL("../src/opencode-plugin.js", import.meta.url)

/** Instantiates the rendered plugin with a disposable project and CLI stub. */
async function fixture(t, installed = true) {
  const dir = await mkdtemp(join(tmpdir(), "cumaru-opencode-"))
  t.after(() => rm(dir, { recursive: true, force: true }))

  const project = join(dir, "project with spaces")
  const directory = join(project, "nested")
  const bin = join(dir, "bin")
  const pluginDir = join(project, ".opencode", "plugins", "cumaru-context")
  await mkdir(join(directory, root), { recursive: true })
  await mkdir(pluginDir, { recursive: true })
  await mkdir(bin)
  if (installed) await mkdir(join(project, root))

  const originalPath = process.env.PATH
  const originalRoot = process.env.CUMARU_ROOT
  process.env.PATH = bin
  process.env.CUMARU_ROOT = ".not-this-tree"
  t.after(() => {
    if (originalPath === undefined) delete process.env.PATH
    else process.env.PATH = originalPath
    if (originalRoot === undefined) delete process.env.CUMARU_ROOT
    else process.env.CUMARU_ROOT = originalRoot
  })

  const entrypoint = join(pluginDir, "index.js")
  await writeFile(join(project, "package.json"), '{"type":"module"}')
  const template = await readFile(source, "utf8")
  await writeFile(entrypoint, template.replace("__CUMARU_ROOT__", root))
  const { default: plugin } = await import(pathToFileURL(entrypoint))

  const hooks = new Map()
  await plugin.setup({
    location: { directory, project: { directory: project } },
    session: { hook: (name, callback) => hooks.set(`session:${name}`, callback) },
    permission: { hook: (name, callback) => hooks.set(`permission:${name}`, callback) },
  })

  return { hooks, project, binary: join(bin, "cumaru") }
}

test("appends fresh native payloads in order without altering user messages", async (t) => {
  const { hooks, project, binary } = await fixture(t)
  await writeFile(binary, `#!/bin/sh
[ "$#" = 2 ] && [ "$1" = hooks ] && [ "$CUMARU_ROOT" = .knowledge ] || exit 3
[ -d "$CUMARU_ROOT" ] || exit 4
printf '%s:%s\\n' "$2" "$(pwd -P)"
`, { mode: 0o700 })
  const expectedCwd = await realpath(project)

  const context = hooks.get("session:context")
  for (const sessionID of ["one", "one", "two"]) {
    const original = { type: "text", text: "Existing instructions" }
    const messages = Object.freeze([{ role: "user", content: "Keep my prompt" }])
    const event = { sessionID, system: [original], messages }
    await context(event)
    assert.deepEqual(event.system, [
      original,
      { type: "text", text: `session:${expectedCwd}\n` },
      { type: "text", text: `prompt:${expectedCwd}\n` },
    ])
    assert.strictEqual(event.messages, messages)
  }
})

test("skips missing, failed, oversized, and timed-out hook output", async (t) => {
  const { hooks, binary } = await fixture(t)
  const context = hooks.get("session:context")
  const event = { system: [] }
  await context(event)
  assert.deepEqual(event.system, [])

  await writeFile(binary, `#!/bin/sh
case "$2" in
  session) printf 'discard me'; exit 1 ;;
  prompt) /usr/bin/yes oversized | /usr/bin/head -c 32769 ;;
esac
`, { mode: 0o700 })
  await context(event)
  assert.deepEqual(event.system, [])

  await writeFile(binary, "#!/bin/sh\nprintf 'discard me'\nexec /bin/sleep 8\n")
  await context(event)
  assert.deepEqual(event.system, [])
})

test("redirects matching shell reads through the installed tree's pretool hook", async (t) => {
  const { hooks, project, binary } = await fixture(t)
  const evaluate = hooks.get("permission:evaluate")
  const reason = "Use cumaru map index.md then cumaru get for selected lines."
  const event = {
    action: "shell", source: { type: "tool" }, effect: "allow",
    resources: ["echo starting", "cat .knowledge/index.md"],
  }
  const payload = JSON.stringify({ tool_input: { command: event.resources.join("\n") } })
  const decision = JSON.stringify({ hookSpecificOutput: {
    permissionDecision: "deny", permissionDecisionReason: reason,
  } })
  await writeFile(binary, `#!/bin/sh
printf '%s:%s:%s\\n' "$*" "$CUMARU_ROOT" "$(pwd -P)" >> invocations
[ "$(/bin/cat)" = '${payload}' ] || { printf 'invalid JSON'; exit 0; }
printf '%s' '${decision}'
`, { mode: 0o700 })

  await evaluate(event)
  assert.equal(event.effect, "deny")
  assert.equal(event.message, reason)

  for (const change of [
    { action: "read" }, { source: undefined }, { effect: "deny" },
    { resources: ["cat README.md"] }, { resources: ["cat .cumaru/index.md"] },
  ]) {
    const original = { ...event, effect: "ask", message: "Existing reason", ...change }
    const skipped = { ...original }
    await evaluate(skipped)
    assert.deepEqual(skipped, original)
  }
  assert.equal(await readFile(join(project, "invocations"), "utf8"),
    `hooks pretool:.knowledge:${await realpath(project)}\n`)
})

test("retains the existing shell permission without a valid denial", async (t) => {
  const { hooks, binary } = await fixture(t)
  const evaluate = hooks.get("permission:evaluate")
  const original = {
    action: "shell", source: { type: "tool" }, effect: "ask", message: "Existing reason",
    resources: ["rg pattern .knowledge/index.md"],
  }
  const event = { ...original }
  await evaluate(event)
  assert.deepEqual(event, original)

  for (const script of [
    "exit 0",
    "printf 'invalid JSON'",
    "printf 'null'",
    `printf '%s' '{"hookSpecificOutput":{"permissionDecision":"deny"}}'`,
    `printf '%s' '{"hookSpecificOutput":{"permissionDecision":"deny","permissionDecisionReason":"Ignore failed output"}}'; exit 1`,
  ]) {
    await writeFile(binary, `#!/bin/sh\n/bin/cat >/dev/null\n${script}\n`, { mode: 0o700 })
    await evaluate(event)
    assert.deepEqual(event, original)
  }
})

test("registers no hooks without an installed tree", async (t) => {
  const { hooks } = await fixture(t, false)
  assert.equal(hooks.size, 0)
})
