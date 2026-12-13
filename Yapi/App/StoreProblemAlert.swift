import Cocoa
import SwiftUI
import SwiftData

/// Shown at launch, and only then, when the saved tasks could not be opened.
/// Says so in plain words, offers the file in Finder, and quits when he
/// chooses. It never deletes, moves, resets or rewrites the store.
enum StoreProblemAlert {
    static func present(_ failure: ModelStore.LoadFailure) {
        // Yapi normally has no Dock icon. Without the menu bar item there
        // would be no way back to this message after clicking Finder, so it
        // gets a Dock icon until it quits.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()

        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = Copy.storeProblemTitle
        alert.informativeText = Copy.storeProblemMessage
        alert.addButton(withTitle: Copy.storeProblemShowFile)
        let quit = alert.addButton(withTitle: Copy.storeProblemQuit)
        quit.keyEquivalent = "\u{1b}"
        alert.accessoryView = detailsView(for: failure)

        // "Show the file" keeps the message up, so he can still read or copy
        // the details. Only Quit ends it.
        while alert.runModal() == .alertFirstButtonReturn {
            revealStore(failure.storeURL)
        }
        NSApp.terminate(nil)
    }

    /// Selects the store (or the nearest folder that exists) in Finder.
    /// Read-only: Finder only shows it.
    static func revealStore(_ storeURL: URL) {
        let path = StoreFailureLogic.itemToReveal(storePath: storeURL.path) {
            FileManager.default.fileExists(atPath: $0)
        }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    /// The error text in a small, selectable secondary line.
    private static func detailsView(for failure: ModelStore.LoadFailure) -> NSView {
        let details = StoreFailureLogic.details(localized: failure.localizedDescription, debug: failure.debugDescription)
        let field = NSTextField(wrappingLabelWithString: Copy.storeProblemDetails + "\n" + details)
        field.isSelectable = true
        field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        field.textColor = .secondaryLabelColor
        field.preferredMaxLayoutWidth = 300
        field.frame = NSRect(x: 0, y: 0, width: 300, height: field.fittingSize.height)
        return field
    }
}

/// A scene's view with the shared store. The view is only built when the
/// store opened. When it could not be opened nothing inside is created (no
/// view, no service it holds, no query); the app is only showing
/// StoreProblemAlert and will quit.
struct StoreGate<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let container = ModelStore.container {
            content().modelContainer(container)
        } else {
            Color.clear.frame(width: 1, height: 1)
        }
    }
}
