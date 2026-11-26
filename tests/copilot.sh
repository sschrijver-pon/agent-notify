#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home/session-state/demo"
export COPILOT_HOME="$tmp/home"
parser="$root/copilot-events.py"

output="$(printf '%s' '{"toolName":"ask_user","toolArgs":{"message":"Pick?","requestedSchema":{"properties":{"drink":{"title":"Drink","oneOf":[{"title":"Tea"},{"title":"Coffee"}]}}}}}' | python3 "$parser" tool)"
python3 - "$output" <<'PY'
import json, sys
data = json.loads(sys.argv[1])
assert data["agent_notify_category"] == "question"
assert data["agent_notify_text"] == "Pick? Drink Tea Coffee"
PY

output="$(printf '%s' '{"toolName":"ask_user","toolArgs":"{\"question\":\"Ready?\",\"choices\":[\"Yes\",\"No\"]}"}' | python3 "$parser" tool)"
[[ "$output" == *"Ready? Yes No"* ]]
[[ -z "$(printf '%s' '{"notification_type":"shell_completed"}' | python3 "$parser" notification)" ]]

log="$COPILOT_HOME/session-state/demo/events.jsonl"
printf '%s\n' '{"type":"assistant.message","data":{"content":"Final answer","phase":"final_answer"}}' > "$log"
payload="{\"sessionId\":\"demo\",\"transcriptPath\":\"$log\",\"timestamp\":123,\"stopReason\":\"end_turn\"}"
( sleep 0.3; printf '%s\n' '{"type":"hook.start","data":{"hookType":"agentStop","input":{"timestamp":123}}}' >> "$log" ) &
output="$(printf '%s' "$payload" | python3 "$parser" stop)"
[[ "$output" == *"Final answer"* ]]
wait

HOME="$tmp" "$root/agent-notify" --setup-copilot >/dev/null
cp "$COPILOT_HOME/hooks/agent-notify.json" "$tmp/original"
HOME="$tmp" "$root/agent-notify" --setup-copilot >/dev/null
cmp "$tmp/original" "$COPILOT_HOME/hooks/agent-notify.json"

mkdir -p "$tmp/bin"
cat > "$tmp/bin/uname" <<'EOF'
#!/usr/bin/env bash
echo Linux
EOF
cat > "$tmp/bin/notify-send" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$HOME/notification"
EOF
chmod +x "$tmp/bin/uname" "$tmp/bin/notify-send"
printf '%s' '{"toolName":"ask_user","toolArgs":{"question":"Ready?"}}' |
  HOME="$tmp" PATH="$tmp/bin:$PATH" CODEX_SILENT=1 CODEX_NOTIFY_BELL=0 \
    "$root/agent-notify" --copilot-hook tool
for _ in {1..100}; do
  [[ -f "$tmp/notification" ]] && break
  sleep 0.02
done
grep -q 'Copilot: Ready?' "$tmp/notification"
echo "copilot: all cases pass"
