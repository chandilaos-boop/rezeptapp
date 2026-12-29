import SwiftUI
import RezepteCore

/// Dedizierte iPhone-Küchenansicht:
/// - Rezeptliste mit Suche, Kategorien, Bildkarten und Sync-Karte
/// - Detailansicht mit Wake-Lock-Button und 4 Bottom-Tabs (Zutaten · Kochen · Kalorien · Obsidian)
/// - Kochen-Tab mit großer Schritt-für-Schritt-Küchenständer-Ansicht + Fokus-Umschalter
struct IPhoneRootView: View {
    @Environment(AppStore.self) private var store
    @State private var navigationPath: [String] = []

    var body: some View {
        NavigationStack(path: $navigationPath) {
            iPhoneListView
                .navigationDestination(for: String.self) { recipeID in
                    if let recipe = store.recipes.first(where: { $0.id == recipeID }) {
                        IPhoneRecipeDetailView(recipe: recipe) {
                            navigationPath.removeAll()
                        }
                    }
                }
        }
    }

    private var iPhoneListView: some View {
        @Bindable var bindableStore = store

        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Search bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline)
                        .foregroundStyle(RezepteTheme.inkMuted)
                    TextField("Rezept oder Zutat suchen…", text: $bindableStore.searchQuery)
                        .textFieldStyle(.plain)
                    if !store.searchQuery.isEmpty {
                        Button {
                            store.searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(RezepteTheme.inkMuted)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RezepteTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
                )

                // Category strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        iPhoneCatChip(title: "Alle (\(store.recipes.count))", key: "Alle")
                        iPhoneCatChip(title: "Favoriten", key: "Favoriten")
                        ForEach(store.allCategories, id: \.name) { cat in
                            iPhoneCatChip(title: "\(cat.name) (\(cat.count))", key: cat.name)
                        }
                    }
                }

                // Recipe cards
                if store.filteredRecipes.isEmpty {
                    Text("Keine passenden Rezepte gefunden.")
                        .font(.subheadline)
                        .foregroundStyle(RezepteTheme.inkMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(store.filteredRecipes) { recipe in
                            Button {
                                store.selectRecipe(recipe)
                                navigationPath.append(recipe.id)
                            } label: {
                                iPhoneRecipeCard(recipe)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Sync status card
                HStack(spacing: 10) {
                    Circle()
                        .fill(store.vaultName != nil ? RezepteTheme.sage : RezepteTheme.borderStrong)
                        .frame(width: 9, height: 9)
                    Text(store.vaultName ?? "Obsidian / GitHub / Server")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(RezepteTheme.inkPrimary)
                        .lineLimit(1)
                    Spacer()
                    if store.activeBackend != .localOnly {
                        Button(store.isSyncing ? "Lädt…" : "Sync") {
                            Task { await store.refreshFromActiveBackend() }
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RezepteTheme.surfaceAlt)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .disabled(store.isSyncing)
                    }
                    Button("Sync-Setup") {
                        store.activeSheet = .syncSettings
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RezepteTheme.surfaceAlt)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .editorialCard(padding: 12, cornerRadius: 12)
            }
            .padding(16)
        }
        .background(RezepteTheme.canvas)
        .navigationTitle("Rezepte")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    store.activeSheet = .importRecipe
                } label: {
                    Image(systemName: "link")
                }
                .accessibilityLabel("Rezept importieren")

                Button {
                    store.activeSheet = .editor(nil)
                } label: {
                    Label("Neu", systemImage: "plus")
                }
            }
        }
    }

    private func iPhoneCatChip(title: String, key: String) -> some View {
        let active = store.selectedCategory == key
        return Button {
            store.selectedCategory = key
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(active ? RezepteTheme.accent : RezepteTheme.surface)
                .foregroundStyle(active ? .white : RezepteTheme.inkSecondary)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(active ? RezepteTheme.accent : RezepteTheme.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func iPhoneRecipeCard(_ recipe: Recipe) -> some View {
        let nutrition = store.nutritionSummary(for: recipe, servings: recipe.servings)
        return VStack(alignment: .leading, spacing: 0) {
            if !recipe.image.isEmpty {
                RecipeImageView(imageSource: recipe.image, title: recipe.title)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(recipe.title)
                        .font(RezepteTheme.serifFont(size: 18, weight: .bold))
                        .foregroundStyle(RezepteTheme.inkPrimary)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    if recipe.favorite {
                        Image(systemName: "heart.fill")
                            .font(.caption)
                            .foregroundStyle(RezepteTheme.accent)
                    }
                }
                HStack(spacing: 6) {
                    Text("\(nutrition.perServing.kcal) kcal / Portion")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(RezepteTheme.sage)
                    if !recipe.cookTime.isEmpty {
                        Text("· \(recipe.cookTime)")
                            .font(.caption)
                            .foregroundStyle(RezepteTheme.inkMuted)
                    }
                    Text("· \(ServingsFormatter.format(recipe.servings)) Port.")
                        .font(.caption)
                        .foregroundStyle(RezepteTheme.inkMuted)
                }
            }
            .padding(12)
        }
        .background(RezepteTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
        )
    }
}

// MARK: - iPhone Recipe Detail with Bottom Tab Bar

private struct IPhoneRecipeDetailView: View {
    @Environment(AppStore.self) private var store
    let recipe: Recipe
    let onDeleted: () -> Void

    @State private var showDeleteConfirmation = false

    private var currentServings: Double { store.currentServings(for: recipe) }
    private var factor: Double { store.scalingFactor(for: recipe) }
    private var nutrition: RecipeNutritionSummary { store.nutritionSummary(for: recipe) }
    private var activeStep: Int { store.activeStep(for: recipe) }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !recipe.image.isEmpty && store.iphoneSelectedTab != .directions {
                        RecipeImageView(imageSource: recipe.image, title: recipe.title, cornerRadius: 14)
                            .frame(maxWidth: .infinity)
                            .frame(height: 175)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(recipe.title)
                            .font(RezepteTheme.serifFont(size: 24, weight: .bold))
                            .foregroundStyle(RezepteTheme.inkPrimary)
                        let timeStr = !recipe.cookTime.isEmpty ? recipe.cookTime : recipe.prepTime
                        Text("\(ServingsFormatter.format(currentServings)) Port. · \(nutrition.perServing.kcal) kcal/Port.\(timeStr.isEmpty ? "" : " · \(timeStr)")")
                            .font(.caption)
                            .foregroundStyle(RezepteTheme.inkSecondary)
                    }

                    switch store.iphoneSelectedTab {
                    case .ingredients:
                        ingredientsTab
                    case .directions:
                        directionsTab
                    case .nutrition:
                        nutritionTab
                    case .info:
                        infoTab
                    }
                }
                .padding(16)
                .padding(.bottom, store.timerService.timers.isEmpty ? 16 : 90)
            }
            .background(RezepteTheme.canvas)

            bottomTabBar
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                WakeLockButton(isActive: store.wakeLock.isActive, compact: true) {
                    store.toggleWakeLock()
                }
            }
        }
        .confirmationDialog(
            "Rezept „\(recipe.title)“ wirklich löschen?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Löschen", role: .destructive) {
                store.deleteRecipe(recipe)
                onDeleted()
            }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    private var ingredientsTab: some View {
        VStack(spacing: 14) {
            PortionScalerCard(
                recipe: recipe,
                currentServings: currentServings,
                onSetServings: { store.setServings($0, for: recipe) },
                onStepServings: { store.stepServings(by: $0, for: recipe) }
            )

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Zutaten")
                        .font(RezepteTheme.serifFont(size: 19, weight: .bold))
                    Spacer()
                    Button("An Todoist") {
                        store.activeSheet = .todoist(recipe)
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(RezepteTheme.surfaceAlt)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .buttonStyle(.plain)

                    Button("Reset") {
                        store.clearCheckedIngredients(for: recipe.id)
                    }
                    .font(.caption)
                    .foregroundStyle(RezepteTheme.inkMuted)
                    .buttonStyle(.plain)
                }

                IngredientChecklistView(recipe: recipe, factor: factor)
            }
            .editorialCard()
        }
    }

    private var directionsTab: some View {
        let total = recipe.directions.count
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Küchenständer-Ansicht")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RezepteTheme.inkMuted)
                Spacer()
                Button {
                    store.iphoneStepFocus.toggle()
                } label: {
                    Label(
                        store.iphoneStepFocus ? "Alle Schritte" : "Fokus-Schritt",
                        systemImage: store.iphoneStepFocus ? "list.bullet" : "iphone"
                    )
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RezepteTheme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            if store.iphoneStepFocus && total > 0 {
                let pct = Int((Double(activeStep + 1) / Double(total) * 100.0).rounded())
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        Text("Schritt \(activeStep + 1) von \(total)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(RezepteTheme.inkSecondary)
                        Spacer()
                        Text("\(pct)%")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(RezepteTheme.accent)
                    }

                    ProgressView(value: Double(activeStep + 1), total: Double(total))
                        .tint(RezepteTheme.accent)

                    StepTextWithTimersView(
                        text: recipe.directions[activeStep],
                        stepIndex: activeStep,
                        font: .title3.weight(.medium),
                        onStartTimer: { label, sec in
                            store.startTimer(label: label, seconds: sec)
                        }
                    )
                    .padding(.vertical, 4)

                    HStack(spacing: 12) {
                        Button {
                            store.setActiveStep(max(0, activeStep - 1), for: recipe)
                        } label: {
                            Label("Zurück", systemImage: "chevron.left")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(RezepteTheme.surfaceAlt)
                                .foregroundStyle(RezepteTheme.inkPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(activeStep == 0)
                        .opacity(activeStep == 0 ? 0.4 : 1)

                        Button {
                            store.setActiveStep(min(total - 1, activeStep + 1), for: recipe)
                        } label: {
                            HStack(spacing: 4) {
                                Text("Weiter")
                                Image(systemName: "chevron.right")
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RezepteTheme.accent)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(activeStep >= total - 1)
                        .opacity(activeStep >= total - 1 ? 0.4 : 1)
                    }
                }
                .editorialCard(padding: 18, cornerRadius: 16)
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(recipe.directions.enumerated()), id: \.offset) { idx, step in
                        let isDone = store.isStepDone(recipeID: recipe.id, index: idx)
                        let isActive = activeStep == idx && !isDone
                        HStack(alignment: .top, spacing: 10) {
                            Button {
                                store.toggleStepDone(recipeID: recipe.id, index: idx)
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(isDone ? RezepteTheme.sage : (isActive ? RezepteTheme.accent : RezepteTheme.surfaceAlt))
                                        .frame(width: 28, height: 28)
                                    if isDone {
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(.white)
                                    } else {
                                        Text("\(idx + 1)")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(isActive ? .white : RezepteTheme.inkSecondary)
                                    }
                                }
                            }
                            .buttonStyle(.plain)

                            StepTextWithTimersView(
                                text: step,
                                stepIndex: idx,
                                font: .body,
                                onStartTimer: { label, sec in
                                    store.startTimer(label: label, seconds: sec)
                                }
                            )
                            .opacity(isDone ? 0.5 : 1)
                        }
                        .padding(12)
                        .background(RezepteTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(isActive ? RezepteTheme.accentBorder : RezepteTheme.borderSubtle, lineWidth: 1)
                        )
                        .onTapGesture {
                            store.setActiveStep(idx, for: recipe)
                        }
                    }
                }
            }
        }
    }

    private var nutritionTab: some View {
        @Bindable var bindableStore = store
        return VStack(spacing: 14) {
            NutritionCardView(
                summary: nutrition,
                alwaysExpanded: true,
                isExpanded: $bindableStore.showNutritionBreakdown,
                onLookupIngredient: { name in
                    store.activeSheet = .nutrition(initialQuery: name)
                }
            )

            Button {
                store.activeSheet = .nutrition(initialQuery: "")
            } label: {
                Label("Open Food Facts / Eigene Zutat", systemImage: "magnifyingglass")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RezepteTheme.surface)
                    .foregroundStyle(RezepteTheme.inkPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private var infoTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Notizen & Aktionen")
                        .font(RezepteTheme.serifFont(size: 18, weight: .bold))
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(1...5, id: \.self) { star in
                            Button {
                                store.setRating(star, for: recipe)
                            } label: {
                                Image(systemName: star <= recipe.rating ? "star.fill" : "star")
                                    .font(.caption)
                                    .foregroundStyle(star <= recipe.rating ? RezepteTheme.amber : RezepteTheme.borderStrong)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                InlineMarkdownText(text: recipe.notes.isEmpty ? "Keine Notizen hinterlegt." : recipe.notes)
                    .font(.subheadline)
                    .foregroundStyle(RezepteTheme.inkSecondary)

                if !recipe.source.isEmpty {
                    if let url = URL(string: recipe.source), recipe.source.lowercased().hasPrefix("http") {
                        Link(destination: url) {
                            Label("Originalquelle öffnen", systemImage: "arrow.up.right.square")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(RezepteTheme.accent)
                        }
                    } else {
                        Text("Quelle: \(recipe.source)")
                            .font(.caption)
                            .foregroundStyle(RezepteTheme.inkMuted)
                    }
                }

                FlowChipsLayout(spacing: 8) {
                    Button {
                        store.toggleFavorite(recipe)
                    } label: {
                        Label(recipe.favorite ? "Favorit" : "Merken", systemImage: recipe.favorite ? "heart.fill" : "heart")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(recipe.favorite ? RezepteTheme.accentSoft : RezepteTheme.surfaceAlt)
                            .foregroundStyle(recipe.favorite ? RezepteTheme.accent : RezepteTheme.inkPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.activeSheet = .editor(recipe)
                    } label: {
                        Label("Bearbeiten", systemImage: "pencil")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(RezepteTheme.surfaceAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.prepareMarkdownExport(for: recipe)
                    } label: {
                        Label(".md exportieren", systemImage: "square.and.arrow.up")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(RezepteTheme.surfaceAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        store.copyMarkdown(for: recipe)
                    } label: {
                        Label("Kopieren", systemImage: "doc.on.doc")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(RezepteTheme.surfaceAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showDeleteConfirmation = true
                    } label: {
                        Label("Löschen", systemImage: "trash")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(RezepteTheme.dangerSoft)
                            .foregroundStyle(RezepteTheme.danger)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .editorialCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("Obsidian Markdown")
                    .font(RezepteTheme.serifFont(size: 17, weight: .bold))
                ScrollView(.horizontal) {
                    Text(ObsidianMarkdown.serializeRecipe(recipe))
                        .font(.system(.caption2, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(10)
                }
                .background(RezepteTheme.surfaceAlt)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .editorialCard()
        }
    }

    private var bottomTabBar: some View {
        HStack(spacing: 0) {
            tabButton(tab: .ingredients, title: "Zutaten", icon: "list.bullet")
            tabButton(tab: .directions, title: "Kochen", icon: "flame.fill")
            tabButton(tab: .nutrition, title: "Kalorien", icon: "chart.pie.fill")
            tabButton(tab: .info, title: "Obsidian", icon: "book.closed.fill")
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
        .background(RezepteTheme.surface)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func tabButton(tab: IPhoneTab, title: String, icon: String) -> some View {
        let active = store.iphoneSelectedTab == tab
        return Button {
            store.iphoneSelectedTab = tab
            if tab == .directions {
                store.wakeLock.acquire()
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.body)
                Text(title)
                    .font(.caption2.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .foregroundStyle(active ? RezepteTheme.accent : RezepteTheme.inkMuted)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
