import Foundation
import SpeaklyCore

public actor LocalStore: LessonRepository {
    private let content: URL
    private let file: URL

    public init(content: URL, directory: URL) {
        self.content = content
        self.file = directory.appendingPathComponent("speakly-position-v1.json")
    }

    public func load() throws -> Lesson {
        let bytes = try Data(contentsOf: content.appendingPathComponent("lesson.json"))
        let lesson = try Lesson.decode(bytes)
        for prompt in lesson.lines {
            let url = content.appendingPathComponent(prompt.audio)
            guard FileManager.default.isReadableFile(atPath: url.path) else {
                throw PracticeError.content
            }
        }
        return lesson
    }

    public func restore() throws -> Position? {
        do {
            return try JSONDecoder().decode(Position.self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
    }

    public func save(_ position: Position) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try JSONEncoder().encode(position).write(to: file, options: .atomic)
    }
}
