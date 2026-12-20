#!/bin/sh
# Starts the newest installed llmster in the foreground, so launchd can supervise it.
set -eu
LMS_HOME="$HOME/.lmstudio"
BIN=$(ls -d "$LMS_HOME"/llmster/*/llmster 2>/dev/null | sort -V | tail -n 1)
[ -x "$BIN" ] || { echo "llmster not found under $LMS_HOME/llmster" >&2; exit 1; }
export PATH="$LMS_HOME/bin:/usr/bin:/bin:/usr/sbin:/sbin"
echo "$(date '+%F %T') starting $BIN"
exec "$BIN"
