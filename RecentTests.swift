import Foundation
import SQLite3

@main struct RecentTests {
    static func main() throws {
        assert(CallControl.Action.start.matches("Start voice chat"))
        for label in ["Start new voice chat","New voice chat","Stop voice chat","Stop","Dictate"] {
            assert(!CallControl.Action.start.matches(label))
        }
        assert(!CallControl.Action.stop.matches("Start voice chat"))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false)
        defer { try? FileManager.default.removeItem(at:dir) }
        assert(Recent.latest(in:dir) == nil)
        var db: OpaquePointer?
        precondition(sqlite3_open(dir.appendingPathComponent("state_5.sqlite").path,&db) == SQLITE_OK)
        defer { sqlite3_close(db) }
        func run(_ sql:String) { precondition(sqlite3_exec(db,sql,nil,nil,nil) == SQLITE_OK) }
        run("CREATE TABLE threads(id,name,archived,originator,thread_source,source,attached_thread_parent_id,recency_at_ms,updated_at_ms)")
        for (index,source) in ["voice_chat","user","subagent","user"].enumerated() {
            run("INSERT INTO threads VALUES ('\(UUID().uuidString)','chat \(index)',\(index == 3 ? 1 : 0),'Codex Desktop','\(source)','vscode',NULL,\(index),0)")
        }
        assert(Recent.latest(in:dir)?.name == "chat 1")
        run("UPDATE threads SET recency_at_ms=5 WHERE name='chat 0'")
        assert(Recent.latest(in:dir)?.name == "chat 0")
        run("UPDATE threads SET id='bad path' WHERE name='chat 0'")
        assert(Recent.latest(in:dir) == nil)
        print("Recent conversation tests passed")
    }
}
