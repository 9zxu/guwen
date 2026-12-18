import Foundation

/// 註釋在原文上的標記方式。
enum MarkStyle: String, CaseIterable, Identifiable {
    case highlighter
    case underline

    var id: String { rawValue }

    var name: String {
        switch self {
        case .highlighter: "螢光筆"
        case .underline: "底線"
        }
    }
}
