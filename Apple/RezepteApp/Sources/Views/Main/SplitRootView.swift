import SwiftUI
import RezepteCore

/// macOS & iPadOS Split-Screen-Ansicht mit Sidebar-Rezeptliste, Topbar und Kochmodus.
struct SplitRootView: View {
    @Environment(AppStore.self) private var store
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    var body: some View {
        Group {
            if store.cookMode, let recipe = store.selectedRecipe {
                VStack(spacing: 0) {
                    topBar(recipe: recipe)
                    RecipeDetailView(recipe: recipe, isCookMode: true)
                }
                .background(RezepteTheme.canvas)
            } else {
                NavigationSplitView(columnVisibility: $columnVisibility) {
                    sidebarView
                        .navigationSplitViewColumnWidth(min: 270, ideal: 310, max: 370)
                        #if os(iOS)
                        .toolbar(.hidden, for: .navigationBar)
                        #endif
                } detail: {
                    VStack(spacing: 0) {
                        topBar(recipe: store.selectedRecipe)
                        if let recipe = store.selectedRecipe {
                            RecipeDetailView(recipe: recipe, isCookMode: false)
                        } else {
                            emptyDetailView
                        }
                    }
                    .background(RezepteTheme.canvas)
                    #if os(iOS)
                    .toolbar(.hidden, for: .navigationBar)
                    #endif
                }
                .navigationSplitViewStyle(.balanced)
            }
        }
    }

    // MARK: - Sidebar

