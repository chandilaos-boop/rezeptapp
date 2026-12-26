import SwiftUI

#if os(iOS)
import UIKit
typealias PlatformImage = UIImage
#elseif os(macOS)
import AppKit
typealias PlatformImage = NSImage
#endif

/// Lädt Rezeptfotos aus allen unterstützten Quellen:
/// - Gebündelte Starter-Bilder (`./images/spaghetti-bolognese.jpg`)
/// - Data-URLs (`data:image/...;base64,...`) aus GitHub-Sync oder Foto-Upload
/// - Lokale Vault-Dateien (`file://...`)
/// - Remote HTTP(S)-URLs (Web-Import oder lokaler Server `/api/vault/asset`)
struct RecipeImageView: View {
    let imageSource: String
    let title: String
    var cornerRadius: CGFloat = 0

    var body: some View {
        Group {
            if let localImage = resolvedPlatformImage(from: imageSource) {
                platformSwiftUIImage(localImage)
                    .resizable()
                    .scaledToFill()
            } else if let remoteURL = remoteImageURL(from: imageSource) {
                AsyncImage(url: remoteURL) { phase in
                    switch phase {
                    case .success(let image):
                        image
                            .resizable()
                            .scaledToFill()
                    case .failure:
                        placeholder
                    case .empty:
                        ZStack {
                            RezepteTheme.surfaceAlt
                            ProgressView()
                                .controlSize(.small)
                        }
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private var placeholder: some View {
        ZStack {
            RezepteTheme.accentSoft
            Text(String(title.prefix(1)).uppercased())
                .font(RezepteTheme.serifFont(size: 22, weight: .bold))
                .foregroundStyle(RezepteTheme.accent)
        }
    }

    private func platformSwiftUIImage(_ img: PlatformImage) -> Image {
        #if os(iOS)
        Image(uiImage: img)
        #elseif os(macOS)
        Image(nsImage: img)
        #endif
    }

    private func remoteImageURL(from source: String) -> URL? {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") else {
            return nil
        }
        return URL(string: trimmed)
    }

    private func resolvedPlatformImage(from source: String) -> PlatformImage? {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 1. Data URL (data:image/...;base64,...)
        if trimmed.hasPrefix("data:image/"), let comma = trimmed.firstIndex(of: ",") {
            let b64 = String(trimmed[trimmed.index(after: comma)...])
            if let data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) {
                return PlatformImage(data: data)
            }
        }

        // 2. Local file:// URL (e.g. from local Obsidian folder)
        if trimmed.hasPrefix("file://"), let url = URL(string: trimmed) {
            if let data = try? Data(contentsOf: url) {
                return PlatformImage(data: data)
            }
        }

        // 3. Bundled starter image (`./images/<name>.jpg` or `<name>.jpg`)
        let cleanName = URL(fileURLWithPath: trimmed).deletingPathExtension().lastPathComponent
        let ext = URL(fileURLWithPath: trimmed).pathExtension
        if !cleanName.isEmpty {
            if let bundleURL = Bundle.main.url(
                forResource: cleanName,
                withExtension: ext.isEmpty ? "jpg" : ext,
                subdirectory: "StarterImages"
            ) ?? Bundle.main.url(forResource: cleanName, withExtension: ext.isEmpty ? "jpg" : ext) {
                if let data = try? Data(contentsOf: bundleURL) {
                    return PlatformImage(data: data)
                }
            }
        }

        return nil
    }
}
