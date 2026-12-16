import AppKit
import Carbon.HIToolbox
import CoreAudio
import HushKit
import Observation
import ServiceManagement

/// Hush's state: whether it's muted, which devices it controls, and who's listening.
@MainActor @Observable
final class Controller {
    static private(set) var shared: Controller?

    private(set) var book: MuteBook
    private(set) var devices: [InputDevice] = []
    private(set) var listeners: [Listener] = []
    private var gesture = HotkeyGesture()
    private var watched = Set<AudioObjectID>()
    private var hotKey: EventHotKeyRef?
    private let hud = HUD()

    var muted: Bool { book.muted }

    var shortcut: Shortcut = Shortcut.saved {
        didSet { Shortcut.saved = shortcut; registerHotKey() }
    }

    var playsSound: Bool = UserDefaults.standard.object(forKey: "playsSound") as? Bool ?? true {
        didSet { UserDefaults.standard.set(playsSound, forKey: "playsSound") }
    }

    var startsMuted: Bool = UserDefaults.standard.bool(forKey: "startsMuted") {
        didSet { UserDefaults.standard.set(startsMuted, forKey: "startsMuted") }
    }

    init(live: Bool = true) {
        book = Self.loadBook()
        guard live else { return }
        Self.shared = self
        // A book that says "muted" at launch means Hush didn't quit cleanly: honour it, so volumes it
        // lowered get restored on unmute. Otherwise start in the user's preferred state.
        if !book.muted { book.muted = startsMuted }
        refresh()
        Audio.observe(Audio.system, kAudioHardwarePropertyDevices) { [weak self] in self?.refresh() }
        Audio.observe(Audio.system, kAudioHardwarePropertyDefaultInputDevice) { [weak self] in self?.refresh() }
        Audio.observe(Audio.system, kAudioHardwarePropertyProcessObjectList) { [weak self] in self?.refreshListeners() }
        installHotKeyHandler()
        registerHotKey()
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { Controller.shared?.setMuted(false, feedback: false) }
        }
    }

    // MARK: State

    func toggle() { setMuted(!book.muted) }

    func setMuted(_ muted: Bool, feedback: Bool = true) {
        guard muted != book.muted || feedback == false else { return }
        book.muted = muted
        enforce()
        if feedback {
            hud.show(muted: muted)
            if playsSound { NSSound(named: muted ? "Bottle" : "Pop")?.play() }
        }
    }

    /// Re-reads devices and brings them in line with the mute state. Runs on every relevant change, so
    /// a call app that unmutes the mic behind Hush's back gets muted again.
    func refresh() {
        devices = Audio.inputDevices()
        for d in devices where !watched.contains(d.id) {
            watched.insert(d.id)
            let input = kAudioObjectPropertyScopeInput
            Audio.observe(d.id, kAudioDevicePropertyMute, input) { [weak self] in self?.refresh() }
            Audio.observe(d.id, kAudioDevicePropertyVolumeScalar, input) { [weak self] in self?.refresh() }
            Audio.observe(d.id, kAudioDevicePropertyDeviceIsRunningSomewhere) { [weak self] in self?.refreshListeners() }
        }
        enforce(reread: false)
        refreshListeners()
    }

    private func enforce(reread: Bool = true) {
        if reread { devices = Audio.inputDevices() }
        let changes = book.plan(devices)
        changes.forEach(Audio.apply)
        if !changes.isEmpty { devices = Audio.inputDevices() }
        Self.saveBook(book)
    }

    func refreshListeners() {
        let next = Listeners.merge(Audio.listeners(), excludingBundleID: Bundle.main.bundleIdentifier)
        if next != listeners { listeners = next }
    }

    var unmutable: [InputDevice] { devices.filter { !$0.isMutable } }

    // MARK: Hot key (Carbon: no Accessibility permission needed)

    private func installHotKeyHandler() {
        var specs = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let t = ProcessInfo.processInfo.systemUptime
            DispatchQueue.main.async { MainActor.assumeIsolated { Controller.shared?.hotKey(pressed: pressed, at: t) } }
            return noErr
        }, 2, &specs, nil, nil)
    }

    private func registerHotKey() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        let id = EventHotKeyID(signature: OSType(0x4855_5348), id: 1)   // 'HUSH'
        RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id, GetApplicationEventTarget(), 0, &hotKey)
    }

    private func hotKey(pressed: Bool, at t: Double) {
        let next = pressed ? gesture.press(at: t, muted: book.muted) : gesture.release(at: t)
        if let next { setMuted(next) }
    }

    // MARK: Persistence

    private static func loadBook() -> MuteBook {
        guard let data = UserDefaults.standard.data(forKey: "book"),
              let book = try? JSONDecoder().decode(MuteBook.self, from: data) else { return MuteBook() }
        return book
    }

    private static func saveBook(_ book: MuteBook) {
        UserDefaults.standard.set(try? JSONEncoder().encode(book), forKey: "book")
    }

    var opensAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do { newValue ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
            catch { NSLog("Hush: login item: \(error)") }
        }
    }
}

/// A few safe global shortcuts. Fixed presets keep the app small and avoid clashing with system keys.
struct Shortcut: Hashable, Identifiable {
    var keyCode: UInt32
    var modifiers: UInt32
    var label: String
    var id: String { label }

    static let all: [Shortcut] = [
        Shortcut(keyCode: UInt32(kVK_ANSI_M), modifiers: UInt32(controlKey | optionKey), label: "⌃⌥M"),
        Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey), label: "⌃⌥Space"),
        Shortcut(keyCode: UInt32(kVK_ANSI_0), modifiers: UInt32(cmdKey | shiftKey), label: "⇧⌘0"),
        Shortcut(keyCode: UInt32(kVK_F5), modifiers: 0, label: "F5"),
        Shortcut(keyCode: UInt32(kVK_F19), modifiers: 0, label: "F19"),
    ]

    static var saved: Shortcut {
        get { all.first { $0.label == UserDefaults.standard.string(forKey: "shortcut") } ?? all[0] }
        set { UserDefaults.standard.set(newValue.label, forKey: "shortcut") }
    }
}
