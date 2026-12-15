# 03 — Firewall: allow only the app server

**Date:** 15 December 2026
**Result:** ✅ The API listens on the LAN. The app server gets `200 OK`; another device in the same LAN (a dev notebook) is blocked.

## Goal

LM Studio's API has no authentication by default. Once it listens on the LAN, every device in the network could use the models. Only the app server should.

## Why `pf` and not the macOS firewall

| | macOS Application Firewall | `pf` (packet filter) |
| --- | --- | --- |
| Filters by | app (allow / block incoming connections per program) | IP address, port, protocol |
| "Only this IP on this port" | not possible | one rule |
| Configured via | System Settings | rule files + `pfctl` |

The Application Firewall is off on this machine and stays off; it can't express the rule we need.

## Design

- **Don't edit `/etc/pf.conf`.** macOS updates may replace it. The stock file already evaluates every sub-anchor under `com.apple/*`:

  ```
  anchor "com.apple/*"
  load anchor "com.apple" from "/etc/pf.anchors/com.apple"
  ```

  Rules loaded into `com.apple/yoster-inference` are therefore evaluated without touching the main file.
- **Load the rules at boot** with a small LaunchDaemon (root). `pf` rules don't survive a reboot on their own.
- **Root-owned files only.** The LaunchDaemon runs as root. If it executed a script the normal user can edit, anything running as that user could get root. The installer copies everything into root-owned locations.
- **Block IPv6 too.** A rule like `from <APP_SERVER_IP>` only matches IPv4. The final `block` rule has no address family, so it drops IPv4 *and* IPv6 to the port.

## Files

| File | Installed to | Template |
| --- | --- | --- |
| Rules | `/etc/pf.anchors/yoster-inference` | [config/firewall/yoster-inference.anchor](../config/firewall/yoster-inference.anchor) |
| Loader script | `/Library/Application Support/yoster-inference/load-pf-rules.sh` | [config/firewall/load-pf-rules.sh](../config/firewall/load-pf-rules.sh) |
| Boot service | `/Library/LaunchDaemons/com.yoster.pf.plist` | [config/firewall/com.yoster.pf.plist](../config/firewall/com.yoster.pf.plist) |
| Installer | run once with `sudo` | [config/firewall/install-firewall.sh](../config/firewall/install-firewall.sh) |

### Rules

```
api_port = "<LMSTUDIO_PORT>"
app_server = "<APP_SERVER_IP>"

# Local clients on this Mac (curl, lms) keep working.
pass  in quick on lo0 proto tcp from any to any port $api_port
# The app server is allowed (IPv4).
pass  in quick inet proto tcp from $app_server to any port $api_port
# Everyone else, IPv4 and IPv6, is dropped.
block drop in quick proto tcp from any to any port $api_port
```

`drop` (not `return`) means a blocked client gets no answer at all and runs into a timeout. It doesn't learn that the port exists.

### Loader (runs as root at boot)

```sh
/sbin/pfctl -q -f /etc/pf.conf                                            # stock main ruleset
/sbin/pfctl -q -a com.apple/yoster-inference -f /etc/pf.anchors/yoster-inference
/sbin/pfctl -q -E                                                         # enable pf
```

## Install

Replace the placeholders in `yoster-inference.anchor`, then:

```bash
sudo sh install-firewall.sh
```

The installer copies the files with `root:wheel` ownership, checks the rule syntax (`pfctl -n`), loads the LaunchDaemon and prints the result:

```
--- pf status:
Status: Enabled for 0 days 00:00:01           Debug: Urgent
--- our rules:
pass in quick on lo0 proto tcp from any to any port = <LMSTUDIO_PORT> flags S/SA keep state
pass in quick inet proto tcp from <APP_SERVER_IP> to any port = <LMSTUDIO_PORT> flags S/SA keep state
block drop in quick proto tcp from any to any port = <LMSTUDIO_PORT>
```

## Open the API to the LAN

Only now, with the filter active, switch the server from `127.0.0.1` to all interfaces. With the LaunchAgent from [step 02](02-serve-api-and-start-at-login.md) running, stop it first so llmster doesn't overwrite the config:

```bash
launchctl bootout gui/$(id -u)/com.yoster.llmster
python3 - <<'EOF'
import json, os
p = os.path.expanduser("~/.lmstudio/.internal/http-server-config.json")
c = json.load(open(p)); c["networkInterface"] = "0.0.0.0"
json.dump(c, open(p, "w"), indent=2)
EOF
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.yoster.llmster.plist

lsof -nP -iTCP:<LMSTUDIO_PORT> -sTCP:LISTEN
# llmster <PID> <MAC_USER> ... IPv4 ... TCP *:<LMSTUDIO_PORT> (LISTEN)
```

The server listens on IPv4 only (`0.0.0.0`). The IPv6 block rule is a safety net in case that changes.

## Verify

Tests on the Mac itself (`localhost` and its own LAN IP) go over `lo0` and **don't test the filter**. The real test needs two other machines:

| From | Command | Expected | Result |
| --- | --- | --- | --- |
| App server | `curl -v http://<INFERENCE_HOST_IP>:<LMSTUDIO_PORT>/v1/models` | `200 OK`, model list | ✅ works |
| Dev notebook, same LAN | `curl -v --max-time 10 http://<INFERENCE_HOST_IP>:<LMSTUDIO_PORT>/v1/models` | timeout | ✅ blocked |

Rule counters (how often each rule matched):

```bash
sudo pfctl -a com.apple/yoster-inference -vs rules
```

## Troubleshooting

- **`curl -s` prints nothing.** `-s` hides errors. Use `-v`. Before the switch to `0.0.0.0`, the server only listened on `127.0.0.1`, so the app server got `Connection refused`, and with `-s` that looks like "nothing happens".
- **Ping works but HTTP doesn't.** Ping is ICMP and doesn't touch the API port. It only proves the network path.

## Remove

```bash
sudo launchctl bootout system/com.yoster.pf
sudo pfctl -a com.apple/yoster-inference -F all
sudo rm /Library/LaunchDaemons/com.yoster.pf.plist /etc/pf.anchors/yoster-inference
sudo rm -r "/Library/Application Support/yoster-inference"
```

Set the server back to `127.0.0.1` **before** removing the filter.

## Still open

- **Reboot test:** are the rules active again after a restart? → part of milestone 1.
- **Defense in depth:** an API token on LM Studio itself (needs the desktop app's server settings), or a gateway with per-app keys later.
