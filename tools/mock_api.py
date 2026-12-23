#!/usr/bin/env python3
"""Minimal OpenAI-compatible mock for testing BloxCode.

First call: asks to write a file. Second call: asks to run Luau. Third: answers.
"""
import json
from http.server import BaseHTTPRequestHandler, HTTPServer

TOOL_CALLS = [
    {
        "name": "write_file",
        "arguments": {"path": "hello.luau", "content": "print('hello from BloxCode')"},
    },
    {
        "name": "run_luau",
        "arguments": {"code": "print('hello from BloxCode')"},
    },
]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = json.loads(self.rfile.read(length) or b"{}")
        msgs = body.get("messages", [])
        tool_results = [m for m in msgs if m.get("role") == "tool"]
        step = len(tool_results)
        if step < len(TOOL_CALLS):
            tc = TOOL_CALLS[step]
            resp = {
                "choices": [{
                    "message": {
                        "role": "assistant",
                        "content": "",
                        "tool_calls": [{
                            "id": "call_%d" % step,
                            "type": "function",
                            "function": {
                                "name": tc["name"],
                                "arguments": json.dumps(tc["arguments"]),
                            },
                        }],
                    },
                    "finish_reason": "tool_calls",
                }]
            }
        else:
            last = tool_results[-1]["content"] if tool_results else ""
            resp = {
                "choices": [{
                    "message": {
                        "role": "assistant",
                        "content": "Pronto! Ultimo resultado: %s" % last,
                    },
                    "finish_reason": "stop",
                }]
            }
        data = json.dumps(resp).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    HTTPServer(("127.0.0.1", 9199), Handler).serve_forever()
