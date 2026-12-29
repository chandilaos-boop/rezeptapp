import SwiftUI
import RezepteCore

/// Vollständige Detail- & Kochansicht für macOS und iPadOS.
struct RecipeDetailView: View {
    @Environment(AppStore.self) private var store
    let recipe: Recipe
    let isCookMode: Bool

    @State private var showDeleteConfirmation = false

    private var currentServings: Double {
        store.currentServings(for: recipe)
    }

    private var factor: Double {
        store.scalingFactor(for: recipe)
    }

    private var nutrition: RecipeNutritionSummary {
        store.nutritionSummary(for: recipe)
    }

    private var activeStep: Int {
        store.activeStep(for: recipe)
    }

    var body: some View {
        @Bindable var bindableStore = store

        GeometryReader { geo in
            let isWide = geo.size.width >= 780

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if isCookMode {
                        cookModeHeader
                    } else {
                        heroSection(isWide: isWide)
                    }

                    // Controls Grid: Portion Scaler + Nutrition Card
                    if isWide {
                        HStack(alignment: .top, spacing: 16) {
                            PortionScalerCard(
                                recipe: recipe,
                                currentServings: currentServings,
                                onSetServings: { store.setServings($0, for: recipe) },
                                onStepServings: { store.stepServings(by: $0, for: recipe) }
                            )
                            .frame(maxWidth: 340)

                            NutritionCardView(
                                summary: nutrition,
                                isExpanded: $bindableStore.showNutritionBreakdown,
                                onLookupIngredient: { name in
                                    store.activeSheet = .nutrition(initialQuery: name)
                                }
                            )
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        VStack(spacing: 14) {
                            PortionScalerCard(
                                recipe: recipe,
                                currentServings: currentServings,
                                onSetServings: { store.setServings($0, for: recipe) },
                                onStepServings: { store.stepServings(by: $0, for: recipe) }
                            )
                            NutritionCardView(
                                summary: nutrition,
                                isExpanded: $bindableStore.showNutritionBreakdown,
                                onLookupIngredient: { name in
                                    store.activeSheet = .nutrition(initialQuery: name)
                                }
                            )
                        }
                    }

                    // Recipe Split: Ingredients + Directions
                    if isWide {
                        HStack(alignment: .top, spacing: 16) {
                            ingredientsPanel
                                .frame(minWidth: 280, maxWidth: 380)
                            directionsPanel
                                .frame(maxWidth: .infinity)
                        }
                    } else {
                        VStack(spacing: 16) {
                            ingredientsPanel
                            directionsPanel
                        }
                    }

                    // Footer panels (hidden in Cook Mode)
                    if !isCookMode {
                        if !recipe.notes.isEmpty || !recipe.source.isEmpty {
                            notesPanel
                        }
                        markdownPanel
                    }
                }
                .padding(.horizontal, isWide ? 28 : 16)
                .padding(.vertical, 20)
                .padding(.bottom, store.timerService.timers.isEmpty ? 20 : 100)
                .frame(maxWidth: 1180, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .confirmationDialog(
            "Rezept „\(recipe.title)“ wirklich löschen?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Löschen", role: .destructive) {
                store.deleteRecipe(recipe)
            }
            Button("Abbrechen", role: .cancel) {}
        }
    }

    // MARK: - Cook Mode Header

    private var cookModeHeader: some View {
        HStack(spacing: 16) {
            if !recipe.image.isEmpty {
                RecipeImageView(imageSource: recipe.image, title: recipe.title, cornerRadius: 12)
                    .frame(width: 76, height: 76)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title)
                    .font(RezepteTheme.serifFont(size: 26, weight: .bold))
                    .foregroundStyle(RezepteTheme.inkPrimary)
                Text("\(ServingsFormatter.format(currentServings)) \(currentServings == 1 ? "Portion" : "Portionen") · \(nutrition.perServing.kcal) kcal / Portion")
                    .font(.subheadline)
                    .foregroundStyle(RezepteTheme.inkSecondary)
            }
            Spacer()
        }
    }

    // MARK: - Hero Section

