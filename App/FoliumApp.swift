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
                    .task(id: invitations.pending?.share.recordID) { await receiveInvitation() }
                    .alert("Abrir a biblioteca compartilhada?", isPresented: isAskingAboutInvitation) {
                        Button("Agora não", role: .cancel) { _ = invitations.take() }
                        Button("Abrir a compartilhada", role: .destructive) { Task { await acceptInvitation() } }
                    } message: {
                        Text(invitationWarning)
                    }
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

    private var isAskingAboutInvitation: Binding<Bool> {
        Binding(get: { invitations.isAsking }, set: { invitations.isAsking = $0 })
    }

    private var invitationWarning: String {
        let count = counted(environment.library.books.count, "livro", "livros")
        return "Ela toma o lugar da biblioteca deste iPhone, que tem \(count). O que foi mudado só aqui se perde. "
            + "Para guardar uma lista antes, toque em Agora não, exporte o CSV em Ajustes e abra o convite de novo."
    }

    private func receiveInvitation() async {
        guard let metadata = invitations.pending else { return }
        switch environment.cloud.effect(of: metadata) {
        case .nothing:
            _ = invitations.take()
        case .opens:
            // In a task of its own: taking the invitation changes the id of the task that called this, and cancels it.
            Task { await acceptInvitation() }
        case .replaces:
            // The question cannot appear over the camera, which takes a moment to leave.
            if environment.router.capture != nil {
                environment.router.capture = nil
                try? await Task.sleep(for: .milliseconds(600))
            }
            invitations.isAsking = true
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
