import Foundation

// MARK: - Catalog status (as stored in the bundled data, always shown honestly)

enum BetaStatus: Int, CaseIterable {
    case unknown = 0
    case open = 1
    case full = 2
    case closed = 3

    var label: String {
        switch self {
        case .unknown: return "Unbekannt"
        case .open: return "Offen"
        case .full: return "Voll"
        case .closed: return "Geschlossen"
        }
    }

    var detailText: String {
        switch self {
        case .unknown: return "Der Status ist aus den Daten nicht bekannt. Live prüfen zeigt den aktuellen Stand."
        case .open: return "Laut Daten nimmt diese Beta aktuell neue Tester an."
        case .full: return "Laut Daten ist diese Beta voll. Plätze werden immer wieder frei – live prüfen lohnt sich."
        case .closed: return "Laut Daten nimmt diese Beta aktuell keine neuen Tester an."
        }
    }
}

// MARK: - Live status (read from the real TestFlight page on device)

enum LiveStatus: Equatable {
    case unchecked
    case checking
    case open
    case full
    case closed
    case failed

    var label: String {
        switch self {
        case .unchecked: return "Nicht geprüft"
        case .checking: return "Wird geprüft …"
        case .open: return "Live: Offen"
        case .full: return "Live: Voll"
        case .closed: return "Live: Geschlossen"
        case .failed: return "Live: Fehler"
        }
    }
}

struct LiveResult: Equatable {
    var status: LiveStatus
    var checkedAt: Date?
}

// MARK: - Entry

struct BetaEntry: Identifiable, Hashable {
    let name: String
    let developer: String
    let code: String
    let category: String
    let status: BetaStatus
    let isTop: Bool
    let desc: String

    var id: String { code }

    var joinURL: URL {
        URL(string: "https://testflight.apple.com/join/\(code)")!
    }

    var initial: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "?" : String(trimmed.first!).uppercased()
    }
}

// MARK: - Launch arguments (QA hooks, read in every configuration)

enum LaunchArgs {
    static var isUITestMode: Bool {
        ProcessInfo.processInfo.arguments.contains("-UITestMode")
    }

    static var startTab: Int {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-QAStartTab"), idx + 1 < args.count,
              let value = Int(args[idx + 1]) else { return 0 }
        return value
    }

    /// -QAOpenCode <joinCode>: QA only – opens that beta's detail screen.
    static var openCode: String? {
        let args = ProcessInfo.processInfo.arguments
        guard let idx = args.firstIndex(of: "-QAOpenCode"), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }
}

// MARK: - Category presentation

enum CategoryStyle {
    static func icon(for category: String) -> String {
        switch category {
        case "AI": return "sparkles"
        case "Games": return "gamecontroller.fill"
        case "Messaging": return "message.fill"
        case "Social": return "person.2.fill"
        case "Productivity": return "checklist"
        case "Utilities": return "wrench.and.screwdriver.fill"
        case "Photo & Video": return "photo.fill"
        case "Browser": return "globe"
        case "Music": return "music.note"
        case "Health & Fitness": return "heart.fill"
        case "Finance": return "creditcard.fill"
        case "Shopping": return "bag.fill"
        case "Developer Tools": return "hammer.fill"
        case "Entertainment": return "tv.fill"
        case "Education": return "book.fill"
        case "News": return "newspaper.fill"
        case "Travel": return "airplane"
        case "Food & Drink": return "fork.knife"
        default: return "square.grid.2x2.fill"
        }
    }
}
