#!/usr/bin/env bash
# shellcheck disable=SC2016  # the backticks in the test messages are literal markdown
# The Codex event parser, run straight from the script: notification text without markdown, clipped at a word
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
parser="$(mktemp)"
trap 'rm -f "$parser"' EXIT
sed -n "/python3 - \"\$payload\" <<'PY'/,/^PY\$/p" "$repo_root/agent-notify" | sed '1d;$d' > "$parser"

title() { python3 "$parser" "$1" | head -1; }

got="$(title '{"type":"agent-turn-complete","last-assistant-message":"**Done.** Fixed the `setup` step in __init__.py.","input-messages":["x"]}')"
[[ "$got" == "Codex: Done. Fixed the setup step in __init__.py." ]] || { echo "markdown: got '$got'" >&2; exit 1; }

got="$(title '{"type":"agent-turn-complete","last-assistant-message":"The migration renamed every column in the accounts table and rebuilt the indexes that depended on them","input-messages":["x"]}')"
[[ "$got" == *"…" && "$got" != *" …" && ${#got} -le 97 ]] || { echo "clip: got '$got'" >&2; exit 1; }
[[ "$got" == "Codex: The migration renamed every column in the accounts table and rebuilt the indexes that…" ]] || { echo "clip at a word: got '$got'" >&2; exit 1; }

# The text as written, and a terminal version with real bold, come after the fields the script already reads
out="$(python3 "$parser" '{"type":"agent-turn-complete","last-assistant-message":"**Done.** Fixed `setup`.","input-messages":["x"]}')"
raw="$(sed -n 10p <<< "$out")"
styled="$(sed -n 12p <<< "$out")"
[[ "$raw" == 'Codex: **Done.** Fixed `setup`.' ]] || { echo "raw: got '$raw'" >&2; exit 1; }
[[ "$styled" == $'Codex: \e[1mDone.\e[22m Fixed \e[36msetup\e[39m.' ]] || { echo "styled: got '$styled'" >&2; exit 1; }

sed -n "/python3 - \"\$stdin_json\" <<'PY'/,/^PY\$/p" "$repo_root/agent-notify" | sed '1d;$d' > "$parser"
out="$(python3 "$parser" '{"hook_event_name":"Notification","notification_type":"elicitation_dialog","title":"Question","message":"Choose one"}')"
[[ "$(sed -n 1p <<< "$out")" == "Claude: Question" && "$(sed -n 5p <<< "$out")" == "question" ]]
out="$(python3 "$parser" '{"hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"description":"Check status"}}')"
[[ "$(sed -n 1p <<< "$out")" == "Claude: Check status" && "$(sed -n 5p <<< "$out")" == "approval" ]]
out="$(python3 "$parser" '{"hook_event_name":"PreToolUse","tool_name":"AskUserQuestion","tool_input":{"questions":[{"question":"Continue?"}]}}')"
[[ "$(sed -n 1p <<< "$out")" == "Claude: Continue?" && "$(sed -n 5p <<< "$out")" == "question" ]]
out="$(python3 "$parser" '{"hook_event_name":"PreToolUse","tool_name":"ExitPlanMode","tool_input":{}}')"
[[ "$(sed -n 5p <<< "$out")" == "question" ]]
out="$(python3 "$parser" '{"hook_event_name":"Notification","notification_type":"permission_prompt","message":"Claude needs your permission to use Bash."}')"
[[ -z "$out" ]]

echo "format: all cases pass"
