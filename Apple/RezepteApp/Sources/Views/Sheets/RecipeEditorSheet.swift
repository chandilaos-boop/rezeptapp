import SwiftUI
import PhotosUI
import RezepteCore

#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Editor zum Erstellen und Bearbeiten eines Rezepts inkl. nativer Foto-Auswahl (`PhotosPicker`).
struct RecipeEditorSheet: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let editingRecipe: Recipe?

    @State private var title: String
    @State private var categoriesText: String
    @State private var servings: Int
    @State private var prepTime: String
    @State private var cookTime: String
    @State private var source: String
    @State private var imageValue: String
    @State private var imageChangedViaPicker: Bool = false
    @State private var ingredientsText: String
    @State private var directionsText: String
    @State private var notes: String
    @State private var selectedPhotoItem: PhotosPickerItem? = nil

    init(editingRecipe: Recipe?) {
        self.editingRecipe = editingRecipe
        _title = State(initialValue: editingRecipe?.title ?? "")
        _categoriesText = State(initialValue: (editingRecipe?.categories ?? ["Hauptgericht"]).joined(separator: ", "))
        _servings = State(initialValue: max(1, Int((editingRecipe?.servings ?? 4).rounded())))
        _prepTime = State(initialValue: editingRecipe?.prepTime ?? (editingRecipe == nil ? "15 Min." : ""))
        _cookTime = State(initialValue: editingRecipe?.cookTime ?? (editingRecipe == nil ? "25 Min." : ""))
        _source = State(initialValue: editingRecipe?.source ?? "")
        _imageValue = State(initialValue: editingRecipe?.image ?? "")
        _ingredientsText = State(initialValue: (editingRecipe?.ingredients ?? []).joined(separator: "\n"))
        _directionsText = State(initialValue: (editingRecipe?.directions ?? []).joined(separator: "\n"))
        _notes = State(initialValue: editingRecipe?.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Grunddaten") {
                    TextField("Titel *", text: $title)
                    TextField("Kategorien (kommagetrennt)", text: $categoriesText)
                    Stepper("Portionen: \(servings)", value: $servings, in: 1...50)
                    TextField("Vorbereitungszeit (z. B. 15 Min.)", text: $prepTime)
                    TextField("Kochzeit (z. B. 30 Min.)", text: $cookTime)
                    TextField("Quelle / URL", text: $source)
                }

                Section("Foto vom Gericht") {
                    HStack(spacing: 12) {
                        RecipeImageView(imageSource: imageValue, title: title.isEmpty ? "R" : title, cornerRadius: 10)
                            .frame(width: 60, height: 60)

                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Bild-URL oder ./images/...", text: $imageValue)
                                .font(.caption)
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label("Foto aus Mediathek wählen", systemImage: "photo.on.rectangle")
                                    .font(.caption.weight(.semibold))
                            }
                        }
                    }
                }

                Section("Zutaten (eine pro Zeile, ### für Gruppen)") {
                    TextEditor(text: $ingredientsText)
                        .font(.body)
                        .frame(minHeight: 130)
                }

                Section("Zubereitung (ein Schritt pro Zeile)") {
                    TextEditor(text: $directionsText)
                        .font(.body)
                        .frame(minHeight: 140)
                }

                Section("Notizen") {
                    TextEditor(text: $notes)
                        .font(.body)
                        .frame(minHeight: 80)
                }
            }
            .formStyle(.grouped)
            .navigationTitle(editingRecipe == nil ? "Neues Rezept" : "Rezept bearbeiten")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editingRecipe == nil ? "Erstellen" : "Speichern") {
                        save()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let jpegDataURL = Self.resizedJPEGDataURL(from: data, maxSide: 1000, quality: 0.82) {
                        imageValue = jpegDataURL
                        imageChangedViaPicker = true
                        store.showToast("Foto übernommen")
                    } else {
                        store.showToast("Foto konnte nicht geladen werden")
                    }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 640, minHeight: 620, idealHeight: 720)
        #endif
    }

    private func save() {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }

        let categories = categoriesText
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let ingredients = ingredientsText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let directions = directionsText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        let slug = ObsidianMarkdown.slugify(cleanTitle)
        let suffix = String(Int(Date().timeIntervalSince1970 * 1000), radix: 36).suffix(4)
        let existing = editingRecipe

        let recipe = Recipe(
            id: existing?.id ?? "\(slug)-\(suffix)",
            fileName: existing?.fileName ?? "\(slug).md",
            relPath: existing?.relPath ?? existing?.fileName ?? "\(slug).md",
            githubSha: existing?.githubSha,
            title: cleanTitle,
            categories: categories.isEmpty ? ["Allgemein"] : categories,
            prepTime: prepTime.trimmingCharacters(in: .whitespacesAndNewlines),
            cookTime: cookTime.trimmingCharacters(in: .whitespacesAndNewlines),
            servings: Double(max(1, servings)),
            rating: existing?.rating ?? 0,
            favorite: existing?.favorite ?? false,
            source: source.trimmingCharacters(in: .whitespacesAndNewlines),
            status: existing?.status ?? "aktiv",
            image: imageValue.trimmingCharacters(in: .whitespacesAndNewlines),
            rawImage: imageChangedViaPicker ? nil : existing?.rawImage,
            ingredients: ingredients,
            directions: directions,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            updatedAt: ISO8601DateFormatter().string(from: Date())
        )

        store.saveRecipe(recipe, isNew: existing == nil)
        dismiss()
    }

    private static func resizedJPEGDataURL(from data: Data, maxSide: CGFloat, quality: CGFloat) -> String? {
        #if os(iOS)
        guard let image = UIImage(data: data) else { return nil }
        let size = image.size
        let scale = min(1.0, maxSide / max(size.width, size.height))
        let targetSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        guard let jpeg = resized.jpegData(compressionQuality: quality) else { return nil }
        return "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
        #elseif os(macOS)
        guard let image = NSImage(data: data) else { return nil }
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1.0, maxSide / max(size.width, size.height))
        let targetSize = NSSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())

        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(targetSize.width),
            pixelsHigh: Int(targetSize.height),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )
        guard let rep else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(origin: .zero, size: targetSize))
        NSGraphicsContext.restoreGraphicsState()
        guard let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: quality]) else {
            return nil
        }
        return "data:image/jpeg;base64,\(jpeg.base64EncodedString())"
        #endif
    }
}
