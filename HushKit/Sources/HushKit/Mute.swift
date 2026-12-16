/// An input device as Hush sees it: what it can do and what state it's in.
public struct InputDevice: Sendable, Equatable {
    public var id: UInt32
    /// Stable across reconnects and reboots (CoreAudio's device UID).
    public var uid: String
    public var name: String
    /// Has a settable mute switch (`kAudioDevicePropertyMute`, input scope).
    public var hasMuteSwitch: Bool
    /// Has a settable input volume, used when there's no mute switch.
    public var hasVolume: Bool
    public var isMuted: Bool
    public var volume: Float?

    public init(id: UInt32, uid: String, name: String, hasMuteSwitch: Bool, hasVolume: Bool,
                isMuted: Bool = false, volume: Float? = nil) {
        self.id = id
        self.uid = uid
        self.name = name
        self.hasMuteSwitch = hasMuteSwitch
        self.hasVolume = hasVolume
        self.isMuted = isMuted
        self.volume = volume
    }

    /// Can Hush silence this device at all? (Continuity iPhone mics, for one, expose neither control.)
    public var isMutable: Bool { hasMuteSwitch || hasVolume }

    /// Is it silent right now, by whichever control it has?
    public var isSilent: Bool {
        if hasMuteSwitch { return isMuted }
        if hasVolume { return (volume ?? 1) <= 0.001 }
        return false
    }
}

/// One change to make to a device.
public enum Change: Sendable, Equatable {
    case setMute(device: UInt32, muted: Bool)
    case setVolume(device: UInt32, volume: Float)
}

/// What Hush remembers between launches: whether it's muted, which mute switches it turned on, and the
/// input volumes it turned down on devices without a switch. Hush only ever undoes its own changes, so a mic
/// you muted yourself (or with a headset button) stays muted when Hush goes live.
public struct MuteBook: Codable, Sendable, Equatable {
    public var muted: Bool
    public var savedVolumes: [String: Float]
    /// UIDs of devices whose mute switch Hush turned on.
    public var mutedSwitches: Set<String>

    public init(muted: Bool = false, savedVolumes: [String: Float] = [:], mutedSwitches: Set<String> = []) {
        self.muted = muted
        self.savedVolumes = savedVolumes
        self.mutedSwitches = mutedSwitches
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        muted = try c.decode(Bool.self, forKey: .muted)
        savedVolumes = try c.decodeIfPresent([String: Float].self, forKey: .savedVolumes) ?? [:]
        mutedSwitches = try c.decodeIfPresent(Set<String>.self, forKey: .mutedSwitches) ?? []
    }

    /// The changes that bring the devices in line with `muted`. Idempotent: devices already in the right
    /// state produce no change, so it's safe to call whenever anything changes (a new headset, or a call
    /// app turning the mic back on behind Hush's back).
    ///
    /// - Muted: every device is silenced, and Hush notes each change it makes.
    /// - Live: Hush reverses only what it noted. Anything muted by someone else is left alone.
    public mutating func plan(_ devices: [InputDevice]) -> [Change] {
        var changes: [Change] = []
        for d in devices {
            if d.hasMuteSwitch {
                if muted {
                    if !d.isMuted {
                        changes.append(.setMute(device: d.id, muted: true))
                        mutedSwitches.insert(d.uid)
                    }
                } else if mutedSwitches.remove(d.uid) != nil, d.isMuted {
                    changes.append(.setMute(device: d.id, muted: false))
                }
            } else if d.hasVolume {
                let v = d.volume ?? 0
                if muted {
                    guard v > 0.001 else { continue }
                    savedVolumes[d.uid] = v
                    changes.append(.setVolume(device: d.id, volume: 0))
                } else if let saved = savedVolumes.removeValue(forKey: d.uid) {
                    if abs(saved - v) > 0.001 { changes.append(.setVolume(device: d.id, volume: saved)) }
                }
            }
        }
        return changes
    }
}
