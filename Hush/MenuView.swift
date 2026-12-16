import HushKit
import SwiftUI

struct MenuContent {
    var muted: Bool
    var devices: [InputDevice]
    var listeners: [Listener]
    var shortcut: String
}

struct MenuView: View {
    var content: MenuContent
    var toggle: () -> Void = {}
    var settings: AnyView = AnyView(EmptyView())

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 12) {
                    Image(systemName: content.muted ? "mic.slash.fill" : "mic.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 44, height: 44)
                        .background(content.muted ? Color.red : Color.green, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(content.muted ? "Microphones muted" : "Microphones live").font(.headline)
                        Text(content.muted ? "Tap \(content.shortcut) to go live, or hold it to talk."
                                           : "Tap \(content.shortcut) to mute, or hold it to cough.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(14)

            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("LISTENING NOW").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(Listeners.sentence(content.listeners, muted: content.muted)).font(.callout)
                ForEach(content.listeners) { l in
                    HStack(spacing: 8) {
                        AppIcon(path: l.appPath).frame(width: 20, height: 20)
                        Text(l.name)
                        Spacer()
                        Circle().fill(content.muted ? Color.secondary : Color.orange).frame(width: 7, height: 7)
                    }
                }
            }
            .padding(14)

            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Text("MICROPHONES").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(content.devices, id: \.id) { d in
                    HStack {
                        Text(d.name).lineLimit(1)
                        Spacer()
                        if !d.isMutable {
                            Text("can't be muted").font(.caption).foregroundStyle(.orange)
                                .help("This device has no mute switch or input volume Hush can control.")
                        } else {
                            Image(systemName: d.isSilent ? "mic.slash" : "mic")
                                .foregroundStyle(d.isSilent ? Color.secondary : Color.primary)
                        }
                    }
                    .font(.callout)
                }
            }
            .padding(14)

            Divider()
            settings.padding(.horizontal, 14).padding(.vertical, 10)
        }
        .frame(width: 330)
    }
}

struct AppIcon: View {
    var path: String?
    var body: some View {
        if let path {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable()
        } else {
            Image(systemName: "terminal.fill").resizable().scaledToFit().foregroundStyle(.secondary)
        }
    }
}

struct SettingsRow: View {
    @Bindable var controller: Controller

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker("Shortcut", selection: $controller.shortcut) {
                    ForEach(Shortcut.all) { Text($0.label).tag($0) }
                }
                .fixedSize()
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
            }
            HStack(spacing: 14) {
                Toggle("Sound", isOn: $controller.playsSound)
                Toggle("Start muted", isOn: $controller.startsMuted)
                Toggle("Open at login", isOn: Binding(get: { controller.opensAtLogin }, set: { controller.opensAtLogin = $0 }))
            }
            .toggleStyle(.checkbox)
        }
        .font(.caption)
    }
}
