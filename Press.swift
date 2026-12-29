import Foundation

struct Press {
    static let gesture = "Mute Control: AAMuteStateChanged message:"
    static let failure = "Mute Control: toggleInputMute returned with error:"
    static let predicate = "process == \"audioaccessoryd\" AND (eventMessage BEGINSWITH \"\(gesture)\" OR eventMessage BEGINSWITH \"\(failure)\")"
    private var pending: (Double, UInt32)?
    private var last = -Double.infinity

    // Consume one rejection per physical press. Successful native calls pass through.
    mutating func accept(_ message: String, at now: Double, device: UInt32?) -> Bool {
        if message.hasPrefix(Self.gesture) {
            pending = device.map { (now, $0) }
            return false
        }
        guard message.hasPrefix(Self.failure) else { return false }
        defer { pending = nil }
        guard let (time, id) = pending, id == device, (0...1).contains(now - time),
              now - last > 0.35 else { return false }
        last = now
        return true
    }
}

// Require both the Bluetooth origin and a command delivered to our own player.
// Either callback may arrive first. Ignore keyboard presses and other players.
struct DoublePress {
    static let prefix = "Received AVRCP Next Track command from device "
    static let predicate = "process == \"bluetoothd\" AND eventMessage BEGINSWITH \"\(prefix)\""
    private var bluetooth: Double?
    private var command: Double?
    mutating func receive(_ message: String?, devices: [String], at now: Double) -> Bool {
        if let message {
            guard message.hasPrefix(Self.prefix) else { return false }
            let address = message.dropFirst(Self.prefix.count).prefix(17).replacingOccurrences(of: ":", with: "-").uppercased()
            guard address.count == 17, devices.contains(where: { $0.uppercased().hasPrefix(address + ":") }) else {
                bluetooth = nil
                return false
            }
            bluetooth = now
        } else { command = now }
        guard let a = bluetooth, let b = command, abs(a-b) < 1.2 else { return false }
        self = DoublePress()
        return true
    }
}

struct Hangup {
    static let prefix = "Received call hangup event (AT+CHUP) from device "
    static let predicate = "process == \"bluetoothd\" AND category == \"Server.Handsfree\" AND eventMessage BEGINSWITH \"\(prefix)\""
    private var last = -Double.infinity
    mutating func accept(_ message: String, devices: [String], at now: Double) -> Bool {
        guard message.hasPrefix(Self.prefix), now-last > 2 else {return false}
        let address = message.dropFirst(Self.prefix.count).prefix(17).replacingOccurrences(of:":",with:"-").uppercased()
        guard address.count == 17, devices.contains(where: { $0.uppercased().hasPrefix(address + ":") }) else {return false}
        last = now
        return true
    }
}

struct StopAttempt {
    static let activated = "[AccessoryController] Siri Activated."
    static let deactivated = "[AccessoryController] Siri Deactivated."
    static let predicate = #"process == "mediaremoted" AND (eventMessage BEGINSWITH "[AccessoryController] Siri Activated." OR eventMessage BEGINSWITH "[AccessoryController] Siri Deactivated.")"#
    enum Decision { case wait, press, ended, timeout }
    let started: Double
    private(set) var presses = 0
    private var lastPress = -Double.infinity
    private var idleSince: Double?
    init(at time: Double) { started = time }

    mutating func decide(at time: Double, siri: Bool, input: Bool?, button: Bool) -> Decision {
        if time-started >= 14 { return .timeout }
        if siri || time-started < 0.35 {
            idleSince = nil
            return .wait
        }
        if input == false && !button {
            let since = idleSince ?? time
            idleSince = since
            return time-since >= 0.9 ? .ended : .wait
        }
        idleSince = nil
        guard input == true, button, presses < 4, time-lastPress >= 1.5 else { return .wait }
        presses += 1
        lastPress = time
        return .press
    }
}
