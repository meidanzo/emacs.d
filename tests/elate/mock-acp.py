#!/usr/bin/env python3
"""Scripted ACP agent for the elate transcript scenario.

Speaks newline-delimited JSON-RPC on stdio like a real agent, but runs no
model: each session/prompt answers with a fixed notification sequence chosen
by the prompt text (a prompt containing one of the keywords below, case
sensitive).  Notifications are sent before the prompt response, the way a
real agent streams them.

  FULL       A thought, a tool call and its completion, then a message of
             two chunks.  Used when no keyword matches.
  INTERRUPT  A thought, then one message chunk with no trailing newline;
             the turn ends with stopReason "cancelled".
  EDGE       A thought, then a message built from chunks that stress the
             transcript writer: empty, starting with a newline, only a
             newline, a heading split across two chunks, and a whole "## "
             heading inside one chunk.  A tool_call_update follows, which
             advances agent-shell's `:last-entry-type' without writing a
             transcript entry, so the turn-end separator is skipped and the
             file is left mid-line for the next heading.

The tool call is always completed before its turn ends, so no permission
request is ever left pending.
"""

import json
import sys

SESSION_ID = "elate-transcript-session"
TOOL_CALL = {"toolCallId": "t1", "title": "Bash", "kind": "execute",
             "status": "pending", "rawInput": {"command": "ls"}}
TOOL_DONE = {"toolCallId": "t1", "status": "completed",
             "content": [{"type": "content",
                          "content": {"type": "text", "text": "file-a"}}]}


def send(message):
    sys.stdout.write(json.dumps(message) + "\n")
    sys.stdout.flush()


def update(session_update, **fields):
    """Return a session/update notification carrying FIELDS."""
    body = {"sessionUpdate": session_update}
    body.update(fields)
    return {"jsonrpc": "2.0", "method": "session/update",
            "params": {"sessionId": SESSION_ID, "update": body}}


def text(value):
    """Return a text content block holding VALUE."""
    return {"type": "text", "text": value}


def message(message_id, value):
    return update("agent_message_chunk", messageId=message_id,
                  content=text(value))


def thought(value):
    return update("agent_thought_chunk", content=text(value))


def full(message_id):
    return [
        thought("thinking A"),
        thought(" and B"),
        update("tool_call", **TOOL_CALL),
        update("tool_call_update", **TOOL_DONE),
        message(message_id, "The answer, part one."),
        message(message_id, " Part two."),
    ]


def interrupt(message_id):
    return [
        thought("thinking"),
        message(message_id, "Interrupted mid-sentence"),
    ]


def edge(message_id):
    return [
        thought("thinking"),
        message(message_id, ""),
        message(message_id, "Hello"),
        message(message_id, ""),
        message(message_id, "\nworld"),
        message(message_id, "\n"),
        message(message_id, "## "),
        message(message_id, "Heading split across chunks"),
        message(message_id, "\n## Whole heading in one chunk"),
        message(message_id, "\nlast line"),
        update("tool_call_update", **TOOL_DONE),
    ]


def turn_for(prompt, number):
    """Return (sequence, stop reason) for PROMPT, the NUMBERth prompt.

    Each turn gets its own message id, as a real agent's messages do: the
    header for a new message is emitted only when the id differs from the
    previous one."""
    message_id = f"m{number}"
    if "INTERRUPT" in prompt:
        return interrupt(message_id), "cancelled"
    if "EDGE" in prompt:
        return edge(message_id), "end_turn"
    return full(message_id), "end_turn"


def main():
    prompt_count = 0
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        request = json.loads(line)
        method = request.get("method")
        request_id = request.get("id")
        if method == "initialize":
            send({"jsonrpc": "2.0", "id": request_id,
                  "result": {"protocolVersion": 1,
                             "agentCapabilities": {"loadSession": True}}})
        elif method == "session/new":
            send({"jsonrpc": "2.0", "id": request_id,
                  "result": {"sessionId": SESSION_ID}})
        elif method == "session/prompt":
            prompt_count += 1
            sequence, stop = turn_for(
                json.dumps(request["params"].get("prompt", [])), prompt_count)
            for notification in sequence:
                send(notification)
            send({"jsonrpc": "2.0", "id": request_id,
                  "result": {"stopReason": stop}})
        elif request_id is not None:
            send({"jsonrpc": "2.0", "id": request_id, "result": {}})


if __name__ == "__main__":
    main()
