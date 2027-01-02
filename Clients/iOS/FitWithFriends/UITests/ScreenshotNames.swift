//
//  ScreenshotNames.swift
//  FitWithFriends
//

/// The competitions' names in the App Store pictures, in the pictures' language.
enum ScreenshotNames {
    /// - Parameter language: Of the app or the App Store: "es", "es-MX", "zh-Hant"
    static func competition(_ language: String) -> String {
        switch language.prefix(2) {
        case "es": "Muévete y gana"
        case "pt": "Mexa-se e vença"
        case "de": "Beweg dich zum Sieg"
        case "ja": "動いて勝とう"
        case "fr": "Bouge et gagne"
        case "ko": "움직이면 이긴다"
        case "id": "Gerak dan Menang"
        case "tr": "Hareket Et, Kazan"
        case "it": "Muoviti e vinci"
        case "zh": "多動多贏"
        default: "Move More, Win More"
        }
    }

    static func publicCompetition(_ language: String) -> String {
        switch language.prefix(2) {
        case "es": "Carrera de la comunidad"
        case "pt": "Corrida da comunidade"
        case "de": "Community-Lauf"
        case "ja": "みんなのランニング"
        case "fr": "Course pour tous"
        case "ko": "커뮤니티 러닝"
        case "id": "Lari Komunitas"
        case "tr": "Topluluk Koşusu"
        case "it": "Corsa della community"
        case "zh": "社群路跑"
        default: "Community Run"
        }
    }
}
