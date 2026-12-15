#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
SRC="$ROOT/Sources/AetherRouteCLI/main.swift"

TEMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/aetherroute-cli-test.XXXXXX")
SERVER_PID=""
cleanup() {
  if [ -n "$SERVER_PID" ]; then
    kill "$SERVER_PID" >/dev/null 2>&1 || true
    wait "$SERVER_PID" >/dev/null 2>&1 || true
  fi
  find "$TEMP_DIR" -depth -delete 2>/dev/null || true
}
trap cleanup EXIT HUP INT TERM

BIN="$TEMP_DIR/aetherroute"
swiftc -swift-version 6 -warnings-as-errors "$SRC" -o "$BIN"

# 1. Standalone --help and --version checks
HELP_OUT=$("$BIN" --help)
printf '%s' "$HELP_OUT" | grep -Fq "USAGE:"
printf '%s' "$HELP_OUT" | grep -Fq "select <group> <node>"
printf '%s' "$HELP_OUT" | grep -Fq "close-all"

VERSION_OUT=$("$BIN" --version)
printf '%s' "$VERSION_OUT" | grep -Fq "aetherroute 3.9.3"
if grep -Fq '"/usr/bin/open"' "$SRC"; then
  echo "FAIL: AetherRouteCLI must open control URLs in-process (LSOpenFromURLSpec), never via /usr/bin/open with ?token= in argv" >&2
  exit 1
fi
if grep -Eq '^[[:space:]]*import[[:space:]]+AppKit\b' "$SRC"; then
  echo "FAIL: AetherRouteCLI must not import AppKit (avoid WindowServer initialization in CLI/SSH sessions)" >&2
  exit 1
fi
if grep -Fq 'NSWorkspace.shared.open' "$SRC"; then
  echo "FAIL: AetherRouteCLI must not call NSWorkspace.shared.open (steals Terminal focus)" >&2
  exit 1
fi
grep -Eq '^[[:space:]]*import[[:space:]]+CoreServices\b' "$SRC" || {
  echo "FAIL: AetherRouteCLI must import CoreServices for LSOpenFromURLSpec" >&2
  exit 1
}
grep -Fq 'LSOpenFromURLSpec' "$SRC" || {
  echo "FAIL: AetherRouteCLI must open control URLs via LSOpenFromURLSpec" >&2
  exit 1
}
grep -Fq '.dontSwitch' "$SRC" || {
  echo "FAIL: AetherRouteCLI must pass .dontSwitch to LSOpenFromURLSpec to preserve background (-g) semantics" >&2
  exit 1
}
grep -Fq '?? "3.9.3"' "$ROOT/Sources/AetherRouteApp/ExternalControllerCoordinator.swift" || {
  echo "FAIL: ExternalControllerCoordinator fallback version must match 3.9.3" >&2
  exit 1
}
printf '%s' "$HELP_OUT" | grep -Fq -- "--control-token"
printf '%s' "$HELP_OUT" | grep -Fq "profiles"
printf '%s' "$HELP_OUT" | grep -Fq "rule-test"
printf '%s' "$HELP_OUT" | grep -Fq "providers"

# 2. Spin up ephemeral loopback Clash HTTP mock server
PORT_FILE="$TEMP_DIR/port"
LOG_FILE="$TEMP_DIR/requests.jsonl"
SECRET="test-secret-token-42"

python3 - "$PORT_FILE" "$LOG_FILE" "$SECRET" <<'PY' &
import http.server
import json
import sys
import urllib.parse

port_file = sys.argv[1]
log_file = sys.argv[2]
expected_secret = sys.argv[3]

STATE = {
    "mode": "rule",
    "engine": "transparent",
    "activeProfile": "prof-1",
    "flushedDNS": False,
    "flushedFakeIP": False,
    "selected": {
        "Proxy": "HK-01",
    },
    "connections": [
        {
            "id": "conn-1",
            "metadata": {
                "network": "tcp",
                "type": "TCP",
                "sourceIP": "127.0.0.1",
                "destinationIP": "1.1.1.1",
                "sourcePort": "54321",
                "destinationPort": "443",
                "host": "example.com",
                "dnsMode": "normal",
                "processPath": "/usr/bin/curl",
            },
            "upload": 1024,
            "download": 4096,
            "start": "2026-11-26T00:00:00Z",
            "chains": ["Proxy", "HK-01"],
            "rule": "MATCH",
            "rulePayload": "",
        },
        {
            "id": "conn-2",
            "metadata": {
                "network": "udp",
                "type": "UDP",
                "sourceIP": "127.0.0.1",
                "destinationIP": "8.8.8.8",
                "sourcePort": "54322",
                "destinationPort": "53",
                "host": "dns.google",
                "dnsMode": "normal",
                "processPath": "/usr/sbin/mDNSResponder",
            },
            "upload": 128,
            "download": 256,
            "start": "2026-11-26T00:00:01Z",
            "chains": ["DIRECT"],
            "rule": "DOMAIN",
            "rulePayload": "dns.google",
        },
    ],
}

class MockClashHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        pass

    def _record(self, method, path, query, body_obj):
        with open(log_file, "a", encoding="utf-8") as fh:
            fh.write(json.dumps({
                "method": method,
                "path": path,
                "query": query,
                "auth": self.headers.get("Authorization", ""),
                "body": body_obj,
            }) + "\n")

    def _send_json(self, code, payload):
        raw = json.dumps(payload).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def _send_empty(self, code):
        self.send_response(code)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def _authorized(self):
        auth = self.headers.get("Authorization", "")
        return auth == f"Bearer {expected_secret}"

    def _handle(self, method):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        query = urllib.parse.parse_qs(parsed.query)
        length = int(self.headers.get("Content-Length", "0") or "0")
        raw_body = self.rfile.read(length) if length > 0 else b""
        body_obj = None
        if raw_body:
            body_obj = json.loads(raw_body.decode("utf-8"))

        self._record(method, path, query, body_obj)

        if not self._authorized():
            self._send_json(401, {"message": "Unauthorized"})
            return

        if method == "GET" and path == "/version":
            self._send_json(200, {"version": "3.6.0", "meta": True, "premium": False})
            return

        if method == "POST" and path == "/aether/connect":
            STATE["connected"] = True
            self._send_empty(204)
            return

        if method == "POST" and path == "/aether/disconnect":
            STATE["connected"] = False
            self._send_empty(204)
            return

        if method == "GET" and path == "/configs":
            self._send_json(200, {
                "port": 7890,
                "socks-port": 7891,
                "redir-port": 0,
                "tproxy-port": 0,
                "mixed-port": 7890,
                "allow-lan": False,
                "bind-address": "127.0.0.1",
                "mode": STATE["mode"],
                "log-level": "info",
                "ipv6": False,
                "tun": {"enable": True, "stack": "system"},
            })
            return

        if method in ("PATCH", "PUT") and path == "/configs":
            mode = (body_obj or {}).get("mode")
            if mode not in ("rule", "global", "direct"):
                self._send_json(400, {"message": f"Unsupported routing mode: {mode}"})
                return
            STATE["mode"] = mode
            self._send_empty(204)
            return

        if method == "GET" and path == "/proxies":
            self._send_json(200, {
                "proxies": {
                    "DIRECT": {"name": "DIRECT", "type": "Direct", "history": [], "udp": True},
                    "HK-01": {"name": "HK-01", "type": "Trojan", "history": [{"time": "2026-11-26T00:00:00Z", "delay": 35}], "udp": True},
                    "JP-01": {"name": "JP-01", "type": "Vless", "history": [{"time": "2026-11-26T00:00:00Z", "delay": 58}], "udp": True},
                    "Proxy": {
                        "name": "Proxy",
                        "type": "Selector",
                        "now": STATE["selected"]["Proxy"],
                        "all": ["HK-01", "JP-01"],
                        "history": [],
                        "udp": True,
                    },
                }
            })
            return

        if path.startswith("/proxies/"):
            rest = path[len("/proxies/"):]
            if method == "GET" and rest.endswith("/delay"):
                target = urllib.parse.unquote(rest[:-len("/delay")])
                if target not in ("Proxy", "HK-01", "JP-01"):
                    self._send_json(404, {"message": f"Proxy not found: {target}"})
                    return
                self._send_json(200, {"delay": 42})
                return
            group = urllib.parse.unquote(rest)
            if method == "PUT" and "/" not in group:
                node = (body_obj or {}).get("name")
                if group not in STATE["selected"] or node not in ("HK-01", "JP-01"):
                    self._send_json(404, {"message": "Proxy group or member not found"})
                    return
                STATE["selected"][group] = node
                self._send_empty(204)
                return

        if method == "GET" and path == "/connections":
            self._send_json(200, {
                "downloadTotal": 4096,
                "uploadTotal": 1024,
                "connections": STATE["connections"],
                "memory": 12582912,
            })
            return

        if method == "DELETE" and path == "/connections":
            STATE["connections"] = []
            self._send_empty(204)
            return

        if method == "DELETE" and path.startswith("/connections/"):
            cid = urllib.parse.unquote(path[len("/connections/"):])
            before = len(STATE["connections"])
            STATE["connections"] = [c for c in STATE["connections"] if c["id"] != cid]
            if len(STATE["connections"]) == before:
                self._send_json(404, {"message": f"Connection not found: {cid}"})
                return
            self._send_empty(204)
            return

        if method == "GET" and path == "/rules":
            self._send_json(200, {
                "rules": [
                    {"type": "DOMAIN-SUFFIX", "payload": "google.com", "proxy": "Proxy"},
                    {"type": "MATCH", "payload": "", "proxy": "DIRECT"},
                ]
            })
            return

        if method == "GET" and path == "/providers/proxies":
            self._send_json(200, {
                "providers": {
                    "default": {
                        "name": "default",
                        "type": "Proxy",
                        "vehicleType": "Compatible",
                        "proxies": [{"name": "HK-01", "type": "Trojan", "history": [], "udp": True}],
                        "updatedAt": "2026-12-06T00:00:00Z",
                    }
                }
            })
            return

        if method == "GET" and path == "/providers/rules":
            self._send_json(200, {
                "providers": {
                    "reject": {
                        "name": "reject",
                        "type": "Rule",
                        "vehicleType": "HTTP",
                        "behavior": "domain",
                        "ruleCount": 42,
                        "updatedAt": "2026-12-06T00:00:00Z",
                    }
                }
            })
            return

        if method == "GET" and path == "/dns/query":
            name = query.get("name", [""])[0]
            qtype = query.get("type", ["A"])[0]
            self._send_json(200, {
                "Status": 0,
                "Question": [{"Name": name, "Type": qtype}],
                "Answer": [{"Name": name, "Type": qtype, "TTL": 60, "data": "93.184.216.34"}],
            })
            return

        if method == "POST" and path == "/cache/dns/flush":
            STATE["flushedDNS"] = True
            self._send_empty(204)
            return

        if method == "POST" and path == "/cache/fakeip/flush":
            STATE["flushedFakeIP"] = True
            self._send_empty(204)
            return

        if method == "GET" and path == "/aether/profiles":
            self._send_json(200, {
                "profiles": [
                    {"id": "prof-1", "name": "Main", "isActive": STATE["activeProfile"] == "prof-1", "nodeCount": 2, "ruleCount": 10},
                    {"id": "prof-2", "name": "Backup", "isActive": STATE["activeProfile"] == "prof-2", "nodeCount": 1, "ruleCount": 5},
                ]
            })
            return

        if method == "PUT" and path.startswith("/aether/profiles/"):
            target = urllib.parse.unquote(path[len("/aether/profiles/"):])
            if target in ("prof-1", "Main"):
                STATE["activeProfile"] = "prof-1"
            elif target in ("prof-2", "Backup"):
                STATE["activeProfile"] = "prof-2"
            else:
                self._send_json(404, {"message": "Profile not found"})
                return
            self._send_empty(204)
            return

        if method == "GET" and path == "/aether/engine":
            self._send_json(200, {"engine": STATE["engine"], "connected": True, "systemProxyActive": STATE["engine"] == "tun"})
            return

        if method in ("PUT", "PATCH") and path == "/aether/engine":
            eng = (body_obj or {}).get("engine", "")
            if eng not in ("transparent", "tun"):
                self._send_json(400, {"message": "Unsupported engine"})
                return
            STATE["engine"] = eng
            self._send_empty(204)
            return

        if method == "POST" and path == "/aether/rule-test":
            host = (body_obj or {}).get("host", "")
            self._send_json(200, {
                "matchedRule": f"DOMAIN-SUFFIX,{host}" if host else "MATCH",
                "target": "Proxy",
                "finalNode": "HK-01",
            })
            return

        if method == "GET" and path == "/aether/logs":
            self._send_json(200, {
                "logs": [
                    {"type": "info", "payload": "engine ready"},
                    {"type": "warning", "payload": "slow upstream"},
                ]
            })
            return

        self._send_json(404, {"message": "Not found"})

    def do_GET(self):
        self._handle("GET")

    def do_PUT(self):
        self._handle("PUT")

    def do_PATCH(self):
        self._handle("PATCH")

    def do_POST(self):
        self._handle("POST")

    def do_DELETE(self):
        self._handle("DELETE")

