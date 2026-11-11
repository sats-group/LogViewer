import SwiftUI
#if canImport(UIKit)
    import UIKit
#endif

struct LevelSelection: View {
    @Binding var selectedLevels: Set<LogLevel>
    let counts: [LogLevel: Int]

    private static let all = Set(LogLevel.allCases)

    private struct Preset: Identifiable {
        let title: String
        let systemImage: String
        /// Level whose colour the icon uses; `nil` for a neutral icon.
        let colorLevel: LogLevel?
        let levels: Set<LogLevel>

        var id: String {
            title
        }
    }

    private static let presets: [Preset] = [
        Preset(title: "All Levels", systemImage: "line.3.horizontal", colorLevel: nil, levels: all),
        Preset(title: "Info and Above", systemImage: "info.circle", colorLevel: .info, levels: LogLevel.atLeast(.info)),
        Preset(
            title: "Warnings and Above",
            systemImage: "exclamationmark.triangle",
            colorLevel: .warning,
            levels: LogLevel.atLeast(.warning),
        ),
        Preset(title: "Errors Only", systemImage: "xmark.octagon", colorLevel: .error, levels: [.error]),
    ]

    var body: some View {
        Menu {
            Section("Show Levels") {
                ForEach(LogLevel.allCases) { level in
                    Toggle(isOn: binding(for: level)) {
                        Text(level.name)
                        Text(entryCountText(for: level))
                        menuIcon(level.systemImage, color: level.color)
                    }
                    #if !os(macOS)
                    // Keep the menu open so several levels can be toggled in a row.
                    .menuActionDismissBehavior(.disabled)
                    #endif
                }
            }

            Section("Presets") {
                ForEach(Self.presets) { preset in
                    Button {
                        selectedLevels = preset.levels
                    } label: {
                        Text(preset.title)
                        menuIcon(preset.systemImage, color: preset.colorLevel?.color)
                    }
                    .disabled(selectedLevels == preset.levels)
                }
            }
        } label: {
            Text("Level: \(summary)")
                .lineLimit(1)
        }
        .menuOrder(.fixed)
        .buttonStyle(.glassProminent)
        .tint(selectedLevels == Self.all ? Color.clear : Color.accentColor)
        .accessibilityLabel("Level filter")
        .accessibilityValue(summary)
    }

    /// Menu item icons inherit the menu button's tint, which is `.clear` while no filter is active,
    /// making them invisible. Rendering the symbol with its own colour keeps it visible and
    /// matches the level colours used in the log rows.
    private func menuIcon(_ systemName: String, color: Color?) -> Image {
        #if canImport(UIKit)
            let uiColor = color.map { UIColor($0) } ?? .secondaryLabel
            if let image = UIImage(systemName: systemName)?.withTintColor(uiColor, renderingMode: .alwaysOriginal) {
                return Image(uiImage: image)
            }
        #endif
        return Image(systemName: systemName)
    }

    private func binding(for level: LogLevel) -> Binding<Bool> {
        Binding(
            get: { selectedLevels.contains(level) },
            set: { isOn in
                if isOn {
                    selectedLevels.insert(level)
                } else {
                    selectedLevels.remove(level)
                }
            },
        )
    }

    private func entryCountText(for level: LogLevel) -> String {
        let count = counts[level, default: 0]
        return count == 1 ? "1 entry" : "\(count.formatted()) entries"
    }

    /// Short description for the filter button, e.g. "All", "Warning+", "Error", "Debug, Error".
    private var summary: String {
        if selectedLevels == Self.all {
            return "All"
        }
        if selectedLevels.isEmpty {
            return "None"
        }
        if let minimum = selectedLevels.min(by: { $0.severity < $1.severity }),
           selectedLevels.count > 1,
           selectedLevels == LogLevel.atLeast(minimum)
        {
            return "\(minimum.name)+"
        }
        if selectedLevels.count <= 2 {
            return selectedLevels
                .sorted { $0.severity < $1.severity }
                .map(\.name)
                .joined(separator: ", ")
        }
        return "\(selectedLevels.count) of \(LogLevel.allCases.count)"
    }
}

#Preview {
    @Previewable @State var levels: Set<LogLevel> = LogLevel.atLeast(.warning)
    LevelSelection(selectedLevels: $levels, counts: [.debug: 30, .info: 15, .warning: 4, .error: 2])
}
