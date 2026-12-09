import SwiftUI
import Combine
import NotesTaskCore

/// Width of the time column on the left.
private let timeColumnWidth: CGFloat = 72

struct BoardView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @State private var query = ""

    init() {}

    var body: some View {
        let days = store.boardDays(query: query)

        VStack(spacing: 0) {
            ColumnHeaderRow()
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)
            Divider().padding(.horizontal, 16)

            if days.isEmpty {
                emptyState
            } else {
                timeline(days)
            }
        }
        .frame(minWidth: 1000, minHeight: 560)
        .background(Color(nsColor: .windowBackgroundColor))
        .navigationTitle("NotesTask")
        .searchable(text: $query, placement: .toolbar, prompt: "Search")
        .toolbar { toolbar }
        .sheet(item: store.editBinding(for: .board)) { request in
            VacancyEditorView(draft: request.vacancy, isNew: request.isNew)
        }
        .sheet(item: store.moveBinding(for: .board)) { request in
            MoveDialogView(request: request)
        }
        .alert("Data restored", isPresented: Binding(
            get: { store.loadWarning != nil },
            set: { if !$0 { store.loadWarning = nil } }
        )) {
            Button("OK") { store.loadWarning = nil }
        } message: {
            Text(store.loadWarning ?? "")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button { openWindow(id: "archive") } label: {
                Label("Archive \(store.archivedCount)", systemImage: "archivebox")
                    .labelStyle(.titleAndIcon)
            }
            .help("Cards that expired or finished their 4 days in Offer")
            Button { openWindow(id: "resumes") } label: {
                Label("Resumes \(store.resumes.count)", systemImage: "doc")
                    .labelStyle(.titleAndIcon)
            }
            Button("Today") { NotificationCenter.default.post(name: .scrollToToday, object: nil) }
            Button { store.newVacancy() } label: {
                Label("New vacancy", systemImage: "plus")
                    .labelStyle(.titleAndIcon)
            }
            .help("New vacancy (⌘N)")
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(query.isEmpty ? "No vacancies yet" : "Nothing found", systemImage: "rectangle.stack")
        } description: {
            Text(query.isEmpty ? "Press ⌘N to add your first vacancy." : "Try another search.")
        } actions: {
            if query.isEmpty {
                Button("New vacancy") { store.newVacancy() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func timeline(_ days: [BoardDay]) -> some View {
        let now = store.now
        let calendar = Calendar.current
        // The "now" line goes above the first row that is still in the future.
        let firstFuture = days.flatMap(\.rows).first { $0.time > now }?.time

        return GeometryReader { geo in
          ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(days) { day in
                        DayHeader(day: day.day, now: now)
                            .id(day.day)
                        ForEach(day.rows) { row in
                            if row.time == firstFuture {
                                NowLine(now: now)
                            }
                            TimelineRowView(row: row)
                        }
                    }
                    if firstFuture == nil {
                        NowLine(now: now)
                    }
                }
                .padding(.bottom, 24)
                // Fill the window so the whole column, down to the bottom, takes drops.
                .frame(maxWidth: .infinity, minHeight: geo.size.height, alignment: .top)
                .background(alignment: .top) { ColumnLanes() }
                .padding(.horizontal, 16)
            }
            .onReceive(NotificationCenter.default.publisher(for: .scrollToToday)) { _ in
                let today = calendar.startOfDay(for: now)
                let target = days.first { $0.day >= today }?.day ?? days.last?.day
                if let target {
                    withAnimation { proxy.scrollTo(target, anchor: .top) }
                }
            }
          }
        }
    }
}

extension Notification.Name {
    static let scrollToToday = Notification.Name("NotesTask.scrollToToday")
}

// MARK: - Pieces

/// Column titles with counts. Dropping a card on a title moves it to that column.
private struct ColumnHeaderRow: View {
    @Environment(AppStore.self) private var store

    init() {}

    var body: some View {
        let counts = store.columnCounts
        HStack(spacing: 12) {
            Text("Expires")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: timeColumnWidth, alignment: .leading)
            ForEach(Stage.allCases) { stage in
                ColumnHeader(stage: stage, count: counts[stage] ?? 0)
            }
        }
    }
}

private struct ColumnHeader: View {
    let stage: Stage
    let count: Int
    @Environment(AppStore.self) private var store

