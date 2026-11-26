#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home"
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/config" TEST_LOG="$tmp/events"

output="$(printf '%s' '{"type":"form.created","data":{"form":{"fields":[{"description":"Choose?"},{"hidden":true,"title":"Hidden"}]}}}' | python3 "$root/copilot-events.py" opencode)"
[[ "$output" == *"Choose?"* && "$output" != *"Hidden"* ]]
output="$(printf '%s' '{"type":"permission.asked","data":{"action":"bash"}}' | python3 "$root/copilot-events.py" opencode)"
[[ "$output" == *'"agent_notify_category": "approval"'* ]]
output="$(printf '%s' '{"type":"session.idle","final_text":"Done"}' | python3 "$root/copilot-events.py" opencode)"
[[ "$output" == *'"agent_notify_text": "Done"'* ]]
output="$(printf '%s' '{"type":"session.execution.succeeded","final_text":"Done"}' | python3 "$root/copilot-events.py" opencode)"
[[ "$output" == *'"agent_notify_text": "Done"'* ]]

"$root/agent-notify" --setup-opencode >/dev/null
plugin="$XDG_CONFIG_HOME/opencode/plugins/agent-notify.js"
cp "$plugin" "$tmp/original"
"$root/agent-notify" --setup-opencode >/dev/null
cmp "$tmp/original" "$plugin"
cat > "$tmp/notifier" <<'EOF'
#!/usr/bin/env python3
import os, sys
with open(os.environ["TEST_LOG"], "a") as out:
    out.write(sys.stdin.read() + "\n")
EOF
chmod +x "$tmp/notifier"
python3 - "$plugin" "$tmp/notifier" "$tmp/plugin.mjs" <<'PY'
import json, sys
source, notifier, target = sys.argv[1:]
text = open(source, encoding="utf-8").read()
start, end = text.index("const script = "), text.index("\n", text.index("const script = "))
text = text[:start] + "const script = " + json.dumps(notifier) + text[end:]
open(target, "w", encoding="utf-8").write(text)
PY
node --input-type=module - "$tmp/plugin.mjs" <<'JS'
import { pathToFileURL } from "node:url"
const plugin = (await import(pathToFileURL(process.argv[2]))).default
const events = [
  { type: "form.created", data: { form: { title: "Choose" } } },
  { type: "session.text.ended", data: { sessionID: "s", assistantMessageID: "m", text: "Done" } },
  { type: "session.step.ended", data: { sessionID: "s", assistantMessageID: "m", finish: "stop" } },
  { type: "session.execution.succeeded", data: { sessionID: "s" } },
]
plugin.setup({
  location: { directory: "/project" },
  event: { async *subscribe() { yield* events } },
  session: { async get() { return {} } },
})
await new Promise(resolve => setTimeout(resolve, 500))
JS
python3 - "$TEST_LOG" <<'PY'
import json, sys
with open(sys.argv[1], encoding="utf-8") as f:
    events = [json.loads(line) for line in f]
assert {event["type"] for event in events} == {"form.created", "session.execution.succeeded"}
assert next(event for event in events if event["type"] == "session.execution.succeeded")["final_text"] == "Done"
PY
echo "opencode: all cases pass"
