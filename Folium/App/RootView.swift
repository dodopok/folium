import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AppState.self) private var app
    @Environment(\.modelContext) private var ctx

    var body: some View {
        @Bindable var app = app
        ZStack {
            CozyBackground()
            tab(.shelf) { ShelfView() }
            tab(.collections) { CollectionsView() }
            tab(.comics) { ComicsView() }
            tab(.journey) { JourneyView() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { CozyTabBar() }
        .overlay(alignment: .top) { ToastLayer() }
        .overlay { LeafBurst(trigger: app.burst) }
        .sheet(isPresented: $app.showScan) { ScanHubView() }
        .sensoryFeedback(.success, trigger: app.burst)
        .sensoryFeedback(.selection, trigger: app.tab)
        .task { Seed.ensure(ctx) }
    }

    /// As abas ficam vivas para não perder rolagem nem navegação ao trocar.
    private func tab<Content: View>(_ which: AppTab, @ViewBuilder content: () -> Content) -> some View {
        let active = app.tab == which
        return content()
            .opacity(active ? 1 : 0)
            .scaleEffect(active ? 1 : 0.985)
            .allowsHitTesting(active)
            .accessibilityHidden(!active)
            .animation(.easeOut(duration: 0.2), value: active)
    }
}

struct CozyTabBar: View {
    @Environment(AppState.self) private var app
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 0) {
            item(.shelf)
            item(.collections)
            scanButton
            item(.comics)
            item(.journey)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private func item(_ tab: AppTab) -> some View {
        let active = app.tab == tab
        return Button {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) { app.tab = tab }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.symbol)
                    .font(.system(size: 19, weight: .semibold))
                    .symbolEffect(.bounce, value: active)
                Text(tab.title).font(Theme.text(11, .semibold))
            }
            .foregroundStyle(active ? Theme.amber : Theme.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background {
                if active {
                    Capsule().fill(Theme.amber.opacity(0.14)).matchedGeometryEffect(id: "pill", in: pill)
                }
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(tab.title)
    }

    private var scanButton: some View {
        Button {
            app.showScan = true
        } label: {
            Image(systemName: "camera.viewfinder")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Theme.bg)
                .frame(width: 58, height: 58)
                .background(Theme.amber, in: Circle())
                .shadow(color: Theme.amber.opacity(0.45), radius: 12, y: 4)
                .offset(y: -14)
        }
        .buttonStyle(PressStyle(scale: 0.88))
        .frame(maxWidth: .infinity)
        .accessibilityLabel("Cadastrar")
    }
}

struct ToastLayer: View {
    @Environment(AppState.self) private var app

    var body: some View {
        VStack {
            if let toast = app.toast {
                HStack(spacing: 10) {
                    if toast.leaves > 0 {
                        Label("+\(toast.leaves)", systemImage: "leaf.fill")
                            .font(Theme.text(15, .bold))
                            .foregroundStyle(Theme.sage)
                    }
                    Text(toast.text)
                        .font(Theme.text(15, .semibold))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(2)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Theme.panel, in: Capsule())
                .overlay(Capsule().strokeBorder(Theme.amber.opacity(0.5), lineWidth: 1))
                .shadow(color: .black.opacity(0.4), radius: 14, y: 6)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(toast.id)
                .task(id: toast.id) {
                    try? await Task.sleep(for: .seconds(2.6))
                    if app.toast?.id == toast.id { app.toast = nil }
                }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: app.toast)
        .allowsHitTesting(false)
    }
}

/// Folhas que sobem quando a casa ganha pontos.
struct LeafBurst: View {
    var trigger: Int
    @State private var start: Date?

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { timeline in
            Canvas { context, size in
                guard let start else { return }
                let elapsed = timeline.date.timeIntervalSince(start)
                guard elapsed < 1.9 else { return }
                let leaf = context.resolve(Text("🍃").font(.system(size: 26)))
                for index in 0..<20 {
                    let seed = Double((index * 7919 + trigger * 104729) % 1000) / 1000
                    let other = Double((index * 3571 + trigger * 7907) % 1000) / 1000
                    let progress = min(1, elapsed / (1.2 + seed * 0.7))
                    let eased = 1 - pow(1 - progress, 3)
                    let x = size.width * (0.5 + (other - 0.5) * 0.9 * eased) + sin(elapsed * 4 + seed * 6) * 14
                    let y = size.height * 0.82 - eased * size.height * (0.35 + seed * 0.4)
                    var layer = context
                    layer.opacity = max(0, 1 - progress * progress)
                    layer.translateBy(x: x, y: y)
                    layer.rotate(by: .radians(elapsed * (2 + seed * 3) * (index.isMultiple(of: 2) ? 1 : -1)))
                    layer.draw(leaf, at: .zero)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onChange(of: trigger) {
            start = Date()
            Task {
                try? await Task.sleep(for: .seconds(2))
                start = nil
            }
        }
    }
}
