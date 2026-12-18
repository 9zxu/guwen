import Foundation
import Observation

/// 資料引擎：管理文獻與註釋，並以 JSON 持久化。UI 只透過此介面存取資料。
@MainActor
@Observable
final class LibraryStore {
    private(set) var documents: [Document] = []
    private(set) var annotations: [Annotation] = []
    var lastError: String?

    private let fileURL: URL

    private struct Snapshot: Codable {
        var documents: [Document]
        var annotations: [Annotation]
    }

    init(fileURL: URL = LibraryStore.defaultURL) {
        self.fileURL = fileURL
        load()
    }

    nonisolated static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Guwen", isDirectory: true).appendingPathComponent("library.json")
    }

    // MARK: Documents

    func document(id: UUID) -> Document? { documents.first { $0.id == id } }

    /// 最近開啟過的文獻（繼續閱讀）。
    var recentlyRead: Document? {
        documents.filter { $0.lastOpenedAt != nil }.max { $0.lastOpenedAt! < $1.lastOpenedAt! }
    }

    func importDocument(from url: URL) {
        do {
            documents.append(try TextImporter.load(url: url))
            save()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func addDocument(pasted text: String) {
        do {
            documents.append(try TextImporter.make(title: "", text: text))
            save()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func renameDocument(_ id: UUID, to title: String) {
        guard let i = documents.firstIndex(where: { $0.id == id }) else { return }
        documents[i].title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        save()
    }

    /// 刪除文獻及其所有註釋。
    func deleteDocuments(_ ids: Set<UUID>) {
        documents.removeAll { ids.contains($0.id) }
        annotations.removeAll { ids.contains($0.documentId) }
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

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            seedSample()
            return
        }
        do {
            let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
            documents = snapshot.documents
            annotations = snapshot.annotations
        } catch {
            lastError = "書庫檔案讀取失敗：\(error.localizedDescription)"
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

    private func save() {
        pendingSave?.cancel()
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(Snapshot(documents: documents, annotations: annotations))
            try data.write(to: fileURL, options: .atomic)
        } catch {
            lastError = "儲存失敗：\(error.localizedDescription)"
        }
    }

    private func seedSample() {
        guard let (doc, notes) = SampleLibrary.daodejing() else { return }
        documents = [doc]
        annotations = notes
        save()
    }
}
