import SwiftUI
import RezepteCore

/// Sync-Konfiguration für alle Backends der Web-App:
/// 1. Direkter Obsidian-Ordner (macOS & iOS/iPadOS Dateisystem / iCloud Drive)
/// 2. Bestehender lokaler Node-Server (`server.mjs` über localhost oder WLAN/Bonjour)
/// 3. GitHub Zwei-Wege-Sync (Token sicher im Apple Keychain)
struct SyncSettingsSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var serverURL: String = "http://localhost:5173"
    @State private var ghOwner: String = ""
    @State private var ghRepo: String = ""
    @State private var ghBranch: String = "main"
    @State private var ghBasePath: String = ""
    @State private var ghToken: String = ""

    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                if let vaultName = store.vaultName {
                    Section("Aktive Verbindung") {
                        HStack {
                            Label(vaultName, systemImage: "checkmark.circle.fill")
                                .foregroundStyle(RezepteTheme.sage)
                            Spacer()
                            Button("Trennen", role: .destructive) {
                                store.disconnectSyncBackend()
                            }
                        }

                        HStack(spacing: 12) {
                            Button("Jetzt synchronisieren") {
                                Task { await store.refreshFromActiveBackend() }
                            }
                            .disabled(store.isSyncing)

                            Button("Alle Rezepte hochladen") {
                                Task { await store.pushAllRecipesToBackend() }
                            }
                            .disabled(store.isSyncing)
                        }
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(RezepteTheme.danger)
                    }
                }

                Section {
                    Button {
                        dismiss()
                        store.isPickingObsidianFolder = true
                    } label: {
                        Label("Obsidian-Rezepte-Ordner auswählen…", systemImage: "folder.badge.gearshape")
                    }
                } header: {
                    Text("Obsidian-Ordner (Lokal / iCloud Drive)")
                } footer: {
                    Text("Liest und schreibt Obsidian-Markdown-Dateien direkt im gewählten Ordner und löst ![[Bilder]] automatisch auf.")
                }

                Section {
                    TextField("Server-URL (z. B. http://localhost:5173)", text: $serverURL)
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()

                    Button {
                        Task { await connectServer() }
                    } label: {
                        HStack {
                            if isLoading { ProgressView().controlSize(.small) }
                            Text("Mit lokalem Server verbinden")
                        }
                    }
                    .disabled(isLoading || serverURL.trimmingCharacters(in: .whitespaces).isEmpty)
                } header: {
                    Text("Lokaler Rezept-Server (server.mjs)")
                } footer: {
                    Text("Verbindet sich mit den bestehenden REST-Endpunkten (/api/vault/*) von `npm run dev` auf dem Mac (auch im WLAN via Bonjour .local).")
                }

                Section {
                    TextField("GitHub-Nutzer / Organisation", text: $ghOwner)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    TextField("Privates Repo (z. B. rezepte-vault)", text: $ghRepo)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    TextField("Branch", text: $ghBranch)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    TextField("Unterordner (optional, leer = Repo-Root)", text: $ghBasePath)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    SecureField("Fine-Grained Access Token (Contents: Read & Write)", text: $ghToken)

                    Button {
                        Task { await connectGitHub() }
                    } label: {
                        HStack {
                            if isLoading { ProgressView().controlSize(.small) }
                            Text("GitHub verbinden & laden")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        isLoading ||
                        ghOwner.trimmingCharacters(in: .whitespaces).isEmpty ||
                        ghRepo.trimmingCharacters(in: .whitespaces).isEmpty ||
                        ghToken.trimmingCharacters(in: .whitespaces).isEmpty
                    )
                } header: {
                    Text("GitHub Zwei-Wege-Sync")
                } footer: {
                    Text("Der Access Token wird ausschließlich im lokalen Apple Keychain dieses Geräts gespeichert.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Vault & Sync")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .onAppear {
                if let savedServer = store.persistence.loadLocalServerConfig() {
                    serverURL = savedServer.baseURLString
                }
                if let savedGH = store.persistence.loadGitHubConfig() {
                    ghOwner = savedGH.owner
                    ghRepo = savedGH.repo
                    ghBranch = savedGH.branch
                    ghBasePath = savedGH.basePath
                    ghToken = savedGH.token
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 580, minHeight: 580)
        #endif
    }

    private func connectServer() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await store.connectLocalServer(LocalServerConfig(baseURLString: serverURL))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func connectGitHub() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let cfg = GitHubSyncConfig(
            owner: ghOwner,
            repo: ghRepo,
            branch: ghBranch,
            basePath: ghBasePath,
            token: ghToken
        )
        do {
            try await store.connectGitHub(cfg)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
