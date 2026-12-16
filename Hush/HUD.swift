import AppKit
import SwiftUI

/// A small "Muted" / "Live" badge near the bottom of the screen, like the volume HUD. It ignores the
/// mouse and never takes focus.
@MainActor
final class HUD {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?

    func show(muted: Bool) {
        let panel = self.panel ?? make()
        self.panel = panel
        (panel.contentView as? NSHostingView<HUDView>)?.rootView = HUDView(muted: muted)
        if let screen = NSScreen.main {
            let size = panel.frame.size
            panel.setFrameOrigin(NSPoint(x: screen.frame.midX - size.width / 2, y: screen.visibleFrame.minY + 120))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()
        hideWork?.cancel()
        let work = DispatchWorkItem { [weak panel] in
            NSAnimationContext.runAnimationGroup { $0.duration = 0.25; panel?.animator().alphaValue = 0 }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9, execute: work)
    }

    private func make() -> NSPanel {
        let host = NSHostingView(rootView: HUDView(muted: true))
        host.frame = NSRect(x: 0, y: 0, width: 168, height: 56)
        let p = NSPanel(contentRect: host.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.contentView = host
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        return p
    }
}

struct HUDView: View {
    var muted: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(muted ? Color.red : Color.green)
            Text(muted ? "Muted" : "Live").font(.system(size: 17, weight: .semibold))
        }
        .frame(width: 168, height: 56)
        .background(.regularMaterial, in: Capsule())
    }
}
