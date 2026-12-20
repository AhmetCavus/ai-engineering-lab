#!/bin/sh
# Moves llmster from a LaunchAgent (starts at GUI login) to a LaunchDaemon
# (starts at boot, after the FileVault unlock, no login needed). Runs as the user.
# Run with: sudo sh install-llmster-daemon.sh
set -eu
[ "$(id -u)" = 0 ] || { echo "Run with sudo." >&2; exit 1; }
USER_NAME=${SUDO_USER:?run via sudo from your user account}
USER_ID=$(id -u "$USER_NAME")
USER_HOME=$(dscl . -read "/Users/$USER_NAME" NFSHomeDirectory | awk '{print $2}')
SRC=$(cd "$(dirname "$0")" && pwd)
LIB="/Library/Application Support/yoster-inference"
DAEMON=/Library/LaunchDaemons/com.yoster.llmster.plist
AGENT="$USER_HOME/Library/LaunchAgents/com.yoster.llmster.plist"
AGENT_OFF="$SRC/com.yoster.llmster.agent.plist.disabled"
PORT=1234
MODEL=qwen/qwen4-35b-a3b

plutil -lint "$SRC/com.yoster.llmster.plist"

wait_port_free() {
  i=0; while lsof -nP -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; do
    i=$((i+1)); [ $i -le 30 ] || { echo "port $PORT still in use" >&2; return 1; }; sleep 1; done
}

rollback() {
  echo "!!! $1 - rolling back to the LaunchAgent"
  launchctl bootout system/com.yoster.llmster 2>/dev/null || true
  rm -f "$DAEMON"
  wait_port_free || true
  [ -f "$AGENT_OFF" ] && mv "$AGENT_OFF" "$AGENT"
  launchctl bootstrap "gui/$USER_ID" "$AGENT" && echo "LaunchAgent restored."
  exit 1
}

# 1. Stop the LaunchAgent and park its plist, so it doesn't start again at login.
echo "== 1. stop LaunchAgent"
launchctl bootout "gui/$USER_ID/com.yoster.llmster" 2>/dev/null || true
[ -f "$AGENT" ] && mv "$AGENT" "$AGENT_OFF"
wait_port_free || rollback "old llmster still holds port $PORT"

# 2. Root-owned wrapper and plist (launchd still runs llmster as the user).
echo "== 2. install LaunchDaemon"
install -d -o root -g wheel -m 755 "$LIB"
install -o root -g wheel -m 755 "$SRC/run-llmster.sh"          "$LIB/run-llmster.sh"
install -o root -g wheel -m 644 "$SRC/com.yoster.llmster.plist" "$DAEMON"
launchctl bootout system/com.yoster.llmster 2>/dev/null || true
launchctl bootstrap system "$DAEMON"

# 3. API up?
echo "== 3. wait for the API"
i=0; until curl -sf -m 3 "http://127.0.0.1:$PORT/v1/models" >/dev/null; do
  i=$((i+1)); [ $i -le 60 ] || rollback "API did not come up within 60 s"; sleep 1; done
echo "API answers after ${i} s"

# 4. Generate a few tokens: proves the model loads on the GPU without a GUI session.
echo "== 4. chat test (loads the model, ~20 s)"
OUT=$(curl -s -m 180 "http://127.0.0.1:$PORT/v1/chat/completions" -H "Content-Type: application/json" \
  -d "{\"model\":\"$MODEL\",\"messages\":[{\"role\":\"user\",\"content\":\"Reply with: ok\"}],\"max_tokens\":10,\"reasoning_effort\":\"none\"}") || true
echo "$OUT" | grep -q '"content"' || rollback "chat test failed: $OUT"
echo "$OUT" | grep -o '"content":"[^"]*"' | head -1

echo "== 5. status"
launchctl print system/com.yoster.llmster | grep -E "state =|pid =|runs =" | head -3
ps -o user=,pid=,command= -p "$(launchctl print system/com.yoster.llmster | awk '/pid =/{print $3; exit}')"
echo "Done. The LaunchAgent plist is parked at: $AGENT_OFF"
