#!/usr/bin/env bash
# Replace the channel's secret token. Run this if a device is lost or the token leaks.
# After rotating you must: restart the session, then update the token in your phone Shortcuts.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FILE="$DIR/.channel-token"

umask 077
head -c 32 /dev/urandom | base64 | tr -d '=+/\n' > "$FILE.new"
chmod 600 "$FILE.new"
mv "$FILE.new" "$FILE"

echo "New token written to $FILE (not printed)."
echo "Next:"
echo "  1. ./run.sh stop && ./run.sh start && ./run.sh attach   (answer the two prompts, then Ctrl-b d)"
echo "  2. pbcopy < $FILE   then paste it into the Authorization header of BOTH phone Shortcuts"
echo "     (value: 'Bearer ' + token). Clear the clipboard afterwards: pbcopy < /dev/null"
