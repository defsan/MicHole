# MicHole

Use your AirPods to mute your Mac’s microphone or start an AI agent session. MicHole lives in the macOS menu bar and supports Codex Voice and custom keyboard shortcuts.

## Mute and unmute

Press the stem once during a call or dictation. If macOS rejects the mute gesture, MicHole toggles the default microphone for **all apps using that input**. If you changed your AirPods controls, use the gesture assigned to Mute & Unmute.

| <img src="docs/images/unmuted.png" width="32" alt="Green microphone"> | <img src="docs/images/muted.png" width="32" alt="Red crossed-out microphone"> | <img src="docs/images/unavailable.png" width="32" alt="Orange microphone with an X"> |
| :---: | :---: | :---: |
| Unmuted | Muted | Hardware mute unavailable |

Click the menu bar icon for manual mute controls, device preferences, and optional “On” and “Off” sounds.

## Double-press to start a session

In **Settings → General**, enable **AirPods double press** and grant MicHole Accessibility access.

**Codex Voice** starts voice in your most recent Codex conversation, including a text chat. Double-press again to end the call.

<img src="docs/images/codex.png" width="540" alt="MicHole settings with Codex Voice selected">

**Custom shortcut** sends a hotkey to the current app or one you choose. Record your AI app’s new-session shortcut to launch a fresh session from your AirPods.

<img src="docs/images/shortcut.png" width="540" alt="Custom shortcut example with Shift-Command-N sent to the current app">

Double press is experimental. MicHole uses a silent player while audio is idle. Other media apps, Siri, or native call controls can take priority.

## Install from source

Install Xcode Command Line Tools first, then run these commands in Terminal.

```sh
git clone https://github.com/defsan/MicHole.git
cd MicHole
./install.sh
```

The installer launches MicHole from `~/Applications`. Rebuilding may require fresh Accessibility approval.

MicHole doesn’t record audio or send telemetry. The Codex preset reads the latest chat’s ID and name from the local Codex index.
