import AppKit
@main struct Test {
 static func main() {
 _ = NSApplication.shared
 let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[.command,.shift],timestamp:0,windowNumber:0,context:nil,characters:"K",charactersIgnoringModifiers:"k",isARepeat:false,keyCode:40)!
 let hotkey=Shortcut.from(event)!
 assert(hotkey.label == "⇧⌘K")
 let name="test."+UUID().uuidString
 let prefs=UserDefaults(suiteName:name)!
 defer {prefs.removePersistentDomain(forName:name)}
 assert(Shortcut.selected(prefs) == .codex)
 prefs.set(true,forKey:"customAction")
 assert(Shortcut.selected(prefs) == nil)
 prefs.set(try! JSONEncoder().encode(hotkey),forKey:"combo")
 assert(Shortcut.selected(prefs)==hotkey)
 print("Shortcut tests passed")
 }
}
