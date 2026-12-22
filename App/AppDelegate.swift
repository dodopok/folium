import CloudKit
import UIKit

/// SwiftUI has no hook for iCloud invitations, so they are received here and forwarded.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication, configurationForConnecting session: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let metadata = options.cloudKitShareMetadata { InvitationInbox.shared.receive(metadata) }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        InvitationInbox.shared.receive(metadata)
    }
}

/// Holds an invitation until the app is ready to accept it.
@MainActor @Observable
final class InvitationInbox {
    static let shared = InvitationInbox()

    private(set) var pending: CKShare.Metadata?
    /// Waits for a yes, because the shared library takes the place of the one on this phone.
    var isAsking = false

    func receive(_ metadata: CKShare.Metadata) { pending = metadata }

    func take() -> CKShare.Metadata? {
        defer { pending = nil }
        return pending
    }
}
