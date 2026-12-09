import Foundation
import AppKit
import Observation
import SwiftUI
import NotesTaskCore

/// Opens the card editor.
struct EditRequest: Identifiable {
    let id = UUID()
    var vacancy: Vacancy
    var isNew: Bool
    /// Which window shows the sheet.
    var window: WindowID = .board
}

enum WindowID: String {
    case board, archive, resumes
}

/// Opens the move dialog (moving to another column, or restoring from the archive).
struct MoveRequest: Identifiable {
    let id = UUID()
    var vacancyID: UUID
    var target: Stage
    var isRestore: Bool
    var window: WindowID = .board
}

/// App state. One instance, shared by every window. Used from the main thread only
/// (views, menu commands and main-queue notifications); background work gets copies.
@Observable
final class AppStore {
    private(set) var data: LibraryData
    /// "Now" as the UI sees it. Advances every minute and at each status change.
    private(set) var now = Date()
    /// Bumped on every data change; used to cache the board layout.
    private(set) var revision = 0

    /// The card being dragged; it's hidden on the board until the drag ends.
    private(set) var draggingID: UUID?
    /// How many drop zones of each column are under the cursor right now.
    private(set) var dropTargetCounts: [Stage: Int] = [:]

    var editRequest: EditRequest?
    var moveRequest: MoveRequest?
    var loadWarning: String?

    @ObservationIgnored private let persistence: Persistence
    @ObservationIgnored private let resumeStorage: ResumeStorage
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var clockTask: Task<Void, Never>?
    @ObservationIgnored private var layoutCache: (key: String, days: [BoardDay])?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var dragWatch: Task<Void, Never>?

    init(persistence: Persistence = .standard()) {
        self.persistence = persistence
        self.resumeStorage = ResumeStorage(dir: persistence.resumesDir)
        try? persistence.prepare()
        let result = persistence.load()
        self.data = result.data
        self.loadWarning = result.warning
        persistence.backupIfNeeded()
        startClock()
        observeSystem()
    }

    // MARK: - Reading

    var vacancies: [Vacancy] { data.vacancies }
    var resumes: [Resume] { data.resumes.sorted { $0.addedAt < $1.addedAt } }

    func vacancy(_ id: UUID) -> Vacancy? { data.vacancies.first { $0.id == id } }
    func resume(_ id: UUID?) -> Resume? { id.flatMap { id in data.resumes.first { $0.id == id } } }
    func resumeURL(_ resume: Resume) -> URL { resumeStorage.url(for: resume) }
    func usageCount(of resumeID: UUID) -> Int { data.vacancies.filter { $0.resumeID == resumeID }.count }

    /// The timeline, computed once per (data, minute, search) and reused between redraws.
    func boardDays(query: String) -> [BoardDay] {
        let minute = Int(now.timeIntervalSince1970 / 60)
        let key = "\(revision)|\(minute)|\(query)"
        if let cache = layoutCache, cache.key == key { return cache.days }
        let days = BoardLayout.days(from: data.vacancies, now: now, query: query)
        layoutCache = (key, days)
        return days
    }

    var columnCounts: [Stage: Int] { BoardLayout.counts(data.vacancies, now: now) }
    func archived(query: String) -> [Vacancy] { BoardLayout.archived(data.vacancies, now: now, query: query) }
    var archivedCount: Int { data.vacancies.filter { ExpiryRules.isArchived($0, now: now) }.count }

    // MARK: - Cards

    /// A new card defaults to tomorrow at the next full hour.
    func newVacancy(in stage: Stage = .screening) {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let hour = cal.dateInterval(of: .hour, for: tomorrow)?.end ?? tomorrow
        var v = Vacancy(stage: stage, expiresAt: hour)
        if stage == .offer { v = ExpiryRules.move(v, to: .offer, newExpiry: nil, now: Date()) }
        editRequest = EditRequest(vacancy: v, isNew: true)
    }

    func edit(_ id: UUID, in window: WindowID = .board) {
        guard let v = vacancy(id) else { return }
        editRequest = EditRequest(vacancy: v, isNew: false, window: window)
    }

    func save(_ vacancy: Vacancy) {
        var v = vacancy
        let original = self.vacancy(v.id)
        if let original, original.stage != v.stage {
            // Stage changed in the editor: same rules as moving the card.
            v = ExpiryRules.move(v, to: v.stage, newExpiry: v.expiresAt, now: Date())
        }
        if let i = data.vacancies.firstIndex(where: { $0.id == v.id }) {
            data.vacancies[i] = v
        } else {
            data.vacancies.append(v)
        }
        didChange()
    }

    func delete(_ id: UUID) {
        data.vacancies.removeAll { $0.id == id }
        didChange()
    }

    /// Dropping a card on another column opens the move dialog.
    func requestMove(_ id: UUID, to stage: Stage) {
        guard let v = vacancy(id), v.stage != stage || ExpiryRules.isArchived(v, now: Date()) else { return }
        moveRequest = MoveRequest(vacancyID: id, target: stage, isRestore: false)
    }

    func requestRestore(_ id: UUID) {
        guard let v = vacancy(id) else { return }
        moveRequest = MoveRequest(vacancyID: id, target: v.stage, isRestore: true, window: .archive)
    }

