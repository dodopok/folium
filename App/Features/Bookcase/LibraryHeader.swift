import SwiftUI

/// Library name, random pick, title and the switch between bookcase and covers.
struct LibraryHeader: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppRouter.self) private var router
    @Environment(CloudSync.self) private var cloud
    let caption: String

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                householdButton
                Spacer()
                CircleButton(icon: .shuffle, label: "Sortear um livro") { router.locateRandomBook(in: library) }
            }
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    ScreenTitle("Nossos livros")
                    Text(caption)
                        .font(.system(size: 14))
                        .foregroundStyle(Color(hex: "A6A6AF"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .contentTransition(.numericText())
                        .animation(.quick, value: caption)
                }
                Spacer(minLength: 8)
                modeSwitch
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
    }

    private var householdButton: some View {
        Button {
            router.path.append(.household)
        } label: {
            HStack(spacing: 10) {
                HStack(spacing: -8) {
                    Avatar(name: library.profile.name, isCurrentUser: true, size: 32)
                    Avatar(name: cloud.partner?.name ?? "", isCurrentUser: false, size: 32)
                        .background { Circle().fill(.black).padding(-2) }
                }
                Text(library.info.name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(.pressable)
        .accessibilityLabel("\(library.info.name), quem participa e ajustes")
    }

    private var modeSwitch: some View {
        SegmentedPicker(
            options: [false, true], selection: showsCovers, cornerRadius: 13,
            accessibilityLabel: { $0 ? "Ver capas" : "Ver na estante" }
        ) { showsCovers, isSelected in
            IconView(showsCovers ? .grid : .spines, size: 19)
                .foregroundStyle(isSelected ? .black : Color.textSecondary)
                .frame(width: 46, height: 38)
        }
    }

    private var showsCovers: Binding<Bool> {
        Binding {
            router.showsCovers
        } set: { showsCovers in
            if showsCovers { router.bookcase.clearSelection() }
            router.showsCovers = showsCovers
        }
    }
}

/// Initial of a person, or a silhouette while the name is unknown.
struct Avatar: View {
    let name: String
    let isCurrentUser: Bool
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(isCurrentUser ? Color.highlight : .track)
            if let initial = name.first {
                Text(String(initial).uppercased()).font(.system(size: size * 0.44, weight: .semibold))
            } else {
                IconView(.person, size: size * 0.53)
            }
        }
        .foregroundStyle(isCurrentUser ? .black : .white)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
