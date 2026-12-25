import Foundation
import TrackpadCore

/// Reads raw finger positions through Apple's undocumented MultitouchSupport framework.
final class TrackpadReader {
    static let shared = TrackpadReader()

    /// Called on the main queue, only while `isDelivering` is true.
    var onTouches: (([Touch], Double) -> Void)?

    private typealias Callback = @convention(c) (
        UnsafeRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32
    private typealias CreateList = @convention(c) () -> Unmanaged<CFArray>?
    private typealias Register = @convention(c) (UnsafeRawPointer, Callback) -> Void
    private typealias Start = @convention(c) (UnsafeRawPointer, Int32) -> Int32
    private typealias Stop = @convention(c) (UnsafeRawPointer) -> Int32
    private typealias GetFamily = @convention(c) (UnsafeRawPointer, UnsafeMutablePointer<Int32>) -> Int32

    private static let framework =
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
    private let createList = systemFunction("MTDeviceCreateList", in: framework, as: CreateList.self)
    private let register = systemFunction("MTRegisterContactFrameCallback", in: framework, as: Register.self)
    private let unregister = systemFunction("MTUnregisterContactFrameCallback", in: framework, as: Register.self)
    private let startDevice = systemFunction("MTDeviceStart", in: framework, as: Start.self)
    private let stopDevice = systemFunction("MTDeviceStop", in: framework, as: Stop.self)
    private let getFamily = systemFunction("MTDeviceGetFamilyID", in: framework, as: GetFamily.self)

    private var deviceList: CFArray?

    // Shared with the framework's callback thread: written under `lock`, and only on the main thread
    // in the case of `devices`.
    private let lock = NSLock()
    private var devices: [UnsafeRawPointer] = []
    private var frames: [UnsafeRawPointer: RawFrame] = [:]
    private var delivering = false

    /// Number of trackpads being read.
    var deviceCount: Int { devices.count }

    var isDelivering: Bool {
        get { lock.withLock { delivering } }
        set { lock.withLock { delivering = newValue } }
    }

    var currentTouches: [Touch] {
        lock.withLock { parseTouches() }
    }

    /// (Re)connects to every trackpad. Safe to call again after sleep or when a trackpad is added.
    func restart() {
        stop()
        guard let createList, let register, let startDevice,
              let list = createList()?.takeRetainedValue() else { return }
        deviceList = list
        for index in 0..<CFArrayGetCount(list) {
            guard let device = CFArrayGetValueAtIndex(list, index), !isMouse(device) else { continue }
            lock.withLock {
                devices.append(device)
                frames[device] = RawFrame()
            }
            register(device, trackpadCallback)
            _ = startDevice(device, 0)
        }
    }

    func stop() {
        for device in devices {
            unregister?(device, trackpadCallback)
            _ = stopDevice?(device)
        }
        lock.withLock {
            devices = []
            frames = [:]
        }
        deviceList = nil
    }

    /// The Magic Mouse has a touch surface too, but it is not a trackpad.
    private func isMouse(_ device: UnsafeRawPointer) -> Bool {
        var family: Int32 = 0
        _ = getFamily?(device, &family)
        return family == 112 || family == 113
    }

    fileprivate func receive(device: UnsafeRawPointer, data: UnsafeRawPointer?, count: Int, time: Double) {
        lock.lock()
        // Outside a hold this runs for every touch of the trackpad, so it only keeps a raw copy.
        if let frame = frames[device] {
            frame.count = data == nil ? 0 : min(count, RawFrame.capacity)
            if let data { frame.bytes.copyMemory(from: data, byteCount: frame.count * RawFrame.stride) }
        }
        let touches = delivering ? parseTouches() : nil
        lock.unlock()

        if let touches {
            DispatchQueue.main.async { self.onTouches?(touches, time) }
        }
    }

    /// Call with `lock` held.
    private func parseTouches() -> [Touch] {
        var touches: [Touch] = []
        for (index, device) in devices.enumerated() {
            guard let frame = frames[device] else { continue }
            for finger in 0..<frame.count {
                let record = UnsafeRawPointer(frame.bytes) + finger * RawFrame.stride
                guard RawFrame.touchingStates.contains(
                    record.load(fromByteOffset: RawFrame.stateOffset, as: Int32.self)) else { continue }
                let touch = Touch(
                    // Keeps finger identifiers from two trackpads apart.
                    id: index * 1_000 + Int(record.load(fromByteOffset: RawFrame.idOffset, as: Int32.self)),
                    x: Double(record.load(fromByteOffset: RawFrame.xOffset, as: Float.self)),
                    y: Double(record.load(fromByteOffset: RawFrame.yOffset, as: Float.self)))
                // If a macOS update changes the layout, ignore the nonsense instead of acting on it.
                if touch.isPlausible { touches.append(touch) }
            }
        }
        return touches
    }
}

/// Latest finger records of one trackpad, in the layout established by the community.
private final class RawFrame {
    static let capacity = 16, stride = 96
    static let idOffset = 16, stateOffset = 20, xOffset = 32, yOffset = 36
    /// 4 = just landed, 5 = touching; the other states are hovering or lifting.
    static let touchingStates: ClosedRange<Int32> = 4...5

    let bytes = UnsafeMutableRawPointer.allocate(byteCount: capacity * stride, alignment: 8)
    var count = 0

    deinit { bytes.deallocate() }
}

private let trackpadCallback: @convention(c) (
    UnsafeRawPointer?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32 = { device, data, count, time, _ in
    if let device {
        TrackpadReader.shared.receive(device: device, data: data, count: Int(count), time: time)
    }
    return 0
}
