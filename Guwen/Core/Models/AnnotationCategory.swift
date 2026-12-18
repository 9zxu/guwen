import Foundation

enum AnnotationCategory: String, Codable, CaseIterable, Identifiable {
    case meaning = "字義"
    case punctuation = "句讀"
    case allusion = "典故"
    case reflection = "心得"

    var id: String { rawValue }
}
