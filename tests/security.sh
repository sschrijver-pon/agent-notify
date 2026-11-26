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

cat > "$tmp/bin/uname" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$TEST_OS"
EOF
cat > "$tmp/bin/terminal-notifier" <<'EOF'
#!/usr/bin/env bash
while (($#)); do
  if [[ "$1" == "-execute" ]]; then
    printf '%s' "$2" > "$HOME/execute-command"
    break
  fi
  shift
done
EOF
cat > "$tmp/bin/osascript" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$HOME/osascript-args"
EOF
chmod +x "$tmp/bin/terminal-notifier" "$tmp/bin/osascript"
malicious_dir="$tmp/project'; touch injected-mac; #"
mkdir -p "$malicious_dir"
mac_payload="$(python3 - "$malicious_dir" <<'PY'
import json, sys
print(json.dumps({"type": "agent-turn-complete", "last-assistant-message": "Done", "cwd": sys.argv[1]}))
PY
)"
(
  cd "$tmp"
  TEST_OS=Darwin HOME="$tmp/home" PATH="$tmp/bin:$PATH" CODEX_SILENT=1 CODEX_NOTIFY_BELL=0 \
    CODEX_ACTIVATE_BUNDLE="bundle'; touch injected-bundle; #" TMUX='' ZELLIJ='' \
    KITTY_WINDOW_ID='' WEZTERM_PANE='' "$repo_root/agent-notify" "$mac_payload" >/dev/null 2>&1
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" /bin/sh -c "$(cat "$tmp/home/execute-command")"
  [[ ! -e injected-mac && ! -e injected-bundle ]]
  grep -Fx "bundle'; touch injected-bundle; #" "$tmp/home/osascript-args" >/dev/null
  grep -Fx "project'; touch injected-mac; #" "$tmp/home/osascript-args" >/dev/null
)

cat > "$tmp/bin/kitty" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$HOME/kitty-args"
EOF
chmod +x "$tmp/bin/kitty"
(
  cd "$tmp"
  TEST_OS=Darwin HOME="$tmp/home" PATH="$tmp/bin:$PATH" CODEX_SILENT=1 CODEX_NOTIFY_BELL=0 \
    TMUX='' ZELLIJ='' WEZTERM_PANE='' KITTY_LISTEN_ON="socket'; touch injected-kitty; #" \
    KITTY_WINDOW_ID="1; touch injected-window" "$repo_root/agent-notify" "$mac_payload" >/dev/null 2>&1
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" /bin/sh -c "$(cat "$tmp/home/execute-command")"
  [[ ! -e injected-kitty && ! -e injected-window ]]
  grep -Fx "socket'; touch injected-kitty; #" "$tmp/home/kitty-args" >/dev/null
  grep -Fx "id:1; touch injected-window" "$tmp/home/kitty-args" >/dev/null
)

cat > "$tmp/bin/tmux" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == display-message ]]; then
  printf "%s\n" "pane'; touch injected-pane; #"
else
  printf '%s\n' "$@" > "$HOME/tmux-args"
fi
EOF
cat > "$tmp/bin/zellij" <<'EOF'
#!/usr/bin/env bash
if [[ "$1" == action && "$2" == dump-layout ]]; then
  printf '%s\n' 'tab name="tab'"'"'; touch injected-tab; #" focus=true'
else
  printf '%s\n' "$@" > "$HOME/zellij-args"
