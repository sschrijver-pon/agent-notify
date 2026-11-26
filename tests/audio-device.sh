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
echo "audio-device: all cases pass"
