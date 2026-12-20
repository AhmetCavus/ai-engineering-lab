# 04 — Server hygiene: power, GPU memory, updates, FileVault

**Date:** 15 December 2026
**Result:** ✅ Never sleeps, restarts after power loss, 56 GiB GPU limit at every boot, macOS updates installed manually, FileVault stays on with remote unlock over SSH.

## Goal

A desktop Mac is tuned for a person sitting in front of it. A server must stay reachable with nobody there, and come back on its own (or with as little help as possible) after a restart.

## Starting point

```bash
pmset -g custom
pmset -g assertions
sysctl iogpu.wired_limit_mb
defaults read /Library/Preferences/com.apple.SoftwareUpdate
fdesetup status
```

| Setting | Found | Problem |
| --- | --- | --- |
| `sleep` | `1` (minute) | The API disappears one minute after the last user activity. It only stayed up because another process held a sleep assertion (`caffeinate`). |
| `autorestart` | `0` | After a power cut, the Mac stays off. |
| `iogpu.wired_limit_mb` | `0` (default, ~52 GiB usable by the GPU) | Fine, but leaves headroom unused. |
| `AutomaticallyInstallMacOSUpdates` | `1` | An overnight update restart can leave the Mac waiting at the FileVault screen. |
| FileVault | on | After any unplanned restart, nothing runs until the disk is unlocked. |
| Remote Login (SSH) | off | No way to unlock remotely. |

> **Testing trap:** sleep problems don't show up while you're working on the machine. Check `pmset -g assertions`: a tool that keeps the Mac awake hides the real setting.

## Decisions

| Decision | Reason |
| --- | --- |
| **Keep FileVault on.** | Turning it off would make unattended restarts trivial, but anyone with physical access to the Mac or its SSD could read everything, including tokens and keys on it. |
| **Enable Remote Login (SSH) for remote unlock.** | On Apple silicon with macOS 26 or later, a FileVault-locked Mac can be unlocked over SSH after a restart. This covers the power-cut case without walking to the machine. |
| **Install macOS updates manually.** | Updates normally use an authenticated restart that unlocks FileVault once, but there are reports of it failing and ending at the unlock screen. Security responses and data files still install automatically. |
| **GPU limit 56 GiB.** | 8 GB stay for macOS, llmster and the rest. Larger models fit, without starving the OS. |

## Install

One script, run once with `sudo` → [config/server-hygiene/install-server-hygiene.sh](../config/server-hygiene/install-server-hygiene.sh)

```bash
sudo sh install-server-hygiene.sh
```

### 1. Power

```bash
pmset -a sleep 0 disksleep 0 autorestart 1 womp 1
```

| Key | Value | Meaning |
| --- | --- | --- |
| `sleep` | `0` | never sleep |
| `disksleep` | `0` | never spin down the disk (no effect on an SSD, set for clarity) |
| `autorestart` | `1` | power on again after a power failure |
| `womp` | `1` | wake on network access (fallback) |
| `displaysleep` | `10` (unchanged) | the screen may turn off; it doesn't affect the server |

### 2. GPU memory limit at every boot

`sysctl iogpu.wired_limit_mb` resets on reboot. A LaunchDaemon sets it at every boot → [config/server-hygiene/com.yoster.gpu-limit.plist](../config/server-hygiene/com.yoster.gpu-limit.plist)

```xml
<key>ProgramArguments</key>
<array>
  <string>/usr/sbin/sysctl</string>
  <string>-w</string>
  <string>iogpu.wired_limit_mb=57344</string>
</array>
<key>RunAtLoad</key>
<true/>
```

It calls `sysctl` directly, without a script, so there's no user-editable file that root would execute.

### 3. macOS updates

```bash
defaults write /Library/Preferences/com.apple.SoftwareUpdate AutomaticallyInstallMacOSUpdates -bool false
```

Updates are still **downloaded** automatically. Install them at a time you choose, then restart with `sudo fdesetup authrestart` (below).

### 4. Remote Login (manual, System Settings)

System Settings → General → Sharing → **Remote Login** on, "Allow access for": **only the admin user**.

- SSH is open to the whole LAN. The `pf` rules from [step 03](03-firewall-allow-only-app-server.md) only cover the API port.
- Before the disk is unlocked, SSH accepts **only a password**, no keys. The account password is the only protection on that path: make it strong.

## Result

```
== 1. Power
 displaysleep         10
 womp                 1
 sleep                0
 autorestart          1
 disksleep            0
== 2. GPU memory limit
iogpu.wired_limit_mb: 57344
== 3. macOS updates
    AutomaticDownload = 1;
    AutomaticallyInstallMacOSUpdates = 0;
    ConfigDataInstall = 1;
    CriticalUpdateInstall = 1;
== 4. FileVault: authenticated restart supported?
true
```

## Restart playbook

| Situation | What to do | API back without help? |
| --- | --- | --- |
| Planned restart (updates, maintenance) | `sudo fdesetup authrestart` | ⚠️ unlocks the disk, but may stop at the login window. The LaunchAgent from step 02 then doesn't start. Fixed by [step 07](07-start-at-boot-without-login.md), not yet reboot-tested. |
| Power cut | Mac powers on (`autorestart`), waits at the FileVault screen. From another machine in the LAN: `ssh <MAC_USER>@<INFERENCE_HOST_IP>`, enter the password. The connection drops briefly while the disk unlocks. | ⚠️ after the SSH unlock; without a desktop login only with [step 07](07-start-at-boot-without-login.md) |
| Normal restart from the Apple menu | same as a power cut | ⚠️ after the SSH unlock |

## Still open

- **Reboot test** with SSH unlock, checked from the app server and from a blocked device → milestone 1.

## Sources

- [Apple Platform Security: FileVault unlock over SSH (macOS 26+)](https://support.apple.com/en-sg/guide/security-pdf/sec8447f5049/web)
- [Jeff Geerling: You can finally manage Macs with FileVault remotely in Tahoe](https://www.jeffgeerling.com/blog/2025/you-can-finally-manage-macs-filevault-remotely-tahoe/)
- [Eclectic Light: macOS 13.2.1, authenticated restart and fdesetup](https://eclecticlight.co/2023/02/20/macos-13-2-1-authenticated-restart-and-fdesetup/)
