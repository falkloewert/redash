"""Slack incoming-webhook mock for the factory sandbox (stdlib only).

POST /services/<team>/<bot>/<token>  stores the message, answers like Slack (contract.md)
GET  /                               inspector page: every message as Slack would show it
GET  /health                         200 ok
GET  /_mock/events                   JSON list of received messages
DELETE /_mock/events, POST /_mock/reset   forget all messages (in-memory only)

Failure catalog (token = last path segment): fail-404 -> 404 no_service, archived -> 410
channel_is_archived, slow -> answers after 7 s (Redash gives up after 5 s), anything else -> 200 ok.
"""

import html
import json
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

EVENTS = []
LOCK = threading.Lock()
FAILURES = {"fail-404": (404, "no_service"), "archived": (410, "channel_is_archived")}


def slack_text(value):
    # Slack decodes only &amp; &lt; &gt; (contract.md); everything else is shown as sent.
    text = str(value).replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&")
    return html.escape(text)


def inspector():
    with LOCK:
        events = list(EVENTS)
    cards = []
    for e in reversed(events):
        for a in e["payload"].get("attachments", []):
            fields = "".join(
                f'<div class="field"><b>{slack_text(f.get("title", ""))}</b><div class="value">{slack_text(f.get("value", ""))}</div></div>'
                for f in a.get("fields", [])
            )
            cards.append(
                f'<article class="msg" style="border-color:{html.escape(a.get("color", "#ccc"))}">'
                f'<div class="meta">#alerts · webhook {html.escape(e["token"])} · HTTP {e["status"]}</div>'
                f'<div class="text">{slack_text(a.get("text", ""))}</div>{fields}</article>'
            )
    body = "".join(cards) or '<p class="empty">No messages yet.</p>'
    return f"""<!doctype html><html><head><meta charset="utf-8"><title>Slack mock</title><style>
body{{font:16px/1.45 system-ui,sans-serif;margin:0;background:#f8f8f8;color:#1d1c1d}}
header{{background:#3f0e40;color:#fff;padding:14px 24px;font-weight:700}} header span{{font-weight:400;opacity:.8}}
main{{padding:20px 24px;max-width:1100px}} .msg{{background:#fff;border-left:5px solid;border-radius:6px;padding:12px 16px;margin:0 0 14px;box-shadow:0 1px 2px #0002}}
.meta{{font-size:13px;color:#616061}} .text{{font-weight:700;margin:4px 0 8px}} .field{{margin:6px 0}}
.value{{white-space:pre-wrap;font-family:ui-monospace,monospace;font-size:15px}} .empty{{color:#616061}}
</style></head><body><header>Slack mock <span>· messages as a Slack channel shows them ({len(events)})</span></header>
<main>{body}</main></body></html>"""


class Handler(BaseHTTPRequestHandler):
    def send(self, status, body, ctype="text/plain; charset=utf-8"):
        data = body.encode()
        self.send_response(status)
        self.send_header("content-type", ctype)
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        if self.path == "/health":
            return self.send(200, "ok")
        if self.path == "/_mock/events":
            with LOCK:
                return self.send(200, json.dumps(EVENTS), "application/json")
        if self.path == "/":
            return self.send(200, inspector(), "text/html; charset=utf-8")
        self.send(404, "not found")

    def do_DELETE(self):
        if self.path != "/_mock/events":
            return self.send(404, "not found")
        with LOCK:
            EVENTS.clear()
        self.send(200, "reset")

    def do_POST(self):
        raw = self.rfile.read(int(self.headers.get("content-length") or 0))
        if self.path == "/_mock/reset":
            with LOCK:
                EVENTS.clear()
            return self.send(200, "reset")
        parts = self.path.strip("/").split("/")
        if len(parts) != 4 or parts[0] != "services":
            return self.send(404, "no_service")
        token = parts[3]
        try:
            payload = json.loads(raw)
        except ValueError:
            return self.send(400, "invalid_payload")
        if not isinstance(payload, dict) or not (payload.get("text") or payload.get("attachments")):
            return self.send(400, "no_text")
        status, answer = FAILURES.get(token, (200, "ok"))
        if token == "slow":
            time.sleep(7)
        with LOCK:
            EVENTS.append(
                {"token": token, "status": status, "payload": payload, "raw": raw.decode("utf-8", "replace")}
            )
        self.send(status, answer)

    def log_message(self, fmt, *args):
        print("slack-mock:", fmt % args, flush=True)


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8080), Handler).serve_forever()
