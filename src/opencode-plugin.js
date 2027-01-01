import { execFile } from "node:child_process"
import { lstat } from "node:fs/promises"
import { basename, join, resolve, sep } from "node:path"
import { fileURLToPath } from "node:url"

const cwd = fileURLToPath(new URL("../../../", import.meta.url))
const root = "__CUMARU_ROOT__"
const timeout = 2000
const sessionBudget = 65536
const promptBudget = 32768
const pretoolBudget = 8192

/** Runs one bounded native hook and discards output from a failed process. */
function runHook(hook, maxBuffer, input) {
  return new Promise((resolve) => {
    const child = execFile(
      "cumaru",
      ["hooks", hook],
      {
        cwd,
        env: { ...process.env, CUMARU_ROOT: root },
        timeout,
        maxBuffer,
        killSignal: "SIGKILL",
        windowsHide: true,
        encoding: "buffer",
      },
      (error, stdout) => resolve(error ? "" : stdout.toString("utf8")),
    )
    child.stdin.on("error", () => resolve(""))
    child.stdin.end(input)
  }).catch(() => "")
}

/** Matches a literal path at or below the installed tree, not a sibling with the same prefix. */
function inTree(path) {
  if (typeof path !== "string" || !path) return false
  const tree = resolve(cwd, root)
  const target = resolve(cwd, path)
  return target === tree || target.startsWith(tree + sep)
}

/** Finds explicit path operands in a simple rg invocation with a positional pattern. */
function searchesTree(command) {
  const text = command.trim()
  const word = /(?:'([^'\n]*)'|"([^"\\$`\n]*)"|([^\s'"\\$`;&|<>()*?\[\]{}#~=]+))(?:[ \t]+|$)/y
  const tokens = []
  while (word.lastIndex < text.length) {
    const match = word.exec(text)
    if (!match) return false
    tokens.push(match[1] ?? match[2] ?? match[3])
  }

  const [program, ...args] = tokens
  if (!program || basename(program) !== "rg") return false

  while (/^-[nFiSwHh]+$|^--(?:hidden|no-ignore|fixed-strings|line-number|ignore-case|smart-case)$/.test(args[0])) args.shift()
  const positional = args[0] === "--"
  if (positional) args.shift()
  if (!positional && args.some(arg => arg.startsWith("-"))) return false
  return args.slice(1).some(inTree)
}

/** Denies targeted native reads and searches, and preserves the existing shell read redirect. */
async function redirectRead(event) {
  if (event.source?.type !== "tool" || event.effect === "deny") return

  const resources = event.resources
  const targeted = event.action === "read" && resources.some(inTree)
    || (event.action === "grep" || event.action === "glob") && inTree(event.metadata?.path)
    || event.action === "shell" && resources.some(searchesTree)
  if (targeted) {
    const prefix = root === ".cumaru" ? "" : `CUMARU_ROOT=${root} `
    event.effect = "deny"
    event.message = `Use the Cumaru CLI from the project root for ${root}/: \`${prefix}cumaru context <query>\` or \`${prefix}cumaru tree [<dir>]\` to discover, \`${prefix}cumaru map <path>\` to outline, and \`${prefix}cumaru get <selector>\` to read. Use tree-relative paths.`
    return
  }
  if (event.action !== "shell") return

  const command = resources.join("\n")
  if (!command.includes(`${root}/`)) return

  const input = JSON.stringify({ tool_input: { command } })
  const output = await runHook("pretool", pretoolBudget, input)
  if (!output.trim()) return

  let decision
  try {
    decision = JSON.parse(output)?.hookSpecificOutput
  } catch {
    return
  }

  const reason = decision?.permissionDecisionReason
  if (decision?.permissionDecision === "deny" && typeof reason === "string" && reason.trim()) {
    event.effect = "deny"
    event.message = reason
  }
}

export default {
  id: "cumaru.context",
  /** Registers native context for the project that owns the plugin entrypoint. */
  async setup(ctx) {
    const tree = await lstat(join(cwd, root)).catch(() => undefined)
    if (!tree?.isDirectory()) return

    await ctx.session.hook("context", async (event) => {
      const [session, prompt] = await Promise.all([
        runHook("session", sessionBudget),
        runHook("prompt", promptBudget),
      ])

      for (const text of [session, prompt]) {
        if (text.trim()) event.system.push({ type: "text", text })
      }
    })

    await ctx.permission.hook("evaluate", redirectRead)
  },
}
