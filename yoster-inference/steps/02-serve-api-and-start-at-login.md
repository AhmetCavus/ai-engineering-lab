# 02 — Serve the API and start it automatically

**Date:** 15 December 2026
**Result:** ✅ launchd starts llmster at login, the API comes up by itself on port `<LMSTUDIO_PORT>`, and a crash is recovered automatically. The API stays on `127.0.0.1` until the firewall from [step 03](03-firewall-allow-only-app-server.md) is active.

## Goal

The OpenAI-compatible API must be running whenever the Mac is running, without anyone typing `lms daemon up` and `lms server start`.

## 1. First manual test (localhost only)

```bash
lms server start --bind 127.0.0.1 --port 1234
lms server status
# The server is running on port 1234.

curl -s http://127.0.0.1:1234/v1/models
lsof -nP -iTCP:1234 -sTCP:LISTEN
# llmster <PID> <MAC_USER> ... TCP 127.0.0.1:1234 (LISTEN)
```

`--bind 0.0.0.0` would accept connections from the whole LAN. That switch happens only after the firewall is in place.

## 2. Make the server start together with the daemon

`lms server start` has no "start on launch" flag. The setting lives in the daemon's server config:

```
~/.lmstudio/.internal/http-server-config.json
```

```json
{
  "autoStartOnLaunch": false,
  "port": 1234,
  "cors": false,
  "logSensitiveData": true,
  "networkInterface": "127.0.0.1",
  "justInTimeModelLoading": true
}
```

Two changes (with the daemon stopped, so it doesn't overwrite the file):

| Key | New value | Why |
| --- | --- | --- |
| `autoStartOnLaunch` | `true` | The API starts whenever llmster starts. One service instead of two. |
| `logSensitiveData` | `false` | Server logs shouldn't contain the apps' prompt contents. |

```bash
lms daemon down
cp ~/.lmstudio/.internal/http-server-config.json ~/http-server-config.json.bak
python3 - <<'EOF'
import json, os
p = os.path.expanduser("~/.lmstudio/.internal/http-server-config.json")
c = json.load(open(p))
c["autoStartOnLaunch"] = True
c["logSensitiveData"] = False
json.dump(c, open(p, "w"), indent=2)
EOF
```

> This is an internal file of LM Studio, not a documented interface. Check it again after `lms daemon update`.

## 3. Why a LaunchAgent and not a LaunchDaemon

| | LaunchAgent (per user) | LaunchDaemon (system) |
| --- | --- | --- |
| Starts | when the user logs in | at boot, before any login |
| Needs `sudo` | no | yes |
| With **FileVault on** | starts after the disk is unlocked (unlocking logs the user in) | also waits for the unlock: the disk is encrypted until then |

FileVault is on on this machine, so a system-level service would not start earlier in practice. The LaunchAgent is simpler and needs no root. What happens after a power loss (someone must unlock the disk) is handled in step 04.

> **Superseded by [step 07](07-start-at-boot-without-login.md).** "Unlocking logs the user in" holds only for an unlock at the screen. After `fdesetup authrestart` or an SSH unlock, the Mac may stop at the login window, and a LaunchAgent never starts. Step 07 moves llmster to a LaunchDaemon that runs as the same user.

## 4. Wrapper script

`lms daemon up` starts llmster and returns at once. launchd needs a process that **stays in the foreground**, so it can restart it when it dies. Running the `llmster` binary directly does that.

The binary sits in a versioned folder (`~/.lmstudio/llmster/<version>/llmster`). The wrapper picks the newest version, so `lms daemon update` doesn't break the service.

`~/Library/Application Support/yoster-inference/run-llmster.sh` → [config/launchd/run-llmster.sh](../config/launchd/run-llmster.sh)

```sh
#!/bin/sh
# Starts the newest installed llmster in the foreground, so launchd can supervise it.
set -eu
LMS_HOME="$HOME/.lmstudio"
BIN=$(ls -d "$LMS_HOME"/llmster/*/llmster 2>/dev/null | sort -V | tail -n 1)
[ -x "$BIN" ] || { echo "llmster not found under $LMS_HOME/llmster" >&2; exit 1; }
export PATH="$LMS_HOME/bin:/usr/bin:/bin:/usr/sbin:/sbin"
echo "$(date '+%F %T') starting $BIN"
exec "$BIN"
```

## 5. LaunchAgent

`~/Library/LaunchAgents/com.yoster.llmster.plist` → [config/launchd/com.yoster.llmster.plist](../config/launchd/com.yoster.llmster.plist)

| Key | Value | Why |
| --- | --- | --- |
| `RunAtLoad` | `true` | Start at login. |
| `KeepAlive` | `true` | Restart when the process exits or crashes. |
| `ThrottleInterval` | `10` | Wait 10 s between restarts, so a broken install doesn't spin. |
| `ProcessType` | `Interactive` | No background throttling by macOS: this is a latency-sensitive server. |
| `StandardOutPath` / `StandardErrorPath` | `~/Library/Logs/yoster-inference/llmster.log` | One log file to look at. |

```bash
mkdir -p ~/Library/LaunchAgents ~/Library/Logs/yoster-inference
# copy the plist and the wrapper into place, replace <MAC_USER> in the plist, then:
chmod +x "$HOME/Library/Application Support/yoster-inference/run-llmster.sh"
plutil -lint ~/Library/LaunchAgents/com.yoster.llmster.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.yoster.llmster.plist
```

## 6. Verify

```bash
launchctl print gui/$(id -u)/com.yoster.llmster | grep -E "state|pid =|runs"
#   state = running
#   runs = 1
curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:1234/v1/models
# 200      ← about 2 s after loading the service
lms server status
# The server is running on port 1234.
```

**Crash test:** kill the process hard and check that launchd brings it back.

```bash
kill -9 $(launchctl print gui/$(id -u)/com.yoster.llmster | awk '/pid =/{print $3}')
sleep 15
launchctl print gui/$(id -u)/com.yoster.llmster | grep -E "pid =|runs"
#   runs = 2       ← restarted with a new PID
curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:1234/v1/models
# 200
```

## Everyday commands

```bash
# restart (e.g. after a config change)
launchctl kickstart -k gui/$(id -u)/com.yoster.llmster
# stop until next login / remove
launchctl bootout gui/$(id -u)/com.yoster.llmster
# logs
tail -f ~/Library/Logs/yoster-inference/llmster.log
```

`lms daemon down` stops llmster, but launchd immediately starts it again (`KeepAlive`). Use `launchctl bootout` to really stop it.

## Still open

- **Reboot test:** does the service come up after a real restart and unlock? → part of milestone 1.
- ~~**LAN access:** switch `networkInterface` to `0.0.0.0` after step 03.~~ Done in [step 03](03-firewall-allow-only-app-server.md#open-the-api-to-the-lan).
