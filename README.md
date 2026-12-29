# Send to OpenTodo

An OpenClip extension: select text anywhere on your Mac and add it as a task
in the Inbox of your self-hosted OpenTodo server. The first line becomes the title, the rest the note.

## Requirements

- macOS with OpenClip 1.1.0 or later
- A self-hosted OpenTodo server
- `jq` (built into macOS 15 and later; otherwise `brew install jq`)

## Install

```sh
mkdir -p ~/.openclip/extensions
cp -Rp raw/SendToOpenTodo.openclipext ~/.openclip/extensions/
```

Quit and reopen OpenClip if the action doesn't appear. Run the same command again to update.

## Get an API token

1. Sign in to your OpenTodo server in a browser.
2. Go to **Settings → Integrations → API tokens**.
3. Create a new token with **full** or **agent** access. Read-only tokens can't create tasks.
4. Copy the token (it starts with `ot_`). Treat it like a password.

## Set up

1. Select some text and choose **Send to OpenTodo**.
2. In the settings sheet, enter:
   - **Server URL**, including `http://` or `https://`, e.g. `https://todo.example.com`
   - **API Token**

## Troubleshooting

| Message | What to do |
| --- | --- |
| Could not reach OpenTodo | Check the server is running and you're on its network (or VPN). For HTTPS, your Mac must trust the certificate. |
| OpenTodo error 301 / 302 / 308 | The address redirects. Use the final URL, usually `https://`. |
| Rejected the API token (401) | Create a new token and paste it again. |
| Unexpected reply | The URL points at something else, such as a login page. |
| No reply from OpenTodo | Check your Inbox before retrying, as the task may have been created. |

## Privacy

The selected text and token are sent only to the server you configure. Proxy settings are not used,
so a server reachable only through a proxy won't work. Over plain `http://`, both travel unencrypted.

## Development

```sh
zsh scripts/test-send-to-opentodo.sh   # runs against a local fake server; needs python3
```

See [REQUIREMENTS.md](REQUIREMENTS.md) and [DESIGN.md](DESIGN.md).

## License

[MIT](LICENSE)
