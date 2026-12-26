import SwiftUI
import QAppCore

@main
struct QAppApp: App {
    @State private var store = StudyStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(MiuixColors.primary)
        }
    }
}
