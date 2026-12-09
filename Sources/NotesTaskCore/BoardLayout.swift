import Foundation

/// One row of the timeline: every active card with the same expiry minute.
public struct BoardRow: Identifiable, Equatable, Sendable {
    public var time: Date
    /// Cards per column (index 0...3). A column can hold several cards with the same time.
    public var columns: [[Vacancy]]
    public var id: Date { time }
}

/// One day of the timeline.
public struct BoardDay: Identifiable, Equatable, Sendable {
    public var day: Date
    public var rows: [BoardRow]
    public var id: Date { day }
}

public enum BoardLayout {
    /// Builds the timeline: active cards only, sorted by expiry time across all columns,
    /// grouped into rows (same minute) and days. Computed once per data change, not per frame.
    public static func days(from vacancies: [Vacancy], now: Date, query: String = "", calendar: Calendar = .current) -> [BoardDay] {
        let active = vacancies
            .filter { !ExpiryRules.isArchived($0, now: now) && $0.matches(query) }
            .sorted { ($0.expiresAt, $0.createdAt) < ($1.expiresAt, $1.createdAt) }

        var days: [BoardDay] = []
        for v in active {
            let minute = calendar.dateInterval(of: .minute, for: v.expiresAt)?.start ?? v.expiresAt
            let day = calendar.startOfDay(for: v.expiresAt)

            if days.last?.day != day {
                days.append(BoardDay(day: day, rows: []))
            }
            if days[days.count - 1].rows.last?.time != minute {
                days[days.count - 1].rows.append(BoardRow(time: minute, columns: Array(repeating: [], count: Stage.allCases.count)))
            }
            let r = days[days.count - 1].rows.count - 1
            days[days.count - 1].rows[r].columns[v.stage.index].append(v)
        }
        return days
    }

    /// Active (not archived) card count per column, for the column headers.
    public static func counts(_ vacancies: [Vacancy], now: Date) -> [Stage: Int] {
        var result = Dictionary(uniqueKeysWithValues: Stage.allCases.map { ($0, 0) })
        for v in vacancies where !ExpiryRules.isArchived(v, now: now) {
            result[v.stage, default: 0] += 1
        }
        return result
    }

    /// Archived cards, newest first.
    public static func archived(_ vacancies: [Vacancy], now: Date, query: String = "") -> [Vacancy] {
        vacancies
            .filter { ExpiryRules.isArchived($0, now: now) && $0.matches(query) }
            .sorted { ExpiryRules.archiveDate(for: $0) > ExpiryRules.archiveDate(for: $1) }
    }
}
