import AppKit
import SwiftUI

@MainActor
enum ReaderTheme {
    static let background = NSColor(srgbRed: 0.200, green: 0.176, blue: 0.153, alpha: 1)
    static let text = NSColor(srgbRed: 0.925, green: 0.890, blue: 0.827, alpha: 1)
    static let secondary = NSColor(srgbRed: 0.60, green: 0.56, blue: 0.51, alpha: 1)

    static let bodySize: CGFloat = 20
    static let maxColumnWidth: CGFloat = 680

    static var bodyFont: NSFont { AppSettings.shared.textNSFont(size: bodySize) }
    static var headingFont: NSFont { AppSettings.shared.textNSFont(size: 28, bold: true) }

    /// 原文、註釋內容用的 Text font。
    static func textFont(_ size: CGFloat, bold: Bool = false) -> Font { AppSettings.shared.textFont(size, bold: bold) }
    /// 側邊欄標題、灰色小字用的 UI font。
    static func uiFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        AppSettings.shared.uiFont(size, weight: weight)
    }

    /// 將原文排版為顯示用字串；只加屬性、不增刪字元，偏移量與 rawText 完全一致。
    static func attributed(_ source: String, chapters: [Chapter]) -> NSAttributedString {
        let body = NSMutableParagraphStyle()
        body.lineSpacing = 12
        body.paragraphSpacing = 6
        body.firstLineHeadIndent = bodySize * 2
        body.alignment = .justified

        let heading = NSMutableParagraphStyle()
        heading.alignment = .center
        heading.paragraphSpacingBefore = 36
        heading.paragraphSpacing = 20

        let result = NSMutableAttributedString(string: source, attributes: [
            .font: bodyFont, .foregroundColor: text, .paragraphStyle: body,
        ])
        for chapter in chapters {
            result.addAttributes([.font: headingFont, .paragraphStyle: heading], range: chapter.range)
        }
        return result
    }
}

extension AnnotationCategory {
    var nsColor: NSColor {
        switch self {
        case .meaning: NSColor(srgbRed: 0.40, green: 0.64, blue: 0.98, alpha: 1)
        case .punctuation: NSColor(srgbRed: 0.42, green: 0.80, blue: 0.50, alpha: 1)
        case .allusion: NSColor(srgbRed: 0.98, green: 0.68, blue: 0.30, alpha: 1)
        case .reflection: NSColor(srgbRed: 0.86, green: 0.50, blue: 0.86, alpha: 1)
        }
    }

    var color: Color { Color(nsColor: nsColor) }
}
