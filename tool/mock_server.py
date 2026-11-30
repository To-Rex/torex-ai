#!/usr/bin/env python3
"""A tiny OpenAI-compatible SSE server for manual end-to-end testing.

Usage:
    python3 tool/mock_server.py --port 8787

Then add a custom provider in the app with base URL http://127.0.0.1:8787/v1,
any API key, and the model `demo-model`.
"""
import argparse
import json
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

REPLY = """Salom! Men **Torex** demo serveriman.

Mana bir nechta muhim narsa:

1. Javob **SSE** orqali bo‘lib-bo‘lib keladi.
2. Kod bloklari rangli ko‘rinadi.
3. Markdown jadvallari ham ishlaydi.

```dart
final answer = await provider.stream(
  request: request,
  connection: connection,
  token: token,
);
```

| Qatlam | Vazifa |
| --- | --- |
| domain | Sof modellar |
| data | Drift + HTTP |
| UI | Riverpod + Widget |

> Bu javob faqat sinov uchun — haqiqiy model emas.
"""


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):  # keep the console quiet
        pass

    def do_GET(self):
        if self.path.rstrip("/").endswith("/models"):
            body = json.dumps(
                {"data": [{"id": "demo-model", "object": "model"}]}
            ).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        self.send_error(404)

    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        raw = self.rfile.read(length)
        try:
            payload = json.loads(raw or b"{}")
        except json.JSONDecodeError:
            payload = {}

        if not self.path.rstrip("/").endswith("/chat/completions"):
            self.send_error(404)
            return

        streaming = payload.get("stream", True)
        if not streaming:
            body = json.dumps(
                {
                    "id": "chatcmpl-demo",
                    "model": payload.get("model", "demo-model"),
                    "choices": [
                        {
                            "index": 0,
                            "message": {
                                "role": "assistant",
                                "content": REPLY,
                            },
                            "finish_reason": "stop",
                        }
                    ],
                }
            ).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return

        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "keep-alive")
        self.end_headers()

        # Emit small chunks so the UI visibly streams.
        step = 6
        for i in range(0, len(REPLY), step):
            chunk = {
                "id": "chatcmpl-demo",
                "object": "chat.completion.chunk",
                "model": payload.get("model", "demo-model"),
                "choices": [
                    {
                        "index": 0,
                        "delta": {"content": REPLY[i : i + step]},
                        "finish_reason": None,
                    }
                ],
            }
            self.wfile.write(f"data: {json.dumps(chunk)}\n\n".encode())
            self.wfile.flush()
            time.sleep(0.035)

        done = {
            "id": "chatcmpl-demo",
            "choices": [{"index": 0, "delta": {}, "finish_reason": "stop"}],
        }
        self.wfile.write(f"data: {json.dumps(done)}\n\n".encode())
        self.wfile.write(b"data: [DONE]\n\n")
        self.wfile.flush()


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8787)
    args = parser.parse_args()
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"Mock OpenAI server on http://127.0.0.1:{args.port}/v1")
    server.serve_forever()
