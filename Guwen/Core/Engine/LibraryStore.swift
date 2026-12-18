import Foundation
import Observation

/// 資料引擎：管理文獻與註釋，並以 JSON 持久化。UI 只透過此介面存取資料。
@MainActor
@Observable
final class LibraryStore {
    private(set) var documents: [Document] = []
    private(set) var annotations: [Annotation] = []
    var lastError: String?

    /// 書庫資料夾：`documents/<id>.json` 一篇一檔（原文與篇名），`state.json` 存註釋與閱讀狀態。
    /// 外部程式（如 MCP）可直接在 `documents/` 放入新檔，App 會自動載入。
    private let rootURL: URL
    private var documentsURL: URL { rootURL.appendingPathComponent("documents", isDirectory: true) }
    private var stateURL: URL { rootURL.appendingPathComponent("state.json") }
    private var legacyURL: URL { rootURL.appendingPathComponent("library.json") }

    /// 一篇文獻的檔案內容。閱讀狀態不在此，避免捲動時重寫原文。
    private struct DocumentFile: Codable {
        var id: UUID
        var title: String
        var rawText: String
        var createdAt: Date
    }

    private struct ReadingState: Codable {
        var lastReadOffset: Int
        var lastOpenedAt: Date?
    }

    private struct State: Codable {
        /// 以文獻 id（uuidString）為鍵。
        var reading: [String: ReadingState]
        var annotations: [Annotation]
    }

    /// 舊版單一檔案格式，僅供遷移。
    private struct LegacySnapshot: Codable {
        var documents: [Document]
        var annotations: [Annotation]
    }

    @ObservationIgnored private var watcher: DispatchSourceFileSystemObject?

    init(rootURL: URL = LibraryStore.defaultURL) {
        self.rootURL = rootURL
        load()
        watchDocuments()
    }

