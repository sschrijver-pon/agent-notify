#!/usr/bin/env bash
set -euo pipefail

dest_dir="${CODEX_NOTIFY_BIN_DIR:-$HOME/bin}"
dest="$dest_dir/agent-notify"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
src="$script_dir/agent-notify"

if [[ ! -f "$src" ]]; then
  echo "Error: missing helper script at $src" >&2
  exit 1
fi

mkdir -p "$dest_dir"
cp "$src" "$dest"
mkdir -p "$dest_dir/agent-notify.d"
cp "$script_dir/copilot-events.py" "$dest_dir/agent-notify.d/copilot-events.py"
cp "$script_dir/audio-device.swift" "$dest_dir/agent-notify.d/audio-device.swift"
cp "$script_dir/opencode-plugin.js" "$dest_dir/agent-notify.d/opencode-plugin.js"
chmod +x "$dest"

if [[ -f "$script_dir/VERSION" ]]; then
  ver="$(cat "$script_dir/VERSION")"
  # Cross-platform sed -i (macOS needs '' arg, Linux does not)
  if sed --version >/dev/null 2>&1; then
    # GNU sed (Linux)
    sed -i "s/^VERSION=.*/VERSION=\"$ver\"/" "$dest"
  else
    # BSD sed (macOS)
    sed -i '' "s/^VERSION=.*/VERSION=\"$ver\"/" "$dest"
  fi
fi

echo "Installed: $dest"

echo ""
echo "Quick setup (auto-configures all detected agents):"
echo "  $dest --setup"
echo ""
echo "Or configure individually:"
echo "  $dest --setup-codex     # Codex CLI"
echo "  $dest --setup-claude    # Claude Code"
echo "  $dest --setup-gemini    # Gemini CLI"
echo "  $dest --setup-copilot   # Copilot CLI"
echo "  $dest --setup-opencode  # OpenCode"
echo ""
echo "macOS recommended: brew install terminal-notifier"
echo "Linux recommended: sudo apt install libnotify-bin (or notify-send)"
