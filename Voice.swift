import AppKit
import MediaPlayer
import AVFoundation
import CoreAudio

final class GestureAction: ObservableObject {
    @Published var status = "Checking AirPods…"
    @Published var permitted = CGPreflightPostEventAccess()
    private var player: AVAudioPlayer?
    private var target: Any?
    private var match = DoublePress()
    private var airpods: [String] = []
    private var resumeAt = 0.0
    private var pending = false
    private var enabled: Bool { UserDefaults.standard.bool(forKey: "doublePressVoice") }
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    private func display(_ text:String) { if status != text {status=text; NSLog("Double press status: %@",text); if CommandLine.arguments.contains("--diagnose") { FileHandle.standardOutput.write(Data((text + "\n").utf8)) }} }
    func requestAccess() {
        if !CGRequestPostEventAccess() {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
        }
    }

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
            display(activity.mic ? "Paused while the microphone is active" : "Paused while another app plays audio")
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
    }

    func stop() {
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
        NSWorkspace.shared.openApplication(at:url,configuration:config) { [weak self] app,_ in
            DispatchQueue.main.async {
                guard let self, let app else {self?.complete("Couldn’t open app");return}
                self.sendWhenReady(app,deadline:self.now+5,shortcut:shortcut,id:id)
            }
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
    private func sendWhenReady(_ app:NSRunningApplication,deadline:Double,shortcut:Shortcut,id:String) {
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25) { [weak self] in
            guard let self else {return}
            guard self.enabled, self.now < deadline, !app.isTerminated, (id.isEmpty || app.bundleIdentifier == id),
                  self.destination == id, Shortcut.selected() == shortcut,
                  !Self.activity().mic, CGPreflightPostEventAccess() else {self.complete("Shortcut cancelled");return}
            guard app.isActive,app.isFinishedLaunching else {self.sendWhenReady(app,deadline:deadline,shortcut:shortcut,id:id);return}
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
