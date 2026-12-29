import AppKit
import MediaPlayer
import AVFoundation
import CoreAudio

final class GestureAction: ObservableObject {
    @Published var status = "Checking AirPods…"
    @Published var permitted = CGPreflightPostEventAccess()
    private var player: AVAudioPlayer?
    private var readyCue: AVAudioPlayer?
    private func announceReady() {
        let prefs = UserDefaults.standard
        guard codexPreset, !prefs.bool(forKey:"silent"), prefs.bool(forKey:"sayReady"),
              let url = Bundle.main.url(forResource:"Ready",withExtension:"wav"),
              let cue = try? AVAudioPlayer(contentsOf:url) else { return }
        cue.volume = prefs.float(forKey:"volume")
        readyCue = cue
        cue.play()
    }
    private var target: Any?
    private var match = DoublePress()
    private var hangup = Hangup()
    private var codexPreset: Bool {
        enabled && !UserDefaults.standard.bool(forKey:"customAction")
    }

    @Published private(set) var lastHangup = ""
    private var lastInput = -Double.infinity
    private var siriUntil = 0.0
    private var attempt: StopAttempt?
    private var clickedStop = false

    func siriChanged(_ active: Bool) { siriUntil = now + (active ? 10 : 0.3) }

    func endCall(_ message: String) {
        guard codexPreset, !pending, hangup.accept(message,devices:airpods,at:now) else {return}
        guard AXIsProcessTrusted() else { lastHangup = "Hangup needs Accessibility access"; return }
        guard CallControl.codexInput() || now-lastInput < 2 else {
            lastHangup = "Hangup ignored · No recent Codex microphone activity"
            return
        }
        pending=true
        stop()
        lastHangup = ""
        clickedStop = false
        attempt = StopAttempt(at:now)
        display("Checking for active Codex voice…")
        scheduleCheck()
    }

    private func finishHangup(_ result: String) {
        attempt = nil
        lastHangup = result
        complete(result)
    }

