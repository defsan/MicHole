# MicHole

Native Swift menu bar app for macOS. Green means the default input is unmuted, red means muted, and orange means hardware mute is unavailable. Click the icon to toggle manually, see the current device, manage login startup or quit. Quitting leaves mute unchanged.

MicHole plays a confirmation sound after verifying each change. Pebble is the default. Open Settings → Sound from the menu bar to preview all 11 pairs. Click a name to save it immediately. Pair plays mute then unmute, while Mute and Unmute preview each side independently. These previews never change input state. The volume slider applies to previews and live confirmations. Voice says “Off” for mute and “On” for unmute. Settings → General controls login startup.

To build the standalone audition page, run `mkdir -p work && python3 playground.py work/MicHole.html` and open the result in a browser. Pair plays mute then unmute. Preview volume affects only the browser. “Use in MicHole” opens the app for confirmation through the michole://sound/ URL scheme. The app saves the selected pair locally. The 20 nonverbal WAVs in Cues were designed from a Sound-generated pop using pitch shifts, resonances, noise layers and envelopes. The two Voice clips were trimmed from a Sound-generated spoken take. This works for both the menu and stem. Turn off “Play Mute and Unmute Sounds” in the menu for silent confirmations. The preference persists across launches. macOS may still play its own rejection sound.

During dictation, press the AirPods stem using the gesture assigned to Mute & Unmute. When macOS rejects the gesture, MicHole toggles the default device’s Core Audio input mute and reads back the result. The Apple error banner or rejection sound can still occur. Successful native gestures stay with the calling app. Outside microphone use a squeeze may control media instead.

All clients using the selected microphone are affected. Switching devices does not transfer mute. Check the new device before speaking. The icon indicates mute state, independent of recording activity.

## AirPods double press (experimental)

In Settings → General, enable AirPods double press. Grant MicHole Accessibility access in macOS when prompted. The Codex Voice preset opens the most recent non-archived desktop conversation (including text chats) and clicks the visible “Start voice chat” button after checking the focused title twice. It skips “New voice chat” and cancels if the current composer is busy or unavailable. The Sound tab lets you preview and enable the optional spoken “Ready” cue. It plays once when the Codex double-press listener starts, subject to confirmation volume and mute settings. It reads only the ID and name from the local Codex thread index in read-only mode. Missing metadata, a changed database schema or a title mismatch can prevent startup. Duplicate chat titles cannot be distinguished by the focus check. To use another action, select Custom shortcut and record a modifier with a key or a function key. Choose Current app for a normal system keystroke, or choose an installed application to activate and target. Escape cancels recording. A shortcut can run immediately, so choose one you are comfortable triggering by accident.

MicHole checks for connected devices with “AirPods” in their name. They need not be the default input or output. While audio is idle, a looping silent player requests macOS media controls. It may replace another app in Now Playing and affect media keys. The shortcut requires both a Bluetooth Next Track event matching a connected AirPods device and a matching player command within 1.2 seconds. The receiver pauses during microphone use and other audio playback. Another player can take control, so normal media actions may still occur. During a call a double press may hang up or trigger Siri. With the Codex preset, MicHole also listens for the AirPods hangup signal, checks for microphone input from Codex and presses its English Stop voice chat button via Accessibility. It cannot prevent the native call or Siri action. The end action never sends a toggle shortcut. After rebuilding, macOS may require fresh Accessibility approval and a relaunch.

## Accessibility setup

Open Settings → General → Set Up Accessibility. The floating guide opens the Accessibility list and lets you drag the installed app into it. Turn on MicHole yourself. If an older build is already on but shortcuts remain blocked, remove its row first. While the guide is open, a short-lived instance of the installed executable checks permission without requesting access. If the fresh check succeeds before the main process notices, choose Restart MicHole to return to General. This also works manually from General. No permissions are reset automatically.

## Devices

Settings → Devices controls the Mac’s default input and playback output independently. Choosing an item switches immediately. Enable “Keep this device selected” to restore it when another device takes over or when it reconnects. The preference follows the Core Audio device UID across launches. To replace a preference, pick another device in MicHole. To follow macOS again, disable the switch. Quitting stops enforcement.

While a device is missing, macOS handles fallback. Mute is device-specific and the new input may be live. Apps pinned to their own device and the separate system alert output may follow different routes. MicHole does not pair or reconnect Bluetooth devices.

## Implementation

MicHole does not record audio or transmit telemetry. Device preferences and the optional key combination stay in macOS preferences. Shortcut recording listens locally while the recorder is active. Status changes can appear in macOS diagnostics. It runs a filtered live macOS log stream, pairing audioaccessoryd’s AAMuteStateChanged event with a failed toggleInputMute within one second. These diagnostic messages are undocumented and may change after a macOS update. Other accessories sending the same events may trigger it. Tested on macOS 26.5.2 with AirPods Pro. The menu toggle works independently of the listener.

## Build and test

Use Swift command line tools. Run ./install.sh to build, ad-hoc sign, install in ~/Applications and launch. Pass --enable-login to register startup. Rebuilding can require reapproval under System Settings > General > Login Items & Extensions.

    mkdir -p work
    swiftc Input.swift Press.swift Routing.swift Tests.swift -o work/test
    work/test
    swiftc Hotkey.swift ShortcutTests.swift -o work/shortcut-test
    work/shortcut-test
    swiftc Input.swift Routing.swift CallControl.swift Recent.swift RecentTests.swift -o work/recent-test
    work/recent-test

With idle, unmuted AirPods as the default input, work/test --device briefly mutes, restores and prints the final state. For an end-to-end test, dictate a phrase, press once, wait for red, speak a second phrase, press again and wait for green. Verify the middle phrase is missing from the transcript.

To remove, unmute, disable Start at Login, quit and move ~/Applications/MicHole.app to the Trash.
