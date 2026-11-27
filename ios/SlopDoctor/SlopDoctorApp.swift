import SwiftUI

@main
struct SlopDoctorApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(model)
                .tint(Theme.ink)
        }
    }
}
