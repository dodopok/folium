import SwiftUI

struct TabBar: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        HStack(spacing: 0) {
            item(.bookcase, icon: .spines, title: "Estante")
            item(.collections, icon: .collections, title: "Coleções")
            addButton
            item(.search, icon: .search, title: "Buscar")
            item(.comics, icon: .comics, title: "Gibis")
        }
        .frame(height: 64)
        .background(Color(hex: "E3E3E7"), in: Capsule())
        .shadow(color: .black.opacity(0.5), radius: 15, y: 8)
        .sensoryFeedback(.selection, trigger: router.tab)
    }

    private var addButton: some View {
        Button {
            Haptics.light()
            router.capture = CaptureRequest(mode: router.tab == .comics ? .comics : .book)
        } label: {
            IconView(.plus, size: 24, weight: 2)
                .foregroundStyle(.white)
                .frame(width: 50, height: 50)
                .background(.black, in: Circle())
        }
        .buttonStyle(.pressable)
        .padding(.horizontal, 6)
        .accessibilityLabel("Adicionar")
    }

    private func item(_ tab: AppRouter.Tab, icon: Icon, title: String) -> some View {
        let isSelected = router.tab == tab
        return Button {
            router.select(tab)
        } label: {
            VStack(spacing: 1) {
                IconView(icon, size: 22, weight: isSelected ? 2.1 : 1.9).frame(height: 26)
                Text(title).font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Color.black : Color(hex: "5A5A62"))
            .scaleEffect(isSelected ? 1 : 0.96)
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .animation(.quick, value: isSelected)
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct ToastView: View {
    let toast: AppRouter.Toast

    var body: some View {
        HStack(spacing: 12) {
            IconView(.check, size: 18, weight: 2.6)
                .foregroundStyle(.black)
                .frame(width: 32, height: 32)
                .background(Color.success, in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(toast.title).font(.system(size: 16, weight: .semibold))
                Text(toast.detail).font(.system(size: 14)).foregroundStyle(Color.textBody).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(Color.field, in: RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.6), radius: 15, y: 10)
        .accessibilityElement(children: .combine)
    }
}
