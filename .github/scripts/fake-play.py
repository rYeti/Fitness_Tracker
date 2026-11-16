#!/usr/bin/env python3
"""A local stand-in for the Google sign-in and Play Developer API endpoints that
play-publish.sh calls, for play-publish.test.sh. Standard library only.

    fake-play.py PUBLIC_KEY_PEM LOG_FILE PORT_FILE [FAULT]

It checks what the real services check and the script could get wrong: the JWT's
signature and claims, the bearer token, the order of the calls. Every request is
appended to LOG_FILE as one JSON line. FAULT makes one call fail:
bundle-403, commit-502, commit-408, commit-400, commit-drop (close without answering).
"""
import base64
import json
import subprocess
import sys
import tempfile
import time
from http.server import BaseHTTPRequestHandler, HTTPServer
from urllib.parse import parse_qs, urlparse

PUBLIC_KEY, LOG_FILE, PORT_FILE = sys.argv[1:4]
FAULT = sys.argv[4] if len(sys.argv) > 4 else ""
TOKEN = "fake-access-token"
APP = "/androidpublisher/v3/applications/com.forgeform.app"
UPLOAD = "/upload" + APP
uploaded = {"bundle": False, "track": False}


def unb64(text):
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


def jwt_problem(assertion, audience):
    """None when the assertion is one Google would accept."""
    try:
        header, claim, signature = assertion.split(".")
    except ValueError:
        return "not three parts"
    if json.loads(unb64(header)) != {"alg": "RS256", "typ": "JWT"}:
        return "wrong header"
    with tempfile.NamedTemporaryFile() as sig:
        sig.write(unb64(signature))
        sig.flush()
        verified = subprocess.run(
            ["openssl", "dgst", "-sha256", "-verify", PUBLIC_KEY, "-signature", sig.name],
            input=f"{header}.{claim}".encode(), capture_output=True)
    if verified.returncode != 0:
        return "Invalid JWT Signature."  # Google's own words for a key it doesn't hold
    claims = json.loads(unb64(claim))
    if claims.get("scope") != "https://www.googleapis.com/auth/androidpublisher":
        return "wrong scope"
    if claims.get("aud") != audience or not claims.get("iss"):
        return "wrong aud or iss"
    now = time.time()
    if not (now - 60 <= claims.get("iat", 0) <= now + 60 and claims["iat"] < claims.get("exp", 0) <= claims["iat"] + 3600):
        return "wrong iat or exp"
    return None


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def answer(self, code, payload):
        data = payload if isinstance(payload, bytes) else json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def handle_call(self):
        url = urlparse(self.path)
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        entry = {"method": self.command, "path": url.path, "query": url.query,
                 "contentType": self.headers.get("Content-Type"), "bytes": len(raw)}
        if (self.headers.get("Content-Type") or "").startswith("application/json") and raw:
            entry["json"] = json.loads(raw)
        with open(LOG_FILE, "a") as log:
            log.write(json.dumps(entry) + "\n")

        if url.path == "/token":
            form = parse_qs(raw.decode())
            if form.get("grant_type") != ["urn:ietf:params:oauth:grant-type:jwt-bearer"]:
                return self.answer(400, {"error": "unsupported_grant_type"})
            problem = jwt_problem(form.get("assertion", [""])[0], f"http://{self.headers['Host']}/token")
            if problem:
                return self.answer(400, {"error": "invalid_grant", "error_description": problem})
            return self.answer(200, {"access_token": TOKEN, "expires_in": 3600})

        if self.headers.get("Authorization") != f"Bearer {TOKEN}":
            return self.answer(401, {"error": {"message": "no or wrong bearer token"}})

        if (self.command, url.path) == ("POST", APP + "/edits"):
            return self.answer(200, {"id": "edit-1"})
        if (self.command, url.path) == ("POST", UPLOAD + "/edits/edit-1/bundles"):
            if FAULT == "bundle-403":
                return self.answer(403, {"error": {"message": "The caller does not have permission"}})
            if url.query != "uploadType=media" or not raw:
                return self.answer(400, {"error": {"message": "not a media upload"}})
            uploaded["bundle"] = True
            return self.answer(200, {"versionCode": 57, "sha256": "x"})
        if (self.command, url.path) == ("POST", UPLOAD + "/edits/edit-1/apks/57/deobfuscationFiles/proguard"):
            return self.answer(200, {"deobfuscationFile": {"symbolType": "proguard"}})
        if (self.command, url.path) == ("PUT", APP + "/edits/edit-1/tracks/" + url.path.rsplit("/", 1)[-1]):
            if not uploaded["bundle"]:
                return self.answer(400, {"error": {"message": "no bundle in this edit"}})
            uploaded["track"] = True
            return self.answer(200, entry.get("json", {}))
        if (self.command, url.path) == ("POST", APP + "/edits/edit-1:commit"):
            if not uploaded["track"]:
                return self.answer(400, {"error": {"message": "nothing to commit"}})
            if FAULT == "commit-502":
                return self.answer(502, b"<!DOCTYPE html><title>Error 502 (Server Error)!!1</title>")
            if FAULT == "commit-408":
                return self.answer(408, b"<!DOCTYPE html><title>Error 408 (Request Timeout)</title>")
            if FAULT == "commit-400":
                return self.answer(400, {"error": {"message": "Changes cannot be sent for review automatically. Please set the query parameter changesNotSentForReview to true."}})
            if FAULT == "commit-drop":
                self.close_connection = True
                return self.connection.close()
            return self.answer(200, {"id": "edit-1"})
        return self.answer(404, {"error": {"message": f"the fake has no {self.command} {url.path}"}})

    do_POST = do_PUT = do_GET = handle_call


server = HTTPServer(("127.0.0.1", 0), Handler)
with open(PORT_FILE, "w") as port:
    port.write(str(server.server_address[1]))
server.serve_forever()
