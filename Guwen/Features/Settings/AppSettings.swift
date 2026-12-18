import AppKit
import Observation
import SwiftUI

/// App 設定：強調色、UI font（側邊欄標題、灰色小字等介面文字）與 Text font（原文、註釋內容）。
/// Text font 由中文字型與英文字型組成，英文字元優先使用英文字型，其餘回退到中文字型。
@MainActor
@Observable
final class AppSettings {
    static let shared = AppSettings()

    static let defaultTextCJK = "Songti TC"
    static let defaultTextLatin = "Iowan Old Style"

    private let defaults = UserDefaults.standard

    /// 空字串代表系統字型。
    var uiFontFamily: String { didSet { defaults.set(uiFontFamily, forKey: "uiFontFamily") } }
    var textFontCJK: String { didSet { defaults.set(textFontCJK, forKey: "textFontCJK") } }
    var textFontLatin: String { didSet { defaults.set(textFontLatin, forKey: "textFontLatin") } }
    /// 強調色。寫入本 App 自己的 `AppleAccentColor` 偏好，覆蓋系統設定；
    /// 系統元件（列表選取、分段控制、按鈕等）因此以原生方式變色。AppKit 只在啟動時讀取，故需重新啟動。
    var accent: SystemAccent {
        didSet {
            if let value = accent.preferenceValue {
                defaults.set(value, forKey: "AppleAccentColor")
            } else {
                defaults.removeObject(forKey: "AppleAccentColor")
            }
        }
    }
    /// 各分類的標記方式（螢光筆或底線），預設皆為螢光筆。
    var markStyles: [AnnotationCategory: MarkStyle] {
        didSet {
            defaults.set(Dictionary(uniqueKeysWithValues: markStyles.map { ($0.key.rawValue, $0.value.rawValue) }),
                         forKey: "markStyles")
        }
    }

    func markStyle(for category: AnnotationCategory) -> MarkStyle { markStyles[category] ?? .highlighter }

    /// 啟動時實際生效的強調色，用於判斷是否需要重新啟動。
    let launchAccent: SystemAccent

    private init() {
        uiFontFamily = defaults.string(forKey: "uiFontFamily") ?? ""
        textFontCJK = defaults.string(forKey: "textFontCJK") ?? Self.defaultTextCJK
        textFontLatin = defaults.string(forKey: "textFontLatin") ?? Self.defaultTextLatin
        // 只讀本 App 網域，不含全域（系統）設定。
        let stored = CFPreferencesCopyAppValue("AppleAccentColor" as CFString,
                                               kCFPreferencesCurrentApplication) as? Int
        let storedStyles = defaults.dictionary(forKey: "markStyles") as? [String: String] ?? [:]
        markStyles = Dictionary(uniqueKeysWithValues: storedStyles.compactMap { key, value in
            guard let category = AnnotationCategory(rawValue: key), let style = MarkStyle(rawValue: value) else {
                return nil
            }
            return (category, style)
        })

        let initial = SystemAccent(preferenceValue: stored)
        accent = initial
        launchAccent = initial
    }

    var needsRelaunch: Bool { accent != launchAccent }

    func relaunch() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    // MARK: Fonts

    /// 內文字型：英文字型為主，缺字（中文、全形標點）時串接中文字型。
    func textNSFont(size: CGFloat, bold: Bool = false) -> NSFont {
        var latin = NSFontDescriptor(fontAttributes: [.family: textFontLatin])
        var cjk = NSFontDescriptor(fontAttributes: [.family: textFontCJK])
        if bold {
            latin = latin.withSymbolicTraits(.bold)
            cjk = cjk.withSymbolicTraits(.bold)
        }
        let descriptor = latin.addingAttributes([.cascadeList: [cjk]])
        return NSFont(descriptor: descriptor, size: size) ?? .systemFont(ofSize: size)
    }

    func textFont(_ size: CGFloat, bold: Bool = false) -> Font {
        Font(textNSFont(size: size, bold: bold) as CTFont)
    }

    func uiFont(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        uiFontFamily.isEmpty ? .system(size: size, weight: weight) : .custom(uiFontFamily, size: size).weight(weight)
    }
}
