import Foundation

/// 文獻（一篇文字）。`rawText` 在匯入後即不可變（Read-only Source）。`title`（篇名）可為空。
struct Document: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    let rawText: String
    let createdAt: Date
    /// 上次閱讀位置（UTF-16 字元偏移，與 NSString / NSRange 一致）。
    var lastReadOffset: Int
    /// 上次開啟時間，供書架「繼續閱讀」排序。
    var lastOpenedAt: Date?

    init(id: UUID = UUID(), title: String, rawText: String,
         createdAt: Date = .now, lastReadOffset: Int = 0, lastOpenedAt: Date? = nil) {
        self.id = id
        self.title = title
        self.rawText = rawText
        self.createdAt = createdAt
        self.lastReadOffset = lastReadOffset
        self.lastOpenedAt = lastOpenedAt
    }

    /// 文字預覽：開頭一段內文，連續空白（含換行）合併為一個空格。實際顯示長度由版面寬度決定。
    var preview: String {
        rawText.prefix(300)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// 閱讀進度（0...1）。
    var progress: Double {
        let length = (rawText as NSString).length
        guard length > 0 else { return 0 }
        return min(1, max(0, Double(lastReadOffset) / Double(length)))
    }
}
