import Foundation

/// 由原文推導出的章節（不儲存，僅為檢視用）。
struct Chapter: Identifiable, Hashable {
    let title: String
    /// 標題行的範圍（UTF-16）。
    let range: NSRange
    var id: Int { range.location }
}