    private func scheduleCheck() {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.4) { [weak self] in
            guard let self, let attempt = self.attempt else {return}
            if self.now < self.siriUntil || self.now-attempt.started >= 14 {
                self.checkStop(nil)
                return
            }
            DispatchQueue.global(qos:.userInitiated).async {
                let button = CallControl.stopButton()
                DispatchQueue.main.async { self.checkStop(button) }
            }
        }
    }

    private func checkStop(_ button: AXUIElement?) {
        guard codexPreset, AXIsProcessTrusted() else { finishHangup("Hangup cancelled · Check settings"); return }
        let siri = now < siriUntil
        let input = CallControl.inputState()
        let valid = button.map(CallControl.isStopButton) ?? false
        let app = NSRunningApplication.runningApplications(withBundleIdentifier:"com.openai.codex").first
        if !siri, !clickedStop, input == true, let app, !app.isActive,
           let attempt, now-attempt.started < 14, attempt.presses == 0 {
            app.activate(options:[])
        }
        guard let decision = attempt?.decide(at:now,siri:siri,input:input,button:valid) else { return }
        switch decision {
        case .ended:
            finishHangup("Codex voice ended · Microphone released")
            return
        case .timeout:
            finishHangup("Couldn’t confirm hangup · Use Stop voice chat in Codex")
            return
        case .wait:
            display(siri ? "Waiting for Siri to close…" : "Checking whether Codex voice ended…")
        case .press:
            if !clickedStop, let button, let app {
                if CallControl.click(.stop,button:button,app:app) {
                    clickedStop = true
                    display("Clicked Stop voice chat · Verifying…")
                } else {
                    display("Waiting for a visible Codex Stop button…")
                }
            }
        }
        scheduleCheck()
    }
    private var airpods: [String] = []
    private var resumeAt = 0.0
    private var pending = false
    private var enabled: Bool { UserDefaults.standard.bool(forKey: "doublePressVoice") }
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private func display(_ text:String) { if status != text {status=text; NSLog("Double press status: %@",text); if CommandLine.arguments.contains("--diagnose") { FileHandle.standardOutput.write(Data((text + "\n").utf8)) }} }
    static func activity() -> (mic: Bool, playback: Bool) {
        var addr = Input.address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(Hardware.system,&addr,0,nil,&size) == 0, size > 0 else { return (true,true) }
        var ids = [UInt32](repeating:0,count:Int(size)/4)
        guard AudioObjectGetPropertyData(Hardware.system,&addr,0,nil,&size,&ids) == 0 else { return (true,true) }
        var output = false
        for id in ids {
            if Hardware.number(id,kAudioProcessPropertyIsRunningInput) != 0 { return (true,output) }
            if Hardware.number(id,kAudioProcessPropertyIsRunningOutput) != 0,
               Hardware.number(id,kAudioProcessPropertyPID) != UInt32(getpid()) { output = true }
        }
        return (false,output)
    }

    func update(_ devices: [Endpoint]) {
        airpods = devices.filter { $0.name.localizedCaseInsensitiveContains("AirPods") }.map(\.uid)
        guard enabled else { stop(); display("Double press is off"); return }
        guard Shortcut.selected() != nil else { stop(); display("Record a shortcut to enable listening"); return }
        let access = CGPreflightPostEventAccess()
        if permitted != access { permitted = access }
        guard access else { stop(); display("Allow MicHole in Accessibility to send a keyboard shortcut."); return }
        guard !airpods.isEmpty else { stop(); display("Waiting for AirPods"); return }
        if pending { return }
        let activity = Self.activity()
        if activity.mic || activity.playback {
            stop()
            resumeAt = now + 2
            if activity.mic && codexPreset && CallControl.codexInput() {
                lastInput = now
                display("Codex microphone active · Double press to end voice chat")
            } else {
                display(activity.mic ? "Paused while the microphone is active" : "Paused while another app plays audio")
            }
            return
        }
        guard now >= resumeAt else {return}
        if player?.isPlaying == true { return }
        stop()
        guard let url=Bundle.main.url(forResource:"Silence",withExtension:"wav"),
              let p=try? AVAudioPlayer(contentsOf:url) else { display("Silent player unavailable");return }
        p.numberOfLoops = -1
        let command=MPRemoteCommandCenter.shared().nextTrackCommand
        command.isEnabled=true
        target=command.addTarget { [weak self] _ in
            DispatchQueue.main.async { self?.receive(nil) }
            return .success
        }
        player=p
        MPNowPlayingInfoCenter.default().nowPlayingInfo=[MPMediaItemPropertyTitle:"MicHole · AirPods double press"]
        MPNowPlayingInfoCenter.default().playbackState = .playing
        guard p.play() else {stop();resumeAt=now+8;display("Couldn’t start the silent player");return}
        display("Listening for an AirPods double press")
        announceReady()
    }

    func stop() {
        readyCue?.stop()
        readyCue = nil
        match = DoublePress()
        if let target { MPRemoteCommandCenter.shared().nextTrackCommand.removeTarget(target) }
        target=nil
        if player != nil {
            player?.stop()
            player=nil
            MPNowPlayingInfoCenter.default().playbackState = .stopped
            MPNowPlayingInfoCenter.default().nowPlayingInfo=nil
        }
    }

    func receive(_ message:String?) {
        guard enabled, player?.isPlaying == true, !pending,
              match.receive(message,devices:airpods,at:now) else {return}
        guard !Self.activity().mic, CGPreflightPostEventAccess() else {return}
        stop()
        pending=true
        guard let shortcut=Shortcut.selected() else {complete("No shortcut selected");return}
        let id = destination
        if id.isEmpty {
            guard let app=NSWorkspace.shared.frontmostApplication else {complete("No current app");return}
            sendWhenReady(app,deadline:now+1,shortcut:shortcut,id:id)
            return
        }
        display("Opening app…")
        guard let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) else {
            complete("App isn’t installed");return
        }
        let config=NSWorkspace.OpenConfiguration()
        config.activates=true
        let recent = codexPreset ? Recent.latest() : nil
        if codexPreset && recent == nil { complete("Couldn’t identify the latest Codex chat"); return }
        let ready: (NSRunningApplication?, Error?) -> Void = { [weak self] app,_ in
            DispatchQueue.main.async {
                guard let self, let app else {self?.complete("Couldn’t open app");return}
                self.sendWhenReady(app,deadline:self.now+8,shortcut:shortcut,id:id,recent:recent)
            }
        }
        if let recent {
            display("Opening the latest Codex chat…")
            NSWorkspace.shared.open([recent.url],withApplicationAt:url,configuration:config,completionHandler:ready)
        } else {
            NSWorkspace.shared.openApplication(at:url,configuration:config,completionHandler:ready)
        }
    }

    private var destination: String {
        let prefs=UserDefaults.standard
        return prefs.bool(forKey:"customAction") ? (prefs.string(forKey:"targetID") ?? "") : "com.openai.codex"
    }

    private func complete(_ result:String) {
        pending=false
        resumeAt=now+5
        display(result)
    }
    private func sendWhenReady(_ app:NSRunningApplication,deadline:Double,shortcut:Shortcut,id:String,recent:Recent? = nil,matched:Bool = false) {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25) { [weak self] in
            guard let self else {return}
            guard self.enabled, self.now < deadline, !app.isTerminated, (id.isEmpty || app.bundleIdentifier == id),
                  self.destination == id, Shortcut.selected() == shortcut,
                  !Self.activity().mic, CGPreflightPostEventAccess() else {self.complete(recent == nil ? "Shortcut cancelled" : "Couldn’t start voice in the latest chat");return}
            guard (recent != nil) == self.codexPreset else { self.complete("Shortcut cancelled"); return }
            let ready = app.isActive && app.isFinishedLaunching && (recent?.isFocused(in:app) ?? true)
            guard ready, recent == nil || matched else {
                self.sendWhenReady(app,deadline:deadline,shortcut:shortcut,id:id,recent:recent,matched:ready)
                return
            }
            guard !Self.activity().mic, app.isActive else { self.complete("Shortcut cancelled"); return }
            if let recent {
                // The app-wide voice shortcut can always create a separate chat.
                // Only the existing conversation's composer can start this action.
                guard let button = recent.startButton(in:app),
                      CallControl.visibleCenter(button,action:.start) != nil else {
                    self.display("Waiting for Start voice chat in the latest conversation…")
                    self.sendWhenReady(app,deadline:deadline,shortcut:shortcut,id:id,recent:recent,matched:true)
                    return
                }
                let activity = Self.activity()
                guard !activity.mic, !activity.playback, self.now < deadline,
                      recent.isFocused(in:app),
                      CallControl.click(.start,button:button,app:app) else {
                    self.complete("Couldn’t verify Start voice chat in the latest conversation")
                    return
                }
                self.complete("Requested voice in the latest conversation")
                return
            }
            for down in [true,false] {
                guard let e=CGEvent(keyboardEventSource:nil,virtualKey:shortcut.code,keyDown:down) else {break}
                e.flags=CGEventFlags(rawValue:UInt64(shortcut.modifiers))
                if id.isEmpty { e.post(tap:.cghidEventTap) }
                else { e.postToPid(app.processIdentifier) }
            }
            self.complete("Shortcut sent")
        }
    }
}
