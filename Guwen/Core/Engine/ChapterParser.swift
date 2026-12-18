import Foundation

/// 從原文中偵測章節標題行，例如「第一章」、「第十二回」、「卷三」，或 Markdown 的「# 標題」。
enum ChapterParser {
    private static let pattern = try! NSRegularExpression(
        pattern: #"^[ \t　]*((第[一二三四五六七八九十百千零〇兩\d]+[章回篇卷節則])|(卷[一二三四五六七八九十百千零〇\d]+))[^\n]{0,30}$|^#{1,6}[ \t]+[^\n]+$"#,
        options: [.anchorsMatchLines]
    )

    static func chapters(in text: String) -> [Chapter] {
        let ns = text as NSString
        return pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            Chapter(title: ns.substring(with: $0.range)
                .trimmingCharacters(in: CharacterSet(charactersIn: "# \t　")), range: $0.range)
        }
    }
}
