#!/bin/sh
# Run with: sudo sh install-server-hygiene.sh
set -eu
[ "$(id -u)" = 0 ] || { echo "Run with sudo." >&2; exit 1; }
SRC=$(cd "$(dirname "$0")" && pwd)

echo "== 1. Power: never sleep, restart after power loss, wake on LAN"
pmset -a sleep 0 disksleep 0 autorestart 1 womp 1
pmset -g custom | grep -E " sleep|disksleep|autorestart |womp|displaysleep"

echo "== 2. GPU memory limit: 56 GiB of 64 GB at every boot"
install -o root -g wheel -m 644 "$SRC/com.yoster.gpu-limit.plist" /Library/LaunchDaemons/com.yoster.gpu-limit.plist
launchctl bootout system/com.yoster.gpu-limit 2>/dev/null || true
launchctl bootstrap system /Library/LaunchDaemons/com.yoster.gpu-limit.plist
sleep 1
sysctl iogpu.wired_limit_mb

echo "== 3. macOS updates: download automatically, install manually"
#    Security responses and data files keep installing automatically.
defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false
defaults read  /Library/Preferences/com.apple.SoftwareUpdate | grep -E "AutomaticDownload|AutomaticallyInstallMacOSUpdates|CriticalUpdateInstall|ConfigDataInstall"

echo "== 4. FileVault: authenticated restart supported?"
fdesetup supportsauthrestart
echo "done"
