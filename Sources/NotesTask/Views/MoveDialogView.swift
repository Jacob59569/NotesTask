import SwiftUI
import NotesTaskCore

/// Asks for a new expiry time when a card moves to another column or comes back
/// from the archive. Moving to Offer needs no time: it lasts 4 days.
struct MoveDialogView: View {
    private let request: MoveRequest
    @State private var expiry: Date
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    init(request: MoveRequest) {
        self.request = request
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        _expiry = State(initialValue: cal.dateInterval(of: .hour, for: tomorrow)?.end ?? tomorrow)
    }

    private var toOffer: Bool { request.target == .offer }

    var body: some View {
        let vacancy = store.vacancy(request.vacancyID)
        VStack(alignment: .leading, spacing: 14) {
            if let vacancy {
                Text([vacancy.company, vacancy.role].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            Text(request.isRestore ? "Restore to \(request.target.title)" : "Move to \(request.target.title)")
                .font(.title2.bold())

            if toOffer {
                Text("No time to pick. The card stays in Offer for 4 days, then moves to the archive.")
                    .fixedSize(horizontal: false, vertical: true)
                Label("Archived on \(Date().addingTimeInterval(ExpiryRules.offerLifetime).formatted(date: .complete, time: .shortened))", systemImage: "timer")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Stage.offer.textColor)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Stage.offer.tint))
            } else {
                Text("Set a new expiry time. 2 hours after it, the card moves to the archive unless you move it forward.")
                    .fixedSize(horizontal: false, vertical: true)
                DatePicker("Expiry time", selection: $expiry, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                HStack(spacing: 6) {
                    quick("Tomorrow", days: 1)
                    quick("In 2 days", days: 2)
                    quick("In a week", days: 7)
                }
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(request.isRestore ? "Restore" : "Move") {
                    store.move(request.vacancyID, to: request.target, newExpiry: toOffer ? nil : expiry)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(vacancy == nil || (!toOffer && expiry <= Date()))
            }
        }
        .padding(22)
        .frame(width: 440, height: toOffer ? 260 : 300)
    }

    /// Keeps the chosen time of day, changes the date.
    private func quick(_ title: String, days: Int) -> some View {
        Button(title) {
            let cal = Calendar.current
            let time = cal.dateComponents([.hour, .minute], from: expiry)
            let day = cal.date(byAdding: .day, value: days, to: Date()) ?? Date()
            expiry = cal.date(bySettingHour: time.hour ?? 10, minute: time.minute ?? 0, second: 0, of: day) ?? day
        }
        .controlSize(.small)
    }
}
