import Foundation

/// 註釋（Stand-off Annotation）：以偏移量指向原文，不修改原文。
struct Annotation: Identifiable, Codable, Hashable {
    let id: UUID
    let documentId: UUID
    /// 起始字元位置（UTF-16 偏移）。
    let rangeLocation: Int
    /// 選取長度（UTF-16 單位）。
    let rangeLength: Int
    /// 冗餘備份的選取字詞，方便清單預覽。
    let selectedText: String
    /// 註釋內容，支援 Markdown。
    var note: String
    var category: AnnotationCategory

    init(id: UUID = UUID(), documentId: UUID, range: NSRange, selectedText: String,
         note: String, category: AnnotationCategory) {
        self.id = id
        self.documentId = documentId
        self.rangeLocation = range.location
        self.rangeLength = range.length
        self.selectedText = selectedText
        self.note = note
        self.category = category
    }

    var range: NSRange { NSRange(location: rangeLocation, length: rangeLength) }
}
