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

## 4. `send.sh`

See [raw/SendToOpenTodo.openclipext/send.sh](raw/SendToOpenTodo.openclipext/send.sh). Behaviour and
toasts are specified in [REQUIREMENTS.md](REQUIREMENTS.md).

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

The selected text is sent only to the server you configure. Proxy settings are not used.
```

## 6. Test plan

1. `./scripts/validate.sh raw/SendToOpenTodo.openclipext` → `✓ Valid`. Also `zsh -n raw/SendToOpenTodo.openclipext/send.sh` and `test -x` on it.
2. Fake server test: add `scripts/test-send-to-opentodo.sh` (repo tests live in `scripts/test-*`), see that file. Run it; it must print `all passed`.
3. Manual in OpenClip (`./scripts/install.sh raw/SendToOpenTodo.openclipext`): first run with no options opens the config sheet; set a real `http://localhost:…` server + token; select multi-line text → success toast, task in Inbox. **Verify once that the secret reaches the script** (task gets created). If it does not, the `secrets.json` fallback in `send.sh` is the path in use; check its format and fix or remove that block.

Optional sanity curl against a real server (same request the script makes):

```bash
curl -sS -X POST "$OT/api/v1/tasks" -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"title":"OpenClip test","description":"line 2"}'
# 201 {"id":"…","title":"OpenClip test","project_id":null,…}
```
