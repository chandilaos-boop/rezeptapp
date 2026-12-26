import SwiftUI
import RezepteCore

/// Todoist API v1 Einkaufslisten-Export für skalierte, noch nicht abgehakte Zutaten.
struct TodoistSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let recipe: Recipe

    @State private var token: String = ""
    @State private var selectedProjectID: String = ""
    @State private var selectedIndices: Set<Int> = []
    @State private var ingredientItems: [(index: Int, label: String)] = []

    var body: some View {
        let currentServings = store.currentServings(for: recipe)

        NavigationStack {
            Form {
                Section {
                    HStack {
                        SecureField("Todoist API-Token", text: $token)
                        Button(store.isTodoistLoading ? "Lädt…" : "Projekte") {
                            Task { await store.loadTodoistProjects(token: token) }
                        }
                        .disabled(store.isTodoistLoading || token.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    Picker("Ziel-Projekt", selection: $selectedProjectID) {
                        Text("Eingang (Standard)").tag("")
                        ForEach(availableProjects) { project in
                            Text(project.name).tag(project.id)
                        }
                    }

                    if store.persistence.loadTodoistConfig() != nil {
                        Button("Todoist-Token löschen", role: .destructive) {
                            store.disconnectTodoist()
                            token = ""
                            selectedProjectID = ""
                        }
                    }
                } header: {
                    Text("Todoist Verbindung")
                } footer: {
                    Text("Das Token bleibt sicher im lokalen Apple Keychain dieses Geräts.")
                }

                if let error = store.todoistError {
                    Section {
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(RezepteTheme.danger)
                    }
                }

                Section("Fehlende Zutaten für \(ServingsFormatter.format(currentServings)) Portionen (\(selectedIndices.count)/\(ingredientItems.count))") {
                    if ingredientItems.isEmpty {
                        Text("Dieses Rezept hat noch keine Zutaten.")
                            .foregroundStyle(RezepteTheme.inkMuted)
                    } else {
                        ForEach(ingredientItems, id: \.index) { item in
                            Button {
                                if selectedIndices.contains(item.index) {
                                    selectedIndices.remove(item.index)
                                } else {
                                    selectedIndices.insert(item.index)
                                }
                            } label: {
                                HStack {
                                    Image(systemName: selectedIndices.contains(item.index) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selectedIndices.contains(item.index) ? RezepteTheme.accent : RezepteTheme.borderStrong)
                                    Text(item.label)
                                        .foregroundStyle(RezepteTheme.inkPrimary)
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Einkaufsliste → Todoist")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(store.isTodoistLoading ? "Sende…" : "Senden") {
                        Task { await send() }
                    }
                    .disabled(
                        store.isTodoistLoading ||
                        token.trimmingCharacters(in: .whitespaces).isEmpty ||
                        selectedIndices.isEmpty
                    )
                }
            }
            .onAppear {
                setupInitialState()
            }
        }
        #if os(macOS)
        .frame(minWidth: 500, idealWidth: 560, minHeight: 540)
        #endif
    }

    private var availableProjects: [TodoistProject] {
        if !store.todoistProjects.isEmpty {
            return store.todoistProjects
        }
        if let saved = store.persistence.loadTodoistConfig(),
           !saved.projectId.isEmpty, !saved.projectName.isEmpty {
            return [TodoistProject(id: saved.projectId, name: saved.projectName)]
        }
        return []
    }

    private func setupInitialState() {
        let factor = store.scalingFactor(for: recipe)
        var built: [(index: Int, label: String)] = []
        var preselected = Set<Int>()

        for (idx, rawLine) in recipe.ingredients.enumerated() {
            let parsed = IngredientScaler.parseIngredientLine(rawLine)
            if parsed.isGroup { continue }
            let scaled = IngredientScaler.scaleIngredient(parsed, factor: factor)
            let label = scaled.fullDisplayLine
            guard !label.isEmpty else { continue }
            built.append((index: idx, label: label))
            if !store.isIngredientChecked(recipeID: recipe.id, index: idx) {
                preselected.insert(idx)
            }
        }
        ingredientItems = built
        selectedIndices = preselected

        if let saved = store.persistence.loadTodoistConfig() {
            token = saved.token
            selectedProjectID = saved.projectId
            if store.todoistProjects.isEmpty {
                Task { await store.loadTodoistProjects(token: saved.token) }
            }
        }
    }

    private func send() async {
        let chosenItems = ingredientItems
            .filter { selectedIndices.contains($0.index) }
            .map(\.label)
        let projName = availableProjects.first(where: { $0.id == selectedProjectID })?.name ?? ""
        let cfg = TodoistConfig(token: token, projectId: selectedProjectID, projectName: projName)
        let ok = await store.sendToTodoist(config: cfg, items: chosenItems, recipeTitle: recipe.title)
        if ok {
            dismiss()
        }
    }
}
