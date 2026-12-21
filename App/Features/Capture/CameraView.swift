import AVFoundation
import SwiftUI

/// Live image with the brackets around the cover.
struct CameraView: View {
    let camera: CameraController
    /// Where the brackets rest while there is no cover, as a part of the view.
    var restingFrame = CGRect(x: 0.2, y: 0.24, width: 0.6, height: 0.42)
    var showsBrackets = true
    var bracketColor = Color.white

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                switch camera.availability {
                case .ready: CameraPreview(session: camera.session)
                case .checking: Color.black
                case .denied:
                    message(
                        "O Folium não pode usar a câmera", "Libere em Ajustes, Folium, Câmera, ou escolha uma foto.")
                case .missing: message("Câmera indisponível", "Escolha uma imagem das Fotos.")
                }
                if showsBrackets, camera.availability == .ready { brackets(in: geometry.size) }
            }
        }
        .task { await camera.start() }
    }

    private func brackets(in size: CGSize) -> some View {
        let frame =
            camera.coverOutline.map {
                AspectFill.frame(of: $0, imageAspectRatio: CameraController.frameAspectRatio, in: size)
            }
            ?? CGRect(
                x: restingFrame.minX * size.width, y: restingFrame.minY * size.height,
                width: restingFrame.width * size.width, height: restingFrame.height * size.height)
        return CornerBrackets()
            .stroke(bracketColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            .frame(width: frame.width + 24, height: frame.height + 24)
            .position(x: frame.midX, y: frame.midY)
            .opacity(camera.coverOutline == nil ? 0.55 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: frame)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func message(_ title: String, _ detail: String) -> some View {
        EmptyMessage(title: title, detail: detail)
            .frame(maxHeight: .infinity)
            .background(Color.shelfNiche)
    }
}

private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}

/// Four rounded corners.
struct CornerBrackets: Shape {
    var armLength: CGFloat = 16
    var cornerRadius: CGFloat = 12

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let reach = cornerRadius + armLength
        for (horizontal, vertical) in [(false, false), (true, false), (true, true), (false, true)] {
            let corner = CGPoint(x: horizontal ? rect.maxX : rect.minX, y: vertical ? rect.maxY : rect.minY)
            let toCenter = CGPoint(x: horizontal ? -1.0 : 1.0, y: vertical ? -1.0 : 1.0)
            path.move(to: CGPoint(x: corner.x, y: corner.y + toCenter.y * reach))
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + toCenter.y * cornerRadius))
            path.addQuadCurve(
                to: CGPoint(x: corner.x + toCenter.x * cornerRadius, y: corner.y), control: corner)
            path.addLine(to: CGPoint(x: corner.x + toCenter.x * reach, y: corner.y))
        }
        return path
    }
}

/// Where a part of an image appears when the image fills a view.
enum AspectFill {
    static func frame(of box: CGRect, imageAspectRatio: CGFloat, in size: CGSize) -> CGRect {
        let isWider = imageAspectRatio > size.width / size.height
        let width = isWider ? size.height * imageAspectRatio : size.width
        let height = isWider ? size.height : size.width / imageAspectRatio
        return CGRect(
            x: (size.width - width) / 2 + box.minX * width, y: (size.height - height) / 2 + box.minY * height,
            width: box.width * width, height: box.height * height)
    }
}

/// Short status over the live image.
struct CameraStatus: View {
    let text: String
    var isBusy = false

    var body: some View {
        HStack(spacing: 8) {
            if isBusy { ProgressView().controlSize(.small).tint(.white) }
            Text(text).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(Color(hex: "141416").opacity(0.82), in: Capsule())
        .contentTransition(.opacity)
        .animation(.quick, value: text)
        .accessibilityAddTraits(.updatesFrequently)
    }
}
