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
echo "install: all cases pass"
