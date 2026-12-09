import SwiftUI
import NotesTaskCore

/// A card on the board. Pastel cards always render in light mode so text stays readable.
struct VacancyCardView: View {
    let vacancy: Vacancy
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var confirmDelete = false

    init(vacancy: Vacancy) {
        self.vacancy = vacancy
    }

    var body: some View {
        let status = ExpiryRules.status(of: vacancy, now: store.now)
        let isExpired: Bool = { if case .expired = status { return true }; return false }()

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(vacancy.color.dot).frame(width: 8, height: 8)
                Text(vacancy.company.isEmpty ? "Untitled" : vacancy.company)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
            }
            if !vacancy.role.isEmpty {
                Text(vacancy.role)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            StatusBadge(status: status, text: DurationText.badge(for: status, expiresAt: vacancy.expiresAt, now: store.now))
            HStack(spacing: 6) {
                if let resume = store.resume(vacancy.resumeID) {
                    Label(resume.title, systemImage: "doc")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.7)))
                        .help(resume.title)
                }
                Spacer(minLength: 0)
                if !vacancy.salary.isEmpty {
                    Text(vacancy.salary)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(vacancy.color.fill))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isExpired ? Palette.danger : Color.black.opacity(0.08), lineWidth: isExpired ? 2 : 1)
        )
        .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
        .environment(\.colorScheme, .light)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { store.edit(vacancy.id) }
        .draggable(vacancy.id.uuidString) {
            Text(vacancy.company.isEmpty ? "Vacancy" : vacancy.company)
                .font(.headline)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(vacancy.color.fill))
        }
        .contextMenu {
            Button("Edit…") { store.edit(vacancy.id) }
            if let url = vacancy.url {
                Button("Open Job Posting") { openURL(url) }
            }
            if let resume = store.resume(vacancy.resumeID) {
                Button("Open Resume") { store.openResume(resume) }
            }
            Menu("Move To") {
                ForEach(Stage.allCases) { stage in
                    Button(stage.title) { store.requestMove(vacancy.id, to: stage) }
                        .disabled(stage == vacancy.stage)
                }
            }
            Divider()
            Button("Delete…", role: .destructive) { confirmDelete = true }
        }
        .confirmationDialog("Delete \(vacancy.company.isEmpty ? "this vacancy" : vacancy.company)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { store.delete(vacancy.id) }
        }
    }
}

/// "Expires in…", "Expired · archived in…", "Day 2 in Offer…".
struct StatusBadge: View {
    let status: ExpiryRules.Status
    let text: String

    var body: some View {
        let colors: (bg: Color, fg: Color) = {
            switch status {
            case .expired, .archived: return (Palette.danger, .white)
            case .soon: return (Palette.warningBg, Palette.warningFg)
            case .offer(_, let left) where left < 24 * 60 * 60: return (Palette.warningBg, Palette.warningFg)
            default: return (Color.white.opacity(0.75), Color(hex: 0x3A3A3C))
            }
        }()
        Label(text, systemImage: "timer")
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(2)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 6).fill(colors.bg))
            .foregroundStyle(colors.fg)
    }
}
