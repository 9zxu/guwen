import Foundation

/// 首次啟動時放入書庫的範例：《道德經》與註釋示範。
enum SampleLibrary {
    static func daodejing() -> (Document, [Annotation])? {
        guard let url = Bundle.main.url(forResource: "daodejing", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let doc = Document(title: "道德經", rawText: text, lastOpenedAt: .now)
        let ns = text as NSString

        let demos: [(String, AnnotationCategory, String)] = [
            ("道可道", .meaning,
             "第一個「道」指宇宙本原；第二個「道」作動詞，**言說**之意。"),
            ("無名天地之始；有名萬物之母", .punctuation,
             "王弼讀作「無名，天地之始；有名，萬物之母」。\n王安石、司馬光則讀作「無，名天地之始；有，名萬物之母」。"),
            ("芻狗", .allusion,
             "結草為狗，祭祀時用之，祭畢即棄。見《莊子·天運》：「夫芻狗之未陳也，盛以篋衍……及其已陳也，行者踐其首脊。」"),
            ("上善若水", .reflection,
             "水之德在**不爭**與**處下**，與第六十六章「江海所以能為百谷王者，以其善下之」可互參。"),
            ("若烹小鮮", .meaning,
             "*小鮮*，小魚。烹小魚不可頻頻翻攪，喻治國不宜擾民。"),
            ("雞犬之聲相聞", .allusion,
             "陶淵明〈桃花源記〉「阡陌交通，雞犬相聞」即化用此語。"),
        ]

        let notes = demos.compactMap { needle, category, note -> Annotation? in
            let range = ns.range(of: needle)
            guard range.location != NSNotFound else { return nil }
            return Annotation(documentId: doc.id, range: range, selectedText: needle,
                              note: note, category: category)
        }
        return (doc, notes)
    }
}
