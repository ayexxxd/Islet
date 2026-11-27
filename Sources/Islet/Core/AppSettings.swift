import SwiftUI

enum AnimationStyle: String, CaseIterable, Identifiable {
    case bouncy, smooth, snappy

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var animation: Animation {
        switch self {
        case .bouncy:
            return .spring(response: 0.46, dampingFraction: 0.74, blendDuration: 0.2)
        case .smooth:
            return .spring(response: 0.48, dampingFraction: 0.88, blendDuration: 0.2)
        case .snappy:
            return .spring(response: 0.32, dampingFraction: 0.86, blendDuration: 0.2)
        }
    }
}

enum IslandMaterial: String, CaseIterable, Identifiable {
    case glass, solid

    var id: String { rawValue }
    var title: String { self == .glass ? "Liquid Glass" : "Solid black" }
}

/// A user defined shortcut shown in Quick actions.
struct CustomLink: Identifiable, Codable, Equatable {
    var id = UUID()
    var title = ""
    var address = ""

    static let maxCount = 4

    /// Accepts full URLs and app links like spotify: or file://,
    /// and turns a plain "github.com" into https://github.com.
    var resolvedURL: URL? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains("://") {
            return URL(string: trimmed)
        }
        // Schemes without slashes, like spotify:track or mailto:me, but not
        // a host with a port such as localhost:3000.
        if let colon = trimmed.firstIndex(of: ":") {
            let scheme = trimmed[..<colon]
            let rest = trimmed[trimmed.index(after: colon)...]
            let isPort = !rest.isEmpty && rest.allSatisfy(\.isNumber)
            if !scheme.contains("."), !isPort, let url = URL(string: trimmed) {
                return url
            }
        }
        return URL(string: "https://" + trimmed)
    }

    var displayTitle: String {
        let name = title.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { return name }
        return resolvedURL?.host ?? address
    }

    var isValid: Bool { resolvedURL != nil }
}

enum DisplayChoice: String, CaseIterable, Identifiable {
    case all, main

    var id: String { rawValue }
    var title: String { self == .all ? "Every display" : "Main display only" }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case artwork, white, blue, purple, pink, orange, green

    var id: String { rawValue }

    var title: String {
        self == .artwork ? "Match artwork" : rawValue.capitalized
    }

    var fixedColor: Color? {
        switch self {
        case .artwork: return nil
        case .white: return .white
        case .blue: return Color(red: 0.35, green: 0.68, blue: 1.0)
        case .purple: return Color(red: 0.72, green: 0.52, blue: 1.0)
        case .pink: return Color(red: 1.0, green: 0.45, blue: 0.68)
        case .orange: return Color(red: 1.0, green: 0.62, blue: 0.25)
        case .green: return Color(red: 0.35, green: 0.9, blue: 0.55)
        }
    }
}

