import PhotosUI
import SwiftUI

/// One photo, from the system camera or from the photo library.
struct PhotoSourceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let onPick: (UIImage) -> Void
    @State private var selection: PhotosPickerItem?
    @State private var showsCamera = false

    var body: some View {
        SheetScaffold(title: title) {
            VStack(spacing: 10) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    PillButton(title: "Tirar a foto") { showsCamera = true }
                }
                PhotosPicker(selection: $selection, matching: .images) {
                    Text("Escolher das Fotos")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 54)
                        .background(Color.control, in: Capsule())
                }
                .tint(.blue)
                .buttonStyle(.pressable)
            }
            .padding(18)
        }
        .presentationDetents([.height(230)])
        .fullScreenCover(isPresented: $showsCamera) {
            SystemCamera { photo in
                showsCamera = false
                if let photo { finish(photo) }
            }
            .ignoresSafeArea()
        }
        .onChange(of: selection) {
            Task { if let photo = await selection?.loadPhoto() { finish(photo) } }
        }
    }

    private func finish(_ photo: UIImage) {
        onPick(photo)
        dismiss()
    }
}

/// Largest photo worth keeping in memory, the same size Claude can see.
enum PhotoLimits {
    static let longestSide: CGFloat = 2576
}

extension PhotosPickerItem {
    func loadPhoto() async -> UIImage? {
        guard let data = try? await loadTransferable(type: Data.self) else { return nil }
        return UIImage(data: data)?.resized(longestSide: PhotoLimits.longestSide)
    }
}

private struct SystemCamera: UIViewControllerRepresentable {
    let onFinish: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let onFinish: (UIImage?) -> Void
        init(_ onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            onFinish((info[.originalImage] as? UIImage)?.resized(longestSide: PhotoLimits.longestSide))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onFinish(nil) }
    }
}
