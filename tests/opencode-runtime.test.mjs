import assert from "node:assert/strict"
import { execFile, execFileSync } from "node:child_process"
import { constants } from "node:fs"
import { access, copyFile, chmod, mkdir, mkdtemp, readdir, readFile, realpath, rm, symlink, writeFile } from "node:fs/promises"
import { createServer } from "node:http"
import { once } from "node:events"
import { tmpdir } from "node:os"
import { delimiter, dirname, join, resolve } from "node:path"
import { test } from "node:test"
import { fileURLToPath } from "node:url"
import { promisify } from "node:util"

const repo = fileURLToPath(new URL("../", import.meta.url))
const run = promisify(execFile)
const optIn = "CUMARU_TEST_OPENCODE_RUNTIME=1"
const skip = process.env.CUMARU_TEST_OPENCODE_RUNTIME !== "1" && `Set ${optIn} to run with OpenCode 2.6.4 and rg`
const model = "fixture/fixture"
const query = "ISSUE188_QUERY"
const knowledgeMarker = "ISSUE188_KNOWLEDGE_38b7"
const sourceMarker = "ISSUE188_SOURCE_91ac"

/** Serves one scripted tool call per conversation dispatch, capturing what OpenCode sends back. */
async function startProvider(t, calls) {
  const systems = []
  const outputs = new Map()
  let failure
  const server = createServer(async (req, res) => {
    try {
      assert.equal(`${req.method} ${req.url}`, "POST /v1/chat/completions")
      req.setEncoding("utf8")
      let data = ""
      for await (const chunk of req) data += chunk
      const { model, messages, tools } = JSON.parse(data)
      assert.equal(model, "fixture")
      let delta = { content: "Fixture complete." }
      let finish = "stop"

      if (tools?.length) {
        const step = systems.length
        assert.ok(step <= calls.length, "Unexpected extra conversation request")
        systems.push(messages.filter(m => m.role === "system").map(m => m.content).join("\n"))
        for (const m of messages.filter(m => m.role === "tool")) outputs.set(m.tool_call_id, m.content)

        if (step < calls.length) {
          const [name, input] = calls[step]
          assert.ok(tools.some(tool => tool.function.name === name), `Missing OpenCode tool: ${name}`)
          delta = { tool_calls: [{
            index: 0, id: `call_${step}`, type: "function",
            function: { name, arguments: JSON.stringify(input) },
          }] }
          finish = "tool_calls"
        }
      }

      res.writeHead(200, { "Content-Type": "text/event-stream" })
      for (const [part, reason] of [[{ role: "assistant" }, null], [delta, null], [{}, finish]]) {
        const event = {
          id: `fixture-${systems.length}`, object: "chat.completion.chunk", created: 1, model,
          choices: [{ index: 0, delta: part, finish_reason: reason }],
        }
        res.write(`data: ${JSON.stringify(event)}\n\n`)
      }
      res.end("data: [DONE]\n\n")
    } catch (error) {
      failure ??= error
      res.writeHead(400).end(JSON.stringify({ error: { message: String(error) } }))
    }
  })
  t.after(() => {
    server.close()
    server.closeAllConnections()
  })
  server.listen(0, "127.0.0.1")
  await once(server, "listening")

  return { systems, outputs, baseURL: `http://127.0.0.1:${server.address().port}/v1`, get failure() { return failure } }
}

