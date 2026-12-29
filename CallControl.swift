import AppKit
import CoreAudio

enum CallControl {
    static func codexInput() -> Bool { inputState() == true }
    static func inputState() -> Bool? {
        var address = Input.address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(Hardware.system,&address,0,nil,&size)==0, size>0 else { return nil }
        var ids = [UInt32](repeating:0,count:Int(size)/4)
        guard AudioObjectGetPropertyData(Hardware.system,&address,0,nil,&size,&ids)==0 else { return nil }
        let roots=NSRunningApplication.runningApplications(withBundleIdentifier:"com.openai.codex").compactMap { $0.bundleURL?.path }
        var unknown = false
        for id in ids where Hardware.number(id,kAudioProcessPropertyIsRunningInput) == 1 {
            let pid=pid_t(bitPattern:Hardware.number(id,kAudioProcessPropertyPID))
            var buf = [CChar](repeating:0,count:4096)
            guard proc_pidpath(pid,&buf,UInt32(buf.count)) > 0 else { unknown = true; continue }
            let path=String(cString:buf)
            if roots.contains(where:{path.hasPrefix($0+"/Contents/")}) {return true}
        }
        return unknown ? nil : false
    }
    static func attribute(_ element: AXUIElement, _ key:String) -> CFTypeRef? {
        var value:CFTypeRef?
        guard AXUIElementCopyAttributeValue(element,key as CFString,&value) == .success else {return nil}
        return value
    }
    enum Action {
        case start, stop
        func matches(_ label:String) -> Bool {
            switch self {
            case .start: return label == "Start voice chat"
            case .stop: return ["Stop voice chat","End Voice Chat","End voice chat"].contains(label)
            }
        }
    }
    static func isStopButton(_ node: AXUIElement) -> Bool { isButton(node, .stop) }
    static func isButton(_ node: AXUIElement, _ action: Action) -> Bool {
        guard attribute(node,"AXRole") as? String == "AXButton",
              attribute(node,"AXEnabled") as? Bool == true else {return false}
        return ["AXTitle","AXDescription","AXHelp"].contains { key in
            guard let value=attribute(node,key) as? String else {return false}
            return action.matches(value)
        }
    }
    static func stopButton() -> AXUIElement? {
        guard AXIsProcessTrusted(), let app=NSRunningApplication.runningApplications(withBundleIdentifier:"com.openai.codex").first else {return nil}
        let root=AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.25)
        let stack=attribute(root,"AXWindows") as? [AXUIElement] ?? []
        return findButton(.stop, roots:stack)
    }
    static func findButton(_ action:Action, roots:[AXUIElement]) -> AXUIElement? {
        var stack = roots
        let limit=ProcessInfo.processInfo.systemUptime + (action == .stop ? 1.6 : 0.45)
        while let node=stack.popLast(), ProcessInfo.processInfo.systemUptime<limit {
            let role=attribute(node,"AXRole") as? String
            if role=="AXButton" {
                if isButton(node, action) {return node}
            } else if role != "AXStaticText" && role != "AXTextArea" {
                stack.append(contentsOf:attribute(node,"AXChildren") as? [AXUIElement] ?? [])
            }
        }
        return nil
    }

    // Codex can expose a button with no AXPress action. Only click when the
    // system-wide hit test resolves to this exact control or its icon.
    static func visibleCenter(_ button: AXUIElement, action:Action = .stop) -> CGPoint? {
        guard isButton(button,action),
              let position = attribute(button,"AXPosition"), CFGetTypeID(position) == AXValueGetTypeID(),
              let bounds = attribute(button,"AXSize"), CFGetTypeID(bounds) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(position as! AXValue,.cgPoint,&origin),
              AXValueGetValue(bounds as! AXValue,.cgSize,&size),
              size.width > 0, size.height > 0 else { return nil }
        let point = CGPoint(x:origin.x + size.width/2,y:origin.y + size.height/2)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(),Float(point.x),Float(point.y),&hit) == .success else { return nil }
        for _ in 0..<4 {
            guard let node = hit else { break }
            if CFEqual(node,button) { return point }
            guard let parent = attribute(node,"AXParent") else { break }
            hit = (parent as! AXUIElement)
        }
        return nil
    }

    static func click(_ action:Action, button: AXUIElement, app: NSRunningApplication) -> Bool {
        var pid: pid_t = 0
        guard app.bundleIdentifier == "com.openai.codex", app.isActive,
              AXUIElementGetPid(button,&pid) == .success, pid == app.processIdentifier,
              CGPreflightPostEventAccess(), codexInput() == (action == .stop),
              let point = visibleCenter(button,action:action),
              let down = CGEvent(mouseEventSource:nil,mouseType:.leftMouseDown,mouseCursorPosition:point,mouseButton:.left),
              let up = CGEvent(mouseEventSource:nil,mouseType:.leftMouseUp,mouseCursorPosition:point,mouseButton:.left),
              app.isActive else { return false }
        for event in [down,up] {
            event.flags = []
            event.setIntegerValueField(.mouseEventClickState,value:1)
            event.post(tap:.cghidEventTap)
        }
        return true
    }
}
