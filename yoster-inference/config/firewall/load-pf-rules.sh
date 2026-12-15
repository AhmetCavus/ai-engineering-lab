#!/bin/sh
# Runs as root at boot (LaunchDaemon com.yoster.pf).
# 1. load the stock main ruleset (it references com.apple/*),
# 2. load our rules into com.apple/yoster-inference,
# 3. enable pf.
set -u
/sbin/pfctl -q -f /etc/pf.conf
/sbin/pfctl -q -a com.apple/yoster-inference -f /etc/pf.anchors/yoster-inference
/sbin/pfctl -q -E
echo "$(date '+%F %T') yoster-inference pf rules loaded"
/sbin/pfctl -a com.apple/yoster-inference -s rules
