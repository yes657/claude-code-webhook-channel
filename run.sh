#!/usr/bin/env bash
# Keep a Claude Code session (with this channel loaded) alive in the background.
#   ./run.sh start    start detached session, kept awake with caffeinate
#   ./run.sh attach   open it (answer the two dev-channel prompts on first start)
#   ./run.sh status   running or not
#   ./run.sh stop     end the session
set -euo pipefail

NAME="mychannel"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_BIN="$(command -v claude || true)"
CMD="caffeinate -is ${CLAUDE_BIN:-claude} --dangerously-load-development-channels server:mychannel"

if command -v tmux >/dev/null 2>&1; then MUX=tmux
elif command -v screen >/dev/null 2>&1; then MUX=screen
else echo "Need tmux (brew install tmux) or screen." >&2; exit 1
fi

running() {
  if [ "$MUX" = tmux ]; then tmux has-session -t "$NAME" 2>/dev/null
  else
    local listing # capture first: `screen -ls` exits non-zero, which breaks a pipe under pipefail
    listing="$(screen -ls 2>/dev/null || true)"
    grep -q "\.${NAME}[[:space:]]" <<<"$listing"
  fi
}

case "${1:-}" in
  start)
    [ -n "$CLAUDE_BIN" ] || { echo "claude not found on PATH" >&2; exit 1; }
    running && { echo "Already running. Use: $0 attach"; exit 0; }
    cd "$DIR"
    if [ "$MUX" = tmux ]; then tmux new-session -d -s "$NAME" -c "$DIR" "$CMD"
    else screen -dmS "$NAME" bash -c "$CMD"
    fi
    echo "Started ($MUX). First run: $0 attach and answer the two prompts, then detach"
    echo "(tmux: Ctrl-b d   screen: Ctrl-a d)."
    ;;
  attach)
    running || { echo "Not running. Use: $0 start" >&2; exit 1; }
    if [ "$MUX" = tmux ]; then exec tmux attach -t "$NAME"; else exec screen -r "$NAME"; fi
    ;;
  status)
    if running; then echo "running ($MUX)"; else echo "stopped"; exit 1; fi
    ;;
  stop)
    running || { echo "Not running."; exit 0; }
    if [ "$MUX" = tmux ]; then tmux kill-session -t "$NAME"; else screen -S "$NAME" -X quit; fi
    echo "Stopped."
    ;;
  *)
    echo "Usage: $0 {start|attach|status|stop}" >&2; exit 2
    ;;
esac
