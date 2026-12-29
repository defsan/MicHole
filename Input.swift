import CoreAudio
import Foundation

struct Input {
    let id: AudioDeviceID
    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    static var current: Input? {
        var addr = address(kAudioHardwarePropertyDefaultInputDevice)
        var value: UInt32 = 0, size: UInt32 = 4
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &value) == noErr,
              value != 0 else { return nil }
        return Input(id: value)
    }
    var name: String {
        var addr = Self.address(kAudioObjectPropertyName)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout.size(ofValue: value))
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr,
              let value else { return "Default microphone" }
        return value.takeRetainedValue() as String
    }
    var muteAddress: AudioObjectPropertyAddress {
        Self.address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
    }
    var muted: Bool? {
        var addr = muteAddress
        var value: UInt32 = 0, size: UInt32 = 4
        var writable: DarwinBoolean = false
        guard AudioObjectIsPropertySettable(id, &addr, &writable) == noErr, writable.boolValue,
              AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr else { return nil }
        return value != 0
    }
    func write(_ muted: Bool) -> OSStatus {
        var addr = muteAddress
        var value: UInt32 = muted ? 1 : 0
        return AudioObjectSetPropertyData(id, &addr, 0, nil, 4, &value)
    }
}
