import { execFile } from "node:child_process"
import { lstat } from "node:fs/promises"
import { join } from "node:path"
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
        encoding: "utf8",
      },
      (error, stdout) => resolve(error ? "" : stdout),
    )
    child.stdin.on("error", () => resolve(""))
    child.stdin.end(input)
  }).catch(() => "")
}

/** Translates the native read redirect into an OpenCode shell permission denial. */
async function redirectRead(event) {
  if (event.action !== "shell" || event.source?.type !== "tool" || event.effect === "deny") return

  const command = event.resources.join("\n")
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
