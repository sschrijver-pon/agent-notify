#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

HOME="$tmp/home" CODEX_NOTIFY_BIN_DIR="$tmp/bin" "$root/install-agent-notify.sh" >/dev/null
[[ -f "$tmp/bin/agent-notify" ]]
for file in audio-device.swift copilot-events.py opencode-plugin.js; do
  [[ -f "$tmp/bin/agent-notify.d/$file" ]]
done
[[ "$("$tmp/bin/agent-notify" --version)" == "agent-notify $(cat "$root/VERSION")" ]]
mkdir -p "$tmp/home"
HOME="$tmp/home" COPILOT_HOME="$tmp/home/copilot" "$tmp/bin/agent-notify" --setup-copilot >/dev/null
HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home/config" "$tmp/bin/agent-notify" --setup-opencode >/dev/null
[[ -f "$tmp/home/copilot/hooks/agent-notify.json" ]]
[[ -f "$tmp/home/config/opencode/plugins/agent-notify.js" ]]
mkdir -p "$tmp/home/.claude"
printf '%s\n' '{"keep":"value","hooks":{"Stop":[{"hooks":[{"type":"command","command":"existing"}]}]}}' > "$tmp/home/.claude/settings.json"
HOME="$tmp/home" "$tmp/bin/agent-notify" --setup-claude >/dev/null
HOME="$tmp/home" "$tmp/bin/agent-notify" --setup-claude >/dev/null
python3 - "$tmp/home/.claude/settings.json" "$tmp/bin/agent-notify" <<'PY'
import json, shlex, sys
with open(sys.argv[1]) as f:
    config = json.load(f)
assert config["keep"] == "value"
assert config["hooks"]["Stop"][0]["hooks"][0]["command"] == "existing"
for event in ("Stop", "Notification", "PermissionRequest", "PreToolUse"):
    matches = [h for entry in config["hooks"][event] for h in entry["hooks"]
               if h["command"] == shlex.quote(sys.argv[2])]
    assert len(matches) == 1 and matches[0]["async"]
PY
echo "install: all cases pass"
