import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var houses: [Household]
    @Query private var books: [Book]

    @State private var key = ""
    @State private var keyStatus: String?
    @State private var testing = false
    @State private var showImport = false
    @State private var showCleanup = false

    var body: some View {
        NavigationStack {
            Form {
                if let house = houses.first {
                    HouseSection(house: house)
                }
                Section {
                    SecureField("sk-ant-…", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Guardar a chave") {
                        Keychain.set(key.trimmingCharacters(in: .whitespacesAndNewlines), for: Keychain.anthropicKey)
                        keyStatus = key.isEmpty ? "Chave apagada." : "Chave guardada no Chaveiro deste aparelho."
                    }
                    Button {
                        test()
                    } label: {
                        HStack {
                            Text("Testar")
                            if testing { ProgressView() }
                        }
                    }
                    .disabled(testing || !ClaudeClient.hasKey)
                    if let keyStatus {
                        Text(keyStatus).font(Theme.text(13)).foregroundStyle(Theme.muted)
                    }
                } header: {
                    Text("Chave da Anthropic")
                } footer: {
                    Text("Usada para ler uma prateleira inteira, identificar lombadas e capas de gibi e rascunhar a história das raridades. Sem ela, o resto do app funciona igual. As fotos vão direto do aparelho para a Anthropic.")
                }
                .listRowBackground(Theme.panel)

                Section {
                    Button {
                        showImport = true
                    } label: {
                        Label("Trazer o CSV do Libib", systemImage: "shippingbox.fill")
                    }
                    Button {
                        showCleanup = true
                    } label: {
                        Label("Arrumar editoras", systemImage: "wand.and.stars")
                    }
                } header: {
                    Text("Acervo")
                } footer: {
                    Text("\(books.count) livros no acervo.")
                }
                .listRowBackground(Theme.panel)

                Section {
                    Label("A biblioteca fica só neste aparelho por enquanto.", systemImage: "iphone")
                    Label("A partilha pelo iCloud, para as duas pessoas verem e editarem, entra numa próxima versão.", systemImage: "person.2.fill")
                } header: {
                    Text("Partilha")
                }
                .font(Theme.text(14))
                .foregroundStyle(Theme.muted)
                .listRowBackground(Theme.panel)
            }
            .cozyScreen()
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Pronto") { dismiss() } }
            }
            .sheet(isPresented: $showImport) { ImportView() }
            .sheet(isPresented: $showCleanup) { PublisherCleanupView() }
            .onAppear { key = Keychain.get(Keychain.anthropicKey) ?? "" }
        }
    }

    private func test() {
        testing = true
        keyStatus = nil
        Task {
            do {
                try await ClaudeClient.fromKeychain().ping()
                keyStatus = "Funcionou. O Claude respondeu."
            } catch {
                keyStatus = error.localizedDescription
            }
            testing = false
        }
    }
}

private struct HouseSection: View {
    @Bindable var house: Household

    var body: some View {
        Section("A casa") {
            TextField("Nome da biblioteca", text: $house.name)
            TextField("Seu nome", text: $house.me)
            TextField("Nome de quem divide a estante", text: $house.partner)
        }
        .listRowBackground(Theme.panel)
        Section {
            Stepper("Estantes: \(house.moduleCount)", value: $house.moduleCount, in: 1...8)
            Stepper("Prateleiras por estante: \(house.shelfCount)", value: $house.shelfCount, in: 1...8)
        } header: {
            Text("A estante de verdade")
        } footer: {
            Text("Cada estante tem ainda o topo, para as pilhas que ficam em cima.")
        }
        .listRowBackground(Theme.panel)
    }
}
