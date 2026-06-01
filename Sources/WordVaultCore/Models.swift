import Foundation

public enum WordStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case new
    case familiar

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .new:
            "未学"
        case .familiar:
            "熟悉"
        }
    }
}

public struct WordMeaning: Codable, Equatable, Hashable, Sendable {
    public var partOfSpeech: String
    public var definition: String
    public var example: String?
    public var synonyms: [String]

    public init(partOfSpeech: String, definition: String, example: String? = nil, synonyms: [String] = []) {
        self.partOfSpeech = partOfSpeech
        self.definition = definition
        self.example = example
        self.synonyms = synonyms
    }
}

public struct VocabularyEntry: Codable, Equatable, Identifiable, Sendable {
    public var word: String
    public var phonetic: String?
    public var audioURL: URL?
    public var meanings: [WordMeaning]
    public var chineseDefinitions: [String]
    public var examples: [String]
    public var synonyms: [String]
    public var createdAt: Date
    public var lastLookedUpAt: Date
    public var lookupCount: Int
    public var status: WordStatus
    public var notes: String

    public var id: String { word.lowercased() }

    public init(
        word: String,
        phonetic: String? = nil,
        audioURL: URL? = nil,
        meanings: [WordMeaning],
        chineseDefinitions: [String] = [],
        examples: [String] = [],
        synonyms: [String] = [],
        createdAt: Date,
        lastLookedUpAt: Date,
        lookupCount: Int = 1,
        status: WordStatus = .new,
        notes: String = ""
    ) {
        self.word = word
        self.phonetic = phonetic
        self.audioURL = audioURL
        self.meanings = meanings
        self.chineseDefinitions = chineseDefinitions
        self.examples = examples
        self.synonyms = synonyms
        self.createdAt = createdAt
        self.lastLookedUpAt = lastLookedUpAt
        self.lookupCount = lookupCount
        self.status = status
        self.notes = notes
    }
}

public enum VocabularyMerger {
    public static func upsert(
        lookup: VocabularyEntry,
        into entries: [VocabularyEntry],
        now: Date = Date()
    ) -> (entries: [VocabularyEntry], selected: VocabularyEntry) {
        var updatedEntries = entries
        let lookupID = lookup.id

        if let index = updatedEntries.firstIndex(where: { $0.id == lookupID }) {
            var existing = updatedEntries[index]
            existing.phonetic = lookup.phonetic
            existing.audioURL = lookup.audioURL
            existing.meanings = lookup.meanings
            existing.chineseDefinitions = lookup.chineseDefinitions
            existing.examples = lookup.examples
            existing.synonyms = lookup.synonyms
            existing.lastLookedUpAt = now
            existing.lookupCount += 1
            updatedEntries[index] = existing
            return (sort(updatedEntries), existing)
        }

        var newEntry = lookup
        newEntry.createdAt = now
        newEntry.lastLookedUpAt = now
        newEntry.lookupCount = 1
        newEntry.status = .new
        newEntry.notes = ""
        updatedEntries.append(newEntry)
        return (sort(updatedEntries), newEntry)
    }

    public static func sort(_ entries: [VocabularyEntry]) -> [VocabularyEntry] {
        entries.sorted {
            if $0.lastLookedUpAt == $1.lastLookedUpAt {
                return $0.word.localizedCaseInsensitiveCompare($1.word) == .orderedAscending
            }
            return $0.lastLookedUpAt > $1.lastLookedUpAt
        }
    }
}