server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), MockClashHandler)
with open(port_file, "w", encoding="utf-8") as fh:
    fh.write(str(server.server_port))
server.serve_forever()
PY
SERVER_PID=$!

# Wait for mock server port file
for _ in $(seq 1 50); do
  if [ -s "$PORT_FILE" ]; then
    break
  fi
  sleep 0.1
done
test -s "$PORT_FILE"
PORT=$(cat "$PORT_FILE")

# 3. Test status --json
STATUS_JSON=$("$BIN" --host 127.0.0.1 --port "$PORT" --secret "$SECRET" --json status)
printf '%s' "$STATUS_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["version"]["version"] == "3.6.0"
assert d["configs"]["mode"] == "rule"
assert d["configs"]["port"] == 7890
assert d["configs"]["tun"]["enable"] is True
'

# 4. Test proxies --json
PROXIES_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json proxies)
printf '%s' "$PROXIES_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["proxies"]["Proxy"]["now"] == "HK-01"
assert "JP-01" in d["proxies"]["Proxy"]["all"]
'

# 5. Test select <group> <node>
"$BIN" --port "$PORT" --secret "$SECRET" select Proxy JP-01 >/dev/null
PROXIES_AFTER=$("$BIN" --port "$PORT" --secret "$SECRET" --json proxies)
printf '%s' "$PROXIES_AFTER" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["proxies"]["Proxy"]["now"] == "JP-01"
'

