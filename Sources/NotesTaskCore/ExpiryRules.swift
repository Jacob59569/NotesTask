import Foundation

/// The single source of truth for expiry and archiving.
///
/// Nothing is ever "moved" to the archive. A card counts as archived as soon as its
/// deadline has passed, so the result is always correct, even if the app was closed
/// or the Mac was asleep. Every function takes `now` as a parameter, which keeps the
/// rules pure and easy to test.
public enum ExpiryRules {
    /// A card in a regular column is archived this long after its expiry time.
    public static let gracePeriod: TimeInterval = 2 * 60 * 60
    /// A card in Offer lives this long, then it is archived.
    public static let offerLifetime: TimeInterval = 4 * 24 * 60 * 60
    /// Less than this left before expiry: the badge turns yellow.
    public static let soonThreshold: TimeInterval = 60 * 60
    /// Hold lengths offered in the card's menu, in days.
    public static let holdOptions = [3, 5, 7]

    /// What the card's badge should say.
    public enum Status: Equatable, Sendable {
        /// Expiry is more than an hour away.
        case active(remaining: TimeInterval)
        /// Expiry is less than an hour away.
        case soon(remaining: TimeInterval)
        /// Expiry has passed; the card is archived when `untilArchive` runs out.
        case expired(untilArchive: TimeInterval)
        /// The card is in Offer, on day `day` (1...4).
        case offer(day: Int, untilArchive: TimeInterval)
        /// The card is on hold; it goes to the archive when the hold ends.
        case onHold(untilArchive: TimeInterval)
        /// The deadline has passed.
        case archived
    }

    /// Why a card is in the archive.
    public enum ArchiveReason: String, Sendable {
        case expired = "Expired"
        case offerEnded = "Offer ended"
        case holdEnded = "No reply"
        case manual = "Archived by hand"
    }

    /// The moment the card goes (or went) to the archive.
    public static func archiveDate(for vacancy: Vacancy) -> Date {
        if let manual = vacancy.archivedManuallyAt { return manual }
        if let hold = vacancy.holdUntil { return hold }
        return vacancy.stage == .offer ? vacancy.expiresAt : vacancy.expiresAt.addingTimeInterval(gracePeriod)
    }

    public static func isArchived(_ vacancy: Vacancy, now: Date) -> Bool {
        now >= archiveDate(for: vacancy)
    }

    public static func archiveReason(for vacancy: Vacancy) -> ArchiveReason {
        if vacancy.archivedManuallyAt != nil { return .manual }
        if vacancy.holdUntil != nil { return .holdEnded }
        return vacancy.stage == .offer ? .offerEnded : .expired
    }

    /// The time that places the card on the timeline: the end of the hold for a card
    /// on hold, otherwise its expiry time.
    public static func timelineDate(for vacancy: Vacancy) -> Date {
        vacancy.holdUntil ?? vacancy.expiresAt
    }

    public static func isOnHold(_ vacancy: Vacancy, now: Date) -> Bool {
        vacancy.holdUntil != nil && !isArchived(vacancy, now: now)
    }

    public static func status(of vacancy: Vacancy, now: Date) -> Status {
        let archive = archiveDate(for: vacancy)
        if now >= archive { return .archived }
        let untilArchive = archive.timeIntervalSince(now)

        if vacancy.holdUntil != nil {
            return .onHold(untilArchive: untilArchive)
        }

        if vacancy.stage == .offer {
            let elapsed = max(0, offerLifetime - untilArchive)
            let day = min(4, Int(elapsed / (24 * 60 * 60)) + 1)
            return .offer(day: day, untilArchive: untilArchive)
        }

        let remaining = vacancy.expiresAt.timeIntervalSince(now)
        if remaining <= 0 { return .expired(untilArchive: untilArchive) }
        if remaining < soonThreshold { return .soon(remaining: remaining) }
        return .active(remaining: remaining)
    }

    /// The next moment any card's status changes kind (active → soon → expired → archived).
    /// The app schedules one timer for it, so cards leave the board exactly on time.
    public static func nextStatusChange(in vacancies: [Vacancy], after now: Date) -> Date? {
        var candidates: [Date] = []
        for v in vacancies {
            let archive = archiveDate(for: v)
            guard archive > now else { continue }
            candidates.append(archive)
            if v.stage != .offer && v.holdUntil == nil {
                candidates.append(v.expiresAt)
                candidates.append(v.expiresAt.addingTimeInterval(-soonThreshold))
            }
        }
        return candidates.filter { $0 > now }.min()
    }

