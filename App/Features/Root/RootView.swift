import SwiftUI

struct RootView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @Namespace private var transition

    var body: some View {
        @Bindable var router = router
        ZStack {
            Color.black.ignoresSafeArea()
            if library.isOpen {
                NavigationStack(path: $router.path) {
                    TabContent(transition: transition)
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: AppRouter.Route.self) { route in
                            destination(route)
                                .toolbar(.hidden, for: .navigationBar)
                                .background(Color.black.ignoresSafeArea())
                        }
                }
                .overlay(alignment: .bottom) { BottomBar() }
                .transition(.opacity)
            } else {
                OnboardingScreen().transition(.opacity)
            }
        }
        .fullScreenCover(item: $router.capture) { CaptureScreen(request: $0) }
        .animation(.easeOut(duration: 0.35), value: library.isOpen)
        .dismissesKeyboardOnOutsideTap()
        .preferredColorScheme(.dark)
        .tint(.white)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    @ViewBuilder
    private func destination(_ route: AppRouter.Route) -> some View {
        switch route {
        case .book(let id, let transitionID):
            BookScreen(bookID: id).navigationTransition(.zoom(sourceID: transitionID, in: transition))
        case .rarities: RaritiesScreen(transition: transition).statusBarFade()
        case .group(let group): BookGroupScreen(group: group, transition: transition).statusBarFade()
        case .household: HouseholdScreen().statusBarFade()
        }
    }
}

private struct TabContent: View {
    @Environment(AppRouter.self) private var router
    let transition: Namespace.ID

    var body: some View {
        let showsBookcase = router.tab == .bookcase && !router.showsCovers
        ZStack {
            // The bookcase stays mounted, so coming back finds it exactly where it was.
            BookcaseScreen(transition: transition)
                .opacity(showsBookcase ? 1 : 0)
                .allowsHitTesting(showsBookcase)
                .accessibilityHidden(!showsBookcase)
            Group {
                switch router.tab {
                case .bookcase: if router.showsCovers { CoversScreen(transition: transition) }
                case .collections: CollectionsScreen(transition: transition)
                case .search: SearchScreen(transition: transition)
                case .comics: ComicsScreen()
                }
            }
            .statusBarFade()
            .background(.black)
            .transition(.opacity)
        }
        .animation(.easeOut(duration: 0.18), value: router.tab)
        .animation(.easeOut(duration: 0.18), value: router.showsCovers)
        .overlay(alignment: .bottom) {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.9), location: 0.6)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 120)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }
}

private struct BottomBar: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        ZStack(alignment: .bottom) {
            if router.showsTabBar {
                TabBar().transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let toast = router.toast {
                ToastView(toast: toast)
                    .padding(.bottom, router.showsTabBar ? 76 : 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onTapGesture { router.dismissToast() }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, -8)
        .animation(.sheet, value: router.showsTabBar)
        // Fills the height so the bar stays behind the keyboard instead of riding on top of it.
        .frame(maxHeight: .infinity, alignment: .bottom)
        .ignoresSafeArea(.keyboard)
    }
}

/// Keeps the swipe back from the edge even with the navigation bar hidden.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