# 6. Test mode <rule|global|direct>
"$BIN" --port "$PORT" --secret "$SECRET" mode global >/dev/null
STATUS_AFTER=$("$BIN" --port "$PORT" --secret "$SECRET" --json status)
printf '%s' "$STATUS_AFTER" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["configs"]["mode"] == "global"
'

# 7. Test latency <group> --url ... --timeout ...
LATENCY_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json latency Proxy --url "https://example.com/204" --timeout 2500)
printf '%s' "$LATENCY_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["name"] == "Proxy"
assert d["delay"] == 42
'

# 8. Test connections --json, close <id>, and close-all
CONN_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json connections)
printf '%s' "$CONN_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert len(d["connections"]) == 2
assert d["connections"][0]["metadata"]["host"] == "example.com"
'

CLOSE_ONE_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json close conn-1)
printf '%s' "$CLOSE_ONE_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["ok"] is True
assert d["action"] == "close"
assert d["detail"] == "conn-1"
'
CONN_MID=$("$BIN" --port "$PORT" --secret "$SECRET" --json connections)
printf '%s' "$CONN_MID" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert len(d["connections"]) == 1
assert d["connections"][0]["id"] == "conn-2"
'

"$BIN" --port "$PORT" --secret "$SECRET" close-all >/dev/null
CONN_AFTER=$("$BIN" --port "$PORT" --secret "$SECRET" --json connections)
printf '%s' "$CONN_AFTER" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["connections"] == []
'

# 8c. Phase 2 subcommands: profiles, rules, rule-test, logs, dns, engine, providers
PROFILES_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json profiles)
printf '%s' "$PROFILES_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert len(d["profiles"]) == 2
assert d["profiles"][0]["isActive"] is True
'
"$BIN" --port "$PORT" --secret "$SECRET" profiles use Backup >/dev/null
PROFILES_AFTER=$("$BIN" --port "$PORT" --secret "$SECRET" --json profiles)
printf '%s' "$PROFILES_AFTER" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["profiles"][1]["isActive"] is True
'

RULES_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json rules)
printf '%s' "$RULES_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert len(d["rules"]) == 2
assert d["rules"][0]["payload"] == "google.com"
'

RULE_TEST_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json rule-test example.com --dest-port 443 --network tcp --process /usr/bin/curl)
printf '%s' "$RULE_TEST_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["target"] == "Proxy"
assert d["finalNode"] == "HK-01"
'

LOGS_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json logs --level info --limit 10)
printf '%s' "$LOGS_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert len(d["logs"]) == 2
'

DNS_QUERY_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json dns query example.com --type A)
printf '%s' "$DNS_QUERY_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["Answer"][0]["data"] == "93.184.216.34"
'
DNS_FLUSH_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json dns flush)
printf '%s' "$DNS_FLUSH_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["ok"] is True
assert d["action"] == "dns-flush"
'

