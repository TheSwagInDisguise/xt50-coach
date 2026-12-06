import SwiftUI

@main
struct XT50CoachApp: App {
    init() {
        Theme.registerFonts()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(Theme.signalText)
        }
    }
}
