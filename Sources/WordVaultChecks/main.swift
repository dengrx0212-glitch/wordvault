import Foundation
import WordVaultCore

enum CheckFailure: Error, CustomStringConvertible {
    case failed(String)

    var description: String {
        switch self {
        case .failed(let message):
            message
        }
    }
}

func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() {
        throw CheckFailure.failed(message)
    }
}

func checkInsert() throws {
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let lookup = VocabularyEntry(
        word: "hello",
        phonetic: "həˈləʊ",
        meanings: [WordMeaning(partOfSpeech: "noun", definition: "A greeting.")],
        chineseDefinitions: ["问候。"],
        createdAt: now,
        lastLookedUpAt: now
    )

    let result = VocabularyMerger.upsert(lookup: lookup, into: [], now: now)

    try expect(result.entries.count == 1, "insert should create one entry")
    try expect(result.selected.word == "hello", "insert should select the new word")
    try expect(result.selected.lookupCount == 1, "new entry lookup count should be one")
    try expect(result.selected.status == .new, "new entry should start as 未学")
}

func checkDuplicateUpdate() throws {
    let createdAt = Date(timeIntervalSince1970: 1_700_000_000)
    let later = Date(timeIntervalSince1970: 1_700_000_100)
    let existing = VocabularyEntry(
        word: "hello",
        phonetic: "old",
        meanings: [WordMeaning(partOfSpeech: "noun", definition: "Old definition.")],
        chineseDefinitions: ["旧解释。"],
        createdAt: createdAt,
        lastLookedUpAt: createdAt,
        lookupCount: 2,
        status: .familiar,
        notes: "keep this"
    )
    let lookup = VocabularyEntry(
        word: "hello",
        phonetic: "new",
        meanings: [WordMeaning(partOfSpeech: "interjection", definition: "Used as a greeting.")],
        chineseDefinitions: ["用作问候。"],
        createdAt: later,
        lastLookedUpAt: later
    )

    let result = VocabularyMerger.upsert(lookup: lookup, into: [existing], now: later)

    try expect(result.entries.count == 1, "duplicate lookup should not create a second entry")
    try expect(result.selected.lookupCount == 3, "duplicate lookup should increment lookup count")
    try expect(result.selected.status == .familiar, "duplicate lookup should preserve status")
    try expect(result.selected.notes == "keep this", "duplicate lookup should preserve notes")
    try expect(result.selected.phonetic == "new", "duplicate lookup should refresh lookup data")
    try expect(result.selected.lastLookedUpAt == later, "duplicate lookup should refresh last lookup date")
}

func checkStoreRoundTrip() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    let fileURL = directory.appendingPathComponent("vocabulary.json")
    let store = VocabularyStore(fileURL: fileURL)
    let entry = VocabularyEntry(
        word: "swift",
        phonetic: "swɪft",
        meanings: [WordMeaning(partOfSpeech: "adjective", definition: "Moving quickly.")],
        chineseDefinitions: ["快速移动。"],
        createdAt: Date(timeIntervalSince1970: 1_700_000_000),
        lastLookedUpAt: Date(timeIntervalSince1970: 1_700_000_010)
    )

    try store.save([entry])
    let loaded = try store.load()

    try expect(loaded == [entry], "store should round-trip JSON entries")
}

do {
    try checkInsert()
    try checkDuplicateUpdate()
    try checkStoreRoundTrip()
    print("WordVault checks passed.")
} catch {
    fputs("WordVault checks failed: \(error)\n", stderr)
    exit(1)
}