    /// Moves a card to another column. Moving to a regular column needs a new expiry
    /// time; moving to Offer sets it to now + 4 days. A hold or a manual archive is cleared.
    public static func move(_ vacancy: Vacancy, to stage: Stage, newExpiry: Date?, now: Date) -> Vacancy {
        var v = vacancy
        v.stage = stage
        v.stageEnteredAt = now
        v.holdUntil = nil
        v.holdStartedAt = nil
        v.archivedManuallyAt = nil
        if stage == .offer {
            v.expiresAt = now.addingTimeInterval(offerLifetime)
        } else if let newExpiry {
            v.expiresAt = newExpiry
        }
        return v
    }

    /// Brings an archived card back to the board with a new expiry time.
    /// A card restored into Offer gets a fresh 4 days.
    public static func restore(_ vacancy: Vacancy, newExpiry: Date?, now: Date) -> Vacancy {
        move(vacancy, to: vacancy.stage, newExpiry: newExpiry, now: now)
    }

    /// "Waiting for reply": a separate timer of `days` days. It freezes the card's own
    /// timer; when it runs out, the card goes to the archive. Starting it again on a card
    /// that is already waiting only restarts the waiting timer.
    public static func hold(_ vacancy: Vacancy, days: Int, now: Date) -> Vacancy {
        var v = vacancy
        if v.holdStartedAt == nil { v.holdStartedAt = now }
        v.holdUntil = now.addingTimeInterval(TimeInterval(days) * 24 * 60 * 60)
        return v
    }

    /// Stops waiting: the card's own timer resumes with exactly the time it had left.
    public static func removeHold(_ vacancy: Vacancy, now: Date) -> Vacancy {
        var v = vacancy
        if let started = v.holdStartedAt, v.holdUntil != nil {
            v.expiresAt = v.expiresAt.addingTimeInterval(max(0, now.timeIntervalSince(started)))
        }
        v.holdUntil = nil
        v.holdStartedAt = nil
        return v
    }

    /// Sends the card to the archive right away.
    public static func archiveNow(_ vacancy: Vacancy, now: Date) -> Vacancy {
        var v = vacancy
        v.archivedManuallyAt = now
        return v
    }
}

// MARK: - Formatting

public enum DurationText {
    /// "20 min", "2 h 50 min", "3 d 4 h".
    public static func short(_ interval: TimeInterval) -> String {
        let minutes = max(0, Int((interval / 60).rounded(.up)))
        let days = minutes / (24 * 60)
        let hours = (minutes % (24 * 60)) / 60
        let mins = minutes % 60
        if days > 0 { return hours > 0 ? "\(days) d \(hours) h" : "\(days) d" }
        if hours > 0 { return mins > 0 ? "\(hours) h \(mins) min" : "\(hours) h" }
        return "\(mins) min"
    }

    /// The badge text for a status, matching the design.
    public static func badge(for status: ExpiryRules.Status, expiresAt: Date, now: Date, calendar: Calendar = .current) -> String {
        switch status {
        case .active(let remaining):
            if remaining > 6 * 60 * 60, !calendar.isDate(expiresAt, inSameDayAs: now) {
                let time = timeString(expiresAt, calendar: calendar)
                if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
                   calendar.isDate(expiresAt, inSameDayAs: tomorrow) {
                    return "Expires tomorrow at \(time)"
                }
                return "Expires \(dayString(expiresAt, calendar: calendar)) at \(time)"
            }
            return "Expires in \(short(remaining))"
        case .soon(let remaining):
            return "Expires in \(short(remaining))"
        case .expired(let untilArchive):
            return "Expired · archived in \(short(untilArchive))"
        case .offer(let day, let untilArchive):
            return "Day \(day) in Offer · archived in \(short(untilArchive))"
        case .onHold(let untilArchive):
            return "Waiting for reply · archived in \(short(untilArchive))"
        case .archived:
            return "Archived"
        }
    }

    static func timeString(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    static func dayString(_ date: Date, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US")
        f.dateFormat = "MMM d"
        return f.string(from: date)
    }
}
