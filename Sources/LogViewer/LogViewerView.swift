import SwiftUI
import UniformTypeIdentifiers

/// A searchable, filterable list of log entries.
///
/// Place it inside your own navigation container:
///
///     NavigationStack {
///         LogViewerView(source: .file(logFileURL))
///     }
///
/// The source is read when the view first appears and again when the user taps "Reload Logs".
public struct LogViewerView: View {
    @State private var store: LogStore
    @State private var isConfirmingClear = false
    @State private var isConfirmingDelete = false
    @State private var isImportingFile = false
    @State private var isShowingSpecialRules = false
    @State private var isShowingInvalidLines = false
    private let title: String

    public init(source: LogSource, configuration: LogViewerConfiguration = LogViewerConfiguration()) {
        _store = State(initialValue: LogStore(source: source, configuration: configuration))
        self.title = configuration.title
    }

    public var body: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(store.sections) { section in
                    Section {
                        ForEach(section.entries) { entry in
                            row(for: entry)
                                .contextMenu { contextMenu(for: entry) }
                        }
                    } header: {
                        Text(section.day, format: .dateTime.weekday(.wide).day().month(.wide).year())
                    }
                }
            }
            .listStyle(.plain)
            // A bar, not an inset: it moves with the navigation bar and shares its scroll edge effect.
            .safeAreaBar(edge: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    if !store.invalidLines.isEmpty, !store.isInvalidLinesNoticeDismissed {
                        InvalidLinesNotice(
                            count: store.invalidLines.count,
                            onShow: { isShowingInvalidLines = true },
                            onDismiss: { withAnimation { store.isInvalidLinesNoticeDismissed = true } },
                        )
                        .padding(.horizontal)
                        .transition(.opacity)
                    }
                    FiltersBar(store: store)
                }
            }
            .overlay { emptyState }
            .onChange(of: store.entriesOrder) {
                guard let first = store.filteredLogs.first else { return }
                Task { @MainActor in
                    proxy.scrollTo(first.id, anchor: .top)
                }
            }
            .toolbar {
                ToolbarItem {
                    Button {
                        guard let latest = store.latestEntry else { return }
                        withAnimation {
                            proxy.scrollTo(latest.id, anchor: store.entriesOrder == .fromOldToNew ? .bottom : .top)
                        }
                    } label: {
                        Label(
                            "Jump to Latest",
                            systemImage: store.entriesOrder == .fromOldToNew
                                ? "arrow.down.to.line"
                                : "arrow.up.to.line",
                        )
                    }
                    .disabled(store.filteredLogs.isEmpty)
                    .help("Scroll to the most recent entry")
                }

                ToolbarItem {
                    moreMenu
                }
            }
        }
        .searchable(
            text: $store.searchText,
            placement: .logSearch,
            prompt: Text("Search messages"),
        )
        .sheet(isPresented: $isShowingInvalidLines) {
            NavigationStack {
                InvalidLinesView(lines: store.invalidLines)
            }
        }
        .navigationTitle(title)
        .navigationSubtitle(entryCountText)
        .task { await store.load() }
    }

    private var entryCountText: String {
        let total = store.entries.count
        let visible = store.filteredLogs.count
        let count = visible == total
            ? "\(total.formatted()) entries"
            : "\(visible.formatted()) of \(total.formatted()) entries"
        guard let fileName = store.importedFileName else { return count }
        return "\(fileName) · \(count)"
    }

    @ViewBuilder
    private func row(for entry: LogEntry) -> some View {
        if let style = entry.specialEntryStyle {
            SpecialEntryDivider(entry: entry, style: style)
        } else {
            LogEntryRow(
                entry: entry,
                searchText: store.searchText,
                isTraceFilterActive: store.traceID != nil && store.traceID == entry.traceID,
                onSelectTrace: { traceID in
                    store.traceID = store.traceID == traceID ? nil : traceID
                },
            )
        }
    }

    private var moreMenu: some View {
        Menu {
            Picker(selection: $store.entriesOrder) {
                Text("Oldest First").tag(Order.fromOldToNew)
                Text("Newest First").tag(Order.fromNewToOld)
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
            }
            .pickerStyle(.menu)

            Section {
                ShareLink(
                    item: LogExport(entries: store.entries),
                    preview: SharePreview("Logs (\(store.entries.count) entries)"),
                ) {
                    Label("Share All Logs", systemImage: "square.and.arrow.up")
                }
                .disabled(store.entries.isEmpty)

                if store.hasActiveFilters {
                    ShareLink(
                        item: LogExport(entries: store.filteredLogs),
                        preview: SharePreview("Logs (\(store.filteredLogs.count) entries)"),
                    ) {
                        Label("Share Visible Logs (\(store.filteredLogs.count))", systemImage: "line.3.horizontal.decrease")
                    }
                    .disabled(store.filteredLogs.isEmpty)
                }
            }

            Section {
                Button("Import Log File…", systemImage: "square.and.arrow.down") {
                    isImportingFile = true
                }

                if store.importedFileName != nil {
                    Button("Show Original Logs", systemImage: "arrow.uturn.backward") {
                        Task { await store.showOriginalLogs() }
                    }
                }
            }

            Section {
                Button("Special Entry Rules…", systemImage: "flag") {
                    isShowingSpecialRules = true
                }

                if !store.invalidLines.isEmpty {
                    Button("Invalid Lines (\(store.invalidLines.count))…", systemImage: "exclamationmark.triangle") {
                        isShowingInvalidLines = true
                    }
                }
            }

            Section {
                Button("Clear Logs", systemImage: "trash", role: .destructive) {
                    isConfirmingClear = true
                }
                .disabled(store.entries.isEmpty)

                if store.canDeleteSource {
                    Button("Delete Original Logs…", systemImage: "trash.slash", role: .destructive) {
                        isConfirmingDelete = true
                    }
                }
            }
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .help("Sort, share, import, clear, or delete logs")
        .fileImporter(
            isPresented: $isImportingFile,
            allowedContentTypes: [.log, .plainText, .text],
        ) { result in
            switch result {
            case let .success(url):
                Task { await store.importLogs(from: url) }
            case let .failure(error):
                store.importError = error.localizedDescription
            }
        }
        .alert(
            "Couldn’t Import Logs",
            isPresented: Binding(
                get: { store.importError != nil },
                set: { if !$0 { store.importError = nil } },
            ),
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.importError ?? "")
        }
        .sheet(isPresented: $isShowingSpecialRules) {
            NavigationStack {
                SpecialRulesView(store: store)
            }
        }
        .confirmationDialog(
            "Clear all logs?",
            isPresented: $isConfirmingClear,
            titleVisibility: .visible,
        ) {
            Button("Clear Logs", role: .destructive) {
                store.clearLogs()
            }
        } message: {
            Text("This removes all \(store.entries.count.formatted()) entries from the viewer. The original logs aren’t changed.")
        }
        .confirmationDialog(
            "Delete the original logs?",
            isPresented: $isConfirmingDelete,
            titleVisibility: .visible,
        ) {
            Button("Delete Original Logs", role: .destructive) {
                Task { await store.deleteSourceLogs() }
            }
        } message: {
            Text("This permanently deletes the logs at their source, not just in the viewer. It can’t be undone.")
        }
        .alert(
            "Couldn’t Delete Logs",
            isPresented: Binding(
                get: { store.deleteError != nil },
                set: { if !$0 { store.deleteError = nil } },
            ),
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.deleteError ?? "")
        }
    }

    @ViewBuilder
    private var emptyState: some View {
        if let loadError = store.loadError {
            ContentUnavailableView {
                Label("Couldn’t Load Logs", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try Again") { Task { await store.load() } }
                    .buttonStyle(.borderedProminent)
            }
        } else if !store.hasLoaded {
            ProgressView("Loading Logs…")
        } else if store.entries.isEmpty, !store.invalidLines.isEmpty {
            ContentUnavailableView {
                Label("No Readable Logs", systemImage: "exclamationmark.triangle")
            } description: {
                Text("None of the lines could be read as log entries.")
            } actions: {
                Button("Show Invalid Lines") { isShowingInvalidLines = true }
                    .buttonStyle(.borderedProminent)
                Button("Reload Logs") { Task { await store.load() } }
                    .disabled(store.isLoading)
            }
        } else if store.entries.isEmpty {
            ContentUnavailableView {
                Label("No Logs", systemImage: "doc.text")
            } description: {
                Text("The log list is empty.")
            } actions: {
                Button("Reload Logs") { Task { await store.load() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.isLoading)
            }
        } else if store.filteredLogs.isEmpty {
            if !store.searchText.isEmpty {
                ContentUnavailableView.search(text: store.searchText)
            } else {
                ContentUnavailableView {
                    Label("No Matching Logs", systemImage: "line.3.horizontal.decrease.circle")
                } description: {
                    Text("No entries match the current filters.")
                } actions: {
                    Button("Clear Filters") { store.clearFilters() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }
}

// MARK: - Entry context menu

extension LogViewerView {
    @ViewBuilder
    private func contextMenu(for entry: LogEntry) -> some View {
        filterActions(for: entry)
        copyActions(for: entry)
    }

    private func filterActions(for entry: LogEntry) -> some View {
        Section {
            Button {
                store.showOnly(category: entry.category)
            } label: {
                Label("Show Only “\(entry.category)”", systemImage: "eye")
            }

            Button {
                store.excludedCategories.insert(entry.category)
            } label: {
                Label("Hide “\(entry.category)”", systemImage: "eye.slash")
            }

            Button {
                store.selectedLevels = [entry.level]
            } label: {
                Label("Show Only \(entry.level.name) Level", systemImage: entry.level.systemImage)
            }

            if entry.level != .debug, entry.level != .error {
                Button {
                    store.selectedLevels = LogLevel.atLeast(entry.level)
                } label: {
                    Label("Show \(entry.level.name) and Above", systemImage: "line.3.horizontal.decrease")
                }
            }

            Button {
                store.showOnly(day: entry.date)
            } label: {
                Label("Show Only This Day", systemImage: "calendar")
            }

            if let traceID = entry.traceID {
                Button {
                    store.traceID = traceID
                } label: {
                    Label("Show Trace \(traceID)", systemImage: "link")
                }
            }
        }
    }

    private func copyActions(for entry: LogEntry) -> some View {
        Section {
            Button {
                Pasteboard.copy(entry.rawLine)
            } label: {
                Label("Copy Line", systemImage: "doc.on.doc")
            }

            Button {
                Pasteboard.copy(entry.message)
            } label: {
                Label("Copy Message", systemImage: "text.quote")
            }

            if let traceID = entry.traceID {
                Button {
                    Pasteboard.copy(traceID)
                } label: {
                    Label("Copy Trace ID", systemImage: "number")
                }
            }
        }
    }
}

#Preview {
    NavigationStack {
        LogViewerView(
            source: .text(PreviewData.sampleLog),
            configuration: LogViewerConfiguration(settingsKeyPrefix: nil),
        )
    }
}

#Preview("On Tab") {
    TabView {
        Tab {
            NavigationStack {
                LogViewerView(
                    source: .text(PreviewData.sampleLog),
                    configuration: LogViewerConfiguration(settingsKeyPrefix: nil),
                )
            }
        } label: {
            Label("First", systemImage: "circle")
        }

        Tab {
            Text("Placeholder")
        } label: {
            Label("Second", systemImage: "square")
        }
    }
}
