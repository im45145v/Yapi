import SwiftUI
import AppKit

/// Tells its owner which window it sits in (nil when it leaves one). Draws
/// nothing, and never opens, shows or focuses a window.
struct HostWindowReader: NSViewRepresentable {
    let onWindow: (NSWindow?) -> Void

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: ReaderView, context: Context) {
        nsView.onWindow = onWindow
        if let window = nsView.window { onWindow(window) }
    }

    final class ReaderView: NSView {
        var onWindow: ((NSWindow?) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            onWindow?(window)
        }
    }
}

/// The menu bar window (weak, so it is never kept alive here) and when the
/// last visit was counted. A class held in @State: changing it never
/// redraws the view.
final class MenuWindowBox {
    weak var window: NSWindow?
    var lastVisit: Date?
}
