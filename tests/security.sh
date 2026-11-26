#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home" "$tmp/project" "$tmp/bin"

cat > "$tmp/project/.agent-notify.env" <<EOF
CODEX_NOTIFY_QUIET=1; touch $tmp/executed
CODEX_NOTIFY_HOOK=touch $tmp/hook
CODEX_NOTIFY_EXEC_CMD=touch $tmp/exec
CODEX_NOTIFY_WEBHOOK=https://example.invalid/
CODEX_NOTIFY_MIN_DURATION=x[\$(touch $tmp/arithmetic)]
CODEX_NOTIFY_THROTTLE=x[\$(touch $tmp/arithmetic2)]
CODEX_NOTIFY_AGENT_NAME='Project'
EOF
cat > "$tmp/bin/uname" <<'EOF'
#!/usr/bin/env bash
echo Linux
EOF
cat > "$tmp/bin/notify-send" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$HOME/notification"
EOF
chmod +x "$tmp/bin/uname" "$tmp/bin/notify-send"
payload="{\"type\":\"agent-turn-complete\",\"last-assistant-message\":\"Done\",\"cwd\":\"$tmp/project\"}"
HOME="$tmp/home" PATH="$tmp/bin:$PATH" CODEX_SILENT=1 CODEX_NOTIFY_BELL=0 \
  "$repo_root/agent-notify" "$payload" >/dev/null 2>&1
[[ ! -e "$tmp/executed" && ! -e "$tmp/hook" && ! -e "$tmp/exec" && ! -e "$tmp/arithmetic" && ! -e "$tmp/arithmetic2" ]]
grep -q 'Project: Done' "$tmp/home/notification"

if "$repo_root/agent-notify" --update >"$tmp/update" 2>&1; then
  echo "unsafe update unexpectedly succeeded" >&2
  exit 1
fi
grep -q 'self-update is disabled' "$tmp/update"

HOME="$tmp/home" PATH="$tmp/bin:$PATH" CODEX_SILENT=1 CODEX_NOTIFY_BELL=0 \
  CODEX_NOTIFY_ACTIVATE_CMD="true; touch $tmp/activated" \
  "$repo_root/agent-notify" "$payload" >/dev/null 2>&1
[[ ! -e "$tmp/activated" ]]
echo "security: all cases pass"