fi
EOF
cat > "$tmp/bin/wezterm" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$@" > "$HOME/wezterm-args"
EOF
chmod +x "$tmp/bin/tmux" "$tmp/bin/zellij" "$tmp/bin/wezterm"
(
  cd "$tmp"
  TEST_OS=Darwin HOME="$tmp/home" PATH="$tmp/bin:$PATH" CODEX_SILENT=1 CODEX_NOTIFY_BELL=0 \
    TMUX="socket'; touch injected-tmux; #,1,0" ZELLIJ='' KITTY_WINDOW_ID='' WEZTERM_PANE='' \
    "$repo_root/agent-notify" "$mac_payload" >/dev/null 2>&1
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" /bin/sh -c "$(cat "$tmp/home/execute-command")"
  [[ ! -e injected-tmux && ! -e injected-pane ]]
  grep -Fx "socket'; touch injected-tmux; #" "$tmp/home/tmux-args" >/dev/null
  grep -Fx "pane'; touch injected-pane; #" "$tmp/home/tmux-args" >/dev/null

  TEST_OS=Darwin HOME="$tmp/home" PATH="$tmp/bin:$PATH" CODEX_SILENT=1 CODEX_NOTIFY_BELL=0 \
    TMUX='' ZELLIJ=1 ZELLIJ_SESSION_NAME="session'; touch injected-session; #" \
    KITTY_WINDOW_ID='' WEZTERM_PANE='' "$repo_root/agent-notify" "$mac_payload" >/dev/null 2>&1
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" /bin/sh -c "$(cat "$tmp/home/execute-command")"
  [[ ! -e injected-tab && ! -e injected-session ]]
  grep -Fx "tab'; touch injected-tab; #" "$tmp/home/zellij-args" >/dev/null
  grep -Fx "session'; touch injected-session; #" "$tmp/home/zellij-args" >/dev/null

  TEST_OS=Darwin HOME="$tmp/home" PATH="$tmp/bin:$PATH" CODEX_SILENT=1 CODEX_NOTIFY_BELL=0 \
    TMUX='' ZELLIJ='' KITTY_WINDOW_ID='' WEZTERM_PANE="1; touch injected-wez-pane" \
    WEZTERM_UNIX_SOCKET="socket'; touch injected-wez; #" "$repo_root/agent-notify" "$mac_payload" >/dev/null 2>&1
  HOME="$tmp/home" PATH="$tmp/bin:$PATH" /bin/sh -c "$(cat "$tmp/home/execute-command")"
  [[ ! -e injected-wez && ! -e injected-wez-pane ]]
  grep -Fx "1; touch injected-wez-pane" "$tmp/home/wezterm-args" >/dev/null
  grep -Fx "socket'; touch injected-wez; #" "$tmp/home/wezterm-args" >/dev/null
)

cat > "$tmp/bin/powershell.exe" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *ToastNotificationManager*)
    printf '%s\n' "$*" > "$HOME/toast-command"
    printf '%s\n' "$CODEX_NOTIFY_PS_TITLE" "$CODEX_NOTIFY_PS_MESSAGE" > "$HOME/toast-values"
    ;;
  *SoundPlayer*)
    printf '%s\n' "$*" > "$HOME/sound-command"
    printf '%s\n' "$CODEX_NOTIFY_PS_SOUND" > "$HOME/sound-value"
    ;;
  *System.Speech*)
    printf '%s\n' "$*" > "$HOME/speech-command"
    printf '%s\n' "$CODEX_NOTIFY_PS_TEXT" > "$HOME/speech-value"
    ;;
esac
EOF
chmod +x "$tmp/bin/powershell.exe"
win_title="Title'; touch $tmp/injected-win; #"
win_sound="$tmp/sound'; touch $tmp/injected-sound; #"
(
  cd "$tmp"
  TEST_OS=MINGW64_NT HOME="$tmp/home" PATH="$tmp/bin:$PATH" CODEX_NOTIFY_BELL=0 \
    CODEX_NOTIFY_SOUND="$win_sound" CODEX_NOTIFY_SAY=1 \
    "$repo_root/agent-notify" "$win_title" 'Message <&>' >/dev/null 2>&1
)
for _ in {1..100}; do
  [[ -f "$tmp/home/sound-value" && -f "$tmp/home/speech-value" ]] && break
  sleep 0.02
done
[[ ! -e "$tmp/injected-win" && ! -e "$tmp/injected-sound" ]]
grep -Fx "$win_title" "$tmp/home/toast-values" >/dev/null
grep -Fx 'Message <&>' "$tmp/home/toast-values" >/dev/null
grep -Fx "$win_title" "$tmp/home/speech-value" >/dev/null
grep -Fx "$win_sound" "$tmp/home/sound-value" >/dev/null
if grep -F "$tmp/injected-" "$tmp/home/toast-command" "$tmp/home/speech-command" "$tmp/home/sound-command"; then
  echo "untrusted data was included in PowerShell source" >&2
  exit 1
fi

if command -v ruby >/dev/null 2>&1; then
  ruby - "$repo_root/Formula/agent-notify.rb" <<'RUBY'
class Formula
  def self.method_missing(*); end
  def self.test; end
  def self.disable!(date:, because:)
    raise "formula is not disabled" if date > Time.now.strftime("%Y-%m-%d") || because.empty?
    @disabled = true
  end
  def self.disabled?; @disabled; end
  def odie(message); raise message; end
end
require ARGV.fetch(0)
raise "formula is not disabled" unless AgentNotify.disabled?
begin
  AgentNotify.new.install
rescue => error
  raise unless error.message.include?("unpatched")
else
  raise "unpatched formula installation succeeded"
end
RUBY
else
  echo "security: Ruby unavailable; Homebrew formula check skipped" >&2
fi
echo "security: completed"
