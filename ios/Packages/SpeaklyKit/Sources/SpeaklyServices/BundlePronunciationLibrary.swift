import Foundation
import SpeaklyCore

public actor BundlePronunciationLibrary: PronunciationLibrary {
    private let root: URL
    private var cached: PronunciationCatalog?

    public init(root: URL) { self.root = root }

    public func catalog() throws -> PronunciationCatalog {
        if let cached { return cached }
        let file = root.appendingPathComponent("catalog.json")
        let catalog = try PronunciationCatalog.decode(Data(contentsOf: file, options: .mappedIfSafe))
        cached = catalog
        return catalog
    }
}
