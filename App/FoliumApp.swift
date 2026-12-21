import SwiftUI

@main
struct FoliumApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var environment = AppEnvironment()
    private let invitations = InvitationInbox.shared

    var body: some Scene {
        WindowGroup {
            if AppEnvironment.isRunningTests {
                Color.black
            } else {
                RootView()
                    .environment(environment.library)
                    .environment(environment.cloud)
                    .environment(environment.router)
                    .environment(\.bookIdentifier, environment.identifier)
                    .task(id: invitations.pending != nil) { await acceptInvitation() }
                    .onChange(of: environment.library.isOpen, initial: true) {
                        Task { await environment.cloud.start() }
                    }
            }
        }
        .onChange(of: scenePhase) {
            switch scenePhase {
            case .active: Task { await environment.cloud.syncNow() }
            case .background: environment.library.saveNow()
            default: break
            }
        }
    }

    private func acceptInvitation() async {
        guard let metadata = invitations.take() else { return }
        await environment.cloud.accept(metadata)
    }
}

extension EnvironmentValues {
    @Entry var bookIdentifier: BookIdentifier?
}