/// User preferences, persisted in UserDefaults.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let defaults = UserDefaults.standard

    @Published var openOnHover: Bool { didSet { defaults.set(openOnHover, forKey: "openOnHover") } }
    @Published var hoverDelay: Double { didSet { defaults.set(hoverDelay, forKey: "hoverDelay") } }
    @Published var hapticFeedback: Bool { didSet { defaults.set(hapticFeedback, forKey: "hapticFeedback") } }
    @Published var animationStyle: AnimationStyle { didSet { defaults.set(animationStyle.rawValue, forKey: "animationStyle") } }
    @Published var accentChoice: AccentChoice { didSet { defaults.set(accentChoice.rawValue, forKey: "accentChoice") } }
    @Published var showVisualizer: Bool { didSet { defaults.set(showVisualizer, forKey: "showVisualizer") } }
    @Published var showTrackToasts: Bool { didSet { defaults.set(showTrackToasts, forKey: "showTrackToasts") } }
    @Published var material: IslandMaterial { didSet { defaults.set(material.rawValue, forKey: "material") } }
    @Published var clipboardEnabled: Bool { didSet { defaults.set(clipboardEnabled, forKey: "clipboardEnabled") } }
    @Published var clipboardLimit: Int { didSet { defaults.set(clipboardLimit, forKey: "clipboardLimit") } }
    @Published var showMenuBarIcon: Bool { didSet { defaults.set(showMenuBarIcon, forKey: "showMenuBarIcon") } }
    @Published var displayChoice: DisplayChoice { didSet { defaults.set(displayChoice.rawValue, forKey: "displayChoice") } }
    @Published var showInFullScreen: Bool { didSet { defaults.set(showInFullScreen, forKey: "showInFullScreen") } }
    @Published var defaultTab: IslandTab { didSet { defaults.set(defaultTab.rawValue, forKey: "defaultTab") } }
    @Published var rememberLastTab: Bool { didSet { defaults.set(rememberLastTab, forKey: "rememberLastTab") } }
    @Published var closeDelay: Double { didSet { defaults.set(closeDelay, forKey: "closeDelay") } }
    @Published var hotKeysEnabled: Bool { didSet { defaults.set(hotKeysEnabled, forKey: "hotKeysEnabled") } }

    // Features. Anything switched off is removed from the island entirely.
    @Published var mediaEnabled: Bool {
        didSet {
            defaults.set(mediaEnabled, forKey: "mediaEnabled")
            if !mediaEnabled && accentChoice == .artwork { accentChoice = .white }
        }
    }
    @Published var playerExtrasEnabled: Bool { didSet { defaults.set(playerExtrasEnabled, forKey: "playerExtrasEnabled") } }
    @Published var notesEnabled: Bool { didSet { defaults.set(notesEnabled, forKey: "notesEnabled") } }
    @Published var shelfEnabled: Bool { didSet { defaults.set(shelfEnabled, forKey: "shelfEnabled") } }
    @Published var calendarEnabled: Bool { didSet { defaults.set(calendarEnabled, forKey: "calendarEnabled") } }
    @Published var mirrorEnabled: Bool { didSet { defaults.set(mirrorEnabled, forKey: "mirrorEnabled") } }
    @Published var quickActionsEnabled: Bool { didSet { defaults.set(quickActionsEnabled, forKey: "quickActionsEnabled") } }
    @Published var customLinks: [CustomLink] {
        didSet {
            if let data = try? JSONEncoder().encode(customLinks) {
                defaults.set(data, forKey: "customLinks")
            }
        }
    }
    @Published var keepAwakeEnabled: Bool { didSet { defaults.set(keepAwakeEnabled, forKey: "keepAwakeEnabled") } }
    @Published var pinButtonEnabled: Bool { didSet { defaults.set(pinButtonEnabled, forKey: "pinButtonEnabled") } }
    @Published var passwordsEnabled: Bool { didSet { defaults.set(passwordsEnabled, forKey: "passwordsEnabled") } }

    // Layout
    @Published var expandedWidth: Double { didSet { defaults.set(expandedWidth, forKey: "expandedWidth") } }
    @Published var contentHeight: Double { didSet { defaults.set(contentHeight, forKey: "contentHeight") } }
    @Published var notchWidthOffset: Double { didSet { defaults.set(notchWidthOffset, forKey: "notchWidthOffset") } }

    static let widthRange: ClosedRange<Double> = 480...760
    static let heightRange: ClosedRange<Double> = 140...230
    static let notchOffsetRange: ClosedRange<Double> = -24...24

    private init() {
        let d = UserDefaults.standard
        openOnHover = d.object(forKey: "openOnHover") as? Bool ?? true
        hoverDelay = d.object(forKey: "hoverDelay") as? Double ?? 0.15
        hapticFeedback = d.object(forKey: "hapticFeedback") as? Bool ?? true
        animationStyle = AnimationStyle(rawValue: d.string(forKey: "animationStyle") ?? "") ?? .smooth
        accentChoice = AccentChoice(rawValue: d.string(forKey: "accentChoice") ?? "") ?? .artwork
        showVisualizer = d.object(forKey: "showVisualizer") as? Bool ?? true
        showTrackToasts = d.object(forKey: "showTrackToasts") as? Bool ?? true
        material = IslandMaterial(rawValue: d.string(forKey: "material") ?? "") ?? .glass
        clipboardEnabled = d.object(forKey: "clipboardEnabled") as? Bool ?? true
        clipboardLimit = d.object(forKey: "clipboardLimit") as? Int ?? 12
        showMenuBarIcon = d.object(forKey: "showMenuBarIcon") as? Bool ?? true
        displayChoice = DisplayChoice(rawValue: d.string(forKey: "displayChoice") ?? "") ?? .all
        showInFullScreen = d.object(forKey: "showInFullScreen") as? Bool ?? false
        defaultTab = IslandTab(rawValue: d.string(forKey: "defaultTab") ?? "") ?? .media
        rememberLastTab = d.object(forKey: "rememberLastTab") as? Bool ?? false
        closeDelay = d.object(forKey: "closeDelay") as? Double ?? 0.4
        hotKeysEnabled = d.object(forKey: "hotKeysEnabled") as? Bool ?? true
        mediaEnabled = d.object(forKey: "mediaEnabled") as? Bool ?? true
        playerExtrasEnabled = d.object(forKey: "playerExtrasEnabled") as? Bool ?? true
        notesEnabled = d.object(forKey: "notesEnabled") as? Bool ?? true
        shelfEnabled = d.object(forKey: "shelfEnabled") as? Bool ?? true
        calendarEnabled = d.object(forKey: "calendarEnabled") as? Bool ?? true
        mirrorEnabled = d.object(forKey: "mirrorEnabled") as? Bool ?? true
        quickActionsEnabled = d.object(forKey: "quickActionsEnabled") as? Bool ?? true
        if let data = d.data(forKey: "customLinks"),
           let saved = try? JSONDecoder().decode([CustomLink].self, from: data) {
            customLinks = saved
        } else {
            customLinks = []
        }
        keepAwakeEnabled = d.object(forKey: "keepAwakeEnabled") as? Bool ?? true
        pinButtonEnabled = d.object(forKey: "pinButtonEnabled") as? Bool ?? true
        passwordsEnabled = d.object(forKey: "passwordsEnabled") as? Bool ?? true
        expandedWidth = d.object(forKey: "expandedWidth") as? Double ?? 600
        contentHeight = d.object(forKey: "contentHeight") as? Double ?? 168
        notchWidthOffset = d.object(forKey: "notchWidthOffset") as? Double ?? 0
    }

    func resetLayout() {
        expandedWidth = 600
        contentHeight = 168
        notchWidthOffset = 0
    }

    var animation: Animation { animationStyle.animation }

    /// A tab is only shown when at least one of its features is on.
    func isTabEnabled(_ tab: IslandTab) -> Bool {
        switch tab {
        case .media: return mediaEnabled
        case .notes: return notesEnabled
        case .tools: return clipboardEnabled || shelfEnabled
        case .extras: return calendarEnabled || mirrorEnabled || quickActionsEnabled
        }
    }

    var enabledTabs: [IslandTab] {
        IslandTab.allCases.filter { isTabEnabled($0) }
    }

    /// Accent used across the island. Falls back to the artwork tint.
    func accent(artworkTint: Color) -> Color {
        accentChoice.fixedColor ?? artworkTint
    }
}
