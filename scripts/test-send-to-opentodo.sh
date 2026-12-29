#!/bin/zsh
# Runs send.sh against a fake OpenTodo on 127.0.0.1 and checks request + toast.
set -eu
DIR="$(cd "$(dirname "$0")/.." && pwd)"
SEND="$DIR/raw/SendToOpenTodo.openclipext/send.sh"
WORK="$(mktemp -d)"; PORT=8765; REQ="$WORK/req.json"
cat > "$WORK/fake.py" <<'PY'
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        json.dump({"path": self.path, "auth": self.headers.get("Authorization"), "body": body.decode()}, open(sys.argv[2], "w"))
        auth = self.headers.get("Authorization")
        if auth == "Bearer ot_500":
            self.send_response(500); self.end_headers(); self.wfile.write(b"boom"); return
        if auth == "Bearer ot_drop": return
        if auth == "Bearer ot_html":
            self.send_response(200); self.end_headers(); self.wfile.write(b"<html>login</html>"); return
        if self.path != "/api/v1/tasks": code, out = 404, {"error": {"code": "not_found", "message": "unknown API route"}}
        elif auth != "Bearer ot_good": code, out = 401, {"error": {"code": "unauthorized", "message": "invalid token"}}
        else: code, out = 201, dict(json.loads(body), id="t1")
        data = json.dumps(out).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data))); self.end_headers(); self.wfile.write(data)
    def log_message(self, *a): pass
HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PY
python3 -I "$WORK/fake.py" $PORT "$REQ" & PID=$!
trap 'kill $PID 2>/dev/null; rm -rf "$WORK" /tmp/opentodo-pwned' EXIT
sleep 1
run() { env -i HOME="$WORK" TMPDIR="$WORK" OPENCLIP_OPTION_SERVER="$1" OPENCLIP_OPTION_TOKEN="$2" OPENCLIP_TEXT="$3" "$SEND"; }
check() { [[ "$1" == "$2" ]] || { print -r -- "FAIL $3: got $1 want $2"; exit 1; } }
U="http://127.0.0.1:$PORT"

# multi-line + trailing slashes
out="$(run "$U//" ot_good $'  Buy milk  \r\n\r\nTwo litres\n  dark green\n\n')"
check "$(jq -r .style <<<"$out")" success multiline-toast
check "$(jq -r .path "$REQ")" /api/v1/tasks path
check "$(jq -r .auth "$REQ")" "Bearer ot_good" auth
check "$(jq -c '.body|fromjson' "$REQ")" '{"title":"Buy milk","description":"Two litres\n  dark green"}' body

# hostile text, /api/v1 suffix in URL
evil=$'"; $(touch /tmp/opentodo-pwned) `id` \'\\ 🎉\x01\nnote "q"'
out="$(run "$U/api/v1/" ot_good "$evil")"
check "$(jq -r .style <<<"$out")" success evil-toast
check "$(jq -r '.body|fromjson|.title' "$REQ")" "${evil%%$'\n'*}" evil-title
[[ ! -e /tmp/opentodo-pwned ]] || { print FAIL injection; exit 1; }

# single line, no description key
run "$U" ot_good "just a title" >/dev/null
check "$(jq -c '.body|fromjson' "$REQ")" '{"title":"just a title"}' single

# long title
run "$U" ot_good "$(printf 'a%.0s' {1..600})" >/dev/null
check "$(jq -c '.body|fromjson|[(.title|length),(.description|length)]' "$REQ")" '[500,600]' long

# errors
check "$(run "$U" ot_bad x | jq -r .message)" "OpenTodo rejected the API token (401). Check the token in the extension options." 401
check "$(run "$U" ot_500 x | jq -r .message)" "OpenTodo error 500" 500
check "$(run http://127.0.0.1:9 ot_good x | jq -r .style)" error unreachable
check "$(run "$U" ot_good $' \n\t\n' | jq -r .message)" "Select some text to send to OpenTodo." blank
check "$(run localhost:$PORT ot_good x | jq -r .style)" error no-scheme
check "$(run "$U" $'ot_good\nX-Evil: 1' x | jq -r .message)" "The API token contains invalid characters." header-injection
check "$(run "$U" '' x | jq -r .style)" error no-token
# only a reply with a task id is success; a dropped reply may have created the task
check "$(run "$U" ot_html x | jq -r .style)" error html-200
check "$(run "$U" ot_drop x | jq -r .message)" "No reply from OpenTodo. The task may have been created; check the Inbox before retrying." dropped

# bad URLs send nothing
rm -f "$REQ"
for bad in "$U/?a=b" "$U/#x" "http://bob:pw@127.0.0.1:$PORT"; do
  check "$(run "$bad" ot_good x | jq -r .style)" error "url $bad"
done
[[ ! -e "$REQ" ]] || { print FAIL bad-url-sent; exit 1; }

# proxy settings and ~/.curlrc are ignored
print 'proxy = "http://127.0.0.1:9"' > "$WORK/.curlrc"
out="$(env -i HOME="$WORK" TMPDIR="$WORK" http_proxy=http://127.0.0.1:9 ALL_PROXY=http://127.0.0.1:9 \
  OPENCLIP_OPTION_SERVER="$U" OPENCLIP_OPTION_TOKEN=ot_good OPENCLIP_TEXT=x "$SEND")"
check "$(jq -r .style <<<"$out")" success no-proxy
rm "$WORK/.curlrc"

# CR-only endings, ellipsis
run "$U" ot_good $'a\rb' >/dev/null
check "$(jq -c '.body|fromjson' "$REQ")" '{"title":"a","description":"b"}' cr
run "$U" ot_good "$(printf 'a%.0s' {1..600})" >/dev/null
check "$(jq -r '.body|fromjson|.title[-2:]' "$REQ")" 'a…' ellipsis
print "all passed"
