"""A stand-in for gadgetpush.app, so that the action can be tried without an account.

It answers POST /api/v1/projects/12/releases like the real server and keeps what it was sent in received.json.
"""
import email.parser
import email.policy
import hashlib
import http.server
import json


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.answer(200, {"ok": True})

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if self.headers.get("Authorization") != "Bearer test-token":
            return self.answer(401, {"error": "unknown token"})
        if self.path != "/api/v1/projects/12/releases":
            return self.answer(404, {"error": "no such project"})
        head = f"Content-Type: {self.headers['Content-Type']}\r\n\r\n".encode()
        form = email.parser.BytesParser(policy=email.policy.HTTP).parsebytes(head + body)
        sent = {}
        for part in form.iter_parts():
            name, data = part.get_param("name", header="content-disposition"), part.get_payload(decode=True)
            sent[name] = hashlib.sha256(data).hexdigest() if name == "file" else data.decode("utf-8")
        if sent["version"] == "v0.9.0":
            return self.answer(409, {"error": "Version \"v0.9.0\" is already on this channel"})
        with open("received.json", "w", encoding="utf-8") as f:
            json.dump(sent, f)
        self.answer(201, {"id": 31, "version": sent["version"], "sha256": sent["file"]})

    def answer(self, code, what):
        data = json.dumps(what).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    http.server.ThreadingHTTPServer(("127.0.0.1", 8123), Handler).serve_forever()
