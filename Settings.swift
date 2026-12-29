import SwiftUI
import ServiceManagement

let soundPairs = [
    ("Pebble","Hollow pop"), ("Velvet","Soft glide"), ("Crystal","Glass chime"),
    ("Latch","Switch click"), ("Drift","Air sweep"), ("Orbit","Three pulses"),
    ("Bamboo","Wood tap"), ("Spark","Digital trill"), ("Ripple","Water drop"),
    ("Felt","Low thump"), ("Voice","“Off” and “On”")
]

final class Preview: ObservableObject {
    @Published var active = ""
    var sound: NSSound?
    var token = UUID()
    func stop() {
        token = UUID()
        sound?.stop()
        active = ""
    }
    func play(_ name: String, _ side: String, both: Bool = false) {
        stop()
        let key = token
        guard let clip = loadCue(name + side) else { NSSound.beep(); return }
        sound = clip
        clip.volume = Float(UserDefaults.standard.double(forKey: "volume"))
        guard clip.play() else { NSSound.beep(); return }
        active = name + side
        DispatchQueue.main.asyncAfter(deadline: .now() + clip.duration + (both ? 0.32 : 0)) { [weak self] in
            guard let self, key == self.token else { return }
            self.active = ""
            if both { self.play(name, "Unmute") }
        }
    }
}

struct PreferencesView: View {
    @AppStorage("pair") var selection = "Pebble"
    @AppStorage("sayReady") var sayReady = false
    @AppStorage("silent") var silent = false
    @AppStorage("volume") var volume = 1.0
    @ObservedObject var preview: Preview
    @ObservedObject var voice: GestureAction
    @StateObject private var access = AccessGuide()
    @AppStorage("doublePressVoice") var doublePressVoice = false
    let input: Route
    let output: Route
    let startup: () -> Void
    @State var tab = 0
    @State private var login = SMAppService.mainApp.status