    nonisolated static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Guwen", isDirectory: true)
    }

    // MARK: Documents

    func document(id: UUID) -> Document? { documents.first { $0.id == id } }

    /// 最近開啟過的文獻（繼續閱讀）。
    var recentlyRead: Document? {
        documents.filter { $0.lastOpenedAt != nil }.max { $0.lastOpenedAt! < $1.lastOpenedAt! }
    }

    func importDocument(from url: URL) {
        do {
            let doc = try TextImporter.load(url: url)
            documents.append(doc)
            writeDocument(doc)
        } catch {
            lastError = error.localizedDescription
        }
    }

    func addDocument(pasted text: String) {
        do {
            let doc = try TextImporter.make(title: "", text: text)
            documents.append(doc)
            writeDocument(doc)
        } catch {
            lastError = error.localizedDescription
        }
    }

    func renameDocument(_ id: UUID, to title: String) {
        guard let i = documents.firstIndex(where: { $0.id == id }) else { return }
        documents[i].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        writeDocument(documents[i])
    }

    /// 刪除文獻及其所有註釋。
    func deleteDocuments(_ ids: Set<UUID>) {
        documents.removeAll { ids.contains($0.id) }
        annotations.removeAll { ids.contains($0.documentId) }
        for id in ids {
            try? FileManager.default.removeItem(at: documentFileURL(id))
        }
        save()
    }

    func markOpened(_ id: UUID) {
        guard let i = documents.firstIndex(where: { $0.id == id }) else { return }
        documents[i].lastOpenedAt = .now
        save()
    }

    func updateReadingPosition(_ id: UUID, offset: Int) {
        guard let i = documents.firstIndex(where: { $0.id == id }),
              documents[i].lastReadOffset != offset else { return }
        documents[i].lastReadOffset = offset
        scheduleSave()
    }

    // MARK: Annotations

    func annotations(for documentId: UUID) -> [Annotation] {
        annotations.filter { $0.documentId == documentId }
            .sorted { ($0.rangeLocation, $0.rangeLength) < ($1.rangeLocation, $1.rangeLength) }
    }

    @discardableResult
    func addAnnotation(documentId: UUID, range: NSRange, note: String, category: AnnotationCategory) -> Annotation? {
        guard let doc = document(id: documentId), range.length > 0,
              NSMaxRange(range) <= (doc.rawText as NSString).length else { return nil }
        let text = (doc.rawText as NSString).substring(with: range)
        let annotation = Annotation(documentId: documentId, range: range, selectedText: text,
                                    note: note, category: category)
        annotations.append(annotation)
        save()
        return annotation
    }

    func updateAnnotation(_ id: UUID, note: String, category: AnnotationCategory) {
        guard let i = annotations.firstIndex(where: { $0.id == id }) else { return }
        annotations[i].note = note
        annotations[i].category = category
        save()
    }

    func deleteAnnotations(_ ids: Set<UUID>) {
        annotations.removeAll { ids.contains($0.id) }
        save()
    }

    func deleteAnnotation(_ id: UUID) { deleteAnnotations([id]) }

    // MARK: Persistence

    private func documentFileURL(_ id: UUID) -> URL {
        documentsURL.appendingPathComponent(id.uuidString).appendingPathExtension("json")
    }

    private func load() {
        let fm = FileManager.default
        if !fm.fileExists(atPath: documentsURL.path) {
            if fm.fileExists(atPath: legacyURL.path) {
                migrateLegacy()
            } else {
                seedSample()
            }
            return
        }

        var reading: [String: ReadingState] = [:]
        if let data = try? Data(contentsOf: stateURL) {
            do {
                let state = try JSONDecoder().decode(State.self, from: data)
                reading = state.reading
                annotations = state.annotations
            } catch {
                lastError = "書庫檔案讀取失敗：\(error.localizedDescription)"
            }
        }
        documents = readDocumentFiles().map { file in
            let r = reading[file.id.uuidString]
            return Document(id: file.id, title: file.title, rawText: file.rawText, createdAt: file.createdAt,
                            lastReadOffset: r?.lastReadOffset ?? 0, lastOpenedAt: r?.lastOpenedAt)
        }
    }

    /// 讀取 `documents/` 下的文獻檔（檔名須為 `<id>.json`），依建立時間排序。
    /// 略過隱藏的暫存檔、`known` 中已載入者與無法解析的檔案。
    private func readDocumentFiles(excluding known: Set<UUID> = []) -> [DocumentFile] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: documentsURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        var failed: [String] = []
        let files = urls.filter { url in
            guard url.pathExtension == "json",
                  let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else { return false }
            return !known.contains(id)
        }.compactMap { url -> DocumentFile? in
            do {
                return try JSONDecoder().decode(DocumentFile.self, from: Data(contentsOf: url))
            } catch {
                failed.append(url.lastPathComponent)
                return nil
            }
        }
        if !failed.isEmpty {
            lastError = "無法讀取文獻檔：\(failed.joined(separator: "、"))"
        }
        return files.sorted { $0.createdAt < $1.createdAt }
    }

    /// 監看 `documents/`，外部新增的文獻檔自動載入。
    private func watchDocuments() {
        try? FileManager.default.createDirectory(at: documentsURL, withIntermediateDirectories: true)
        let fd = open(documentsURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.reloadExternalDocuments() }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        watcher = source
    }

    private func reloadExternalDocuments() {
        let added = readDocumentFiles(excluding: Set(documents.map(\.id)))
        guard !added.isEmpty else { return }
        documents += added.map {
            Document(id: $0.id, title: $0.title, rawText: $0.rawText, createdAt: $0.createdAt)
        }
    }

    @ObservationIgnored private var pendingSave: Task<Void, Never>?

    /// 閱讀位置變動頻繁，延遲合併寫入。
    private func scheduleSave() {
        pendingSave?.cancel()
        pendingSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// 寫入註釋與閱讀狀態（不含原文）。
    private func save() {
        pendingSave?.cancel()
        let reading = Dictionary(uniqueKeysWithValues: documents.map {
            ($0.id.uuidString, ReadingState(lastReadOffset: $0.lastReadOffset, lastOpenedAt: $0.lastOpenedAt))
        })
        do {
            try FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(State(reading: reading, annotations: annotations))
            try data.write(to: stateURL, options: .atomic)
        } catch {
            lastError = "儲存失敗：\(error.localizedDescription)"
        }
    }

    /// 寫入單篇文獻檔（匯入或重新命名時）。
    private func writeDocument(_ doc: Document) {
        do {
            try FileManager.default.createDirectory(at: documentsURL, withIntermediateDirectories: true)
            let file = DocumentFile(id: doc.id, title: doc.title, rawText: doc.rawText, createdAt: doc.createdAt)
            try JSONEncoder().encode(file).write(to: documentFileURL(doc.id), options: .atomic)
        } catch {
            lastError = "儲存失敗：\(error.localizedDescription)"
        }
    }

    /// 舊版 `library.json` 拆成一篇一檔，原檔改名為 `library.json.bak` 保留。
    private func migrateLegacy() {
        do {
            let snapshot = try JSONDecoder().decode(LegacySnapshot.self, from: Data(contentsOf: legacyURL))
            documents = snapshot.documents
            annotations = snapshot.annotations
            documents.forEach(writeDocument)
            save()
            guard lastError == nil else {
                // 寫入不完整：移除半成品，下次啟動重新遷移。
                try? FileManager.default.removeItem(at: documentsURL)
                return
            }
            try FileManager.default.moveItem(at: legacyURL, to: legacyURL.appendingPathExtension("bak"))
        } catch {
            lastError = "書庫遷移失敗：\(error.localizedDescription)"
        }
    }

    private func seedSample() {
        guard let (doc, notes) = SampleLibrary.daodejing() else { return }
        documents = [doc]
        annotations = notes
        writeDocument(doc)
        save()
    }
}
