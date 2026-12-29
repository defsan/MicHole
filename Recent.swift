import AppKit
import SQLite3

struct Recent {
    let url: URL
    let name: String

    static func latest(in directory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")) -> Recent? {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(directory.appendingPathComponent("state_5.sqlite").path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        let sql = """
        SELECT id, name FROM threads
        WHERE archived=0 AND originator='Codex Desktop'
        AND (thread_source IN ('user','voice_chat') OR (thread_source IS NULL AND source='vscode'))
        AND attached_thread_parent_id IS NULL
        ORDER BY recency_at_ms DESC, updated_at_ms DESC, id DESC LIMIT 1
        """
        guard sqlite3_prepare_v2(db,sql,-1,&statement,nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW,
              let key = sqlite3_column_text(statement,0),
              let uuid = UUID(uuidString:String(cString:key)),
              let title = sqlite3_column_text(statement,1),
              let url = URL(string:"codex://threads/" + uuid.uuidString.lowercased()) else { return nil }
        let name = String(cString:title)
        guard !name.isEmpty else { return nil }
        return Recent(url:url,name:name)
    }

    func focusedArea(in app: NSRunningApplication) -> AXUIElement? {
        guard app.isActive, app.bundleIdentifier == "com.openai.codex", AXIsProcessTrusted() else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root,0.15)
        guard let window = CallControl.attribute(root,"AXFocusedWindow") else { return nil }
        var stack = [window as! AXUIElement]
        var budget = 80
        while let node = stack.popLast(), budget > 0 {
            budget -= 1
            if CallControl.attribute(node,"AXRole") as? String == "AXWebArea" {
                return CallControl.attribute(node,"AXTitle") as? String == name ? node : nil
            }
            stack.append(contentsOf:CallControl.attribute(node,"AXChildren") as? [AXUIElement] ?? [])
        }
        return nil
    }

    func isFocused(in app:NSRunningApplication) -> Bool { focusedArea(in:app) != nil }

    func startButton(in app:NSRunningApplication) -> AXUIElement? {
        guard let area = focusedArea(in:app) else { return nil }
        return CallControl.findButton(.start, roots:[area])
    }
}
