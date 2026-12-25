import AppKit
import AudioToolbox
import CoreAudio

/// Volume of the current output device. Some outputs, such as HDMI monitors, have no volume control.
enum Volume {
    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioDevicePropertyScopeOutput,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static var device: AudioObjectID? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr && id != 0 ? id : nil
    }

    private static func read<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, initial: T) -> T? {
        guard let device else { return nil }
        var address = address(selector), value = initial
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    @discardableResult
    private static func write<T: BitwiseCopyable>(_ selector: AudioObjectPropertySelector, _ newValue: T) -> Bool {
        guard let device else { return false }
        var address = address(selector), value = newValue
        return AudioObjectSetPropertyData(
            device, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    static var level: Double? {
        get { read(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, initial: Float32(0)).map(Double.init) }
        set { if let newValue { write(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float32(newValue)) } }
    }

    static var isMuted: Bool {
        get { read(kAudioDevicePropertyMute, initial: UInt32(0)) == 1 }
        set { write(kAudioDevicePropertyMute, UInt32(newValue ? 1 : 0)) }
    }
}

/// Brightness of the built-in display, through Apple's undocumented DisplayServices framework.
enum Brightness {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let framework =
        "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
    private static let get = systemFunction("DisplayServicesGetBrightness", in: framework, as: Get.self)
    private static let set = systemFunction("DisplayServicesSetBrightness", in: framework, as: Set.self)

    private static var builtInDisplay: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    static var level: Double? {
        get {
            guard let get, let display = builtInDisplay else { return nil }
            var value: Float = 0
            return get(display, &value) == 0 ? Double(value) : nil
        }
        set {
            guard let set, let display = builtInDisplay, let newValue else { return }
            _ = set(display, Float(newValue))
        }
    }
}

/// Playback control that needs no permission, through Apple's undocumented MediaRemote framework.
private func sendMediaCommand(_ key: Keys.MediaKey) {
    typealias Send = @convention(c) (UInt32, CFDictionary?) -> Bool
    let command: UInt32 = switch key {
    case .playPause: 2
    case .next: 4
    case .previous: 5
    }
    _ = systemFunction("MRMediaRemoteSendCommand",
                       in: "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote",
                       as: Send.self)?(command, nil)
}

/// Marks the key presses this app generates, so it does not mistake them for the user's.
let syntheticEventTag: Int64 = 0x5354_5031

enum Keys {
    static func pressArrow(right: Bool) {
        let source = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: right ? 124 : 123, keyDown: down)
            // Explicit flags, so the held ⌘ does not turn this into ⌘ + arrow.
            event?.flags = [.maskSecondaryFn, .maskNumericPad]
            event?.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            event?.post(tap: .cgSessionEventTap)
        }
    }

    /// Codes of the media keys on Apple keyboards.
    enum MediaKey: Int {
        case playPause = 16, next = 17, previous = 18
    }

    static func pressMedia(_ key: MediaKey) {
        guard AXIsProcessTrusted() else { return sendMediaCommand(key) }
        for (state, flags) in [(0xA, 0xA00), (0xB, 0xB00)] {
            NSEvent.otherEvent(
                with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(flags)),
                timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                data1: (key.rawValue << 16) | (state << 8), data2: -1
            )?.cgEvent?.post(tap: .cgSessionEventTap)
        }
    }
}