    func move(_ id: UUID, to stage: Stage, newExpiry: Date?) {
        guard let i = data.vacancies.firstIndex(where: { $0.id == id }) else { return }
        data.vacancies[i] = ExpiryRules.move(data.vacancies[i], to: stage, newExpiry: newExpiry, now: Date())
        didChange()
    }

    /// A sheet binding that only shows the request in the given window.
    func editBinding(for window: WindowID) -> Binding<EditRequest?> {
        Binding(get: { self.editRequest?.window == window ? self.editRequest : nil },
                set: { if $0 == nil { self.editRequest = nil } })
    }

    func moveBinding(for window: WindowID) -> Binding<MoveRequest?> {
        Binding(get: { self.moveRequest?.window == window ? self.moveRequest : nil },
                set: { if $0 == nil { self.moveRequest = nil } })
    }

    func hold(_ id: UUID, days: Int) {
        update(id) { ExpiryRules.hold($0, days: days, now: Date()) }
    }

    func removeHold(_ id: UUID) {
        update(id) { ExpiryRules.removeHold($0, now: Date()) }
    }

    func archiveNow(_ id: UUID) {
        update(id) { ExpiryRules.archiveNow($0, now: Date()) }
        now = Date()
    }

    private func update(_ id: UUID, _ change: (Vacancy) -> Vacancy) {
        guard let i = data.vacancies.firstIndex(where: { $0.id == id }) else { return }
        data.vacancies[i] = change(data.vacancies[i])
        didChange()
    }

    // MARK: - Dragging

    /// SwiftUI doesn't report when a drag ends, so we watch the mouse button:
    /// once it's released, the drag is over (dropped or cancelled).
    func startDrag(_ id: UUID) {
        draggingID = id
        dragWatch?.cancel()
        dragWatch = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            while !Task.isCancelled {
                if NSEvent.pressedMouseButtons & 1 == 0 {
                    self?.endDrag()
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    func endDrag() {
        dragWatch?.cancel()
        draggingID = nil
        dropTargetCounts = [:]
    }

    func setDropTarget(_ stage: Stage, _ isTargeted: Bool) {
        dropTargetCounts[stage] = max(0, (dropTargetCounts[stage] ?? 0) + (isTargeted ? 1 : -1))
    }

    func isDropTarget(_ stage: Stage) -> Bool {
        (dropTargetCounts[stage] ?? 0) > 0
    }

    // MARK: - Resumes

    /// Imports several files at once. Returns the names of files that failed.
    @discardableResult
    func addResumes(_ urls: [URL]) -> [String] {
        var failed: [String] = []
        for url in urls {
            do {
                let imported = try resumeStorage.importFile(at: url)
                // Same content already in the library: don't list it twice.
                if data.resumes.contains(where: { $0.fileName == imported.fileName }) { continue }
                let title = url.deletingPathExtension().lastPathComponent
                data.resumes.append(Resume(title: title, fileName: imported.fileName, originalName: url.lastPathComponent, byteSize: imported.byteSize))
            } catch {
                failed.append(url.lastPathComponent)
            }
        }
        didChange()
        return failed
    }

    func renameResume(_ id: UUID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = data.resumes.firstIndex(where: { $0.id == id }) else { return }
        data.resumes[i].title = trimmed
        didChange()
    }

    /// Removes the resume from the library and from every card that used it.
    func deleteResume(_ id: UUID) {
        guard let resume = data.resumes.first(where: { $0.id == id }) else { return }
        data.resumes.removeAll { $0.id == id }
        for i in data.vacancies.indices where data.vacancies[i].resumeID == id {
            data.vacancies[i].resumeID = nil
        }
        if !data.resumes.contains(where: { $0.fileName == resume.fileName }) {
            resumeStorage.deleteFile(named: resume.fileName)
        }
        didChange()
    }

    func openResume(_ resume: Resume) {
        NSWorkspace.shared.open(resumeURL(resume))
    }

    // MARK: - Saving

    private func didChange() {
        revision += 1
        scheduleSave()
        startClock()
    }

    /// Writes 0.5 s after the last change, off the main thread.
    private func scheduleSave() {
        saveTask?.cancel()
        let snapshot = data
        let persistence = self.persistence
        saveTask = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            do {
                try persistence.save(snapshot)
                persistence.backupIfNeeded()
            } catch {
                NSLog("NotesTask: save failed: \(error)")
            }
        }
    }

    /// Writes immediately. Called when the app quits.
    func flush() {
        saveTask?.cancel()
        do { try persistence.save(data) } catch { NSLog("NotesTask: save failed: \(error)") }
    }

    // MARK: - Clock

    /// Wakes at the next full minute (badges show minutes) or at the next status
    /// change, whichever comes first. No polling beyond that.
    private func startClock() {
        clockTask?.cancel()
        clockTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let current = Date()
                let nextMinute = Calendar.current.dateInterval(of: .minute, for: current)?.end ?? current.addingTimeInterval(60)
                let nextChange = ExpiryRules.nextStatusChange(in: self.data.vacancies, after: current) ?? nextMinute
                let wake = min(nextMinute, nextChange)
                let seconds = max(0.05, wake.timeIntervalSince(current))
                try? await Task.sleep(for: .seconds(seconds))
                if Task.isCancelled { return }
                self.now = Date()
            }
        }
    }

    func refreshNow() {
        now = Date()
        startClock()
    }

    private func observeSystem() {
        let ws = NSWorkspace.shared.notificationCenter
        observers.append(ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refreshNow()
        })
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            self?.flush()
        })
    }
}
