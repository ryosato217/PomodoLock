import Foundation

/// アプリ内で切り替えられる表示言語。OS の言語設定とは独立して選べる
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, ja, en

    static let defaultsKey = "language"

    var id: String { rawValue }

    static var current: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .system
    }

    /// 実際に表示する言語が日本語か
    static var isJapanese: Bool {
        switch current {
        case .ja: true
        case .en: false
        case .system: Locale.preferredLanguages.first?.hasPrefix("ja") ?? false
        }
    }
}

/// 日本語と英語を並べて書く。文言が2言語しかないので、文字列ファイルより見通しが良い
func L(_ ja: String, _ en: String) -> String {
    AppLanguage.isJapanese ? ja : en
}