    private func heroSection(isWide: Bool) -> some View {
        let hasImage = !recipe.image.isEmpty

        return Group {
            if isWide && hasImage {
                HStack(alignment: .top, spacing: 20) {
                    RecipeImageView(imageSource: recipe.image, title: recipe.title, cornerRadius: 12)
                        .frame(width: 280, height: 220)
                    heroBody
                }
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    if hasImage {
                        RecipeImageView(imageSource: recipe.image, title: recipe.title, cornerRadius: 12)
                            .frame(maxWidth: .infinity)
                            .frame(height: 220)
                    }
                    heroBody
                }
            }
        }
        .editorialCard(padding: 18, cornerRadius: 16)
    }

    private var heroBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 8) {
                FlowChipsLayout(spacing: 6) {
                    ForEach(recipe.categories, id: \.self) { cat in
                        Text(cat)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(RezepteTheme.accentSoft)
                            .foregroundStyle(RezepteTheme.accent)
                            .clipShape(Capsule())
                    }
                }
                Spacer(minLength: 8)
                ratingStars
            }

            Text(recipe.title)
                .font(RezepteTheme.serifFont(size: 28, weight: .bold))
                .foregroundStyle(RezepteTheme.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 20) {
                metaItem(label: "VORBEREITUNG", icon: "clock", value: recipe.prepTime.isEmpty ? "–" : recipe.prepTime)
                metaItem(label: "KOCHZEIT", icon: "flame", value: recipe.cookTime.isEmpty ? "–" : recipe.cookTime)
                metaItem(label: "PORTIONEN", icon: "person.2", value: ServingsFormatter.format(currentServings))
            }

            FlowChipsLayout(spacing: 8) {
                Button {
                    store.toggleCookMode()
                } label: {
                    Label("Kochmodus", systemImage: "flame.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                        .background(RezepteTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.toggleFavorite(recipe)
                } label: {
                    Label(recipe.favorite ? "Favorit" : "Merken", systemImage: recipe.favorite ? "heart.fill" : "heart")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(recipe.favorite ? RezepteTheme.accentSoft : RezepteTheme.surfaceAlt)
                        .foregroundStyle(recipe.favorite ? RezepteTheme.accent : RezepteTheme.inkPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(recipe.favorite ? RezepteTheme.accentBorder : RezepteTheme.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    store.activeSheet = .editor(recipe)
                } label: {
                    Label("Bearbeiten", systemImage: "pencil")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RezepteTheme.surfaceAlt)
                        .foregroundStyle(RezepteTheme.inkPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    store.prepareMarkdownExport(for: recipe)
                } label: {
                    Label(".md", systemImage: "square.and.arrow.up")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RezepteTheme.surfaceAlt)
                        .foregroundStyle(RezepteTheme.inkPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    showDeleteConfirmation = true
                } label: {
                    Image(systemName: "trash")
                        .font(.subheadline)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .foregroundStyle(RezepteTheme.danger)
                        .background(RezepteTheme.dangerSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("Rezept löschen")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ratingStars: some View {
        HStack(spacing: 3) {
            ForEach(1...5, id: \.self) { star in
                Button {
                    store.setRating(star, for: recipe)
                } label: {
                    Image(systemName: star <= recipe.rating ? "star.fill" : "star")
                        .font(.subheadline)
                        .foregroundStyle(star <= recipe.rating ? RezepteTheme.amber : RezepteTheme.borderStrong)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(star) Sterne")
            }
        }
    }

    private func metaItem(label: String, icon: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(RezepteTheme.inkMuted)
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(RezepteTheme.accent)
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RezepteTheme.inkPrimary)
            }
        }
    }

    // MARK: - Ingredients Panel

    private var ingredientsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Zutaten")
                    .font(RezepteTheme.serifFont(size: 20, weight: .bold))
                    .foregroundStyle(RezepteTheme.inkPrimary)
                Spacer()
                Button("An Todoist") {
                    store.activeSheet = .todoist(recipe)
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(RezepteTheme.surfaceAlt)
                .foregroundStyle(RezepteTheme.inkPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
                )
                .buttonStyle(.plain)

                Button("Zurücksetzen") {
                    store.clearCheckedIngredients(for: recipe.id)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(RezepteTheme.inkMuted)
                .buttonStyle(.plain)
            }

            IngredientChecklistView(recipe: recipe, factor: factor, isLargeText: isCookMode)
        }
        .editorialCard()
    }

    // MARK: - Directions Panel

    private var directionsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Zubereitung")
                    .font(RezepteTheme.serifFont(size: 20, weight: .bold))
                    .foregroundStyle(RezepteTheme.inkPrimary)
                Spacer()
                Text("Zeitangaben anklicken für Timer")
                    .font(.caption)
                    .foregroundStyle(RezepteTheme.inkMuted)
            }

            VStack(spacing: 10) {
                ForEach(Array(recipe.directions.enumerated()), id: \.offset) { idx, step in
                    let isDone = store.isStepDone(recipeID: recipe.id, index: idx)
                    let isActive = activeStep == idx && !isDone

                    HStack(alignment: .top, spacing: 12) {
                        Button {
                            store.toggleStepDone(recipeID: recipe.id, index: idx)
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(isDone ? RezepteTheme.sage : (isActive ? RezepteTheme.accent : RezepteTheme.surfaceAlt))
                                    .frame(width: 30, height: 30)
                                if isDone {
                                    Image(systemName: "checkmark")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.white)
                                } else {
                                    Text("\(idx + 1)")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(isActive ? .white : RezepteTheme.inkSecondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        StepTextWithTimersView(
                            text: step,
                            stepIndex: idx,
                            font: isCookMode ? .title3 : .body,
                            onStartTimer: { label, sec in
                                store.startTimer(label: label, seconds: sec)
                            }
                        )
                        .opacity(isDone ? 0.5 : 1.0)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                    .background(isActive ? RezepteTheme.accentSoft.opacity(0.6) : RezepteTheme.surfaceAlt.opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isActive ? RezepteTheme.accentBorder : Color.clear, lineWidth: 1.5)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        store.setActiveStep(idx, for: recipe)
                    }
                }
            }
        }
        .editorialCard()
    }

    // MARK: - Notes & Source Panel

    private var notesPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Notizen & Quelle")
                    .font(RezepteTheme.serifFont(size: 18, weight: .bold))
                Spacer()
                if !recipe.source.isEmpty {
                    if let url = URL(string: recipe.source),
                       recipe.source.lowercased().hasPrefix("http") {
                        Link(destination: url) {
                            Label("Quelle", systemImage: "arrow.up.right.square")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(RezepteTheme.accent)
                        }
                    } else {
                        Text("Quelle: \(recipe.source)")
                            .font(.caption)
                            .foregroundStyle(RezepteTheme.inkMuted)
                    }
                }
            }
            InlineMarkdownText(text: recipe.notes.isEmpty ? "Keine Notizen hinterlegt." : recipe.notes)
                .font(.subheadline)
                .foregroundStyle(RezepteTheme.inkSecondary)
        }
        .editorialCard()
    }

    // MARK: - Obsidian Markdown Panel

    private var markdownPanel: some View {
        let mdFileName = recipe.fileName.isEmpty ? "\(ObsidianMarkdown.slugify(recipe.title)).md" : recipe.fileName
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Obsidian Markdown (\(mdFileName))")
                    .font(RezepteTheme.serifFont(size: 18, weight: .bold))
                Spacer()
                Button("Kopieren") {
                    store.copyMarkdown(for: recipe)
                }
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(RezepteTheme.surfaceAlt)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .buttonStyle(.plain)

                Button(store.showMarkdownPreview ? "Ausblenden" : "Vorschau") {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.showMarkdownPreview.toggle()
                    }
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(RezepteTheme.accent)
                .buttonStyle(.plain)
            }

            if store.showMarkdownPreview {
                ScrollView(.horizontal, showsIndicators: true) {
                    Text(ObsidianMarkdown.serializeRecipe(recipe))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(RezepteTheme.inkPrimary)
                        .textSelection(.enabled)
                        .padding(12)
                }
                .background(RezepteTheme.surfaceAlt)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                Text("Gespeichert im Obsidian-Format mit YAML-Frontmatter, Zutatenliste und Zubereitung.")
                    .font(.caption)
                    .foregroundStyle(RezepteTheme.inkMuted)
            }
        }
        .editorialCard()
    }
}

