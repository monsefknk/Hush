import AppKit
import HushKit
import SwiftUI

/// `Hush -snapshot <folder>` renders the README images from sample data and exits.
@MainActor
enum Snapshots {
    static func render(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let mic = InputDevice(id: 1, uid: "a", name: "MacBook Pro Microphone", hasMuteSwitch: true, hasVolume: true, isMuted: true)
        let usb = InputDevice(id: 2, uid: "b", name: "Shure MV7", hasMuteSwitch: false, hasVolume: true, volume: 0)
        let phone = InputDevice(id: 3, uid: "c", name: "iPhone Microphone", hasMuteSwitch: false, hasVolume: false)
        let listeners = [
            Listener(pid: 1, bundleID: "com.apple.FaceTime", appPath: "/System/Applications/FaceTime.app", name: "FaceTime"),
            Listener(pid: 2, bundleID: "com.apple.Safari", appPath: "/Applications/Safari.app", name: "Safari"),
        ]
        var live = [mic, usb]
        live[0].isMuted = false
        live[1].volume = 0.6
        let settings = AnyView(SettingsPreview())
        let shots: [(String, AnyView)] = [
            ("muted", AnyView(MenuView(content: MenuContent(muted: true, devices: [mic, usb, phone], listeners: listeners, shortcut: "⌃⌥M"), settings: settings))),
            ("live", AnyView(MenuView(content: MenuContent(muted: false, devices: live, listeners: [listeners[0]], shortcut: "⌃⌥M"), settings: settings))),
            ("hud", AnyView(HStack(spacing: 16) { HUDView(muted: true); HUDView(muted: false) }.padding(20))),
        ]
        for (name, view) in shots {
            for dark in [false, true] {
                let v = view.background(dark ? Color(white: 0.16) : Color(white: 0.96))
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                write(v, dark: dark, to: folder.appending(path: "\(name)-\(dark ? "dark" : "light").png"))
            }
        }
    }

    /// Draws through a real off-screen window: ImageRenderer dims text in an agent app that is never active.
    private static func write(_ view: some View, dark: Bool, to url: URL) {
        let host = NSHostingView(rootView: view)
        host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let size = host.fittingSize
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = size
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }
}

/// The settings row with fixed values, so screenshots don't depend on this Mac's preferences.
private struct SettingsPreview: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker("Shortcut", selection: .constant("⌃⌥M")) { Text("⌃⌥M").tag("⌃⌥M") }.fixedSize()
                Spacer()
                Button("Quit") {}
            }
            HStack(spacing: 14) {
                Toggle("Sound", isOn: .constant(true))
                Toggle("Start muted", isOn: .constant(false))
                Toggle("Open at login", isOn: .constant(true))
            }
            .toggleStyle(.checkbox)
        }
        .font(.caption)
    }
}
