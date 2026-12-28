import SwiftUI

@main
struct RefereaderApp: App {
    @State private var library = Self.library()

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .environment(library)
        }
    }

    private static func library() -> Library {
        #if DEBUG
        if Demo.isOn { return Demo.library() }
        #endif
        return Library()
    }
}
