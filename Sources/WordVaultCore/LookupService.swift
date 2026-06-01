import Foundation

public enum LookupError: LocalizedError, Equatable {
    case emptyWord
    case invalidWord
    case notFound
    case network(String)
    case invalidResponse

    public var errorDescription: String? {
        switch self {
        case .emptyWord:
            "请输入要查询的英文单词。"
        case .invalidWord:
            "第一版只支持英文单词查询。"
        case .notFound:
            "未找到释义，请检查拼写。"
        case .network(let message):
            "网络请求失败：\(message)"
        case .invalidResponse:
            "词典返回的数据无法识别。"
        }
    }
}

public struct DictionaryLookupService: Sendable {
    public init() {}

    public func lookup(word rawWord: String) async throws -> VocabularyEntry {
        let word = rawWord.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !word.isEmpty else { throw LookupError.emptyWord }
        guard word.range(of: #"^[a-zA-Z][a-zA-Z '-]*$"#, options: .regularExpression) != nil else {
            throw LookupError.invalidWord
        }

        let encodedWord = word.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? word
        let url = URL(string: "https://api.dictionaryapi.dev/api/v2/entries/en/\(encodedWord)")!
        let data = try await fetch(url: url)
        let responses = try JSONDecoder().decode([DictionaryEntryResponse].self, from: data)
        guard let first = responses.first else { throw LookupError.notFound }

        let meanings = first.flattenedMeanings(limit: 3)
        guard !meanings.isEmpty else { throw LookupError.notFound }

        let englishDefinitions = meanings.map(\.definition)
        let chineseDefinitions = await translateDefinitions(englishDefinitions)
        let examples = meanings.compactMap(\.example)
        let synonyms = Array(Set(meanings.flatMap(\.synonyms))).sorted()

        return VocabularyEntry(
            word: first.word,
            phonetic: first.bestPhonetic,
            audioURL: first.bestAudioURL,
            meanings: meanings,
            chineseDefinitions: chineseDefinitions,
            examples: examples,
            synonyms: synonyms,
            createdAt: Date(),
            lastLookedUpAt: Date(),
            lookupCount: 1,
            status: .new,
            notes: ""
        )
    }

    private func fetch(url: URL) async throws -> Data {
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw LookupError.invalidResponse
            }
            if httpResponse.statusCode == 404 {
                throw LookupError.notFound
            }
            guard (200...299).contains(httpResponse.statusCode) else {
                throw LookupError.network("HTTP \(httpResponse.statusCode)")
            }
            return data
        } catch let error as LookupError {
            throw error
        } catch {
            throw LookupError.network(error.localizedDescription)
        }
    }

    private func translateDefinitions(_ definitions: [String]) async -> [String] {
        var translations: [String] = []

        for definition in definitions {
            guard let translation = await translate(definition: definition), !translation.isEmpty else {
                translations.append("中文解释暂不可用")
                continue
            }
            translations.append(translation)
        }

        return translations
    }

    private func translate(definition: String) async -> String? {
        var components = URLComponents(string: "https://api.mymemory.translated.net/get")
        components?.queryItems = [
            URLQueryItem(name: "q", value: definition),
            URLQueryItem(name: "langpair", value: "en|zh-CN")
        ]

        guard let url = components?.url else { return nil }

        do {
            let data = try await fetch(url: url)
            let response = try JSONDecoder().decode(MyMemoryResponse.self, from: data)
            return response.responseData.translatedText
        } catch {
            return nil
        }
    }
}

private struct DictionaryEntryResponse: Decodable {
    let word: String
    let phonetic: String?
    let phonetics: [PhoneticResponse]?
    let meanings: [MeaningResponse]

    var bestPhonetic: String? {
        if let phonetic, !phonetic.isEmpty {
            return phonetic
        }
        return phonetics?.first(where: { ($0.text?.isEmpty == false) })?.text
    }

    var bestAudioURL: URL? {
        guard let audio = phonetics?.first(where: { ($0.audio?.isEmpty == false) })?.audio else {
            return nil
        }
        return URL(string: audio)
    }

    func flattenedMeanings(limit: Int) -> [WordMeaning] {
        var output: [WordMeaning] = []

        for meaning in meanings {
            for definition in meaning.definitions {
                output.append(
                    WordMeaning(
                        partOfSpeech: meaning.partOfSpeech,
                        definition: definition.definition,
                        example: definition.example,
                        synonyms: Array(Set(definition.synonyms + meaning.synonyms)).sorted()
                    )
                )

                if output.count == limit {
                    return output
                }
            }
        }

        return output
    }
}

private struct PhoneticResponse: Decodable {
    let text: String?
    let audio: String?
}

private struct MeaningResponse: Decodable {
    let partOfSpeech: String
    let definitions: [DefinitionResponse]
    let synonyms: [String]
}

private struct DefinitionResponse: Decodable {
    let definition: String
    let example: String?
    let synonyms: [String]
}

private struct MyMemoryResponse: Decodable {
    let responseData: MyMemoryData
}

private struct MyMemoryData: Decodable {
    let translatedText: String
}
