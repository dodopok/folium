import CloudKit
import SwiftUI

/// Apple's own invitation screen: picks the person and sends the link through Messages.
struct CloudSharingSheet: UIViewControllerRepresentable {
    let share: CKShare
    let container: CKContainer
    let title: String
    let onStop: () -> Void
    let onChange: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowPrivate, .allowReadWrite]
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: UICloudSharingController, context: Context) {}

    final class Coordinator: NSObject, UICloudSharingControllerDelegate {
        private let sheet: CloudSharingSheet
        init(_ sheet: CloudSharingSheet) { self.sheet = sheet }

        func itemTitle(for controller: UICloudSharingController) -> String? { sheet.title }

        func cloudSharingController(
            _ controller: UICloudSharingController, failedToSaveShareWithError error: Error
        ) { sheet.onChange() }

        func cloudSharingControllerDidSaveShare(_ controller: UICloudSharingController) { sheet.onChange() }
        func cloudSharingControllerDidStopSharing(_ controller: UICloudSharingController) { sheet.onStop() }
    }
}
