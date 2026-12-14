import SwiftUI
@main struct Horizon: App {
    @StateObject private var session = Session()
    @Environment(\.scenePhase) private var phase
    var body: some Scene {
        WindowGroup {
            Dashboard(session: session)
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
                .onChange(of: phase) { _, value in session.focus(value == .active) }
        }
    }
}
