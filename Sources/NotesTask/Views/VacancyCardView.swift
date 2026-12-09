import SwiftUI
import NotesTaskCore

/// A card on the board: double-click to edit, drag to move, right-click for more.
struct VacancyCardView: View {
    let vacancy: Vacancy
    @Environment(AppStore.self) private var store
    @Environment(\.openURL) private var openURL
    @State private var confirmDelete = false

    init(vacancy: Vacancy) {
        self.vacancy = vacancy
    }

    /// Scale of the card under the cursor while dragging: 40% smaller than on the board.
    private static let dragScale: CGFloat = 0.6

    @State private var size: CGSize = CGSize(width: 260, height: 100)

    var body: some View {
        let status = ExpiryRules.status(of: vacancy, now: store.now)
        let badge = DurationText.badge(for: status, expiresAt: vacancy.expiresAt, now: store.now)
        let resumeTitle = store.resume(vacancy.resumeID)?.title

        CardFace(vacancy: vacancy, status: status, badge: badge, resumeTitle: resumeTitle)
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { size = proxy.size }
                        .onChange(of: proxy.size) { _, new in size = new }
                }
            )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { store.edit(vacancy.id) }
        .draggable(vacancy.id.uuidString) {
            // The same card, 40% smaller.
            CardFace(vacancy: vacancy, status: status, badge: badge, resumeTitle: resumeTitle)
                .frame(width: size.width, height: size.height)
                .scaleEffect(Self.dragScale)
                .frame(width: size.width * Self.dragScale, height: size.height * Self.dragScale)
        }
        .contextMenu {
            Button("Edit…") { store.edit(vacancy.id) }
            if let url = vacancy.url {
                Button("Open Job Posting") { openURL(url) }
            }
            if let resume = store.resume(vacancy.resumeID) {
                Button("Open Resume") { store.openResume(resume) }
            }
            if let meeting = vacancy.meetingURL {
                Button("Join Video Call") { openURL(meeting) }
            }
            Divider()
            Menu("Move To") {
                ForEach(Stage.allCases) { stage in
                    Button(stage.title) { store.requestMove(vacancy.id, to: stage) }
                        .disabled(stage == vacancy.stage)
                }
            }
            if vacancy.holdUntil != nil {
                Button("Remove Hold") { store.removeHold(vacancy.id) }
            } else {
                Menu("Put on Hold") {
                    ForEach(ExpiryRules.holdOptions, id: \.self) { days in
                        Button("\(days) days") { store.hold(vacancy.id, days: days) }
                    }
                }
            }
            Button("Archive") { store.archiveNow(vacancy.id) }
            Divider()
            Button("Delete…", role: .destructive) { confirmDelete = true }
        }
        .confirmationDialog("Delete \(vacancy.company.isEmpty ? "this vacancy" : vacancy.company)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { store.delete(vacancy.id) }
        }
    }
}

/// How a card looks: used on the board and as the drag preview.
/// Pastel cards always render in light mode so text stays readable.
struct CardFace: View {
    let vacancy: Vacancy
    let status: ExpiryRules.Status
    let badge: String
    let resumeTitle: String?

    var body: some View {
        let isExpired: Bool = { if case .expired = status { return true }; return false }()
        let isOnHold: Bool = { if case .onHold = status { return true }; return false }()

        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(isOnHold ? Palette.holdDot : vacancy.color.dot).frame(width: 8, height: 8)
                Text(vacancy.company.isEmpty ? "Untitled" : vacancy.company)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isOnHold ? Color.secondary : Color.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let meeting = vacancy.meetingURL {
                    Link(destination: meeting) {
                        Image(systemName: "video.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Palette.accent)
                    }
                    .help("Join video call")
                    .accessibilityLabel("Join video call")
                }
            }
            if !vacancy.role.isEmpty {
                Text(vacancy.role)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            StatusBadge(status: status, text: badge)
            HStack(spacing: 6) {
                if let resumeTitle {
                    Label(resumeTitle, systemImage: "doc")
                        .labelStyle(.titleAndIcon)
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 5).fill(.white.opacity(0.7)))
                        .help(resumeTitle)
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
        .background(RoundedRectangle(cornerRadius: 8).fill(isOnHold ? Palette.holdFill : vacancy.color.fill))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isExpired ? Palette.danger : Color.black.opacity(0.08), lineWidth: isExpired ? 2 : 1)
        )
        .shadow(color: .black.opacity(0.06), radius: 1, y: 1)
        .environment(\.colorScheme, .light)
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
            case .onHold: return (Palette.holdBadge, Color(hex: 0x3A3A3C))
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
