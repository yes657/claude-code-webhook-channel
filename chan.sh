#!/usr/bin/env bash
# Tiny client for the channel's HTTP API.
#   ./chan.sh send "text" [chat_id]   post a message, then wait up to 25s for Claude's reply
#   ./chan.sh perms                   list pending approval requests
#   ./chan.sh allow|deny REQUEST_ID   answer an approval request
# Env: CHANNEL_URL (default http://127.0.0.1:8788), CHANNEL_SENDER (default "cli")
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
URL="${CHANNEL_URL:-http://127.0.0.1:8788}"
SENDER="${CHANNEL_SENDER:-cli}"
TOKEN="${CHANNEL_TOKEN:-$(cat "$DIR/.channel-token")}"
command -v jq >/dev/null || { echo "jq required" >&2; exit 1; }

# Token goes in a header read from stdin-config, not on the process command line.
api() { # method path [json]
  local method="$1" path="$2" body="${3:-}"
  local args=(-sS --max-time 40 -X "$method" "$URL$path" -K -)
  [ -n "$body" ] && args+=(-d "$body")
  printf 'header = "Authorization: Bearer %s"\n' "$TOKEN" | curl "${args[@]}"
}

case "${1:-}" in
  send)
    [ -n "${2:-}" ] || { echo "Usage: $0 send \"text\" [chat_id]" >&2; exit 2; }
    chat="${3:-c$(date +%s)$RANDOM}"
    payload="$(jq -n --arg t "$2" --arg s "$SENDER" --arg c "$chat" '{text:$t,sender:$s,chat_id:$c}')"
    resp="$(api POST / "$payload")"
    echo "$resp" | jq -e '.ok' >/dev/null || { echo "$resp" >&2; exit 1; }
    echo "sent (chat_id=$chat); waiting for reply..." >&2
    api GET "/replies/$chat?wait=25" | jq -r '.replies[]?.text' | { read -r first || { echo "(no reply yet: poll again with: $0 replies $chat)" >&2; exit 0; }; echo "$first"; cat; }
    ;;
  replies)
    api GET "/replies/${2:?chat_id}?wait=25" | jq -r '.replies[]?.text'
    ;;
  perms)
    api GET /permissions | jq '.pending'
    ;;
  allow|deny)
    payload="$(jq -n --arg r "${2:?request_id}" --arg b "$1" '{request_id:$r,behavior:$b}')"
    api POST /verdict "$payload" | jq .
    ;;
  *)
    echo "Usage: $0 {send|replies|perms|allow|deny} ..." >&2; exit 2
    ;;
esac
