import SwiftUI

/// The row of filter buttons pinned above the search field.
struct FiltersBar: View {
    @Bindable var store: LogStore

    var body: some View {
        ScrollView(.horizontal) {
            HStack {
                // First, so they keep their place while the other chips come and go.
                FilterSettingsMenu(store: store)

                SavedSearchesMenu(store: store)

                if store.hasActiveFilters {
                    Button {
                        store.clearFilters()
                    } label: {
                        Label("Clear Filters", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                    }
                    .buttonStyle(.glass)
                    .help("Clear all filters and search")
                }

                CategorySelectionButton(
                    excludedCategories: $store.excludedCategories,
                    categories: store.categories,
                    counts: store.categoryCounts,
                )

                LevelSelection(selectedLevels: $store.selectedLevels, counts: store.levelCounts)

                DateRangeSelection(store: store)

                if let traceID = store.traceID {
                    Button {
                        store.traceID = nil
                    } label: {
                        Label {
                            Text("Trace: \(Text(traceID).monospaced())")
                        } icon: {
                            Image(systemName: "xmark.circle.fill")
                        }
                    }
                    .buttonStyle(.glassProminent)
                    .help("Stop filtering by this trace")
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 4)
        }
        .scrollIndicators(.hidden)
    }
}

/// Small cogwheel menu with options that change how the filters behave.
private struct FilterSettingsMenu: View {
    @Bindable var store: LogStore

    var body: some View {
        Menu {
            Toggle(isOn: $store.alwaysShowsSpecialEntries) {
                Text("Always Show Special Entries")
                Text("Keep markers like app launches visible when filters hide other entries")
            }
        } label: {
            Label("Filter Settings", systemImage: "gearshape")
                .labelStyle(.iconOnly)
        }
        .menuOrder(.fixed)
        .buttonStyle(.glass)
        .help("Filter settings")
    }
}