    private var sidebarView: some View {
        @Bindable var bindableStore = store

        return VStack(spacing: 0) {
            // Brand header
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(RezepteTheme.accent)
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: "book.pages.fill")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Color(hex: 0xFAF8F4))
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text("Rezepte")
                        .font(RezepteTheme.serifFont(size: 19, weight: .bold))
                        .foregroundStyle(RezepteTheme.inkPrimary)
                    Text("Obsidian Kochbuch")
                        .font(.caption2)
                        .foregroundStyle(RezepteTheme.inkMuted)
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)

            // Primary action buttons
            HStack(spacing: 8) {
                Button {
                    store.activeSheet = .editor(nil)
                } label: {
                    Label("Neues Rezept", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(RezepteTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.activeSheet = .importRecipe
                } label: {
                    Label("Import", systemImage: "link")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(RezepteTheme.surface)
                        .foregroundStyle(RezepteTheme.inkPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            // Search box
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(RezepteTheme.inkMuted)
                TextField("Rezept oder Zutat suchen…", text: $bindableStore.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.subheadline)
                if !store.searchQuery.isEmpty {
                    Button {
                        store.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(RezepteTheme.inkMuted)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RezepteTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            // Vault / Sync card
            vaultCard
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

            // Category chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    categoryChip(title: "Alle (\(store.recipes.count))", key: "Alle")
                    categoryChip(title: "Favoriten", key: "Favoriten")
                    ForEach(store.allCategories, id: \.name) { cat in
                        categoryChip(title: "\(cat.name) (\(cat.count))", key: cat.name)
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 10)

            Divider()

            // Recipe list
            ScrollView {
                LazyVStack(spacing: 6) {
                    if store.filteredRecipes.isEmpty {
                        Text("Keine passenden Rezepte.")
                            .font(.subheadline)
                            .foregroundStyle(RezepteTheme.inkMuted)
                            .padding(.top, 24)
                    } else {
                        ForEach(store.filteredRecipes) { recipe in
                            sidebarRecipeRow(recipe)
                        }
                    }
                }
                .padding(12)
            }
        }
        .background(RezepteTheme.sidebar)
    }

    private var vaultCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(store.vaultName != nil ? RezepteTheme.sage : RezepteTheme.borderStrong)
                    .frame(width: 8, height: 8)
                Text(store.vaultName ?? "Obsidian Vault / Sync")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(RezepteTheme.inkPrimary)
                    .lineLimit(1)
                Spacer()
                if store.vaultName != nil {
                    Button("Trennen") {
                        store.disconnectSyncBackend()
                    }
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(RezepteTheme.inkMuted)
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                if store.activeBackend != .localOnly {
                    Button {
                        Task { await store.refreshFromActiveBackend() }
                    } label: {
                        HStack(spacing: 4) {
                            if store.isSyncing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.caption2)
                            }
                            Text(store.isSyncing ? "Lädt…" : "Sync")
                        }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(RezepteTheme.surfaceAlt)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isSyncing)
                }

                Button {
                    store.activeSheet = .syncSettings
                } label: {
                    Text(store.activeBackend == .localOnly ? "Verbinden…" : "Sync-Einstellungen")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(RezepteTheme.surfaceAlt)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.isImportingMarkdownFiles = true
                } label: {
                    Label(".md", systemImage: "square.and.arrow.down")
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(RezepteTheme.surfaceAlt)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(RezepteTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
        )
    }

    private func categoryChip(title: String, key: String) -> some View {
        let isActive = store.selectedCategory == key
        return Button {
            store.selectedCategory = key
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(isActive ? RezepteTheme.accent : RezepteTheme.surface)
                .foregroundStyle(isActive ? .white : RezepteTheme.inkSecondary)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(isActive ? RezepteTheme.accent : RezepteTheme.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func sidebarRecipeRow(_ recipe: Recipe) -> some View {
        let isSelected = store.selectedRecipe?.id == recipe.id
        let nutrition = store.nutritionSummary(for: recipe, servings: recipe.servings)
        let timeLabel = !recipe.cookTime.isEmpty ? recipe.cookTime : recipe.prepTime

        return Button {
            store.selectRecipe(recipe)
        } label: {
            HStack(spacing: 10) {
                RecipeImageView(imageSource: recipe.image, title: recipe.title, cornerRadius: 9)
                    .frame(width: 46, height: 46)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(recipe.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(RezepteTheme.inkPrimary)
                            .lineLimit(1)
                        if recipe.favorite {
                            Image(systemName: "heart.fill")
                                .font(.caption2)
                                .foregroundStyle(RezepteTheme.accent)
                        }
                    }
                    HStack(spacing: 4) {
                        Text("\(nutrition.perServing.kcal) kcal")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(RezepteTheme.sage)
                        if !timeLabel.isEmpty {
                            Text("· \(timeLabel)")
                                .font(.caption)
                                .foregroundStyle(RezepteTheme.inkMuted)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(isSelected ? RezepteTheme.surface : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(isSelected ? RezepteTheme.accentBorder : Color.clear, lineWidth: 1.5)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Topbar

    private func topBar(recipe: Recipe?) -> some View {
        HStack(spacing: 10) {
            if store.cookMode {
                Button {
                    store.toggleCookMode()
                } label: {
                    Label("Kochmodus beenden", systemImage: "arrow.left")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(RezepteTheme.surface)
                        .foregroundStyle(RezepteTheme.inkPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(RezepteTheme.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    store.activeSheet = .nutrition(initialQuery: "")
                } label: {
                    Label("Nährwert-DB", systemImage: "chart.bar.doc.horizontal")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(RezepteTheme.inkSecondary)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            WakeLockButton(isActive: store.wakeLock.isActive) {
                store.toggleWakeLock()
            }

            if recipe != nil && !store.cookMode {
                Button {
                    store.toggleCookMode()
                } label: {
                    Label("Kochmodus", systemImage: "flame.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(RezepteTheme.sage)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(RezepteTheme.canvas)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private var emptyDetailView: some View {
        VStack(spacing: 14) {
            Image(systemName: "fork.knife.circle")
                .font(.system(size: 48))
                .foregroundStyle(RezepteTheme.inkMuted)
            Text("Noch keine Rezepte vorhanden")
                .font(RezepteTheme.serifFont(size: 22, weight: .bold))
            Button {
                store.activeSheet = .editor(nil)
            } label: {
                Label("Neues Rezept erstellen", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(RezepteTheme.accent)
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
