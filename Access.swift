import AppKit
import SwiftUI

// A new process can observe a grant that the running process cached as denied.
// Uses the same installed executable and never prompts or changes TCC settings.
enum AccessState: Int {
    case missing = 0, partial = 1, ready = 2
    static func current() -> Self {
        let keyboard = CGPreflightPostEventAccess()
        let accessibility = AXIsProcessTrusted()
        if keyboard && accessibility { return .ready }
        return keyboard || accessibility ? .partial : .missing
    }
}

final class AccessGuide: NSObject, ObservableObject, NSWindowDelegate {
    @Published var state = AccessState.current()
    @Published var restartNeeded = false
    @Published var restarting = false
    @Published var error = ""
    private var panel: NSPanel?
    private weak var settings: NSWindow?
    private var clock: Timer?
    private var probe: Process?
    private var lastFrame: CGRect?
    private var nextCheck = Date.distantPast
    private var watchUntil = Date.distantPast
    @Published var expired = false

    func show() {
        if let panel { panel.orderFrontRegardless(); openSettings();return }
        settings = NSApp.windows.first { $0.title == "MicHole Settings" }
        settings?.orderOut(nil)
        let p = NSPanel(contentRect: NSRect(x:0,y:0,width:316,height:420),
                        styleMask:[.titled,.closable,.nonactivatingPanel],backing:.buffered,defer:false)
        p.title = "MicHole • Accessibility"
        p.isReleasedWhenClosed = false
        p.hidesOnDeactivate = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
        p.contentView = NSHostingView(rootView: AccessCard(guide:self))
        p.delegate = self
        panel = p
        if let screen=NSScreen.screens.first(where:{$0.frame.contains(NSEvent.mouseLocation)}) {
            p.setFrameTopLeftPoint(NSPoint(x:screen.visibleFrame.minX+18,y:screen.visibleFrame.midY+p.frame.height/2))
        }
        p.orderFrontRegardless()
        openSettings()
        clock=Timer.scheduledTimer(withTimeInterval:0.6,repeats:true){ [weak self] _ in self?.tick() }
        tick()
    }
    func openSettings() {
        expired=false
        watchUntil=Date().addingTimeInterval(600)
        nextCheck = .distantPast
        NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    private func tick() {
        followSettings()
        let live=AccessState.current()
        if state != live { state=live }
        if live == .ready { if restartNeeded {restartNeeded=false};return }
        if Date() >= watchUntil {
            if !expired { expired=true }
            return
        }
        guard !restarting,Date()>=nextCheck,probe == nil,
              let exe=Bundle.main.executableURL else {return}
        nextCheck=Date().addingTimeInterval(2.5)
        let job=Process()
        job.executableURL=exe
        job.arguments=["--check-access"]
        job.standardOutput=FileHandle.nullDevice
        job.standardError=FileHandle.nullDevice
        job.terminationHandler={ [weak self] proc in
            DispatchQueue.main.async {
                guard let self,self.probe === proc else {return}
                self.probe=nil
                let restart=proc.terminationReason == .exit && proc.terminationStatus == 12 && AccessState.current() != .ready
                if self.restartNeeded != restart { self.restartNeeded=restart }
            }
        }
        probe=job
        do { try job.run() } catch {probe=nil; self.error="Couldn’t recheck access. Restart to check again."}
    }

    private func followSettings() {
        guard let p=panel,let screen=NSScreen.screens.first,
              let pid=NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.systempreferences").first?.processIdentifier,
              let rows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],kCGNullWindowID) as? [[String:Any]] else {return}
        for row in rows where row[kCGWindowOwnerPID as String] as? Int32 == pid && row[kCGWindowLayer as String] as? Int == 0 {
            guard let bounds=row[kCGWindowBounds as String] as? [String:CGFloat],
                  let x=bounds["X"],let y=bounds["Y"],let w=bounds["Width"],let h=bounds["Height"],w>430,h>350 else {continue}
            let frame=CGRect(x:x,y:screen.frame.maxY-y-h,width:w,height:h)
            guard frame != lastFrame else {return}
            lastFrame=frame
            guard let area=NSScreen.screens.first(where:{$0.frame.contains(CGPoint(x:frame.midX,y:frame.midY))})?.visibleFrame else {return}
            let right=frame.maxX+12, left=frame.minX-p.frame.width-12
            let px=right+p.frame.width<=area.maxX ? right : max(area.minX+4,left)
            let py=max(area.minY+4,min(area.maxY-p.frame.height-4,frame.midY-p.frame.height/2))
            p.setFrameOrigin(NSPoint(x:px,y:py))
            return
        }
    }
    func restart() {
        guard !restarting else {return}
        restarting=true
        error=""
        let config=NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance=true
        config.arguments=["--settings","--general"]
        NSWorkspace.shared.openApplication(at:Bundle.main.bundleURL,configuration:config) { [weak self] app,_ in
            DispatchQueue.main.async {
                if let app,app.processIdentifier != getpid() {NSApp.terminate(nil)}
                else {self?.restarting=false;self?.error="Restart failed. MicHole is still running."}
            }
        }
    }
    func close() {panel?.close()}
    func windowWillClose(_ notification:Notification) {
        clock?.invalidate();clock=nil;probe=nil;lastFrame=nil
        panel=nil
        if !restarting {NSApp.activate(ignoringOtherApps:true);settings?.makeKeyAndOrderFront(nil)}
    }
}

struct AccessCard: View {
    @ObservedObject var guide: AccessGuide
    var body:some View {
        VStack(spacing:12) {
            if guide.restartNeeded || guide.state == .ready {
                Image(systemName:"checkmark.circle.fill").font(.system(size:54)).foregroundStyle(.green)
                Text("Access approved").font(.title2.bold())
                Text(guide.restartNeeded ? "Restart MicHole to apply the change. Your settings will stay in place." : "MicHole can now send shortcuts and use the Codex stop button.")
                    .multilineTextAlignment(.center)
                if guide.restartNeeded {
                    Button("Restart MicHole"){guide.restart()}.buttonStyle(.borderedProminent)
                } else { Button("Done"){guide.close()}.buttonStyle(.borderedProminent) }
            } else {
                Text("Allow MicHole").font(.title2.bold())
                Text("Accessibility lets MicHole send your shortcut and end Codex voice chats.").multilineTextAlignment(.center).foregroundStyle(.secondary)
                VStack(spacing:4) {
                    Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:68,height:68)
                    Text("Drag MicHole into the list").fontWeight(.semibold)
                }.frame(maxWidth:.infinity).padding(.vertical,9)
                .background(RoundedRectangle(cornerRadius:12).fill(Color.accentColor.opacity(0.1)))
                .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(Color.accentColor,style:StrokeStyle(lineWidth:1,dash:[5,4])))
                .contentShape(Rectangle()).onDrag { NSItemProvider(object:Bundle.main.bundleURL as NSURL) }
                Text("Turn on MicHole in Accessibility. If it’s already on, remove the old row with − and drag this icon back in.").fixedSize(horizontal:false,vertical:true)
                Label(guide.expired ? "Open Settings to recheck" : "Checking for approval…",systemImage:"clock").foregroundStyle(.secondary)
                HStack {
                    Button("Open Settings"){guide.openSettings()}
                    Button("Restart MicHole"){guide.restart()}
                }
                Button("Show in Finder"){NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])}.buttonStyle(.link)
            }
            if !guide.error.isEmpty {Text(guide.error).foregroundStyle(.red)}
        }.padding(18).frame(width:316,height:420).disabled(guide.restarting)
    }
}