    init(stage: Stage, count: Int) {
        self.stage = stage
        self.count = count
    }

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(stage.color).frame(width: 10, height: 10)
            Text(stage.title).font(.system(size: 15, weight: .bold))
            Text("\(count)")
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .padding(.horizontal, 8)
                .padding(.vertical, 1)
                .background(Capsule().fill(Color.primary.opacity(0.08)))
            Spacer(minLength: 0)
            Button { store.newVacancy(in: stage) } label: { Image(systemName: "plus") }
                .buttonStyle(.borderless)
                .help("Add a vacancy to \(stage.title)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 8).fill(stage.color.opacity(store.isDropTarget(stage) ? 0.25 : 0.12)))
        .dropDestination(for: String.self) { ids, _ in
            handleDrop(ids, to: stage, store: store)
        } isTargeted: { store.setDropTarget(stage, $0) }
    }
}

private struct DayHeader: View {
    let day: Date
    let now: Date

    var body: some View {
        let cal = Calendar.current
        let isToday = cal.isDate(day, inSameDayAs: now)
        HStack(spacing: 10) {
            Text(title(cal: cal, isToday: isToday))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isToday ? Palette.accent : Color.secondary)
            Rectangle().fill(Color.secondary.opacity(0.3)).frame(height: 1)
        }
        .padding(.top, 14)
        .padding(.bottom, 6)
    }

    private func title(cal: Calendar, isToday: Bool) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "EEEE, MMMM d"
        let date = f.string(from: day)
        if isToday { return "Today, \(date)" }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(day, inSameDayAs: tomorrow) {
            return "Tomorrow, \(date)"
        }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(day, inSameDayAs: yesterday) {
            return "Yesterday, \(date)"
        }
        return date
    }
}

private struct NowLine: View {
    let now: Date

    var body: some View {
        HStack(spacing: 8) {
            Text("now \(now.formatted(date: .omitted, time: .shortened))")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Palette.danger)
                .frame(width: timeColumnWidth, alignment: .leading)
            Rectangle().fill(Palette.danger).frame(height: 2)
        }
        .padding(.vertical, 2)
    }
}

/// Full-height column backgrounds behind the timeline. Dropping a card anywhere in a
/// column moves it there; the card then takes its place by time.
private struct ColumnLanes: View {
    var body: some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: timeColumnWidth)
            ForEach(Array(Stage.allCases.enumerated()), id: \.element) { index, stage in
                ColumnLane(stage: stage, striped: index % 2 == 1)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct ColumnLane: View {
    let stage: Stage
    let striped: Bool
    @Environment(AppStore.self) private var store

    init(stage: Stage, striped: Bool) {
        self.stage = stage
        self.striped = striped
    }

    var body: some View {
        let targeted = store.isDropTarget(stage)
        RoundedRectangle(cornerRadius: 8)
            .fill(targeted ? stage.color.opacity(0.14) : (striped ? Color.primary.opacity(0.03) : Color.clear))
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(stage.color, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .dropDestination(for: String.self) { ids, _ in
                handleDrop(ids, to: stage, store: store)
            } isTargeted: { store.setDropTarget(stage, $0) }
    }
}

/// One timeline row: the time on the left, then a cell per column.
private struct TimelineRowView: View {
    let row: BoardRow

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(row.time.formatted(date: .omitted, time: .shortened))
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.top, 10)
                .frame(width: timeColumnWidth, alignment: .leading)
            ForEach(Array(Stage.allCases.enumerated()), id: \.element) { index, stage in
                TimelineCell(stage: stage, cards: row.columns[index], striped: index % 2 == 1)
            }
        }
    }
}

/// A column's cell in one row. Several cards with the same time sit side by side.
private struct TimelineCell: View {
    let stage: Stage
    let cards: [Vacancy]
    let striped: Bool
    @Environment(AppStore.self) private var store

    init(stage: Stage, cards: [Vacancy], striped: Bool) {
        self.stage = stage
        self.cards = cards
        self.striped = striped
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            ForEach(cards) { VacancyCardView(vacancy: $0) }
            if cards.isEmpty {
                Color.clear.frame(height: 1)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { ids, _ in
            handleDrop(ids, to: stage, store: store)
        } isTargeted: { store.setDropTarget(stage, $0) }
    }
}

/// A dropped card keeps its row: only its column changes, and the move dialog asks for a new time.
private func handleDrop(_ ids: [String], to stage: Stage, store: AppStore) -> Bool {
    store.endDrag()
    guard let raw = ids.first, let id = UUID(uuidString: raw), let card = store.vacancy(id) else { return false }
    guard card.stage != stage else { return false }
    store.requestMove(id, to: stage)
    return true
}
