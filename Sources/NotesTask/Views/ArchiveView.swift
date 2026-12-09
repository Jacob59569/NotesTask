import SwiftUI
import NotesTaskCore

/// One archived card as a table row.
private struct ArchiveRow: Identifiable {
    let id: UUID
    let company: String
    let role: String
    let stage: Stage
    let expiredAt: Date
    let archivedOn: Date
    let color: CardColor
    let reason: String

    var stageIndex: Int { stage.index }
}

struct ArchiveView: View {
    @Environment(AppStore.self) private var store
    @State private var query = ""
    @State private var selection = Set<UUID>()
    @State private var sortOrder = [KeyPathComparator(\ArchiveRow.archivedOn, order: .reverse)]
    @State private var confirmDelete: Set<UUID> = []

    init() {}

    var body: some View {
        let rows = store.archived(query: query)
            .map { v in
                ArchiveRow(id: v.id, company: v.company, role: v.role, stage: v.stage,
                           expiredAt: v.expiresAt, archivedOn: ExpiryRules.archiveDate(for: v), color: v.color,
                           reason: ExpiryRules.archiveReason(for: v).rawValue)
            }
            .sorted(using: sortOrder)

        VStack(alignment: .leading, spacing: 0) {
            Text("Cards land here if they weren't moved forward within 2 hours after their expiry time, offers after 4 days, cards that got no reply in time, and cards you archived by hand. You can restore a card to the board with a new time.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)

            if rows.isEmpty {
                ContentUnavailableView(query.isEmpty ? "The archive is empty" : "Nothing found", systemImage: "archivebox")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(rows, selection: $selection, sortOrder: $sortOrder) {
                    TableColumn("Company", value: \.company) { row in
                        HStack(spacing: 8) {
                            Circle().fill(row.color.dot).frame(width: 10, height: 10)
                            Text(row.company.isEmpty ? "Untitled" : row.company).fontWeight(.semibold)
                        }
                    }
                    TableColumn("Role", value: \.role)
                    TableColumn("Stuck at", value: \.stageIndex) { row in
                        Text(row.stage.title)
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 6).fill(row.stage.tint))
                            .foregroundStyle(row.stage.textColor)
                    }
                    .width(110)
                    TableColumn("Reason", value: \.reason)
                        .width(120)
                    TableColumn("Expiry time", value: \.expiredAt) { row in
                        Text(row.expiredAt.formatted(date: .abbreviated, time: .shortened))
                    }
                    TableColumn("Archived on", value: \.archivedOn) { row in
                        Text(row.archivedOn.formatted(date: .abbreviated, time: .shortened))
                            .foregroundStyle(.secondary)
                    }
                    TableColumn("") { row in
                        Button("Restore to board") { store.requestRestore(row.id) }
                    }
                    .width(140)
                }
                .contextMenu(forSelectionType: UUID.self) { ids in
                    if ids.count == 1, let id = ids.first {
                        Button("Restore to Board…") { store.requestRestore(id) }
                        Button("Edit…") { store.edit(id, in: .archive) }
                        Divider()
                    }
                    Button("Delete Permanently…", role: .destructive) { confirmDelete = ids }
                } primaryAction: { ids in
                    if let id = ids.first { store.edit(id, in: .archive) }
                }
            }
        }
        .frame(minWidth: 820, minHeight: 400)
        .navigationTitle("Archive")
        .searchable(text: $query, placement: .toolbar, prompt: "Search archive")
        .sheet(item: store.moveBinding(for: .archive)) { request in
            MoveDialogView(request: request)
        }
        .sheet(item: store.editBinding(for: .archive)) { request in
            VacancyEditorView(draft: request.vacancy, isNew: request.isNew)
        }
        .confirmationDialog(
            confirmDelete.count == 1 ? "Delete this card for good?" : "Delete \(confirmDelete.count) cards for good?",
            isPresented: Binding(get: { !confirmDelete.isEmpty }, set: { if !$0 { confirmDelete = [] } })
        ) {
            Button("Delete", role: .destructive) {
                for id in confirmDelete { store.delete(id) }
                confirmDelete = []
            }
        }
    }
}
