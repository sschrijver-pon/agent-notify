#!/usr/bin/env python3
"""Translate Copilot CLI hooks to agent-notify's stdin format."""
import json
import os
import re
import sys
import time
from collections import deque


def final_answer(data):
    session = data.get("sessionId")
    timestamp = data.get("timestamp")
    if not isinstance(session, str) or not re.fullmatch(r"[A-Za-z0-9_-]+", session):
        return ""
    if not isinstance(timestamp, (int, float)):
        return ""
    root = os.environ.get("COPILOT_HOME", os.path.join(os.path.expanduser("~"), ".copilot"))
    path = os.path.join(root, "session-state", session, "events.jsonl")
    if data.get("transcriptPath") != path:
        return ""
    for _ in range(30):
        try:
            with open(path, encoding="utf-8") as transcript:
                lines = deque(transcript, maxlen=40)
        except OSError:
            lines = ()
        text = ""
        for line in lines:
            try:
                event = json.loads(line)
            except ValueError:
                continue
            if not isinstance(event, dict) or event.get("agentId") is not None:
                continue
            kind = event.get("type")
            details = event.get("data")
            if not isinstance(details, dict):
                continue
            hook_input = details.get("input")
            if (kind == "hook.start" and details.get("hookType") == "agentStop"
                    and isinstance(hook_input, dict) and hook_input.get("timestamp") == timestamp):
                return text if isinstance(text, str) else ""
            if kind == "assistant.message":
                text = (details.get("content", "") if not details.get("toolRequests")
                        and details.get("phase") in (None, "final_answer") else "")
            elif kind in ("user.message", "assistant.turn_start", "tool.execution_start"):
                text = ""
        time.sleep(0.1)
    print("agent-notify: Copilot final-turn transcript not ready", file=sys.stderr)
    return ""


def question(args):
    if isinstance(args, str):
        try:
            args = json.loads(args)
        except ValueError:
            return ""
    if not isinstance(args, dict):
        return ""
    parts = [args.get("question") or args.get("message")]
    choices = args.get("choices")
    if isinstance(choices, list):
        parts.extend(choices)
    schema = args.get("requestedSchema")
    fields = schema.get("properties", {}) if isinstance(schema, dict) else {}
    if isinstance(fields, dict):
        for field in fields.values():
            if not isinstance(field, dict):
                continue
            parts.extend((field.get("title"), field.get("description")))
            choices = field.get("oneOf", field.get("enum", []))
            if isinstance(choices, list):
                parts.extend(choice.get("title", choice.get("const")) if isinstance(choice, dict)
                             else choice for choice in choices)
    return " ".join(dict.fromkeys(part.strip() for part in parts
                                   if isinstance(part, str) and part.strip()))


def main():
    mode = sys.argv[1]
    try:
        data = json.load(sys.stdin)
    except (ValueError, TypeError):
        return
    if not isinstance(data, dict):
        return
    category, text = "", ""
    agent = "Copilot"
    if mode == "opencode":
        agent = "OpenCode"
        kind = data.get("type")
        details = data.get("data") if isinstance(data.get("data"), dict) else {}
        if kind in ("session.idle", "session.execution.succeeded"):
            category, text = "stop", data.get("final_text", "")
        elif kind == "session.step.failed":
            category, text = "error", "Session step failed"
        elif kind == "permission.asked":
            category, text = "approval", details.get("action") or "Permission required"
        elif kind == "form.created":
            form = details.get("form") if isinstance(details.get("form"), dict) else {}
            fields = form.get("fields") if isinstance(form.get("fields"), list) else []
            parts = [field.get("description") or field.get("title") for field in fields
                     if isinstance(field, dict) and not field.get("hidden") and not field.get("when")]
            text = " ".join(part for part in parts if isinstance(part, str)) or form.get("title", "")
            category = "question"
        if not isinstance(text, str) or not text:
            category = ""
    elif mode == "stop" and data.get("stopReason") == "end_turn":
        text = final_answer(data)
        category = "stop" if text else ""
    elif mode == "tool" and data.get("toolName", data.get("tool_name")) == "ask_user":
        text = question(data.get("toolArgs", data.get("tool_input")))
        category = "question" if text else ""
    elif mode == "notification":
        kind = data.get("notification_type", data.get("notificationType", ""))
        category = {"permission_prompt": "approval", "elicitation_dialog": "question",
                    "idle_prompt": "question", "auth_success": "auth"}.get(kind, "")
        text = data.get("message") or kind
    if category:
        location = data.get("location") if isinstance(data.get("location"), dict) else {}
        details = data.get("data") if isinstance(data.get("data"), dict) else {}
        print(json.dumps({"hook_event_name": "AgentNotify", "agent_notify_agent": agent,
                          "agent_notify_category": category, "agent_notify_text": text,
                          "cwd": data.get("cwd") or location.get("directory", ""),
                          "session_id": data.get("sessionId") or details.get("sessionID", "")}))


if __name__ == "__main__":
    main()
