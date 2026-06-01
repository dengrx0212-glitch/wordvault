import AVFoundation
import SwiftUI
import WordVaultCore

@main
struct WordVaultApp: App {
    @StateObject private var model = WordVaultViewModel()

    var body: some Scene {
        WindowGroup("生词仓") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 980, minHeight: 640)
        }
        .windowResizability(.contentSize)
    }
}

@MainActor
final class WordVaultViewModel: ObservableObject {
    enum StatusFilter: String, CaseIterable, Identifiable {
        case all
        case new
        case familiar

        var id: String { rawValue }

        var label: String {
            switch self {
            case .all:
                "全部"
            case .new:
                "未学"
            case .familiar:
                "熟悉"
            }
        }
    }

    @Published var lookupText = ""
    @Published var listSearchText = ""
    @Published var filter: StatusFilter = .all
    @Published var entries: [VocabularyEntry] = []
    @Published var selectedID: VocabularyEntry.ID?
    @Published var isLookingUp = false
    @Published var message = "输入英文单词开始查询。"

    private let store: VocabularyStore
    private let lookupService: DictionaryLookupService
    private var audioPlayer: AVPlayer?

    init(
        store: VocabularyStore = VocabularyStore(),
        lookupService: DictionaryLookupService = DictionaryLookupService()
    ) {
        self.store = store
        self.lookupService = lookupService
        load()
    }

    var filteredEntries: [VocabularyEntry] {
        let trimmedSearch = listSearchText.trimmingCharacters(in: .whitespacesAndNewlines)

        return entries.filter { entry in
            let statusMatches: Bool
            switch filter {
            case .all:
                statusMatches = true
            case .new:
                statusMatches = entry.status == .new
            case .familiar:
                statusMatches = entry.status == .familiar
            }

            guard statusMatches else { return false }
            guard !trimmedSearch.isEmpty else { return true }

            let haystack = ([entry.word, entry.phonetic ?? "", entry.notes] + entry.chineseDefinitions + entry.meanings.map(\.definition))
                .joined(separator: " ")
            return haystack.localizedCaseInsensitiveContains(trimmedSearch)
        }
    }

    var selectedEntry: VocabularyEntry? {
        guard let selectedID else { return entries.first }
        return entries.first(where: { $0.id == selectedID })
    }

    func load() {
        do {
            entries = VocabularyMerger.sort(try store.load())
            selectedID = entries.first?.id
            message = entries.isEmpty ? "输入英文单词开始查询。" : "已加载 \(entries.count) 个生词。"
        } catch {
            entries = []
            message = "生词本读取失败：\(error.localizedDescription)"
        }
    }

    func lookup() {
        guard !isLookingUp else { return }
        let word = lookupText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.isEmpty else {
            message = "请输入要查询的英文单词。"
            return
        }

        isLookingUp = true
        message = "正在查询 \(word)..."

        Task {
            do {
                let lookup = try await lookupService.lookup(word: word)
                let result = VocabularyMerger.upsert(lookup: lookup, into: entries)
                entries = result.entries
                selectedID = result.selected.id
                lookupText = result.selected.word
                try saveEntries()
                message = "已保存 \(result.selected.word)，累计查询 \(result.selected.lookupCount) 次。"
            } catch {
                message = error.localizedDescription
            }
            isLookingUp = false
        }
    }

    func toggleStatus(for entry: VocabularyEntry) {
        update(entryID: entry.id) { item in
            item.status = item.status == .new ? .familiar : .new
        }
    }

    func updateNotes(for entry: VocabularyEntry, notes: String) {
        update(entryID: entry.id) { item in
            item.notes = notes
        }
    }

    func notes(for entry: VocabularyEntry) -> String {
        entries.first(where: { $0.id == entry.id })?.notes ?? entry.notes
    }

    func playAudio(for entry: VocabularyEntry) {
        guard let audioURL = entry.audioURL else { return }
        audioPlayer = AVPlayer(url: audioURL)
        audioPlayer?.play()
    }

    private func update(entryID: VocabularyEntry.ID, mutate: (inout VocabularyEntry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.id == entryID }) else { return }
        mutate(&entries[index])

