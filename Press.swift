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
