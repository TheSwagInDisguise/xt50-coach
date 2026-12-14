import SwiftUI
import UIKit

@main
struct XT50CoachApp: App {
    init() {
        Theme.registerFonts()
        // Navigation titles in the same mono as the rest of the app.
        if Theme.fontsRegistered, let title = UIFont(name: "JetBrainsMono-Bold", size: 16),
           let large = UIFont(name: "JetBrainsMono-Bold", size: 30) {
            let bar = UINavigationBar.appearance()
            bar.titleTextAttributes = [.font: title]
            bar.largeTitleTextAttributes = [.font: large]
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(Theme.signalText)
        }
    }
}
