import SwiftUI
import RezepteCore

/// Nährwertdatenbank-Sheet mit Open Food Facts Live-Suche und Verwaltung eigener Zutaten (pro 100 g).
struct NutritionDBSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let initialQuery: String

    @State private var searchQuery: String
    @State private var searchResults: [NutritionEntry] = []
    @State private var isSearching: Bool = false
    @State private var searchError: String? = nil

    @State private var customName: String
    @State private var customKcal: String = ""
    @State private var customProtein: String = "0"
    @State private var customCarbs: String = "0"
    @State private var customFat: String = "0"
    @State private var customPieceGrams: String = ""

    init(initialQuery: String) {
        self.initialQuery = initialQuery
        _searchQuery = State(initialValue: initialQuery)
        _customName = State(initialValue: initialQuery)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Online in Open Food Facts suchen (pro 100 g)") {
                    HStack {
                        TextField("z. B. Halloumi, Burrata…", text: $searchQuery)
                            .onSubmit {
                                Task { await searchOFF() }
                            }
                        Button {
                            Task { await searchOFF() }
                        } label: {
                            if isSearching {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("Suchen")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isSearching || searchQuery.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    if let searchError {
                        Text(searchError)
                            .font(.caption)
                            .foregroundStyle(RezepteTheme.amber)
                    }

                    ForEach(searchResults) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.subheadline.weight(.medium))
                                Text("\(Int(item.kcal)) kcal · E: \(ServingsFormatter.format(item.protein))g · KH: \(ServingsFormatter.format(item.carbs))g · F: \(ServingsFormatter.format(item.fat))g")
                                    .font(.caption)
                                    .foregroundStyle(RezepteTheme.inkMuted)
                            }
                            Spacer()
                            Button("Übernehmen") {
                                var entry = item
                                let aliases = [item.name.lowercased(), searchQuery.lowercased()]
                                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                                    .filter { !$0.isEmpty }
                                entry.aliases = Array(Set(aliases))
                                store.saveCustomNutritionEntry(entry)
                            }
                            .buttonStyle(.bordered)
                            .tint(RezepteTheme.sage)
                        }
                    }
                }

                Section("Eigene Zutat lokal hinzufügen (pro 100 g)") {
                    TextField("Name *", text: $customName)
                    TextField("kcal / 100 g *", text: $customKcal)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif
                    HStack {
                        TextField("Eiweiß (g)", text: $customProtein)
                        TextField("KH (g)", text: $customCarbs)
                        TextField("Fett (g)", text: $customFat)
                    }
                    #if os(iOS)
                    .keyboardType(.decimalPad)
                    #endif
                    TextField("Stückgewicht in g (optional)", text: $customPieceGrams)
                        #if os(iOS)
                        .keyboardType(.decimalPad)
                        #endif

                    Button("Zutat speichern") {
                        saveCustomEntry()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(customName.trimmingCharacters(in: .whitespaces).isEmpty || parseDouble(customKcal) == nil)
                }

                if !store.customNutritionEntries.isEmpty {
                    Section("Eigene Zutaten (\(store.customNutritionEntries.count))") {
                        ForEach(store.customNutritionEntries) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.name)
                                        .font(.subheadline.weight(.medium))
                                    Text("\(Int(entry.kcal)) kcal · E: \(ServingsFormatter.format(entry.protein))g · KH: \(ServingsFormatter.format(entry.carbs))g · F: \(ServingsFormatter.format(entry.fat))g")
                                        .font(.caption)
                                        .foregroundStyle(RezepteTheme.inkMuted)
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    store.deleteCustomNutritionEntry(id: entry.id)
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(RezepteTheme.danger)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Nährwertdatenbank")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 540, idealWidth: 600, minHeight: 560)
        #endif
    }

    private func searchOFF() async {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        isSearching = true
        searchError = nil
        defer { isSearching = false }
        do {
            let results = try await NutritionCalculator.searchOpenFoodFacts(query: q)
            searchResults = results
            if results.isEmpty {
                searchError = "Keine Treffer gefunden. Unten manuell anlegen."
            }
        } catch {
            searchError = "Open Food Facts aktuell nicht erreichbar. Zutat unten lokal eintragen."
        }
    }

    private func saveCustomEntry() {
        let name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let kcal = parseDouble(customKcal) else { return }

        var aliases = [name.lowercased()]
        let initLower = initialQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !initLower.isEmpty && !aliases.contains(initLower) {
            aliases.append(initLower)
        }

        let entry = NutritionEntry(
            id: "custom-\(Int(Date().timeIntervalSince1970 * 1000))",
            name: name,
            aliases: aliases,
            kcal: kcal,
            protein: parseDouble(customProtein) ?? 0,
            carbs: parseDouble(customCarbs) ?? 0,
            fat: parseDouble(customFat) ?? 0,
            pieceGrams: parseDouble(customPieceGrams),
            custom: true
        )
        store.saveCustomNutritionEntry(entry)
        dismiss()
    }

    private func parseDouble(_ s: String) -> Double? {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard !trimmed.isEmpty else { return nil }
        return Double(trimmed)
    }
}
