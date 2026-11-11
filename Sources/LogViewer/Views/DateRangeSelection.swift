import SwiftUI

/// Filter-bar button that opens native From/To date pickers for limiting the logs to a range of days.
struct DateRangeSelection: View {
    @Bindable var store: LogStore
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented = true
        } label: {
            Text("Date: \(DateRangeText(store: store).summary)")
                .lineLimit(1)
        }
        .buttonStyle(.glassProminent)
        .tint(store.hasDateRange ? Color.accentColor : Color.clear)
        .disabled(store.availableDays.isEmpty)
        .accessibilityLabel("Date filter")
        .accessibilityValue(DateRangeText(store: store).summary)
        .popover(isPresented: $isPresented) {
            NavigationStack {
                DateRangeSheet(store: store)
            }
            .frame(idealWidth: 380, idealHeight: 460)
            // On iPhone the popover becomes a sheet; keep the log list behind it visible and usable.
            .presentationCompactAdaptation(.sheet)
            .presentationDetents([.medium, .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
    }
}

private struct DateRangeSheet: View {
    @Bindable var store: LogStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let firstDay = store.availableDays.first, let lastDay = store.availableDays.last {
            Form {
                Section {
                    DatePicker(
                        "From",
                        selection: Binding(
                            get: { store.fromDay ?? firstDay },
                            set: { store.setFromDay($0) },
                        ),
                        in: firstDay ... (store.toDay ?? lastDay),
                        displayedComponents: .date,
                    )

                    DatePicker(
                        "To",
                        selection: Binding(
                            get: { store.toDay ?? lastDay },
                            set: { store.setToDay($0) },
                        ),
                        in: (store.fromDay ?? firstDay) ... lastDay,
                        displayedComponents: .date,
                    )
                } footer: {
                    Text(footerText(firstDay: firstDay, lastDay: lastDay))
                }

                Section("Quick Ranges") {
                    Button("Latest Day") {
                        store.showOnly(day: lastDay)
                    }

                    Button("Last 7 Days") {
                        store.toDay = nil
                        store.setFromDay(Calendar.current.date(byAdding: .day, value: -6, to: lastDay) ?? lastDay)
                    }

                    Button("All Dates") {
                        store.clearDateRange()
                    }
                    .disabled(!store.hasDateRange)
                }
            }
            .navigationTitle("Date Range")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func footerText(firstDay: Date, lastDay: Date) -> String {
        let from = store.fromDay ?? firstDay
        let to = store.toDay ?? lastDay
        let daysInRange = store.availableDays.filter { $0 >= from && $0 <= to }
        let entries = daysInRange.reduce(0) { $0 + store.dayCounts[$1, default: 0] }
        let span = "\(firstDay.formatted(date: .abbreviated, time: .omitted)) – \(lastDay.formatted(date: .abbreviated, time: .omitted))"
        return """
        \(entries.formatted()) entries on \(daysInRange.count) of \(store.availableDays.count) days with logs. \
        Logs cover \(span). Days without logs move to the nearest day that has logs.
        """
    }
}

/// Short description of the selected range for the filter button.
private struct DateRangeText {
    let store: LogStore

    /// "All", "6 Nov" for a single day, or "20 Oct – 6 Nov".
    var summary: String {
        guard let firstDay = store.availableDays.first, let lastDay = store.availableDays.last else {
            return "All"
        }
        let from = store.fromDay ?? firstDay
        let to = store.toDay ?? lastDay
        if !store.hasDateRange {
            return "All"
        }
        if from == to {
            return shortText(from)
        }
        return "\(shortText(from)) – \(shortText(to))"
    }

    /// Day and month, plus the year when the logs span more than one year.
    private func shortText(_ day: Date) -> String {
        guard let first = store.availableDays.first, let last = store.availableDays.last else {
            return day.formatted(.dateTime.day().month(.abbreviated))
        }
        let calendar = Calendar.current
        let spansYears = calendar.component(.year, from: first) != calendar.component(.year, from: last)
        return spansYears
            ? day.formatted(.dateTime.day().month(.abbreviated).year())
            : day.formatted(.dateTime.day().month(.abbreviated))
    }
}
