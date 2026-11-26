import { execFile } from "node:child_process"

const script = __AGENT_NOTIFY_SCRIPT__

export default {
  id: "agent-notify",
  setup(ctx) {
    const stop = new AbortController()
    void (async () => {
      const turns = new Map()
      const types = ["form.created", "permission.asked", "session.step.started",
        "session.text.ended", "session.step.ended", "session.step.failed", "session.idle",
        "session.execution.succeeded"]
      for await (const event of ctx.event.subscribe({ types, signal: stop.signal })) {
        if (event.location && event.location.directory !== ctx.location.directory) continue
        const { sessionID, assistantMessageID, text, finish } = event.data
        let payload = event
        if (event.type === "session.text.ended") {
          if (typeof text === "string") turns.set(sessionID, { assistantMessageID, text: text.slice(0, 1000) })
          continue
        }
        if (event.type === "session.step.ended") {
          const turn = turns.get(sessionID)
          if (turn && finish === "stop" && turn.assistantMessageID === assistantMessageID) turn.done = true
          else turns.delete(sessionID)
          continue
        }
        if (event.type === "session.idle" || event.type === "session.execution.succeeded") {
          const turn = turns.get(sessionID)
          turns.delete(sessionID)
          if (!turn?.done || (await ctx.session.get({ sessionID })).parentID) continue
          payload = { ...event, final_text: turn.text }
        } else if (event.type === "session.step.failed") {
          turns.delete(sessionID)
        } else if (event.type.startsWith("session.")) {
          turns.delete(sessionID)
          continue
        }
        const child = execFile(script, ["--opencode-hook"], error => {
          if (error) console.error("agent-notify: notification failed", error.message)
        })
        child.stdin.on("error", error => console.error("agent-notify: input not delivered", error.message))
        child.stdin.end(JSON.stringify(payload))
      }
    })().catch(error => {
      if (!stop.signal.aborted) console.error("agent-notify: subscription failed", error.message)
    })
    return () => stop.abort()
  },
}
