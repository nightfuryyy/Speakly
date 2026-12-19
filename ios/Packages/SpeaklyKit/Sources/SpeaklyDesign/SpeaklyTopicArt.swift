#if os(iOS)
import SwiftUI
import UIKit

/// The illustrations and backgrounds from src/Art.jsx, not emoji or a runtime download.
/// The atlas uses one immutable slot per illustration; the web's remaining slots
/// reuse its conversation graphic with the same six-color background rotation.
public struct SpeaklyTopicArt: View {
    public let slot: Int

    public init(slot: Int) { self.slot = slot }

    @MainActor private static let tiles: [UIImage] = {
        guard let url = Bundle.module.url(forResource: "topic-progress-atlas", withExtension: "png"),
              let image = UIImage(contentsOfFile: url.path)?.cgImage,
              image.height > 0, image.width == image.height * 22 else { return [] }
        let side = image.height
        return (0..<22).compactMap { i in
            image.cropping(to: CGRect(x: i * side, y: 0, width: side, height: side)).map { UIImage(cgImage: $0) }
        }
    }()

    public var body: some View {
        let tiles = Self.tiles
        let shape = RoundedRectangle(cornerRadius: 4)
        Group {
            if tiles.indices.contains(slot) {
                Image(uiImage: tiles[slot]).resizable().scaledToFit()
            } else {
                Image(systemName: "text.bubble").foregroundStyle(SpeaklyWeb.accentDark)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(SpeaklyWeb.accentSoft)
            }
        }
        .frame(width: 36, height: 36).clipShape(shape)
        .overlay { shape.strokeBorder(SpeaklyWeb.line).allowsHitTesting(false) }
        .accessibilityHidden(true)
    }
}
#endif