        do {
            try saveEntries()
            message = "已保存更改。"
        } catch {
            message = "保存失败：\(error.localizedDescription)"
        }
    }

    private func saveEntries() throws {
        try store.save(entries)
        entries = VocabularyMerger.sort(entries)
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: WordVaultViewModel

    var body: some View {
        VStack(spacing: 0) {
            lookupBar
            Divider()
            NavigationSplitView {
                SidebarView()
                    .navigationSplitViewColumnWidth(min: 280, ideal: 340)
            } detail: {
                DetailView(entry: model.selectedEntry)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var lookupBar: some View {
        HStack(spacing: 12) {
            TextField("输入英文单词", text: $model.lookupText)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 18, weight: .medium))
                .onSubmit {
                    model.lookup()
                }

            Button {
                model.lookup()
            } label: {
                if model.isLookingUp {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 52)
                } else {
                    Label("查询", systemImage: "magnifyingglass")
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isLookingUp)
        }
        .padding(16)
    }
}

struct SidebarView: View {
    @EnvironmentObject private var model: WordVaultViewModel

    var body: some View {
        VStack(spacing: 12) {
            TextField("搜索生词本", text: $model.listSearchText)
                .textFieldStyle(.roundedBorder)

            Picker("状态", selection: $model.filter) {
                ForEach(WordVaultViewModel.StatusFilter.allCases) { filter in
                    Text(filter.label).tag(filter)
                }
            }
            .pickerStyle(.segmented)

            List(model.filteredEntries, selection: $model.selectedID) { entry in
                EntryRow(entry: entry)
                    .tag(entry.id)
            }
            .overlay {
                if model.filteredEntries.isEmpty {
                    EmptyStateView(text: model.entries.isEmpty ? "还没有保存的单词" : "没有匹配结果")
                }
            }

            Text(model.message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
    }
}

struct EntryRow: View {
    let entry: VocabularyEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(entry.word)
                    .font(.headline)
                Spacer()
                Text(entry.status.displayName)
                    .font(.caption)
                    .foregroundStyle(entry.status == .new ? .orange : .green)
            }

            Text(entry.chineseDefinitions.first ?? entry.meanings.first?.definition ?? "")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(.vertical, 4)
    }
}

struct DetailView: View {
    @EnvironmentObject private var model: WordVaultViewModel
    let entry: VocabularyEntry?

    var body: some View {
        Group {
            if let entry {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        header(for: entry)
                        definitions(for: entry)
                        examples(for: entry)
                        synonyms(for: entry)
                        notes(for: entry)
                    }
                    .padding(28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                EmptyStateView(text: "查询后会在这里显示释义")
            }
        }
    }

    private func header(for entry: VocabularyEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.word)
                    .font(.system(size: 42, weight: .bold))
                if let phonetic = entry.phonetic {
                    Text(phonetic)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                Button {
                    model.toggleStatus(for: entry)
                } label: {
                    Label(entry.status == .new ? "标记熟悉" : "改为未学", systemImage: entry.status == .new ? "checkmark.circle" : "arrow.uturn.backward.circle")
                }

                Button {
                    model.playAudio(for: entry)
                } label: {
                    Label("发音", systemImage: "speaker.wave.2")
                }
                .disabled(entry.audioURL == nil)

                Text("查询 \(entry.lookupCount) 次")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                Text(entry.lastLookedUpAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func definitions(for entry: VocabularyEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "释义")

            ForEach(Array(entry.meanings.enumerated()), id: \.offset) { index, meaning in
                VStack(alignment: .leading, spacing: 6) {
                    Text(meaning.partOfSpeech)
                        .font(.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(.blue)

                    Text(meaning.definition)
                        .font(.body)

                    if entry.chineseDefinitions.indices.contains(index) {
                        Text(entry.chineseDefinitions[index])
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    @ViewBuilder
    private func examples(for entry: VocabularyEntry) -> some View {
        if !entry.examples.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "例句")
                ForEach(entry.examples, id: \.self) { example in
                    Text(example)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder
    private func synonyms(for entry: VocabularyEntry) -> some View {
        if !entry.synonyms.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: "同义词")
                Text(entry.synonyms.prefix(12).joined(separator: ", "))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func notes(for entry: VocabularyEntry) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "备注")
            TextEditor(
                text: Binding(
                    get: { model.notes(for: entry) },
                    set: { model.updateNotes(for: entry, notes: $0) }
                )
            )
            .font(.body)
            .frame(minHeight: 90)
            .scrollContentBackground(.hidden)
            .background(Color(nsColor: .textBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }
}

struct SectionTitle: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.primary)
    }
}

struct EmptyStateView: View {
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "book.closed")
                .font(.system(size: 34))
                .foregroundStyle(.secondary)
            Text(text)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
