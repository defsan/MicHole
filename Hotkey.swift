import SwiftUI
import UniformTypeIdentifiers

struct Shortcut: Equatable, Codable {
    var code: UInt16
    var modifiers: UInt
    var label: String
    static let codex = Shortcut(code:9, modifiers:NSEvent.ModifierFlags([.control,.shift]).rawValue, label:"⌃⇧V")
    static let mask: NSEvent.ModifierFlags = [.command,.control,.option,.shift]
    static func selected(_ prefs:UserDefaults = .standard) -> Shortcut? {
        if !prefs.bool(forKey:"customAction") { return .codex }
        guard let data=prefs.data(forKey:"combo"),let result=try? JSONDecoder().decode(Self.self,from:data),
              result.code < 128, result.modifiers & ~mask.rawValue == 0 else { return nil }
        return result
    }
    static func from(_ event:NSEvent) -> Shortcut? {
        let flags=event.modifierFlags.intersection(mask)
        let special:[UInt16:String]=[36:"Return",48:"Tab",49:"Space",51:"Delete",53:"Esc",123:"←",124:"→",125:"↓",126:"↑"]
        let fn:[UInt16]=[122,120,99,118,96,97,98,100,101,109,103,111,105,107,113,106,64,79,80,90]
        let function=fn.firstIndex(of:event.keyCode).map{"F\($0+1)"}
        guard function != nil || !flags.intersection([.control,.option,.command]).isEmpty else {return nil}
        let key = special[event.keyCode] ?? function ?? event.characters(byApplyingModifiers: [])?.uppercased() ?? ""
        guard !key.isEmpty else { return nil }
        let symbols=[flags.contains(.control) ? "⌃":"",flags.contains(.option) ? "⌥":"",flags.contains(.shift) ? "⇧":"",flags.contains(.command) ? "⌘":""].joined()
        return Shortcut(code:event.keyCode,modifiers:flags.rawValue,label:symbols+key)
    }
}

struct ShortcutEditor: View {
    @AppStorage("customAction") var custom=false
    @AppStorage("combo") var combo=Data()
    @AppStorage("targetID") var target=""
    @State var monitor: Any?
    @State var hint=""
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Picker("Action",selection:$custom) {
                Text("Codex Voice").tag(false)
                Text("Custom shortcut").tag(true)
            }.pickerStyle(.segmented)
            if custom {
                HStack {
                    Text("Shortcut").frame(width:72,alignment:.leading)
                    Text((try? JSONDecoder().decode(Shortcut.self,from:combo))?.label ?? "None").font(.headline)
                    Spacer()
                    Button(monitor == nil ? "Record shortcut…" : "Cancel") {
                        if monitor != nil {cancel();return}
                        hint="Press a modifier with a key, or a function key. Escape cancels."
                        monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown) { event in
                            guard !event.isARepeat else {return nil}
                            if event.keyCode == 53 && event.modifierFlags.intersection(Shortcut.mask).isEmpty { cancel();return nil }
                            guard let value=Shortcut.from(event),let data=try? JSONEncoder().encode(value) else {NSSound.beep();return nil}
                            combo=data
                            cancel()
                            return nil
                        }
                    }
                }
                if !hint.isEmpty {Text(hint).font(.callout)}
                HStack {
                    Text("Send to").frame(width:72,alignment:.leading)
                    Text(target.isEmpty ? "Current app" : NSWorkspace.shared.urlForApplication(withBundleIdentifier:target)?.deletingPathExtension().lastPathComponent ?? target).lineLimit(1)
                    Spacer()
                    if !target.isEmpty { Button("Current app") {target=""} }
                    Button("Choose app…") {
                        cancel()
                        let panel=NSOpenPanel()
                        panel.allowedContentTypes=[.applicationBundle]
                        panel.directoryURL=URL(fileURLWithPath:"/Applications")
                        panel.allowsMultipleSelection=false
                        if panel.runModal() == .OK, let url=panel.url,let id=Bundle(url:url)?.bundleIdentifier {target=id}
                    }
                }
            } else { Text("Double-press to start voice in the most recent Codex chat, including text chats. Double-press again to end the active chat.").foregroundStyle(.secondary) }
        }.padding(14).background(RoundedRectangle(cornerRadius:12).fill(Color.secondary.opacity(0.08)))
        .onChange(of:custom){cancel()}.onDisappear{cancel()}
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didResignKeyNotification)){_ in cancel()}
    }
    func cancel() {
        if let monitor {NSEvent.removeMonitor(monitor)}
        monitor=nil
        hint=""
    }
}
