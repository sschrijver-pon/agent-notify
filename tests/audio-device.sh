#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home"
cat > "$tmp/bin/uname" <<'EOF'
#!/usr/bin/env bash
echo Darwin
EOF
cat > "$tmp/bin/swift" <<'EOF'
#!/usr/bin/env bash
echo "$2" >> "$HOME/swift-calls"
[[ "$CODEX_NOTIFY_AUDIO_DEVICE" == "Available" ]] || exit 1
[[ "$2" != "lookup" ]] || echo 42
EOF
cat > "$tmp/bin/terminal-notifier" <<'EOF'
#!/usr/bin/env bash
echo notification >> "$HOME/notifications"
printf '%s\n' "$@" > "$HOME/notification-args"
EOF
cat > "$tmp/bin/say" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "$HOME/say-args"
cat > "$HOME/say-text"
EOF
cat > "$tmp/bin/afplay" <<'EOF'
#!/usr/bin/env bash
echo called >> "$HOME/afplay-calls"
EOF
cat > "$tmp/bin/logger" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$HOME/log"
EOF
chmod +x "$tmp/bin/"*
export HOME="$tmp/home" PATH="$tmp/bin:$PATH" CODEX_NOTIFY_SAY=1 CODEX_NOTIFY_BELL=1

CODEX_NOTIFY_AUDIO_DEVICE=Missing "$root/agent-notify" "Title [[slnc 5000]]" "Message" 2>"$tmp/stderr"
for _ in {1..100}; do
  [[ -f "$HOME/log" ]] && [[ "$(wc -l < "$HOME/log")" -ge 2 ]] && break
  sleep 0.02
done
[[ -f "$HOME/notifications" && ! -e "$HOME/say-args" && ! -e "$HOME/afplay-calls" ]]
[[ "$(wc -l < "$HOME/log")" -ge 2 ]]
if grep -q $'\a' "$tmp/stderr"; then
  echo "unexpected terminal bell" >&2
  exit 1
fi

CODEX_NOTIFY_AUDIO_DEVICE=Available "$root/agent-notify" "Title [[slnc 5000]]" "Message" 2>/dev/null
for _ in {1..100}; do
  [[ -s "$HOME/say-text" ]] && break
  sleep 0.02
done
[[ "$(cat "$HOME/say-text")" == "Title slnc 5000 [[slnc 1500]]" ]]
[[ "$(cat "$HOME/say-args")" == *"-a 42"* ]]
[[ ! -e "$HOME/afplay-calls" ]]

rm -f "$HOME/say-text"
payload='{"hook_event_name":"AgentNotify","agent_notify_agent":"Copilot","agent_notify_category":"stop","agent_notify_text":"A very long answer that should not be read aloud"}'
printf '%s' "$payload" | CODEX_NOTIFY_AUDIO_DEVICE=Available CODEX_NOTIFY_BRIEF_COMPLETION=1 \
  "$root/agent-notify" 2>/dev/null
for _ in {1..100}; do
  [[ -s "$HOME/say-text" ]] && break
  sleep 0.02
done
[[ "$(cat "$HOME/say-text")" == "Copilot is klaar. [[slnc 1500]]" ]]
grep -Fx "Copilot is klaar." "$HOME/notification-args" >/dev/null
grep -Fx "Taak afgerond." "$HOME/notification-args" >/dev/null
count="$(wc -l < "$HOME/notifications")"
printf '%s' '{"hook_event_name":"AgentNotify","agent_notify_agent":"Copilot","agent_notify_category":"question","agent_notify_text":"Question"}' |
  CODEX_NOTIFY_AUDIO_DEVICE=Available CODEX_NOTIFY_BRIEF_COMPLETION=1 "$root/agent-notify" 2>/dev/null
[[ "$(wc -l < "$HOME/notifications")" == "$count" ]]
echo "audio-device: all cases pass"
