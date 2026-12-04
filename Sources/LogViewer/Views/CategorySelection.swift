import SwiftUI

struct CategoryItem: Hashable, Identifiable {
    let name: String

    var id: String {
        name
    }

    static let sampleCategories: [CategoryItem] = [
        CategoryItem(name: "AppLog"),
        CategoryItem(name: "HealthKitService"),
        CategoryItem(name: "LiveActivityService"),
        CategoryItem(name: "Marketing Service"),
        CategoryItem(name: "Networking"),
        CategoryItem(name: "Router"),
        CategoryItem(name: "TipKitService"),
        CategoryItem(name: "Tracking"),
    ]
}

enum CategorySortOrder: Hashable {
    case name
    case entryCount
}

struct SelectionList: View {
    @Binding var excludedCategories: Set<String>
    let categories: [CategoryItem]
    let counts: [String: Int]

    @State private var filterText: String = ""
    @State private var sortOrder: CategorySortOrder = .name
    @Environment(\.dismiss) private var dismiss

    private var allNames: Set<String> {
        Set(categories.map(\.name))
    }

    /// Categories matching the filter text, in the chosen order.
    private var visibleCategories: [CategoryItem] {
        let matching = filterText.isEmpty
            ? categories
            : categories.filter { $0.name.localizedCaseInsensitiveContains(filterText) }

        return matching.sorted { lhs, rhs in
            let byName = lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            switch sortOrder {
            case .name:
                return byName
            case .entryCount:
                let lhsCount = counts[lhs.name, default: 0]
                let rhsCount = counts[rhs.name, default: 0]
                return lhsCount != rhsCount ? lhsCount > rhsCount : byName
            }
        }
    }

    private var shownCount: Int {
        allNames.subtracting(excludedCategories).count
    }

    private var everythingHidden: Bool {
        !categories.isEmpty && shownCount == 0
    }

    var body: some View {
        List {
            if everythingHidden {
                Label("All categories are hidden, so no logs will show.", systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }

            Section {
                ForEach(visibleCategories) { category in
                    row(for: category)
                }
            } header: {
                quickActions
            }
        }
        .listStyle(.plain)
        .overlay {
            if visibleCategories.isEmpty, !filterText.isEmpty {
                ContentUnavailableView.search(text: filterText)
            }
        }
        .searchable(text: $filterText, prompt: Text("Filter categories"))
        .navigationTitle("Categories")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem {
                Menu {
                    Picker("Sort By", selection: $sortOrder) {
                        Text("Name").tag(CategorySortOrder.name)
                        Text("Entry Count").tag(CategorySortOrder.entryCount)
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Sort By", systemImage: "arrow.up.arrow.down")
                }
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    /// Bulk actions. While filtering, they only affect the categories that match the filter.
    private var quickActions: some View {
        let targets = Set(visibleCategories.map(\.name))

        return HStack(spacing: 8) {
            Button("Show All") { excludedCategories.subtract(targets) }
                .disabled(targets.isDisjoint(with: excludedCategories))

            Button("Hide All") { excludedCategories.formUnion(targets) }
                .disabled(targets.isSubset(of: excludedCategories))

            Button("Invert") { excludedCategories = excludedCategories.symmetricDifference(targets) }
                .disabled(targets.isEmpty)

            Spacer(minLength: 8)

            Text("\(shownCount) of \(categories.count) shown")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .textCase(nil)
    }

    private func row(for category: CategoryItem) -> some View {
        let isShown = !excludedCategories.contains(category.name)
        let count = counts[category.name, default: 0]

        return Button {
            excludedCategories.toggle(category.name)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isShown ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isShown ? Color.accentColor : Color.secondary)

                Circle()
                    .fill(Color.category(category.name))
                    .frame(width: 10, height: 10)

                Text(category.name)
                    .foregroundStyle(isShown ? Color.primary : Color.secondary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(count, format: .number)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(category.name), \(count) entries")
        .accessibilityHint(isShown ? "Hides this category" : "Shows this category")
        .accessibilityAddTraits(isShown ? .isSelected : [])
        .swipeActions(edge: .leading) {
            Button(isShown ? "Hide" : "Show") {
                excludedCategories.toggle(category.name)
            }
            .tint(isShown ? .gray : .green)
        }
        .swipeActions(edge: .trailing) {
            Button("Only") { showOnly(category) }
                .tint(.accentColor)
        }
        .contextMenu {
            Button("Show Only “\(category.name)”", systemImage: "eye") { showOnly(category) }
            Button(isShown ? "Hide" : "Show", systemImage: isShown ? "eye.slash" : "eye") {
                excludedCategories.toggle(category.name)
            }
        }
    }

    private func showOnly(_ category: CategoryItem) {
        excludedCategories = allNames.subtracting([category.name])
    }
}

struct CategorySelectionButton: View {
    @Binding var excludedCategories: Set<String>
    let categories: [CategoryItem]
    let counts: [String: Int]

    @State private var isPresented: Bool = false

    private var shownNames: [String] {
        categories.map(\.name).filter { !excludedCategories.contains($0) }
    }

    var body: some View {
        Button {
            isPresented = true
        } label: {
            label.lineLimit(1)
        }
        .buttonStyle(.glass)
        .tint(shownNames.count == categories.count ? nil : Color.accentColor)
        .popover(isPresented: $isPresented) {
            NavigationStack {
                SelectionList(excludedCategories: $excludedCategories, categories: categories, counts: counts)
            }
            .frame(idealWidth: 380, idealHeight: 520)
            // On iPhone the popover becomes a sheet: start at half height and keep the log list
            // behind it interactive, so filter changes are visible while choosing.
            .presentationCompactAdaptation(.sheet)
            .presentationDetents([.medium, .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
    }

    @ViewBuilder
    private var label: some View {
        switch shownNames.count {
        case categories.count:
            Text("Category: All")
        case 0:
            Text("Category: None")
        case 1:
            Text("Category: \(shownNames[0])")
        default:
            Text("Category: \(shownNames.count) of \(categories.count)")
        }
    }
}

#Preview {
    @Previewable @State var excluded: Set = ["Router"]
    NavigationStack {
        SelectionList(
            excludedCategories: $excluded,
            categories: CategoryItem.sampleCategories,
            counts: ["Networking": 32, "Tracking": 7, "Router": 3],
        )
    }
}

#Preview {
    VStack {
        CategorySelectionButton(
            excludedCategories: .constant([]),
            categories: CategoryItem.sampleCategories,
            counts: [:]
        )

        CategorySelectionButton(
            excludedCategories: .constant(["Router"]),
            categories: CategoryItem.sampleCategories,
            counts: [:]
        )
    }
}
