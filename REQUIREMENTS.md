# Send to OpenTodo — requirements

## Purpose

An OpenClip extension that turns the selected text into a new task in the Inbox of the user's
self-hosted OpenTodo server. Implementation details are in [DESIGN.md](DESIGN.md).

## Functional requirements

### Creating the task

- **F1** One action on a text selection creates one task in the Inbox.
- **F2** The first non-blank line, trimmed, is the title.
- **F3** The remaining lines are the description, with indentation and Markdown kept. Blank lines
  before them and whitespace at the end are removed. With nothing left, no description is sent.
- **F4** CRLF and CR line endings are treated as LF.
- **F5** A title over 500 characters is cut to 499 plus `…`, and the full trimmed first line is put
  at the start of the description.
- **F6** A blank selection creates nothing.

### Configuration

- **C1** The user sets a server URL and an API token; both are required. The token is stored as a
  secret. If either is missing, OpenClip opens the configuration sheet before running. If OpenClip
  passes no token, the script reads it from `~/.openclip/secrets.json`.
- **C2** The server URL must start with `http://` or `https://` and have no `user:password@`,
  query or fragment. Trailing `/` and a trailing `/api/v1` are ignored.
- **C5** All whitespace in the URL and token, including inside them, is removed.
- **C3** Servers on localhost, a LAN or the internet all work.
- **C4** The token needs `full` or `agent` scope.

### Feedback

- **U1** A loading message shows while the request runs.
- **U2** Every run ends in exactly one toast.

| Case | Toast |
| --- | --- |
| Task created (2xx reply with a task id) | success, with the first 60 characters of the title |
| `jq` not installed | error, with how to install it |
| Server URL or token missing or invalid | error naming the setting |
| Blank selection | error asking for a selection |
| Server unreachable | error with the server URL |
| No reply in 20 s, or connection lost | error saying the task may exist; check the Inbox before retrying |
| 2xx reply without a task id | error asking to check the server URL |
| No temporary file possible | error saying so |
| 401 | error saying the token was rejected |
| Any other status | error with the status code and the server's message, if it sends one |

## Non-functional requirements

- **S1** Selected text is never run as shell code or spliced into JSON by hand.
- **S2** A token with characters outside `A-Z a-z 0-9 . _ ~ + / = -` is refused (after whitespace
  is stripped), so it cannot add HTTP headers.
- **S3** The token never appears in process arguments.
- **S4** The selection and token are sent only to the configured server. Redirects are not followed,
  and proxy settings and `~/.curlrc` are ignored, so a server reachable only through a proxy does
  not work.
- **S5** The token is visible in the script's environment to other processes of the same user; this
  is accepted.
- **S6** The server's reply is kept in a private temporary file, deleted when the script exits.
- **P1** macOS with OpenClip 1.1.0 or later, `curl`, and `jq` (built into macOS 15+, or from
  Homebrew).
- **P2** Name, description, option labels, action title and loading message are in English,
  Simplified Chinese, Traditional Chinese, French and Japanese. Toasts are English only.

## Out of scope

- Choosing a project or labels
- Parsing due dates, default reminders
- Protection against duplicate tasks (idempotency key); hence the warning after a lost reply
- Truncating text over the server's size limit (the server's error is shown)
- Accepting self-signed TLS certificates
- A link to the created task
- End-to-end-encrypted accounts (the server's refusal is shown)

## Acceptance

1. `scripts/test-send-to-opentodo.sh` prints `all passed`. It covers F2–F6 (long titles only
   partly), C2 (not `https`), S1, S2, S4 (proxies, not redirects) and most error toasts.
2. Manual check in OpenClip against a real server: the configuration sheet opens on first run, the
   saved token reaches the script, and a multi-line selection appears in the Inbox.

Everything else is checked by hand or not at all, including a real 20 s timeout, missing `jq`, the
server's error message, the success text, C1, C4, C5, S3, S5, S6, U1 and P1–P2.

## Known limitation

Over plain `http://`, the token and text travel unencrypted. Use `https://` for anything outside
your own machine or a trusted network.
