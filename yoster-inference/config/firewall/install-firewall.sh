#!/bin/sh
# Run with: sudo sh install-firewall.sh
set -eu
[ "$(id -u)" = 0 ] || { echo "Run with sudo." >&2; exit 1; }
SRC=$(cd "$(dirname "$0")" && pwd)
LIB="/Library/Application Support/yoster-inference"

# Root-owned copies: a root service must never run a file the user can edit.
install -d -o root -g wheel -m 755 "$LIB"
install -o root -g wheel -m 644 "$SRC/yoster-inference.anchor" /etc/pf.anchors/yoster-inference
install -o root -g wheel -m 755 "$SRC/load-pf-rules.sh"        "$LIB/load-pf-rules.sh"
install -o root -g wheel -m 644 "$SRC/com.yoster.pf.plist"     /Library/LaunchDaemons/com.yoster.pf.plist

# Syntax check before loading anything.
pfctl -n -a com.apple/yoster-inference -f /etc/pf.anchors/yoster-inference

launchctl bootout system/com.yoster.pf 2>/dev/null || true
launchctl bootstrap system /Library/LaunchDaemons/com.yoster.pf.plist
sleep 2
echo "--- pf status:";  pfctl -s info 2>/dev/null | head -1
echo "--- our rules:";  pfctl -a com.apple/yoster-inference -s rules 2>/dev/null
