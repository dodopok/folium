import SwiftUI
import PhotosUI
import UIKit

/// Câmera do sistema. No simulador não existe, por isso sempre há também o botão de Fotos.
struct CameraPicker: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// Dois botões, Câmera e Fotos, que devolvem a imagem já com a orientação corrigida.
struct ImageSourceButtons: View {
    var cameraTitle = "Fotografar"
    var onImage: (UIImage) -> Void

    @State private var showCamera = false
    @State private var item: PhotosPickerItem?
    @State private var loading = false

    var body: some View {
        VStack(spacing: 10) {
            if CameraPicker.isAvailable {
                Button {
                    showCamera = true
                } label: {
                    Label(cameraTitle, systemImage: "camera.fill")
                }
                .buttonStyle(CozyButtonStyle())
            }
            PhotosPicker(selection: $item, matching: .images) {
                HStack {
                    if loading { ProgressView().tint(Theme.cream) }
                    Label("Escolher das Fotos", systemImage: "photo.on.rectangle")
                }
            }
            .buttonStyle(CozyButtonStyle(filled: !CameraPicker.isAvailable))
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in onImage(image.normalized(maxSide: 2600)) }
                .ignoresSafeArea()
        }
        .onChange(of: item) { _, new in
            guard let new else { return }
            loading = true
            Task {
                let data = try? await new.loadTransferable(type: Data.self)
                loading = false
                item = nil
                if let data, let image = UIImage(data: data) {
                    onImage(image.normalized(maxSide: 2600))
                }
            }
        }
    }
}
