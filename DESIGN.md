# Send to OpenTodo — implementation spec

Selection → new task in the user's self-hosted OpenTodo **Inbox**. Implement mechanically; every
file below is complete. The script was run against a fake local server (see Test plan) and passed.

## 1. Decisions

| Topic | Decision | Why |
| --- | --- | --- |
| Runtime | `shell` (zsh script file) + `/usr/bin/curl` + `jq` | `openclip.fetch` SSRF guard rejects loopback / RFC1918 / link-local (AGENTS.md §7); self-hosted servers are usually `localhost` or LAN. Shell has no such guard and needs no TCC. |
| JSON building | `jq -Rs` reads the raw selection from stdin; all toasts via `jq -n --arg` | No string interpolation of selected text anywhere → no shell or JSON injection. jq is `/usr/bin/jq` on macOS 15+, else Homebrew; missing jq → error toast (same pattern as Harper). |
| Endpoint | `POST {server}/api/v1/tasks` | ot/docs/api.md "Tasks" table. `project_id` omitted ⇒ `null` ⇒ Inbox. |
| Auth | `Authorization: Bearer ot_…` (required; no anonymous create) | api.md "Authentication". Token scope must be `full` or `agent` (`read` ⇒ 403 `insufficient_scope`). |
| Payload | `{"title": <first non-blank line, trimmed>, "description": <remaining lines>}` | `description` is Markdown, ≤ 64 KB. Omitted when empty. Same split as the LinearIssue extension and OpenTodo's own capture (title + description). |
| Long title | first line > 500 chars ⇒ title = first 499 chars + `…`, description = full first line + rest | Capture screen cuts titles at 500; keeps all text. |
| CRLF | normalised to `\n` before splitting | Windows-style selections. |
| Server URL | strip whitespace, all trailing `/`, and a trailing `/api/v1`; must match `^https?://host` | Handles `http://nas:8080/`, `…/api/v1/`. |
| Token | strip whitespace; must match `^[A-Za-z0-9._~+/=-]+$` | Blocks header injection (newline). Sent via `-H @<(…)`, never in argv, so not visible in `ps`. |
| Async / loading | `"loading": true` + `loadingMessage`; curl `--max-time 20` | Popup closes, spinner toast until the script's toast replaces it. |
| Toasts | script prints exactly one JSON `toast` effect, always exits 0 | Script toast wins over companion toast (§5b). Exit 0 so our message, not a generic error, is shown. |
| Required options | `requirements.requiredOptions: ["server","token"]` | Host opens the config sheet before running when either is blank. |

Skipped (not asked for): project/label pickers, quick-add date parsing (`/quick-add/parse`),
`Idempotency-Key`, default reminder, self-signed TLS bypass, link to the created task,
end-to-end-encrypted accounts (server answers 409 `encryption_enabled`; its message is shown).

## 2. Package

- Folder: `raw/SendToOpenTodo.openclipext/`
- Identifier: `com.krk.sendtoopentodo`; action id `send` ⇒ runtime id `com.krk.sendtoopentodo.send`
- Files: `openclip.json`, `send.sh` (**`chmod +x`**, it is run directly), `README.md`
- Icon: SF Symbol `checklist` (no SVG)
- Option env vars (host convention `OPENCLIP_OPTION_<ID uppercased>`, seen in Harper / RenderMermaid):
  `OPENCLIP_OPTION_SERVER`, `OPENCLIP_OPTION_TOKEN`. Keep option ids single lowercase words.
- Selection: `$OPENCLIP_TEXT`.

## 3. `openclip.json`

