import AppKit
import CoreAudio
import SwiftUI
import ServiceManagement

func loadCue(_ name: String) -> NSSound? {
    Bundle.main.url(forResource: name, withExtension: "wav").flatMap {
        NSSound(contentsOf: $0, byReference: false)
    }
}

final class MicHole: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    let menu = NSMenu()
    let device = NSMenuItem()
    let state = NSMenuItem()
    let listener = NSMenuItem()
    let last = NSMenuItem()
    let toggle = NSMenuItem(title: "Mute", action: #selector(change), keyEquivalent: "m")
    let sounds = NSMenuItem(title: "Play Mute and Unmute Sounds", action: #selector(toggleSounds), keyEquivalent: "")
    let pairs = soundPairs.map { $0.0 }
    let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
    let preview = Preview()
    let voice = GestureAction()
    let voiceStatus = NSMenuItem()
    let inputRoute = Route(.input)
    let outputRoute = Route(.output)
    var window: NSWindow?
    @objc func showSettings() {
        if window == nil {
            let view = PreferencesView(preview: preview, voice: voice, input: inputRoute, output: outputRoute, startup: { [weak self] in self?.startup() }, tab: CommandLine.arguments.contains("--general") ? 1 : (CommandLine.arguments.contains("--devices") ? 2 : 0))
            let panel = NSWindow(contentViewController: NSHostingController(rootView: view))
            panel.title = "MicHole Settings"
            panel.styleMask = [.titled, .closable, .resizable, .miniaturizable]
            panel.isReleasedWhenClosed = false
            panel.level = .floating
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel.setContentSize(NSSize(width: 650, height: min(660, (NSScreen.main?.visibleFrame.height ?? 800) - 70)))
            panel.center()
            window = panel
            NotificationCenter.default.addObserver(self, selector: #selector(endPreview), name: NSWindow.willCloseNotification, object: panel)
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
    @objc func endPreview() { preview.stop() }
    let selected = NSMenuItem()
    var cue: NSSound?
    var pair: String { UserDefaults.standard.string(forKey: "pair") ?? "Pebble" }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, url.scheme == "michole", url.host == "sound",
              let pair = pairs.first(where: { $0 == url.lastPathComponent }) else { return }
        let alert = NSAlert()
        alert.window.level = .modalPanel
        alert.messageText = "Use “\(pair)” for mute and unmute?"
        alert.informativeText = "This changes MicHole’s confirmation sounds. Your microphone stays as it is."
        alert.addButton(withTitle: "Use \(pair)")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        UserDefaults.standard.set(pair, forKey: "pair")
        selected.title = "Sound pair · " + pair
    }
    let login = NSMenuItem(title: "Start at Login", action: #selector(startup), keyEquivalent: "")
    var process: Process?
    var press = Press()
    var buffer = Data()
    var previous = ""
    var busy = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["volume": 1.0])
        UserDefaults.standard.register(defaults: ["doublePressVoice":false,"sayReady":false])
        voiceStatus.isEnabled = false
        selected.isEnabled = false
        menu.autoenablesItems = false
        for row in [device, state, listener, last] { row.isEnabled = false }
        last.title = "No stem presses handled yet"
        for row in [device, state, .separator(), toggle, sounds, selected, voiceStatus, settings, .separator(), listener, last, .separator(), login] {
            row.target = self
            menu.addItem(row)
        }
        menu.addItem(withTitle: "Quit MicHole", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        if CommandLine.arguments.contains("--enable-login"), [.notRegistered, .notFound].contains(SMAppService.mainApp.status) {
            do { try SMAppService.mainApp.register() }
            catch { last.title = error.localizedDescription }
        }
        var listAddress = Input.address(kAudioHardwarePropertyDevices)
        AudioObjectAddPropertyListenerBlock(Hardware.system, &listAddress, .main) { [weak self] _,_ in
            self?.inputRoute.invalidate()
            self?.outputRoute.invalidate()
        }
        monitor()
        refresh()
        if CommandLine.arguments.contains("--settings") { showSettings() }
        let timer = Timer(timeInterval: 0.6, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)
    }

    func refresh() {
        if !busy {
            inputRoute.refresh()
            outputRoute.refresh()
            voice.update(outputRoute.devices)
            voiceStatus.title = voice.status
        }
        sounds.state = UserDefaults.standard.bool(forKey: "silent") ? .off : .on
        selected.title = "Sound pair · " + pair
        let input = Input.current
        let muted = input?.muted
        let name = input?.name ?? "No input device"
        device.title = name
        state.title = muted.map { $0 ? "Input muted" : "Input unmuted" } ?? "Mute unavailable"
        toggle.title = muted == true ? "Unmute Microphone" : "Mute Microphone"
        toggle.isEnabled = muted != nil && !busy
        let status = SMAppService.mainApp.status
        login.state = status == .enabled ? .on : .off
        login.title = status == .requiresApproval ? "Approve in Login Items…" : "Start at Login"
        item.button?.toolTip = "MicHole · \(name) · \(state.title) · \(listener.title)"
        guard previous != state.title else { return }
        previous = state.title
        let symbol = muted.map { $0 ? "mic.slash.fill" : "mic.fill" } ?? "mic.badge.xmark"
        let color: NSColor = muted.map { $0 ? .systemRed : .systemGreen } ?? .systemOrange
        let config = NSImage.SymbolConfiguration(paletteColors: [color])
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: state.title)?
            .withSymbolConfiguration(config)
        image?.isTemplate = false
        item.button?.image = image
    }

    @objc func toggleSounds() {
        sounds.state = sounds.state == .on ? .off : .on
        UserDefaults.standard.set(sounds.state == .off, forKey: "silent")
    }

    @objc func startup() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: break
            default: try service.register()
            }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { last.title = error.localizedDescription }
        refresh()
    }

    @objc func change() { flip("Menu") }
    func flip(_ source: String) {
        guard !busy, let input = Input.current, let muted = input.muted else {
            last.title = "\(source) · Mute unavailable"
            return
        }
        busy = true
        let status = input.write(!muted)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            self.busy = false
            let ok = status == 0 && Input.current?.id == input.id && input.muted == !muted
            self.last.title = source + " · " + (ok ? (muted ? "Unmuted" : "Muted") : "Change failed")
            if !ok {
                NSSound.beep()
            } else if !UserDefaults.standard.bool(forKey: "silent") {
                self.preview.stop()
                self.cue?.stop()
                self.cue = loadCue(self.pair + (muted ? "Unmute" : "Mute"))
                self.cue?.volume = Float(UserDefaults.standard.double(forKey: "volume"))
                if self.cue?.play() != true { self.last.title += " · Sound unavailable" }
            }
            self.refresh()
        }
    }

    func monitor() {
        let stream = Process()
        let pipe = Pipe()
        stream.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        stream.arguments = ["stream", "--style", "ndjson", "--predicate", "(" + Press.predicate + ") OR (" + DoublePress.predicate + ") OR (" + Hangup.predicate + ") OR (" + StopAttempt.predicate + ")"]
        stream.standardOutput = pipe
        stream.standardError = FileHandle.nullDevice
        listener.title = "Starting stem listener…"
        buffer.removeAll()
        press = Press()
        process = stream
        pipe.fileHandleForReading.readabilityHandler = { [weak self, weak stream] file in
            let bytes = file.availableData
            if bytes.isEmpty { file.readabilityHandler = nil; return }
            DispatchQueue.main.async {
                guard let self, let stream, self.process === stream else { return }
                self.consume(bytes)
            }
        }
        stream.terminationHandler = { [weak self] task in
            DispatchQueue.main.async {
                guard let self, self.process === task else { return }
                self.retry()
            }
        }
        do {
            try stream.run()
            listener.title = "Listening for rejected presses"
        } catch { retry() }
    }

    func retry() {
        listener.title = "Stem listener offline · Retrying"
        process = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { self.monitor() }
    }

    func consume(_ bytes: Data) {
        buffer.append(bytes)
        while let end = buffer.firstIndex(of: 10) {
            let line = buffer[..<end]
            buffer.removeSubrange(...end)
            guard let json = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let message = json["eventMessage"] as? String else { continue }
            if message.hasPrefix(StopAttempt.activated) { voice.siriChanged(true); continue }
            if message.hasPrefix(StopAttempt.deactivated) { voice.siriChanged(false); continue }
            if message.hasPrefix(Hangup.prefix) { voice.endCall(message); continue }
            if message.hasPrefix(DoublePress.prefix) { voice.receive(message); continue }
            if press.accept(message, at: ProcessInfo.processInfo.systemUptime, device: Input.current?.id) {
                flip("Stem")
            }
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        voice.stop()
        let child = process
        process = nil
        if child?.isRunning == true { child?.terminate() }
    }
}

if CommandLine.arguments.contains("--check-access") {
    exit(Int32(10 + AccessState.current().rawValue))
}
let app = NSApplication.shared
let delegate = MicHole()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
