# Step 07: Start LM Studio at boot, without a desktop login

**Goal:** the API comes back after any restart once the disk is unlocked, even if nobody logs in to the desktop.
**Result:** 🔶 Install script written, **not yet run**. The reboot test is still open.

## Why

A review on the pull request ([Codex, on step 04](04-server-hygiene.md#restart-playbook)) pointed out a gap in step 02:

- The service from [step 02](02-serve-api-and-start-at-login.md) is a **LaunchAgent**. It starts only when a user session starts.
- Unlocking FileVault **at the screen** also logs you in. That is how the earlier reboot tests came back: the boot was at 16:06, and the screen login followed at 16:15 (`last`).
- The headless restart paths are `sudo fdesetup authrestart` and the SSH unlock after a power cut. Both unlock the disk but may stop at the login window. Then the LaunchAgent never starts, and the API stays down.

Step 02 assumed that "unlocking logs the user in". That holds only for an unlock at the screen.

## Design

A **LaunchDaemon** in the system domain, with `UserName` set:

| | Before (LaunchAgent) | After (LaunchDaemon) |
| --- | --- | --- |
| Starts | at the desktop login | at boot, right after the FileVault unlock |
| Runs as | `<MAC_USER>` | `<MAC_USER>` (`UserName`), **not** root |
| Domain | `gui/<uid>/com.yoster.llmster` | `system/com.yoster.llmster` |
| Plist | `~/Library/LaunchAgents/` | `/Library/LaunchDaemons/`, root-owned |
| Wrapper | in the home folder | root-owned copy in `/Library/Application Support/yoster-inference/` |

- `HOME` is set explicitly, because the wrapper looks for llmster under `$HOME/.lmstudio`.
- The wrapper and the plist are owned by root, the same rule as for the firewall: a system service never runs a file the user can edit.
- llmster itself and the models stay in `~/.lmstudio`, which the user owns. It runs with the user's rights only.
- Open question: does Metal (GPU) inference work without a desktop session? The install script answers that with a chat request.

## Files

- [`config/llmster-daemon/com.yoster.llmster.plist`](../config/llmster-daemon/com.yoster.llmster.plist): the LaunchDaemon. Replace `<MAC_USER>`.
- [`config/llmster-daemon/run-llmster.sh`](../config/llmster-daemon/run-llmster.sh): the same wrapper as in step 02.
- [`config/llmster-daemon/install-llmster-daemon.sh`](../config/llmster-daemon/install-llmster-daemon.sh): the installer.

## Install

```sh
sudo sh ~/Library/Application\ Support/yoster-inference/llmster-daemon/install-llmster-daemon.sh
```

What it does:

1. Stops the LaunchAgent and moves its plist next to the script (`com.yoster.llmster.agent.plist.disabled`), so it doesn't start again at login. Waits until the port is free.
2. Installs the root-owned wrapper and plist and loads the daemon into the `system` domain.
3. Waits up to 60 s for `GET /v1/models`.
4. Sends a short chat request (`reasoning_effort: "none"`). The model loads on the GPU (~20 s), which proves that Metal works without a desktop session.
5. Prints the state and the user llmster runs as.

If step 3 or 4 fails, the script **rolls back**: it removes the daemon and restores and starts the LaunchAgent.

The API on the LAN is down for about 30–60 s during the switch.

## Verify

```sh
sudo launchctl print system/com.yoster.llmster | grep -E "state =|pid =|runs ="
ps -o user=,pid=,command= -p <PID>      # user must be <MAC_USER>, not root
```

Then the real test, the reason for this step:

1. `sudo fdesetup authrestart`
2. Do **not** log in at the screen.
3. From the app server: `curl http://<INFERENCE_HOST_IP>:<LMSTUDIO_PORT>/v1/models` → must answer.

| Check | Result |
| --- | --- |
| Installer: API up, chat test passes | ⬜ open |
| llmster runs as `<MAC_USER>` | ⬜ open |
| `authrestart`, no login: API answers from the app server | ⬜ open |
| Power cut path: SSH unlock, no login: API answers | ⬜ open |

## Manage

```sh
# restart
sudo launchctl kickstart -k system/com.yoster.llmster
# stop
sudo launchctl bootout system/com.yoster.llmster
# back to the LaunchAgent
sudo launchctl bootout system/com.yoster.llmster
sudo rm /Library/LaunchDaemons/com.yoster.llmster.plist
mv ~/Library/Application\ Support/yoster-inference/llmster-daemon/com.yoster.llmster.agent.plist.disabled ~/Library/LaunchAgents/com.yoster.llmster.plist
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.yoster.llmster.plist
```

The commands from step 02 that use `gui/$(id -u)/com.yoster.llmster` now become `sudo launchctl … system/com.yoster.llmster`.
