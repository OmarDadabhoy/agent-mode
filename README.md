# Agent Mode

A one-click menu bar switch that keeps a Mac awake, even with the lid closed, so agents keep running.

| Icon | Mode | Same as |
|---|---|---|
| Bolt | On: never sleeps | `sudo pmset -a disablesleep 1` |
| Moon | Off: sleeps normally | `sudo pmset -a disablesleep 0` |

Click the icon to switch. Right-click it for Open at Login and Quit. Quitting leaves the mode as it is.

## Install

Needs macOS 14 or later and Xcode or its command line tools.

```sh
./build.sh
```

The first click asks for your password once. It adds `/etc/sudoers.d/agent-mode`, which lets your user run those two commands, and nothing else, without a password.

## Test

```sh
xcrun swiftc -o /tmp/agent-mode-test test.swift && /tmp/agent-mode-test
```

This clicks the real icon and turns the mode off and on for a few seconds, so run it with the lid open. Your terminal needs Accessibility permission.

## Uninstall

Click to the moon, then right-click the icon, untick Open at Login and quit. Then:

```sh
sudo rm /etc/sudoers.d/agent-mode
rm -r "/Applications/Agent Mode.app"
```
