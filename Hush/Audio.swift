import AppKit
import CoreAudio
import Darwin
import HushKit

/// Thin, synchronous wrappers over the CoreAudio HAL. All public API; nothing here needs a permission,
/// because Hush changes device controls and never reads audio.
enum Audio {
    static let system = AudioObjectID(kAudioObjectSystemObject)

    static func address(_ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func objects(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
        var a = address(selector, scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(object, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
        var out = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(object, &a, 0, nil, &size, &out) == noErr else { return [] }
        return out
    }

    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var a = address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &a, 0, nil, &size, &value) == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }

    static func value<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                         _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, default d: T) -> T {
        var a = address(selector, scope)
        var v = d
        var size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(object, &a, 0, nil, &size, &v) == noErr ? v : d
    }

    static func settable(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                         _ scope: AudioObjectPropertyScope) -> Bool {
        var a = address(selector, scope)
        guard AudioObjectHasProperty(object, &a) else { return false }
        var ok: DarwinBoolean = false
        return AudioObjectIsPropertySettable(object, &a, &ok) == noErr && ok.boolValue
    }

    // MARK: Devices

    /// Every device with at least one input stream.
    static func inputDevices() -> [InputDevice] {
        objects(system, kAudioHardwarePropertyDevices).compactMap { id in
            guard !objects(id, kAudioDevicePropertyStreams, kAudioObjectPropertyScopeInput).isEmpty else { return nil }
            let input = kAudioObjectPropertyScopeInput
            let hasMute = settable(id, kAudioDevicePropertyMute, input)
            let hasVolume = settable(id, kAudioDevicePropertyVolumeScalar, input)
            return InputDevice(
                id: id,
                uid: string(id, kAudioDevicePropertyDeviceUID) ?? "device-\(id)",
                name: string(id, kAudioObjectPropertyName) ?? "Microphone",
                hasMuteSwitch: hasMute,
                hasVolume: hasVolume,
                isMuted: hasMute && value(id, kAudioDevicePropertyMute, input, default: UInt32(0)) != 0,
                volume: hasVolume ? value(id, kAudioDevicePropertyVolumeScalar, input, default: Float32(0)) : nil
            )
        }
    }

    static func apply(_ change: Change) {
        switch change {
        case .setMute(let id, let muted):
            var a = address(kAudioDevicePropertyMute, kAudioObjectPropertyScopeInput)
            var v: UInt32 = muted ? 1 : 0
            AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<UInt32>.size), &v)
        case .setVolume(let id, let volume):
            var a = address(kAudioDevicePropertyVolumeScalar, kAudioObjectPropertyScopeInput)
            var v = Float32(volume)
            AudioObjectSetPropertyData(id, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        }
    }

    // MARK: Who's listening (macOS 14.4+ process objects)

    static func listeners() -> [Listener] {
        objects(system, kAudioHardwarePropertyProcessObjectList).compactMap { p in
            guard value(p, kAudioProcessPropertyIsRunningInput, default: UInt32(0)) != 0 else { return nil }
            let pid = value(p, kAudioProcessPropertyPID, default: pid_t(0))
            let bundleID = string(p, kAudioProcessPropertyBundleID).flatMap { $0.isEmpty ? nil : $0 }
            let path = executablePath(pid).flatMap(Listeners.appBundle(forExecutable:))
            let name = path.map(Listeners.displayName(appPath:))
                ?? NSRunningApplication(processIdentifier: pid)?.localizedName
                ?? executablePath(pid).map { ($0 as NSString).lastPathComponent }
                ?? "pid \(pid)"
            return Listener(pid: pid, bundleID: bundleID, appPath: path, name: name)
        }
    }

    static func executablePath(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let n = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard n > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(n)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    // MARK: Change notifications

    /// Calls `handler` on the main queue whenever `selector` changes on `object`.
    @discardableResult
    static func observe(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal,
                        _ handler: @escaping @MainActor () -> Void) -> Bool {
        var a = address(selector, scope)
        guard AudioObjectHasProperty(object, &a) else { return false }
        return AudioObjectAddPropertyListenerBlock(object, &a, .main) { _, _ in
            MainActor.assumeIsolated { handler() }
        } == noErr
    }
}