ENGINE_GET_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json engine)
printf '%s' "$ENGINE_GET_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["engine"] == "transparent"
'
"$BIN" --port "$PORT" --secret "$SECRET" engine tun >/dev/null
ENGINE_AFTER_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json engine)
printf '%s' "$ENGINE_AFTER_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["engine"] == "tun"
assert d["systemProxyActive"] is True
'

PROVIDERS_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json providers)
printf '%s' "$PROVIDERS_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert "default" in d["proxyProviders"]
assert "reject" in d["ruleProviders"]
'

# 8b. Test connect and disconnect go over authenticated HTTP controller endpoints (not aetherroute:// URL scheme)
CONNECT_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json connect)
printf '%s' "$CONNECT_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["ok"] is True
assert d["action"] == "connect"
assert d["detail"] == "controller"
'
DISCONNECT_JSON=$("$BIN" --port "$PORT" --secret "$SECRET" --json disconnect)
printf '%s' "$DISCONNECT_JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["ok"] is True
assert d["action"] == "disconnect"
assert d["detail"] == "controller"
'

# 9. Verify env defaults (AETHERROUTE_CONTROLLER_PORT / AETHERROUTE_CONTROLLER_SECRET)
ENV_STATUS=$(AETHERROUTE_CONTROLLER_PORT="$PORT" AETHERROUTE_CONTROLLER_SECRET="$SECRET" "$BIN" --json status)
printf '%s' "$ENV_STATUS" | python3 -c '
import json, sys
d = json.load(sys.stdin)
assert d["configs"]["mode"] == "global"
'

# 10. Verify Bearer auth header on server log & error exit codes
python3 - "$LOG_FILE" "$SECRET" <<'PY'
import json, sys
rows = [json.loads(line) for line in open(sys.argv[1], encoding="utf-8")]
secret = sys.argv[2]
assert len(rows) >= 8
assert all(r["auth"] == f"Bearer {secret}" for r in rows), rows
latency_rows = [r for r in rows if r["path"] == "/proxies/Proxy/delay"]
assert latency_rows[0]["query"]["url"] == ["https://example.com/204"]
assert latency_rows[0]["query"]["timeout"] == ["2500"]
connect_rows = [r for r in rows if r["method"] == "POST" and r["path"] == "/aether/connect"]
disconnect_rows = [r for r in rows if r["method"] == "POST" and r["path"] == "/aether/disconnect"]
assert len(connect_rows) == 1, rows
assert len(disconnect_rows) == 1, rows
PY

# Bad secret -> exit 1
if "$BIN" --port "$PORT" --secret "wrong-secret" status >/dev/null 2>&1; then
  echo "Expected non-zero exit code for invalid secret" >&2
  exit 1
fi

# Invalid mode -> exit 2
if "$BIN" --port "$PORT" --secret "$SECRET" mode invalid-mode >/dev/null 2>&1; then
  echo "Expected non-zero exit code for invalid mode" >&2
  exit 1
fi

# Unknown proxy group -> exit 1
if "$BIN" --port "$PORT" --secret "$SECRET" select MissingGroup Node1 >/dev/null 2>&1; then
  echo "Expected non-zero exit code for missing proxy group" >&2
  exit 1
fi

# Unreachable controller -> exit 1
if "$BIN" --port 1 --secret "$SECRET" status >/dev/null 2>&1; then
  echo "Expected non-zero exit code for unreachable controller" >&2
  exit 1
fi

# Raw IPv6 --host ::1 must produce a valid controller URL (network failure, NOT "Invalid controller URL" usage exit 2)
set +e
IPV6_ERR=$("$BIN" --host ::1 --port 1 --secret "$SECRET" status 2>&1)
IPV6_RC=$?
set -e
if [ "$IPV6_RC" -ne 1 ]; then
  echo "Expected network failure exit 1 for --host ::1 on closed port, got $IPV6_RC: $IPV6_ERR" >&2
  exit 1
fi
if printf '%s' "$IPV6_ERR" | grep -Fq "Invalid controller URL"; then
  echo "CLI failed to construct URL for raw IPv6 --host ::1: $IPV6_ERR" >&2
  exit 1
fi

# Request timeout in CLI must accommodate --timeout up to 35s (controller allows up to 30s)
if ! grep -Fq 'timeoutIntervalForRequest = 35' "$SRC"; then
  echo "Expected CLI URLSession timeoutIntervalForRequest >= 35s to cover 30s latency probes" >&2
  exit 1
fi

echo "CLI integration tests passed."
