import Foundation

enum TextImporter {
    enum ImportError: LocalizedError {
        case undecodable(String)
        case empty
        var errorDescription: String? {
            switch self {
            case .undecodable(let name): return "無法辨識「\(name)」的文字編碼。"
            case .empty: return "沒有可匯入的文字。"
            }
        }
    }

    /// 讀取 .txt / .md，依序嘗試 UTF-8、UTF-16、Big5、GB18030。篇名取自檔名。
    static func load(url: URL) throws -> Document {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }

        let data = try Data(contentsOf: url)
        let encodings: [String.Encoding] = [
            .utf8, .utf16,
            String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.big5.rawValue))),
            String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))),
        ]
        guard let text = encodings.lazy.compactMap({ String(data: data, encoding: $0) }).first else {
            throw ImportError.undecodable(url.lastPathComponent)
        }
        return try make(title: url.deletingPathExtension().lastPathComponent, text: text)
    }

    /// 由貼上的文字建立文獻（篇名留空）。
    static func make(title: String, text: String) throws -> Document {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ImportError.empty }
        return Document(title: title, rawText: normalized)
    }
}
