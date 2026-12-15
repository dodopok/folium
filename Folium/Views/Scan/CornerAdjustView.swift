import SwiftUI

/// A foto com os quatro cantos arrastáveis e uma lupa para acertar a pontaria.
struct CornerAdjustView: View {
    var image: UIImage
    @Binding var quad: Quad
    @State private var dragging: Int?

    var body: some View {
        GeometryReader { geo in
            let rect = fitted(in: geo.size)
            ZStack(alignment: .topLeading) {
                Image(uiImage: image)
                    .resizable()
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)

                shade(rect)
                    .fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)

                outline(rect)
                    .stroke(Theme.amber, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
                    .allowsHitTesting(false)

                ForEach(0..<4, id: \.self) { index in
                    handle(index, rect)
                }

                if let dragging {
                    loupe(for: quad[dragging], rect: rect)
                        .position(x: geo.size.width / 2, y: 56)
                        .allowsHitTesting(false)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: dragging)
        }
        .sensoryFeedback(.selection, trigger: dragging)
    }

    private func fitted(in size: CGSize) -> CGRect {
        let imageSize = image.size
        guard imageSize.width > 0, imageSize.height > 0, size.width > 0, size.height > 0 else { return .zero }
        let ratio = min(size.width / imageSize.width, size.height / imageSize.height)
        let width = imageSize.width * ratio
        let height = imageSize.height * ratio
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }

    private func place(_ unit: CGPoint, _ rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + unit.x * rect.width, y: rect.minY + unit.y * rect.height)
    }

    private func outline(_ rect: CGRect) -> Path {
        var path = Path()
        let points = quad.points.map { place($0, rect) }
        path.move(to: points[0])
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }

    private func shade(_ rect: CGRect) -> Path {
        var path = Path(rect)
        path.addPath(outline(rect))
        return path
    }

    private func handle(_ index: Int, _ rect: CGRect) -> some View {
        let active = dragging == index
        return Circle()
            .fill(Theme.amber.opacity(active ? 0.35 : 0.9))
            .overlay(Circle().strokeBorder(Theme.cream, lineWidth: 2))
            .frame(width: 30, height: 30)
            .scaleEffect(active ? 1.5 : 1)
            .contentShape(Circle().inset(by: -14))
            .position(place(quad[index], rect))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard rect.width > 0, rect.height > 0 else { return }
                        dragging = index
                        quad[index] = CGPoint(
                            x: (value.location.x - rect.minX) / rect.width,
                            y: (value.location.y - rect.minY) / rect.height
                        )
                    }
                    .onEnded { _ in dragging = nil }
            )
            .accessibilityLabel("Canto \(index + 1)")
    }

    private func loupe(for unit: CGPoint, rect: CGRect) -> some View {
        let zoom: CGFloat = 3
        let width = rect.width * zoom
        let height = rect.height * zoom
        return Image(uiImage: image)
            .resizable()
            .frame(width: width, height: height)
            .offset(x: (0.5 - unit.x) * width, y: (0.5 - unit.y) * height)
            .frame(width: 96, height: 96)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Theme.amber, lineWidth: 3))
            .overlay {
                Image(systemName: "plus").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.amber)
            }
            .shadow(radius: 10)
    }
}
