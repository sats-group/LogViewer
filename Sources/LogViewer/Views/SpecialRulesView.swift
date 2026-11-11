import SwiftUI

/// Lists the user's special-entry rules, with options to add, edit, enable, reorder and delete them.
struct SpecialRulesView: View {
    @Bindable var store: LogStore
    @Environment(\.dismiss) private var dismiss
    @State private var editorRule: SpecialEntryRule?

    var body: some View {
        List {
            if !store.specialRules.isEmpty {
                Section {
                    // Iterate values, not `$store.specialRules`: element bindings look rules up by index,
                    // and a row's toggle could read a deleted index while the swipe-to-delete animates.
                    ForEach(store.specialRules) { rule in
                        RuleRow(
                            rule: rule,
                            isEnabled: isEnabledBinding(for: rule.id),
                            matchCount: store.matchCount(for: rule.pattern),
                        ) {
                            editorRule = rule
                        }
                    }
                    .onDelete { store.specialRules.remove(atOffsets: $0) }
                    .onMove { store.specialRules.move(fromOffsets: $0, toOffset: $1) }
                } footer: {
                    Text("""
                    Matching entries are shown as dividers. \
                    When several rules match, the first one in the list is used.
                    """)
                }
            }

            // With no rules at all, the empty state below offers this button instead.
            if !store.missingDefaultRules.isEmpty, !store.specialRules.isEmpty {
                Section {
                    Button("Restore Default Rules") { store.restoreDefaultRules() }
                } footer: {
                    Text("Adds back \(store.missingDefaultRules.map(\.name).formatted()).")
                }
            }
        }
        .overlay {
            if store.specialRules.isEmpty {
                ContentUnavailableView {
                    Label("No Special Rules", systemImage: "flag")
                } description: {
                    Text("""
                    Create a rule to highlight log entries that match a pattern, \
                    such as logins or screen changes.
                    """)
                } actions: {
                    Button("Add Rule") { editorRule = newRule() }
                        .buttonStyle(.borderedProminent)
                    if !store.missingDefaultRules.isEmpty {
                        Button("Restore Default Rules") { store.restoreDefaultRules() }
                    }
                }
            }
        }
        .navigationTitle("Special Entry Rules")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
            ToolbarItem {
                Button {
                    editorRule = newRule()
                } label: {
                    Label("Add Rule", systemImage: "plus")
                }
            }
            #if !os(macOS)
                if !store.specialRules.isEmpty {
                    ToolbarItem(placement: .cancellationAction) {
                        EditButton()
                    }
                }
            #endif
        }
        .sheet(item: $editorRule) { rule in
            NavigationStack {
                RuleEditor(store: store, rule: rule, isNew: !store.specialRules.contains { $0.id == rule.id })
            }
        }
    }

    /// Looks the rule up by ID on every access, so it stays safe after rules are deleted or moved.
    private func isEnabledBinding(for id: SpecialEntryRule.ID) -> Binding<Bool> {
        Binding(
            get: { store.specialRules.first { $0.id == id }?.isEnabled ?? false },
            set: { newValue in
                guard let index = store.specialRules.firstIndex(where: { $0.id == id }) else { return }
                store.specialRules[index].isEnabled = newValue
            },
        )
    }

    private func newRule() -> SpecialEntryRule {
        // Cycle through a few distinct defaults so new rules don't all look the same.
        let palette: [Color] = [.orange, .teal, .pink, .indigo, .green, .brown]
        let color = palette[store.specialRules.count % palette.count]
        return SpecialEntryRule(
            name: "",
            pattern: "",
            color: color.resolve(in: EnvironmentValues()),
        )
    }
}

private struct RuleRow: View {
    let rule: SpecialEntryRule
    @Binding var isEnabled: Bool
    let matchCount: Int?
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onEdit) {
                HStack(spacing: 12) {
                    Image(systemName: rule.systemImage)
                        .foregroundStyle(Color(rule.color))
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.name)
                            .foregroundStyle(rule.isEnabled ? .primary : .secondary)
                        Text(rule.pattern)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 8)

                    Text(matchText)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edits this rule")

            Toggle("Enabled", isOn: $isEnabled)
                .labelsHidden()
        }
    }

    private var matchText: String {
        switch matchCount {
        case nil: "Invalid"
        case 1: "1 match"
        case let count?: "\(count.formatted()) matches"
        }
    }
}

/// Creates or edits a rule. Saving is only possible with a name and a valid regular expression.
private struct RuleEditor: View {
    let store: LogStore
    let isNew: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.self) private var environment

    @State private var name: String
    @State private var pattern: String
    @State private var color: Color
    private let original: SpecialEntryRule

    init(store: LogStore, rule: SpecialEntryRule, isNew: Bool) {
        self.store = store
        self.isNew = isNew
        self.original = rule
        _name = State(initialValue: rule.name)
        _pattern = State(initialValue: rule.pattern)
        _color = State(initialValue: Color(rule.color))
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var patternError: String? {
        SpecialEntryRule.validationError(for: pattern)
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && patternError == nil
    }

    var body: some View {
        Form {
            Section("Name") {
                TextField("e.g. User Login", text: $name)
            }

            Section {
                TextField("e.g. logged in|signed in", text: $pattern, axis: .vertical)
                    .font(.body.monospaced())
                    .autocorrectionDisabled()
                #if !os(macOS)
                    .textInputAutocapitalization(.never)
                #endif
                    .accessibilityLabel("Pattern")
            } header: {
                Text("Pattern")
            } footer: {
                patternFeedback
            }

            Section {
                ColorPicker("Color", selection: $color, supportsOpacity: false)
            } footer: {
                preview
                    .padding(.top, 8)
            }
        }
        .navigationTitle(isNew ? "New Rule" : "Edit Rule")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .disabled(!canSave)
            }
        }
    }

    /// Shows why the pattern is invalid, or how many loaded entries it matches.
    @ViewBuilder
    private var patternFeedback: some View {
        if pattern.isEmpty {
            Text("""
            A regular expression matched against each entry's message. \
            Matching is case-sensitive; start with (?i) to ignore case.
            """)
        } else if let patternError {
            Label(patternError, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
        } else if let count = store.matchCount(for: pattern) {
            Label(
                count == 1 ? "Matches 1 loaded entry." : "Matches \(count.formatted()) loaded entries.",
                systemImage: count > 0 ? "checkmark.circle.fill" : "info.circle",
            )
            .foregroundStyle(count > 0 ? .green : .secondary)
        }
    }

    /// How matching entries will look in the list.
    private var preview: some View {
        let resolved = color.resolve(in: environment)
        let rule = SpecialEntryRule(
            name: trimmedName,
            pattern: pattern,
            color: resolved,
            systemImage: original.systemImage,
        )
        let entry = LogEntry(
            lineNumber: 0,
            rawLine: "",
            date: .now,
            level: .info,
            category: "",
            message: trimmedName.isEmpty ? "Matching entry" : trimmedName,
        )
        return SpecialEntryDivider(entry: entry, style: rule.style)
            .accessibilityHidden(true)
    }

    private func save() {
        var rule = original
        rule.name = trimmedName
        rule.pattern = pattern
        rule.color = color.resolve(in: environment)

        if let index = store.specialRules.firstIndex(where: { $0.id == rule.id }) {
            store.specialRules[index] = rule
        } else {
            store.specialRules.append(rule)
        }
        dismiss()
    }
}
