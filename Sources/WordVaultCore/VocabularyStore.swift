import Foundation

public final class VocabularyStore {
    public let fileURL: URL

    public init(fileURL: URL = VocabularyStore.defaultFileURL()) {
        self.fileURL = fileURL
    }

    public static func defaultFileURL() -> URL {
        let supportDirectory = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        )[0]
        return supportDirectory
            .appendingPathComponent("WordVault", isDirectory: true)
            .appendingPathComponent("vocabulary.json")
    }

    public func load() throws -> [VocabularyEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return []
        }

        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([VocabularyEntry].self, from: data)
    }

    public func save(_ entries: [VocabularyEntry]) throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(VocabularyMerger.sort(entries))
        try data.write(to: fileURL, options: [.atomic])
    }
}