/// Wiederverwendbare Zutatenliste mit Abhak-Kreisen und Gruppentiteln (`### ...`).
struct IngredientChecklistView: View {
    @Environment(AppStore.self) private var store
    let recipe: Recipe
    let factor: Double
    var isLargeText: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { idx, rawLine in
                let parsed = IngredientScaler.parseIngredientLine(rawLine)
                if parsed.isGroup {
                    Text(parsed.groupTitle ?? "")
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .tracking(0.6)
                        .foregroundStyle(RezepteTheme.accent)
                        .padding(.top, idx == 0 ? 0 : 8)
                } else {
                    let scaled = IngredientScaler.scaleIngredient(parsed, factor: factor)
                    let checked = store.isIngredientChecked(recipeID: recipe.id, index: idx)

                    Button {
                        store.toggleIngredient(recipeID: recipe.id, index: idx)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            ZStack {
                                Circle()
                                    .stroke(checked ? RezepteTheme.sage : RezepteTheme.borderStrong, lineWidth: 1.5)
                                    .background(Circle().fill(checked ? RezepteTheme.sage : Color.clear))
                                    .frame(width: 22, height: 22)
                                if checked {
                                    Image(systemName: "checkmark")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.white)
                                }
                            }
                            .padding(.top, 1)

                            HStack(alignment: .firstTextBaseline, spacing: 5) {
                                if !scaled.quantityText.isEmpty {
                                    Text(scaled.quantityText)
                                        .font(isLargeText ? .body.weight(.bold) : .subheadline.weight(.bold))
                                        .foregroundStyle(checked ? RezepteTheme.inkMuted : RezepteTheme.accent)
                                        .monospacedDigit()
                                }
                                InlineMarkdownText(text: scaled.name)
                                    .font(isLargeText ? .body : .subheadline)
                                    .foregroundStyle(checked ? RezepteTheme.inkMuted : RezepteTheme.inkPrimary)
                                    .strikethrough(checked)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
