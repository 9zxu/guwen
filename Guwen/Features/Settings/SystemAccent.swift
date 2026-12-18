import SwiftUI

/// macOS 內建的強調色選項（與「系統設定 › 外觀 › 強調色」相同）。
enum SystemAccent: Hashable, CaseIterable, Identifiable {
    case system, graphite, red, orange, yellow, green, blue, purple, pink

    var id: Self { self }

    /// `AppleAccentColor` 的值；`nil` 表示不覆寫，跟隨系統設定。
    var preferenceValue: Int? {
        switch self {
        case .system: nil
        case .graphite: -1
        case .red: 0
        case .orange: 1
        case .yellow: 2
        case .green: 3
        case .blue: 4
        case .purple: 5
        case .pink: 6
        }
    }

    init(preferenceValue: Int?) {
        self = Self.allCases.first { $0.preferenceValue == preferenceValue } ?? .system
    }

    var name: String {
        switch self {
        case .system: "跟隨系統"
        case .graphite: "石墨"
        case .red: "紅"
        case .orange: "橙"
        case .yellow: "黃"
        case .green: "綠"
        case .blue: "藍"
        case .purple: "紫"
        case .pink: "粉紅"
        }
    }

    /// 設定畫面色票用的近似色。
    var swatch: AnyShapeStyle {
        switch self {
        case .system: AnyShapeStyle(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .pink, .red],
                                                    center: .center))
        case .graphite: AnyShapeStyle(Color(red: 0.55, green: 0.55, blue: 0.55))
        case .red: AnyShapeStyle(Color(red: 1.00, green: 0.32, blue: 0.34))
        case .orange: AnyShapeStyle(Color(red: 0.97, green: 0.51, blue: 0.11))
        case .yellow: AnyShapeStyle(Color(red: 1.00, green: 0.78, blue: 0.00))
        case .green: AnyShapeStyle(Color(red: 0.38, green: 0.73, blue: 0.27))
        case .blue: AnyShapeStyle(Color(red: 0.00, green: 0.48, blue: 1.00))
        case .purple: AnyShapeStyle(Color(red: 0.65, green: 0.31, blue: 0.65))
        case .pink: AnyShapeStyle(Color(red: 0.97, green: 0.31, blue: 0.62))
        }
    }
}
