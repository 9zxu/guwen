import AppKit
import SwiftUI

/// 設定：強調色、UI 字型、內文字型、標記樣式。
struct SettingsView: View {
    private let settings = AppSettings.shared

    private static let allFamilies = NSFontManager.shared.availableFontFamilies
    /// 含漢字的字型家族。
    private static let cjkFamilies: [String] = allFamilies.filter { family in
        guard let font = NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: 12) else {
            return false
        }
        return font.coveredCharacterSet.contains(Unicode.Scalar(0x9053)!)  // 道
    }

    var body: some View {
        @Bindable var settings = settings
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack(spacing: 10) {
                        ForEach(SystemAccent.allCases) { option in
                            Button { settings.accent = option } label: {
                                Circle().fill(option.swatch)
                                    .frame(width: 20, height: 20)
                                    .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: 2)
                                        .opacity(settings.accent == option ? 1 : 0))
                            }
                            .buttonStyle(.plain)
                            .help(option.name)
                        }
                        Spacer()
                        Text(settings.accent.name).foregroundStyle(.secondary)
                    }
                    if settings.needsRelaunch {
                        HStack {
                            Text("重新啟動後生效").foregroundStyle(.secondary)
                            Spacer()
                            Button("立即重新啟動") { settings.relaunch() }
                        }
                    }
                } header: {
                    Text("強調色")
                }

                Section("UI 字型") {
                    Picker("字型", selection: $settings.uiFontFamily) {
                        Text("系統預設").tag("")
                        Divider()
                        ForEach(Self.allFamilies, id: \.self) { Text($0).tag($0) }
                    }
                }

                Section("內文字型") {
                    Picker("中文", selection: $settings.textFontCJK) {
                        ForEach(Self.cjkFamilies, id: \.self) { Text($0).tag($0) }
                    }
                    Picker("英文", selection: $settings.textFontLatin) {
                        ForEach(Self.allFamilies, id: \.self) { Text($0).tag($0) }
                    }
                    Text("道可道，非常道。The Way that can be told is not the eternal Way.")
                        .font(settings.textFont(17))
                        .padding(.vertical, 4)
                }

                Section("標記樣式") {
                    ForEach(AnnotationCategory.allCases) { category in
                        HStack {
                            Circle().fill(category.color).frame(width: 10, height: 10)
                            Text(category.rawValue)
                            Spacer()
                            Picker(category.rawValue, selection: Binding(
                                get: { settings.markStyle(for: category) },
                                set: { settings.markStyles[category] = $0 }
                            )) {
                                ForEach(MarkStyle.allCases) { Text($0.name).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 480)
    }
}
