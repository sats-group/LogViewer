import SwiftUI

/// Filter-bar menu for applying, saving and updating saved searches.
struct SavedSearchesMenu: View {
    @Bindable var store: LogStore

    @State private var isNamingNewSearch = false
    @State private var newSearchName = ""
    @State private var isManaging = false

    var body: some View {
        Menu {
            Section("Saved Searches") {
                if store.savedSearches.isEmpty {
                    Text("No saved searches yet")
                }
                ForEach(store.savedSearches) { search in
                    Button {
                        store.apply(search)
                    } label: {
                        Text(search.name)
                        Text(search.filters.summary)
                        if search.id == store.activeSavedSearchID {
                            Image(systemName: store.isActiveSavedSearchModified ? "pencil" : "checkmark")
                        }
                    }
                }
            }

            Section {
                if let active = store.activeSavedSearch, store.isActiveSavedSearchModified {
                    Button("Update “\(active.name)”", systemImage: "arrow.triangle.2.circlepath") {
                        store.updateSavedSearch(id: active.id)
                    }
                }

                Button("Save Current Filters…", systemImage: "plus") {
                    newSearchName = ""
                    isNamingNewSearch = true
                }
                .disabled(!store.hasActiveFilters)

                Button("Manage Saved Searches…", systemImage: "list.bullet") {
                    isManaging = true
                }
                .disabled(store.savedSearches.isEmpty)
            }
        } label: {
            label
        }
        .menuOrder(.fixed)
        .modifier(ChipStyle(isActive: store.activeSavedSearch != nil))
        .help("Saved searches")
        .alert("Save Search", isPresented: $isNamingNewSearch) {
            TextField("Name", text: $newSearchName)
            Button("Save") {
                store.saveCurrentFilters(named: newSearchName)
            }
            .disabled(newSearchName.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(store.currentFilters.summary)
        }
        .sheet(isPresented: $isManaging) {
            NavigationStack {
                SavedSearchesView(store: store)
            }
        }
    }

    @ViewBuilder
    private var label: some View {
        if let active = store.activeSavedSearch {
            Label {
                Text(store.isActiveSavedSearchModified ? "\(active.name) · Edited" : active.name)
            } icon: {
                Image(systemName: "bookmark.fill")
            }
            .lineLimit(1)
        } else {
            Label("Saved Searches", systemImage: "bookmark")
                .labelStyle(.iconOnly)
        }
    }
}

/// Matches the other filter chips: prominent and tinted while a saved search is active.
private struct ChipStyle: ViewModifier {
    let isActive: Bool

    func body(content: Content) -> some View {
        if isActive {
            content
                .buttonStyle(.glassProminent)
                .tint(.accentColor)
        } else {
            content
                .buttonStyle(.glass)
        }
    }
}

/// Lists saved searches to apply, rename, update with the current filters, reorder or delete.
struct SavedSearchesView: View {
    @Bindable var store: LogStore
    @Environment(\.dismiss) private var dismiss

    @State private var renamingID: SavedSearch.ID?
    @State private var renameText = ""

    var body: some View {
        List {
            Section {
                ForEach(store.savedSearches) { search in
                    row(for: search)
                }
                .onDelete { store.deleteSavedSearches(atOffsets: $0) }
                .onMove { store.moveSavedSearches(fromOffsets: $0, toOffset: $1) }
            } footer: {
                Text("""
                Tap a search to apply it. Use its menu to rename it or replace its filters with the current ones.
                """)
            }
        }
        .overlay {
            if store.savedSearches.isEmpty {
                ContentUnavailableView(
                    "No Saved Searches",
                    systemImage: "bookmark",
                    description: Text("Set up filters, then choose “Save Current Filters…” from the bookmark menu."),
                )
            }
        }
        .navigationTitle("Saved Searches")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
            #if !os(macOS)
                if !store.savedSearches.isEmpty {
                    ToolbarItem(placement: .cancellationAction) {
                        EditButton()
                    }
                }
            #endif
        }
        .alert("Rename Search", isPresented: isRenaming) {
            TextField("Name", text: $renameText)
            Button("Rename") {
                if let renamingID {
                    store.renameSavedSearch(id: renamingID, to: renameText)
                }
            }
            .disabled(renameText.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
    }

    private func row(for search: SavedSearch) -> some View {
        Button {
            store.apply(search)
            dismiss()
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(search.name)
                        .foregroundStyle(.primary)
                    Text(search.filters.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                if search.id == store.activeSavedSearchID {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                        .accessibilityLabel("Applied")
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
            actions(for: search)
        }
        .swipeActions(edge: .leading) {
            Button("Rename", systemImage: "pencil") {
                startRenaming(search)
            }
            .tint(.indigo)
        }
    }

    @ViewBuilder
    private func actions(for search: SavedSearch) -> some View {
        Button("Rename…", systemImage: "pencil") {
            startRenaming(search)
        }
        Button("Update with Current Filters", systemImage: "arrow.triangle.2.circlepath") {
            store.updateSavedSearch(id: search.id)
        }
        .disabled(store.matches(search.filters))
        Button("Delete", systemImage: "trash", role: .destructive) {
            store.deleteSavedSearch(id: search.id)
        }
    }

    private var isRenaming: Binding<Bool> {
        Binding(
            get: { renamingID != nil },
            set: { if !$0 { renamingID = nil } },
        )
    }

    private func startRenaming(_ search: SavedSearch) {
        renameText = search.name
        renamingID = search.id
    }
}

#Preview {
    let store = LogStore(
        source: .text(PreviewData.sampleLog),
        configuration: LogViewerConfiguration(settingsKeyPrefix: nil),
    )
    store.savedSearches = [
        SavedSearch(
            name: "Network errors",
            filters: FilterSnapshot(categories: .only(["Networking"]), levels: [.error]),
        ),
        SavedSearch(name: "Survey flow", filters: FilterSnapshot(searchText: "feedback")),
    ]
    return NavigationStack {
        SavedSearchesView(store: store)
    }
}
