# claude-code-webhook-channel

Two-way webhook channel for Claude Code. Messages in via HTTP, Claude replies via a `reply` tool, tool approvals can be relayed.

> **Security warning.** This gives anything holding the token a way to send instructions to a Claude Code session on your computer. Read "Known gaps" and the remote-access section before exposing it beyond localhost, and never put the token in a repo, URL or screenshot. Channels are a Claude Code research-preview feature and may change.

## Setup

Requires [Bun](https://bun.sh), Claude Code, and (for phone access) Tailscale.

```bash
bun install
head -c 32 /dev/urandom | base64 | tr -d '=+/\n' > .channel-token && chmod 600 .channel-token
cp .mcp.json.example .mcp.json   # edit: absolute path to bun, optional allowed host
./run.sh start && ./run.sh attach
```

`.channel-token` and `.mcp.json` are git-ignored on purpose.

## Run it

```bash
./run.sh start     # detached session, kept awake (tmux if installed, else screen)
./run.sh attach    # first time only: answer the two dev-channel prompts, then detach
./run.sh status
./run.sh stop
```

The Claude Code session must stay alive: events sent while it is stopped are lost.
The Mac must also stay awake and logged in (`caffeinate -is` handles idle sleep, not a closed lid on battery).

## Talk to it

```bash
./chan.sh send "what is on my Desktop?"   # posts, then waits up to 25s for the reply
./chan.sh perms                            # pending tool-approval requests
./chan.sh allow|deny REQUEST_ID
```

## Current setup: Tailscale Serve (tailnet only, not Funnel)

- Serve: `https://<your-machine>.<your-tailnet>.ts.net` proxies to `127.0.0.1:8788` (set up with `tailscale serve --bg 8788`).
- `.mcp.json` sets `CHANNEL_ALLOWED_HOSTS` to that hostname, so the Host check passes.
- From another device on your tailnet: `CHANNEL_URL=https://<your-machine>.<your-tailnet>.ts.net ./chan.sh send "hi"`, or a phone Shortcut POSTing there with the bearer token.
- Turn it off: `/Applications/Tailscale.app/Contents/MacOS/Tailscale serve --https=443 off`.
- Never run `tailscale funnel` on this port: that makes it public.

## Reaching it from your phone (read before exposing anything)

The server binds `127.0.0.1` and checks the `Host` header. Anything beyond this Mac needs a proxy that
forwards to `127.0.0.1:8788`, plus `CHANNEL_ALLOWED_HOSTS=<the proxy's hostname>` so the Host check passes.

| Option | Exposure | Notes |
|---|---|---|
| **Tailscale Serve** (recommended) | Only your own devices on the tailnet | `tailscale serve --bg 8788`; set `CHANNEL_ALLOWED_HOSTS=<machine>.<tailnet>.ts.net`. Do **not** use `tailscale funnel` (public internet). |
| Cloudflare Tunnel + Access | Public hostname gated by Cloudflare login | Put an Access policy in front; the bearer token alone is then a second layer. |
| Bare port-forward / public tunnel | Anyone on the internet | Don't. A single leaked token would give an attacker a prompt and tool-approval channel into your Mac. |

Whatever you choose: always use HTTPS, keep the token out of URLs and shell history, and rotate it
(`head -c 32 /dev/urandom | base64 | tr -d '=+/\n' > .channel-token`, then restart) if it ever leaks.
A phone Shortcut can use "Get contents of URL" (POST, JSON, `Authorization: Bearer ...` header).

## Phone Shortcuts

Two shortcuts, both calling `https://<your-machine>.<your-tailnet>.ts.net` with header `Authorization: Bearer <token>`:

1. **Ask Claude**: *Ask for Text* -> *Get Contents of URL* (POST `/`, JSON body: `text` = Provided Input, `sender` = `phone`, `chat_id` = `phone`).
2. **Claude Replies**: *Get Contents of URL* (GET `/replies/phone?wait=3`, no body) -> *Get Dictionary Value* `replies` -> *Repeat with Each* { *Get Dictionary Value* `text` from Repeat Item } -> *Show Content* (Repeat Results).

Gotchas found while building them:
- Fetching replies **removes** them from the server, so a second fetch is empty until you send a new message.
- Type URLs by hand; pasted URLs can carry rich-text formatting and fail with "couldn't convert Rich Text to URL".
- Build the GET card fresh instead of copying the POST card (copied cards keep the JSON body and method).
- `Not found` = wrong path or method. `Unauthorized` = bad `Authorization` header. `Body must be valid JSON` = body not set to JSON or `text` empty.
- Tailscale must be on, on the phone.

## Rotating the token

```bash
./rotate-token.sh
```

Then restart the session and update the header in both Shortcuts.

## Known gaps

- Permission relay is implemented and unit-tested but untested against a live approval prompt, because the session runs in auto mode.
- Replies are in memory: restarting the session loses unfetched ones.
- The session works in this folder; to code on another project, launch the channel from that project.

## Config (env)

| Var | Default | Purpose |
|---|---|---|
| `CHANNEL_PORT` | 8788 | Listen port |
| `CHANNEL_ALLOWED_HOSTS` | none | Extra accepted `Host` values (comma-separated) |
| `CHANNEL_URL` / `CHANNEL_TOKEN` / `CHANNEL_SENDER` | localhost / token file / `cli` | For `chan.sh` |

## Tests

```bash
bun test-e2e.ts
```

## License

MIT, see [LICENSE](LICENSE).