    var body: some View {
        VStack(spacing: 15) {
            Picker("Settings", selection: $tab) {
                Label("Sound", systemImage: "speaker.wave.2").tag(0)
                Label("Devices", systemImage: "headphones").tag(2)
                Label("General", systemImage: "gearshape").tag(1)
            }.labelsHidden().pickerStyle(.segmented).frame(width: 360)
            if tab == 0 {
                HStack {
                    Toggle("Confirmation sounds", isOn: Binding(get: { !silent }, set: { silent = !$0 })).toggleStyle(.switch)
                    Spacer()
                    Image(systemName: "speaker.wave.2")
                    Slider(value: $volume, in: 0.05...1).frame(width: 120).accessibilityLabel("Cue volume")
                    Text("\(Int((volume*100).rounded()))%").monospacedDigit().frame(width: 42)
                }
                HStack {
                    Toggle("Say “Ready” when listening for a Codex double press", isOn: $sayReady).disabled(silent)
                    Spacer()
                    Button("Preview") { preview.play("Ready","") }
                }
                HStack {
                    Text("Choose a name to save it. Play previews without changing your mic.").foregroundStyle(.secondary)
                    Spacer()
                }
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(soundPairs.indices, id: \.self) { index in
                            row(soundPairs[index].0, soundPairs[index].1)
                        }
                    }
                }
                HStack {
                    Text("Selected · " + selection).fontWeight(.medium)
                    Spacer()
                    Text("Pair plays mute, then unmute.").foregroundStyle(.secondary)
                }
            } else if tab == 2 {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Mac audio devices").font(.title2.bold())
                        Text("Choose a device to switch the Mac’s default immediately. Turn on the switch to keep it selected while connected.")
                        RouteCard(route: input)
                        RouteCard(route: output)
                        Text("If a preferred device disconnects, macOS chooses a fallback. MicHole switches back when it reconnects. Choosing another device here moves the preference.").foregroundStyle(.secondary)
                        Label("Mute is specific to each microphone. Check it after switching.", systemImage: "mic.badge.xmark")
                    }.padding(3)
                }
            } else {
                ScrollView { VStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 60,height: 60)
                    Text("MicHole").font(.title.bold())
                    Text("AirPods controls for the default microphone").foregroundStyle(.secondary)
                    Divider()
                    Toggle("Enable AirPods double press", isOn: $doublePressVoice).toggleStyle(.switch)
                    if doublePressVoice { ShortcutEditor() }
                    Text(voice.status).font(.callout).foregroundStyle(.secondary)
                    if doublePressVoice && !voice.lastHangup.isEmpty && voice.lastHangup != voice.status {
                        Text(voice.lastHangup).font(.caption).foregroundStyle(.secondary)
                    }
                    if doublePressVoice {
                        HStack {
                            if voice.permitted && AXIsProcessTrusted() {
                                Label("Accessibility enabled",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
                            } else {
                                Button("Set Up Accessibility…") { access.show() }.buttonStyle(.borderedProminent)
                            }
                            if !voice.permitted || !AXIsProcessTrusted() {
                                Button("Restart MicHole") { access.restart() }.disabled(access.restarting)
                            }
                        }
                        if !access.error.isEmpty { Text(access.error).foregroundStyle(.red) }
                    }
                    Text("When audio is idle, MicHole uses a silent player to receive Next Track. It can appear in Now Playing and take over media controls. Active playback may take priority. In calls macOS may also activate Siri or hang up.").font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).fixedSize(horizontal:false, vertical:true)
                    Divider()
                    Toggle("Start at login", isOn: Binding(get: { login == .enabled },set: { _ in
                        startup()
                        login = SMAppService.mainApp.status
                    })).toggleStyle(.switch)
                    if login == .requiresApproval {
                        Button("Approve in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }.padding(4) }.onAppear {
                    login = SMAppService.mainApp.status
                    if CommandLine.arguments.contains("--setup-access") && doublePressVoice && !voice.permitted {
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.5) {
                            if !voice.permitted { access.show() }
                        }
                    }
                }
                Spacer()
            }
        }.padding(20).frame(minWidth: 600, minHeight: 380)
        .onChange(of: tab) { preview.stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in login = SMAppService.mainApp.status }
    }

    func row(_ name: String, _ detail: String) -> some View {
        HStack(spacing: 9) {
            Button {
                selection = name
            } label: {
                HStack {
                    Image(systemName: selection == name ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selection == name ? Color.accentColor : Color.secondary)
                    Text(name).fontWeight(.semibold).frame(width: 65, alignment: .leading)
                    Text(detail).foregroundStyle(.secondary)
                    Spacer()
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityValue(selection == name ? "Selected" : "")
            Button { preview.play(name,"Mute",both:true) } label: {
                Label("Pair", systemImage:"play.fill").frame(width:60)
            }.accessibilityLabel(name + " pair")
            ForEach(["Mute","Unmute"], id: \.self) { side in
                Button { preview.play(name,side) } label: {
                    Label(side, systemImage: side == "Mute" ? "mic.slash.fill" : "mic.fill")
                        .foregroundStyle(side == "Mute" ? Color.red : Color.green).frame(width: 79)
                }.accessibilityLabel(name + " " + side)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(preview.active == name + side ? Color.accentColor : .clear, lineWidth: 2))
            }
        }.padding(.horizontal,10).frame(height:40)
        .background(RoundedRectangle(cornerRadius: 8).fill(selection == name ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.055)))
    }
}

struct RouteCard: View {
    @ObservedObject var route: Route
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(route.direction.rawValue, systemImage: route.direction == .input ? "mic.fill" : "speaker.wave.2.fill")
                .font(.headline)
            Picker("Device", selection: Binding(get: { route.active?.uid ?? "" }, set: { route.choose($0) })) {
                if route.active == nil { Text("No active device").tag("") }
                ForEach(route.devices, id: \.uid) { device in
                    Text(device.name).tag(device.uid)
                }
            }.labelsHidden().accessibilityLabel(route.direction.rawValue + " device")
            Toggle(route.preferred == nil ? "Keep this device selected" : "Keep " + route.preferredName + " selected", isOn: Binding(get: { route.preferred != nil },
                set: { route.lock($0 ? route.active : nil) }))
                .toggleStyle(.switch)
                .disabled(route.active == nil && route.preferred == nil)
            Text(!route.message.isEmpty ? route.message : (route.preferred == nil ? "Follows macOS after you switch." : "Preferred device · " + route.preferredName))
                .foregroundStyle(.secondary).font(.callout)
        }.frame(maxWidth: .infinity,alignment: .leading).padding(18)
         .background(RoundedRectangle(cornerRadius: 12).fill(Color.secondary.opacity(0.08)))
    }
}