/** Verifies that a permission rejection gives navigation guidance without file output. */
function assertDenied(output, label, guidance) {
  assert.match(output, /^\{/, `${label} did not return a permission error: ${output}`)
  const { error, content } = JSON.parse(output)
  assert.equal(error?.type, "permission.rejected", label)
  assert.match(error.message, guidance, label)
  assert.match(error.message, /cumaru map.*cumaru get/, label)
  assert.deepEqual(content, [], label)
  assert.ok(!output.includes(knowledgeMarker), `${label} returned knowledge contents`)
}

for (const root of [".cumaru", ".knowledge"]) {
  test(`OpenCode runtime redirects targeted knowledge tools (${root})`, { skip }, async (t) => {
    const cumaru = resolve(process.env.CUMARU_TEST_BINARY ?? join(repo, "target/debug/cumaru"))
    const opencode = process.env.OPENCODE_TEST_BINARY ? resolve(process.env.OPENCODE_TEST_BINARY) : "opencode"
    await access(cumaru, constants.X_OK).catch(error => {
      throw new Error(`Run cargo build --locked or set CUMARU_TEST_BINARY: ${cumaru}`, { cause: error })
    })

    const scratch = await realpath(await mkdtemp(join(tmpdir(), "cumaru-opencode-runtime-")))
    t.after(() => rm(scratch, { recursive: true, force: true }))
    const project = join(scratch, "project")
    const home = join(scratch, "home")
    const bin = join(scratch, "bin")
    await Promise.all([mkdir(project), mkdir(home), mkdir(bin)])

    const inventory = join(scratch, "inventory.json")
    const domain = "domains/sdlc-light"
    const entries = await readdir(join(repo, domain), { recursive: true, withFileTypes: true })
    const tree = entries.filter(entry => entry.isFile() && entry.name !== ".DS_Store").map(entry => ({
      path: join(entry.parentPath ?? entry.path, entry.name).slice(repo.length), type: "blob", mode: "100644",
    }))
    await writeFile(inventory, JSON.stringify({ truncated: false, tree }))
    await copyFile(join(repo, "tests/native/curl-stub.sh"), join(bin, "curl"))
    await chmod(join(bin, "curl"), 0o700)
    await symlink(cumaru, join(bin, "cumaru"))

    const env = {
      HOME: home, PATH: `${bin}${delimiter}${process.env.PATH}`, TMPDIR: scratch, SHELL: "/bin/bash", TERM: "dumb",
      XDG_CONFIG_HOME: join(home, "config"), XDG_DATA_HOME: join(home, "data"),
      XDG_STATE_HOME: join(home, "state"), XDG_CACHE_HOME: join(home, "cache"),
      CUMARU_TEST_SOURCE: repo, CUMARU_TEST_INVENTORY: inventory, CUMARU_TEST_REQUESTS: join(scratch, "curl.log"),
      OPENCODE_DISABLE_AUTOUPDATE: "1", OPENCODE_DISABLE_MODELS_FETCH: "1", OPENCODE_DISABLE_FREE_MODELS: "1",
      MOCK_API_KEY: "fixture",
    }
    const options = { cwd: project, env, encoding: "utf8", timeout: 45_000, killSignal: "SIGKILL" }
    const nativeOptions = { ...options, env: { ...env, ...(root === ".cumaru" ? {} : { CUMARU_ROOT: root }) } }
    assert.match(execFileSync(opencode, ["--version"], options).trim(), /^(?:opencode v?)?2\.6\.4$/)
    execFileSync("rg", ["--version"], options)
    execFileSync(cumaru, ["install", "agent", "opencode", "--domain", "sdlc-light"], nativeOptions)

    const file = "issue-188.md"
    const target = `specs/${file}`
    const knowledge = join(project, root, target)
    const source = join(project, "src", file)
    const heading = "# Runtime fixture"
    const selector = `${target}:4,6`
    await mkdir(dirname(source))
    await writeFile(knowledge, `---\nsummary: Disposable knowledge for the runtime permission regression.\n---\n${heading}\n\n${query} ${knowledgeMarker}\n`)
    await writeFile(source, `${query} ${sourceMarker}\n`)

    const sourceQuery = ["context", "--scope", "source", query]
    assert.equal(execFileSync(cumaru, sourceQuery, nativeOptions), "", "Source is not selected by default")
    const treeConfig = join(project, root, "config.yaml")
    const yaml = await readFile(treeConfig, "utf8")
    await writeFile(treeConfig, yaml.replace("adopter: [plans, specs, exploring], source: []", "adopter: [plans, specs, exploring], source: [src]"))
    assert.ok(execFileSync(cumaru, sourceQuery, nativeOptions).startsWith(`./src/${file}:`), "Source is ranked only after opt-in")

    const prefix = root === ".cumaru" ? "" : `CUMARU_ROOT=${root} `
    const calls = [
      ["shell", { command: `cat ${root}/${target}` }],
      ["read", { path: knowledge }],
      ["grep", { pattern: query, path: dirname(knowledge) }],
      ["glob", { pattern: `**/${file}`, path: dirname(knowledge) }],
      ["shell", { command: `rg ${query} ${root}/specs/` }],
      ["read", { path: source }],
      ["grep", { pattern: query, path: dirname(source) }],
      ["glob", { pattern: `**/${file}`, path: dirname(source) }],
      ["shell", { command: `rg ${query} src/` }],
      ["shell", { command: `${prefix}cumaru map ${target}` }],
      ["shell", { command: `${prefix}cumaru get ${selector}` }],
    ]
    const provider = await startProvider(t, calls)

    const configPath = join(project, ".opencode/opencode.json")
    const config = JSON.parse(await readFile(configPath, "utf8"))
    config.model = model
    config.small_model = model
    config.providers = { fixture: {
      name: "Fixture", env: ["MOCK_API_KEY"], package: "@opencode/ai/providers/openai-compatible",
      settings: { baseURL: provider.baseURL }, models: { fixture: { name: "Fixture" } },
    } }
    config.permissions = [{ action: "*", resource: "*", effect: "allow" }]
    await writeFile(configPath, JSON.stringify(config))

    const result = await run(opencode, ["--standalone", "run", "--archived", "--format", "json", "--model", model,
      "Run the scripted permission fixtures."], options).catch(error => { throw provider.failure ?? error })
    if (provider.failure) throw provider.failure
    assert.equal(provider.systems.length, calls.length + 1, `Incomplete conversation: ${result.stderr}\n${result.stdout.slice(-2000)}`)
    assert.equal(provider.outputs.size, calls.length)

    const output = i => provider.outputs.get(`call_${i}`)
    assertDenied(output(0), "legacy cat", /Cumaru blocks shell reads/)
    for (const i of [1, 2, 3, 4]) {
      assertDenied(output(i), `${calls[i][0]} in knowledge tree`, /Use the Cumaru CLI.*cumaru context/)
      assert.ok(!output(i).includes(file), `${calls[i][0]} returned a knowledge match`)
      assert.ok(output(i).includes(`${prefix}cumaru map <path>`), "Guidance must use the installed root")
    }
    for (const i of [5, 6, 8]) assert.ok(output(i).includes(sourceMarker), `${calls[i][0]} must read source: ${output(i)}`)
    assert.equal(output(7).trim(), source)
    assert.equal(output(9).trim(), `${selector}\t${heading}`)
    assert.equal(output(10).trim(), `==> ${selector} <==\n${heading}\n\n${query} ${knowledgeMarker}`)

    const [session, digest] = ["session", "prompt"].map(hook => execFileSync(cumaru, ["hooks", hook], nativeOptions).trim())
    const disciplinePath = join(root, "disciplines", "cumaru-first.md")
    const discipline = (await readFile(join(project, disciplinePath), "utf8")).trim()
    assert.ok(session.includes(discipline), "The native session payload must include the discipline body")
    assert.ok(digest.includes(disciplinePath), "The native prompt payload must include the discipline digest")
    assert.ok(!digest.includes(discipline), "The prompt digest must not repeat the full discipline")
    for (const [i, system] of provider.systems.entries()) {
      assert.equal(system.split(session).length - 1, 1, `Session payload on conversation request ${i}`)
      assert.equal(system.split(digest).length - 1, 1, `Prompt digest on conversation request ${i}`)
      assert.ok(system.indexOf(session) < system.indexOf(digest), `Context order on conversation request ${i}`)
    }
  })
}
