import SwiftUI

/// Marks entries whose message matches a regular expression, so they're drawn as dividers
/// (for example app launches).
///
/// Rules are managed in the viewer's "Special Entry Rules" screen and saved in `UserDefaults`.
/// ``LogViewerConfiguration/defaultSpecialRules`` provides the starting set, ``appLaunch`` by default.
public nonisolated struct SpecialEntryRule: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// Regular expression matched against each entry's message.
    public var pattern: String
    public var color: Color.Resolved
    /// SF Symbol shown on the divider.
    public var systemImage: String
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        pattern: String,
        color: Color.Resolved,
        systemImage: String = "flag.fill",
        isEnabled: Bool = true,
    ) {
        self.id = id
        self.name = name
        self.pattern = pattern
        self.color = color
        self.systemImage = systemImage
        self.isEnabled = isEnabled
    }

    /// Marks `== launched app` lines as app-launch dividers.
    public static let appLaunch = SpecialEntryRule(
        // Fixed, so "Restore Default Rules" can tell whether it's still in the list.
        id: UUID(uuidString: "6A7F2C1E-3B4D-4E5F-8A9B-0C1D2E3F4A5B")!,
        name: "App Launch",
        pattern: "== launched app",
        color: Color.Resolved(colorSpace: .sRGB, red: 0.69, green: 0.32, blue: 0.87),
        systemImage: "power",
    )

    public static let defaults: [SpecialEntryRule] = [.appLaunch]

    var style: SpecialEntryStyle {
        SpecialEntryStyle(
            backgroundColor: Color(color),
            foregroundColor: color.prefersDarkText ? .black : .white,
            systemImage: systemImage,
        )
    }

    /// The compiled pattern, or `nil` if it isn't a valid regular expression.
    var regex: Regex<AnyRegexOutput>? {
        try? Regex(pattern)
    }

    /// A user-facing reason the pattern can't be used, or `nil` when it's a valid regular expression.
    static func validationError(for pattern: String) -> String? {
        if pattern.isEmpty {
            return "Enter a pattern."
        }
        do {
            _ = try Regex(pattern)
            return nil
        } catch {
            // The compiler's own description is short and specific, e.g. "expected ')'".
            // `localizedDescription` only gives a generic "operation couldn't be completed".
            let reason = String(describing: error)
            return "Invalid regular expression: \(reason)."
        }
    }
}

extension Color.Resolved {
    /// Whether black text reads better than white on this color (perceived brightness above ~60%).
    nonisolated var prefersDarkText: Bool {
        // Components are gamma-encoded sRGB, so Rec. 601 luma gives perceived brightness directly.
        let brightness = 0.299 * Double(red) + 0.587 * Double(green) + 0.114 * Double(blue)
        return brightness > 0.6
    }
}