```json
{
  "identifier": "com.krk.sendtoopentodo",
  "name": {
    "en": "Send to OpenTodo",
    "zh-Hans": "发送到 OpenTodo",
    "zh-Hant": "傳送到 OpenTodo",
    "fr": "Envoyer vers OpenTodo",
    "ja": "OpenTodo に送信"
  },
  "description": {
    "en": "Add the selected text as a task in your OpenTodo Inbox. First line is the title, the rest the note.",
    "zh-Hans": "将所选文本添加为 OpenTodo 收件箱中的任务。第一行为标题，其余为备注。",
    "zh-Hant": "將選取的文字新增為 OpenTodo 收件匣中的任務。第一行為標題，其餘為備註。",
    "fr": "Ajoute le texte sélectionné comme tâche dans la boîte OpenTodo. 1re ligne : titre, le reste : note.",
    "ja": "選択したテキストを OpenTodo の受信箱にタスクとして追加します。1行目がタイトル、残りがメモ。"
  },
  "version": "1.0.0",
  "releaseNotes": "First release: send the selection to a self-hosted OpenTodo Inbox.",
  "minOpenClipVersion": "1.1.0",
  "author": "krk",
  "keywords": ["opentodo", "todo", "task", "inbox", "self-hosted"],
  "options": [
    {
      "identifier": "server",
      "label": {
        "en": "Server URL (e.g. http://localhost:8080)",
        "zh-Hans": "服务器地址（例如 http://localhost:8080）",
        "zh-Hant": "伺服器位址（例如 http://localhost:8080）",
        "fr": "URL du serveur (ex. http://localhost:8080)",
        "ja": "サーバー URL（例: http://localhost:8080）"
      },
      "type": "string"
    },
    {
      "identifier": "token",
      "label": {
        "en": "API Token",
        "zh-Hans": "API 令牌",
        "zh-Hant": "API 權杖",
        "fr": "Jeton d'API",
        "ja": "API トークン"
      },
      "type": "secret"
    }
  ],
  "action": {
    "id": "send",
    "title": {
      "en": "Send to OpenTodo",
      "zh-Hans": "发送到 OpenTodo",
      "zh-Hant": "傳送到 OpenTodo",
      "fr": "Envoyer vers OpenTodo",
      "ja": "OpenTodo に送信"
    },
    "icon": "symbol(checklist)",
    "type": "shell",
    "script": "send.sh",
    "output": "none",
    "loading": true,
    "loadingMessage": {
      "en": "Sending to OpenTodo…",
      "zh-Hans": "正在发送到 OpenTodo…",
      "zh-Hant": "正在傳送到 OpenTodo…",
      "fr": "Envoi vers OpenTodo…",
      "ja": "OpenTodo に送信中…"
    },
    "keywords": ["opentodo", "todo", "task", "inbox", "任务", "任務", "tâche", "タスク"],
    "requirements": {
      "requiredOptions": ["server", "token"]
    }
  }
}
```

Notes: `minOpenClipVersion` 1.1.0 is for localized dictionaries (AGENTS.md §7b). Toast messages come
from the script and are English only (acceptable; matches YouTubeThumbnail).

## 4. `send.sh` (verbatim)

```zsh
#!/bin/zsh
# Send to OpenTodo: POST the selection as a new Inbox task (first line = title, rest = description).
# Shell + curl, not openclip.fetch: fetch blocks localhost/LAN, where self-hosted servers usually live.
set -u

CURL=/usr/bin/curl
JQ=""
for c in /usr/bin/jq /opt/homebrew/bin/jq /usr/local/bin/jq; do
  [[ -x "$c" ]] && { JQ="$c"; break; }
done

toast() { # toast <style> <message> -> one JSON toast effect on stdout, then stop
  if [[ -n "$JQ" ]]; then
    "$JQ" -nc --arg s "$1" --arg m "$2" '{type: "toast", message: $m, style: $s}'
  else # only reached for the "jq missing" message, which is plain ASCII
    printf '{"type":"toast","message":"%s","style":"%s"}\n' "$2" "$1"
  fi
  exit 0
}

[[ -n "$JQ" ]] || toast error "jq is required. Install it with: brew install jq"

server="${OPENCLIP_OPTION_SERVER:-}"
token="${OPENCLIP_OPTION_TOKEN:-}"
if [[ -z "$token" && -r "$HOME/.openclip/secrets.json" ]]; then
  # shortcut: assumes secrets.json is a flat {key: value} map; drop if the host always injects secret env vars
  token="$("$JQ" -r --arg k "action.${OPENCLIP_ACTION_ID:-}.option.token" '.[$k] // empty' "$HOME/.openclip/secrets.json" 2>/dev/null)"
fi

server="${server//[[:space:]]/}"
while [[ "$server" == */ ]]; do server="${server%/}"; done
server="${server%/api/v1}"
[[ "$server" =~ '^https?://[^/]+' ]] || toast error "Set the OpenTodo server URL (e.g. http://localhost:8080) in the extension options."
token="${token//[[:space:]]/}"
[[ -n "$token" ]] || toast error "Set an OpenTodo API token in the extension options."
[[ "$token" =~ '^[A-Za-z0-9._~+/=-]+$' ]] || toast error "The API token contains invalid characters."

body="$(printf '%s' "${OPENCLIP_TEXT:-}" | "$JQ" -Rsc '
  gsub("\r\n?"; "\n") | split("\n") as $l
  | ([$l | to_entries[] | select(.value | test("\\S"))][0]) as $f
  | if $f == null then empty else
      ($f.value | gsub("^\\s+|\\s+$"; "")) as $t
      | ($l[$f.key + 1:] | join("\n") | gsub("^\\s*\\n|\\s+$"; "")) as $rest
      | if ($t | length) > 500
        then {title: ($t[0:499] + "…"), description: ([$t, $rest] | map(select(length > 0)) | join("\n"))}
        else {title: $t} + (if ($rest | length) > 0 then {description: $rest} else {} end)
        end
    end')"
[[ -n "$body" ]] || toast error "Select some text to send to OpenTodo."

resp="$(mktemp "${TMPDIR:-/tmp}/opentodo.XXXXXX")"
trap 'rm -f "$resp"' EXIT

# Token via header file (not argv) so it never shows in `ps`.
code="$(printf '%s' "$body" | "$CURL" -sS --max-time 20 -o "$resp" -w '%{http_code}' \
  -X POST "$server/api/v1/tasks" \
  -H 'Content-Type: application/json' -H 'Accept: application/json' \
  -H @<(printf 'Authorization: Bearer %s\n' "$token") \
  --data-binary @- 2>/dev/null)" || toast error "Could not reach OpenTodo at $server"

case "$code" in
  2??) toast success "Added to OpenTodo: $("$JQ" -r '.title[0:60]' <<<"$body")" ;;
  401) toast error "OpenTodo rejected the API token (401). Check the token in the extension options." ;;
  *)   msg="$("$JQ" -r '.error.message // empty' "$resp" 2>/dev/null)"
       toast error "OpenTodo error $code${msg:+: $msg}" ;;
esac
```

