import AppKit
import HushKit
import SwiftUI

@main
struct HushApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var controller = Controller(live: !CommandLine.arguments.contains { ["-snapshot", "-status", "-selftest"].contains($0) })

    var body: some Scene {
        MenuBarExtra {
            MenuView(
                content: MenuContent(muted: controller.muted, devices: controller.devices,
                                     listeners: controller.listeners, shortcut: controller.shortcut.label),
                toggle: controller.toggle,
                settings: AnyView(SettingsRow(controller: controller))
            )
            .onAppear { controller.refresh() }
        } label: {
            Image(systemName: controller.muted ? "mic.slash.fill" : (controller.listeners.isEmpty ? "mic" : "mic.fill"))
                .accessibilityLabel(controller.muted ? "Microphones muted" : "Microphones live")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var sigterm: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // `kill` or a logout script sends SIGTERM: quit properly so the microphones get unmuted.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        sigterm = source

        if let i = CommandLine.arguments.firstIndex(of: "-snapshot"), i + 1 < CommandLine.arguments.count {
            Snapshots.render(to: URL(filePath: CommandLine.arguments[i + 1]))
            exit(0)
        }
        // `Hush -status` prints the devices and listeners, for bug reports.
        if CommandLine.arguments.contains("-status") {
            for d in Audio.inputDevices() {
                print("\(d.name) [\(d.uid)]: \(d.hasMuteSwitch ? "mute switch" : d.hasVolume ? "volume only" : "no controls")\(d.isSilent ? ", silent" : "")")
            }
            let l = Listeners.merge(Audio.listeners(), excludingBundleID: Bundle.main.bundleIdentifier)
            print(Listeners.sentence(l, muted: false))
            exit(0)
        }
        // `Hush -selftest` mutes every device, checks it's silent, unmutes and checks it's restored.
        if CommandLine.arguments.contains("-selftest") {
            var book = MuteBook(muted: true)
            let before = Audio.inputDevices()
            book.plan(before).forEach(Audio.apply)
            let during = Audio.inputDevices()
            book.muted = false
            book.plan(during).forEach(Audio.apply)
            let after = Audio.inputDevices()
            var ok = true
            for d in before where d.isMutable {
                let m = during.first { $0.uid == d.uid }, a = after.first { $0.uid == d.uid }
                let silent = m?.isSilent == true
                let restored = a?.isMuted == d.isMuted && abs((a?.volume ?? 0) - (d.volume ?? 0)) < 0.01
                print("\(d.name): muted \(silent ? "✓" : "✗"), restored \(restored ? "✓" : "✗")")
                ok = ok && silent && restored
            }
            exit(ok ? 0 : 1)
        }
    }
}
