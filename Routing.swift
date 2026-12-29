import CoreAudio
import Combine
import Foundation

enum Direction: String, CaseIterable {
    case input = "Input", output = "Output"
    var selector: AudioObjectPropertySelector {
        self == .input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice
    }
    var scope: AudioObjectPropertyScope {
        self == .input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput
    }
}

struct Endpoint: Equatable {
    let id: AudioDeviceID
    let uid: String
    let name: String
}

enum Hardware {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static func number(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                       _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32 {
        var addr = Input.address(selector, scope)
        var result: UInt32 = 0, size: UInt32 = 4
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &result) == noErr ? result : 0
    }
    static func uid(_ id: AudioObjectID) -> String? {
        var addr = Input.address(kAudioDevicePropertyDeviceUID)
        var result: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: result))
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &result) == noErr else { return nil }
        return result?.takeRetainedValue() as String?
    }
    static func list(_ direction: Direction) -> [Endpoint] {
        var addr = Input.address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size)/4)
        guard AudioObjectGetPropertyData(system, &addr, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id -> Endpoint? in
            guard id != 0, number(id,kAudioDevicePropertyDeviceIsAlive) == 1,
                  number(id,kAudioDevicePropertyDeviceCanBeDefaultDevice,direction.scope) == 1,
                  let key = uid(id) else { return nil }
            return Endpoint(id: id, uid: key, name: Input(id: id).name)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    static func select(_ direction: Direction, _ device: Endpoint) -> Bool {
        guard uid(device.id) == device.uid else { return false }
        var addr = Input.address(direction.selector)
        var id = device.id
        return AudioObjectSetPropertyData(system, &addr, 0, nil, 4, &id) == noErr
    }
}

final class Route: ObservableObject {
    let direction: Direction
    let defaults: UserDefaults
    let write: (Direction,Endpoint) -> Bool
    @Published var devices = [Endpoint]()
    @Published var active: Endpoint?
    @Published var preferred: String?
    @Published var message = ""
    private var pending: String?
    private var deadline = 0.0
    private var retry = 0.0
    var key: String { "locked" + direction.rawValue }
    var preferredName: String { defaults.string(forKey: key + "Name") ?? "Saved device" }
    init(_ direction: Direction, defaults: UserDefaults = .standard,
         write: @escaping (Direction,Endpoint) -> Bool = Hardware.select) {
        self.direction = direction
        self.defaults = defaults
        self.write = write
        preferred = defaults.string(forKey: "locked" + direction.rawValue)
    }
    func lock(_ device: Endpoint?) {
        defaults.set(device?.name, forKey: key + "Name")
        defaults.set(device?.uid, forKey: key)
        preferred = device?.uid
        message = ""
        retry = 0
        pending = nil
    }
    func choose(_ uid: String, now: Double = ProcessInfo.processInfo.systemUptime) {
        guard let target = devices.first(where: { $0.uid == uid }) else { return }
        guard write(direction,target) else {
            message = "Couldn’t switch to " + target.name
            retry = now + 8
            return
        }
        if preferred != nil && preferred != uid { lock(target) }
        pending = uid
        deadline = now + 2
        message = "Switching to " + target.name + "…"
    }
    func update(_ available: [Endpoint], current: AudioDeviceID, now: Double) {
        if devices != available { devices = available }
        let actual = available.first { $0.id == current }
        if actual != active { active = actual }
        if let target = pending {
            if actual?.uid == target {
                pending = nil
                message = ""
            } else if now < deadline { return }
            else {
                pending = nil
                message = "macOS didn’t complete the switch."
                retry = now + 8
            }
        }
        guard let uid = preferred else { return }
        guard available.contains(where: { $0.uid == uid }) else {
            let waiting = "Waiting for " + preferredName + " to reconnect."
            if message != waiting { message = waiting }
            retry = 0
            return
        }
        if actual?.uid == uid {
            if !message.isEmpty { message = "" }
            retry = 0
        } else if now >= retry {
            choose(uid, now: now)
        }
    }
    private var nextScan = 0.0
    func invalidate() { nextScan = 0 }
    func refresh() {
        let now = ProcessInfo.processInfo.systemUptime
        let current = Hardware.number(Hardware.system,direction.selector)
        let scan = now >= nextScan || current != active?.id
        if scan { nextScan = now + 15 }
        update(scan ? Hardware.list(direction) : devices, current: current,
               now: ProcessInfo.processInfo.systemUptime)
    }
}
