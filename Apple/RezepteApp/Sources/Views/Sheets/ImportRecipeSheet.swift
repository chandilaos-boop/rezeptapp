import SwiftUI
import RezepteCore

/// Import-Sheet für Website-URLs (Schema.org JSON-LD), Obsidian-Markdown/HTML-Text und `.md`-Dateien.
struct ImportRecipeSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var urlInput: String = ""
    @State private var rawTextInput: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section("Von Website-URL importieren (Schema.org / JSON-LD)") {
                    TextField("https://...", text: $urlInput)
                        #if os(iOS)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()

                    Button {
                        Task { await runURLImport() }
                    } label: {
                        HStack {
                            if isLoading {
                                ProgressView().controlSize(.small)
                            }
                            Text(isLoading ? "Lädt…" : "Von URL abrufen")
                        }
                    }
                    .disabled(isLoading || urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(RezepteTheme.danger)
                    }
                }

                Section("Oder Obsidian-Markdown / HTML direkt einfügen") {
                    TextEditor(text: $rawTextInput)
                        .font(.system(.body, design: .monospaced))
                        .frame(minHeight: 160)

                    HStack {
                        Button {
                            dismiss()
                            store.isImportingMarkdownFiles = true
                        } label: {
                            Label(".md Datei wählen", systemImage: "doc.badge.plus")
                        }

                        Spacer()

                        Button("Text importieren") {
                            runTextImport()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(rawTextInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Rezept importieren")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 560, minHeight: 500)
        #endif
    }

    private func runURLImport() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            try await store.importFromURL(urlInput)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func runTextImport() {
        errorMessage = nil
        do {
            try store.importFromText(rawTextInput)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
