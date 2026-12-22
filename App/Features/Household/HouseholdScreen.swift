import CloudKit
import SwiftUI

/// Who shares the library, what each one did, and the few settings there are.
struct HouseholdScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(CloudSync.self) private var cloud
    @State private var serverStatus: ServerStatus?
    @State private var invitation: Invitation?
    @State private var isPreparingInvitation = false
    @State private var failure: String?
    @State private var editing: EditableName?
    @State private var newName = ""
    @State private var userName = ""
    @State private var isConfirmingCopy = false

    private struct Invitation: Identifiable {
        let share: CKShare
        var id: String { share.recordID.recordName }
    }

    private enum EditableName: String {
        case user, library
        var title: String { self == .user ? "Seu nome" : "Nome da biblioteca" }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PushedHeader(title: library.info.name)
                VStack(alignment: .leading, spacing: 0) {
                    if let reason = cloud.pendingDecision { decisionCard(reason).padding(.top, 18) }
                    people.padding(.top, 18)
                    invitationSection
                    activity
                    settings
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
            }
        }
        .scrollIndicators(.hidden)
        .foregroundStyle(.white)
        .onAppear { userName = library.profile.name }
        .task { await cloud.refreshShare() }
        .sheet(item: $invitation) { invitation in
            CloudSharingSheet(share: invitation.share, container: cloud.container, title: library.info.name) {
                cloud.sharingStopped()
            } onChange: {
                Task { await cloud.refreshShare() }
            }
            .ignoresSafeArea()
        }
        .alert(editing?.title ?? "", isPresented: isEditing) {
            TextField("Nome", text: $newName)
            Button("Cancelar", role: .cancel) {}
            Button("Guardar", action: saveName)
        }
        .alert("Não deu para preparar o convite", isPresented: hasFailed) {
            Button("Fechar", role: .cancel) {}
        } message: {
            Text(failure ?? "")
        }
    }

    // MARK: - iCloud stopped

    private func decisionCard(_ reason: CloudPause) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(reason == .invitationEnded ? "O convite foi encerrado" : "A conta do iCloud mudou")
                .font(.system(size: 17, weight: .semibold))
            Text(
                reason == .invitationEnded
                    ? "Os livros continuam neste iPhone, sem enviar nem receber mudanças. Para voltar, peça outro convite."
                    : "Nada vai para a conta nova sem você pedir. Para continuar como antes, volte à conta anterior."
            )
            .font(.system(size: 14))
            .lineSpacing(3)
            .foregroundStyle(Color.textBody)
            .padding(.top, 4)
            PillButton(title: "Guardar uma cópia neste iCloud", height: 48, prominence: .secondary) {
                isConfirmingCopy = true
            }
            .padding(.top, 14)
        }
        .padding(14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
        .alert("Guardar uma cópia neste iCloud?", isPresented: $isConfirmingCopy) {
            Button("Cancelar", role: .cancel) {}
            Button("Guardar a cópia") { Task { await cloud.keepLibraryInCurrentAccount() } }
        } message: {
            Text("Ela passa a ser uma biblioteca separada. As mudanças de um iPhone não aparecem mais no outro.")
        }
    }

    // MARK: - People

    private var people: some View {
        VStack(spacing: 0) {
            Button {
                edit(.user, current: userName)
            } label: {
                personRow(
                    name: userName.isEmpty ? "Escreva o seu nome" : userName, avatarName: userName, detail: "Você",
                    isCurrentUser: true)
            }
            .buttonStyle(.row)
            .bottomSeparator(.separatorRaised)
            personRow(
                name: partnerName, avatarName: cloud.partner?.name ?? "", detail: partnerDetail, isCurrentUser: false)
        }
        .padding(.horizontal, 14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 16))
        .animation(.quick, value: partnerName + partnerDetail)
    }

    private func personRow(name: String, avatarName: String, detail: String, isCurrentUser: Bool) -> some View {
        HStack(spacing: 12) {
            Avatar(name: avatarName, isCurrentUser: isCurrentUser, size: 40)
            Text(name).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                .contentTransition(.opacity)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(detail).font(.system(size: 16)).foregroundStyle(Color(hex: "A6A6AF"))
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var partnerName: String {
        guard let partner = cloud.partner else { return "Ninguém convidado ainda" }
        return partner.name.isEmpty ? "Convite enviado" : partner.name
    }

    private var partnerDetail: String {
        guard let partner = cloud.partner else { return "" }
        if cloud.isGuest { return "Criou a biblioteca" }
        return partner.hasAccepted ? "Participa" : "Convite pendente"
    }

    // MARK: - Invitation

    @ViewBuilder
    private var invitationSection: some View {
        Text(
            "Vocês dois podem adicionar, mover e editar. A entrada é pelo convite, sem criar senha nem configurar nada."
        )
        .font(.system(size: 14))
        .lineSpacing(3)
        .foregroundStyle(Color(hex: "A6A6AF"))
        .padding(.horizontal, 4)
        .padding(.top, 10)
        if !cloud.isGuest, cloud.pendingDecision == nil {
            PillButton(title: invitationTitle, isBusy: isPreparingInvitation, action: prepareInvitation)
                .padding(.top, 16)
        }
    }

    private var invitationTitle: String {
        switch cloud.partner?.hasAccepted {
        case nil: "Enviar convite"
        case false?: "Reenviar convite"
        case true?: "Gerenciar convite"
        }
    }

    private func prepareInvitation() {
        isPreparingInvitation = true
        Task {
            defer { isPreparingInvitation = false }
            do {
                invitation = Invitation(share: try await cloud.shareForInvitation())
            } catch {
                failure = error is CKError ? CloudErrorMessage.text(for: error) : error.localizedDescription
            }
        }
    }

    // MARK: - Activity

    @ViewBuilder
    private var activity: some View {
        let recent = library.activities.prefix(12)
        SectionTitle("Atividade").padding(.top, 32).padding(.bottom, 2)
        if recent.isEmpty {
            Text("O que vocês guardarem e conferirem aparece aqui.")
                .font(.system(size: 15))
                .foregroundStyle(Color.textSecondary)
                .padding(.vertical, 12)
        }
        ForEach(recent) { item in
            VStack(alignment: .leading, spacing: 2) {
                Text(item.sentence(readBy: library.profile.id)).font(.system(size: 16))
                Text(item.updatedAt.formatted(.relativeDay)).font(.system(size: 14)).foregroundStyle(
                    Color(hex: "A6A6AF"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            .bottomSeparator()
        }
    }

    // MARK: - Settings

    private var settings: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Ajustes").padding(.top, 28).padding(.bottom, 2)
            ListRow(title: "Nome da biblioteca") { edit(.library, current: library.info.name) }
            ListRow(title: "iCloud", value: cloudStatus)
            ListRow(title: "Chave do Claude", value: claudeStatus)
                .task { serverStatus = await ServerStatus.check() }
            ShareLink(
                item: CSVExport(snapshot: library.snapshot, layout: library.layout),
                preview: SharePreview("Biblioteca em CSV")
            ) {
                HStack {
                    Text("Exportar para CSV")
                    Spacer()
                    IconView(.chevron, size: 16).foregroundStyle(Color.textTertiary)
                }
                .font(.system(size: 16))
                .frame(minHeight: 54)
                .bottomSeparator()
                .contentShape(Rectangle())
            }
            .buttonStyle(.row)
        }
    }

    private var claudeStatus: String {
        switch serverStatus {
        case nil: "Verificando"
        case .ready: "No servidor"
        case .notConfigured: "Não configurada"
        case .unreachable: "Servidor sem resposta"
        }
    }

    private var cloudStatus: String {
        switch cloud.status {
        case .disabled: "Desligado"
        case .signedOut: "Desligado neste iPhone"
        case .syncing: "Atualizando"
        case .upToDate: "Em dia"
        case .waiting(let reason): reason
        }
    }

    // MARK: - Editing names

    private func edit(_ name: EditableName, current: String) {
        newName = current
        editing = name
    }

    private func saveName() {
        guard !newName.trimmed.isEmpty else { return }
        switch editing {
        case .user:
            library.profile.name = newName
            userName = library.profile.name
        case .library: library.rename(to: newName)
        case nil: break
        }
    }

    private var isEditing: Binding<Bool> { Binding(get: { editing != nil }, set: { if !$0 { editing = nil } }) }
    private var hasFailed: Binding<Bool> { Binding(get: { failure != nil }, set: { if !$0 { failure = nil } }) }
}

extension Activity {
    /// "Você guardou Anglican Identities na D4".
    func sentence(readBy personID: String) -> String {
        let subject = personID == self.personID ? "Você" : personName.isEmpty ? "Outra pessoa" : personName
        return "\(subject) \(predicate)"
    }
}