Behaviour summary (each line ends in one toast, exit 0):

| Case | Toast |
| --- | --- |
| no jq | error "jq is required…" |
| server blank / no `http(s)://` | error "Set the OpenTodo server URL…" |
| token blank / bad chars | error "Set an OpenTodo API token…" / "…invalid characters." |
| selection blank | error "Select some text…" |
| curl fails (refused, DNS, timeout, TLS) | error "Could not reach OpenTodo at <server>" |
| 2xx | success "Added to OpenTodo: <title, 60 chars>" |
| 401 | error "OpenTodo rejected the API token (401)…" |
| other | error "OpenTodo error <code>: <error.message>" (message omitted if body is not OpenTodo JSON) |

## 5. `README.md` outline (end-user only; no repo paths or scripts)

```markdown
# Send to OpenTodo

One line: turns the selected text into a task in your OpenTodo Inbox on your own server.

## Features
- First line → task title; remaining lines → the task's note (Markdown kept).
- Works with servers on localhost, your LAN, or the internet (http or https).
- Shows a confirmation, or the server's error message if something goes wrong.

## Usage Examples
- Select "Call the plumber" → task "Call the plumber".
- Select an email snippet: subject line becomes the title, body becomes the note.

## Configuration
- **Server URL**: your OpenTodo address, e.g. `http://localhost:8080` or `https://todo.example.com`. A trailing `/` is fine.
- **API Token**: create one in OpenTodo **Settings → Integrations → API tokens** with **full** access
  (read-only tokens can't create tasks). Stored as a secret on this Mac.

## Requirements
- A self-hosted OpenTodo server and an API token.
- `jq` (built into macOS 15 and later; otherwise `brew install jq`).
- Accounts with end-to-end encryption can't receive tasks this way.

The selected text is sent only to the server you configure.
```

## 6. Test plan

1. `./scripts/validate.sh raw/SendToOpenTodo.openclipext` → `✓ Valid`. Also `zsh -n raw/SendToOpenTodo.openclipext/send.sh` and `test -x` on it.
2. Fake server test: add `scripts/test-send-to-opentodo.sh` (repo tests live in `scripts/test-*`), content below. Run it; it must print `all passed`.
3. Manual in OpenClip (`./scripts/install.sh raw/SendToOpenTodo.openclipext`): first run with no options opens the config sheet; set a real `http://localhost:…` server + token; select multi-line text → success toast, task in Inbox. **Verify once that the secret reaches the script** (task gets created). If it does not, the `secrets.json` fallback in `send.sh` is the path in use; check its format and fix or remove that block.

```zsh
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
print "all passed"
```

Optional sanity curl against a real server (same request the script makes):

```bash
curl -sS -X POST "$OT/api/v1/tasks" -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"title":"OpenClip test","description":"line 2"}'
# 201 {"id":"…","title":"OpenClip test","project_id":null,…}
```
