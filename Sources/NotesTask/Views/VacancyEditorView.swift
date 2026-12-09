import SwiftUI
import NotesTaskCore

/// The vacancy card: create, edit or delete.
struct VacancyEditorView: View {
    @State private var draft: Vacancy
    private let isNew: Bool
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @State private var confirmDelete = false

    init(draft: Vacancy, isNew: Bool) {
        _draft = State(initialValue: draft)
        self.isNew = isNew
    }

    private var canSave: Bool {
        !draft.company.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The chosen time is so far in the past that the card would land straight in the archive.
    private var goesStraightToArchive: Bool {
        draft.stage != .offer && ExpiryRules.isArchived(draft, now: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(isNew ? "New vacancy" : "Vacancy")
                .font(.title2.bold())
                .padding([.top, .horizontal], 20)

            Form {
                Section {
                    TextField("Company", text: $draft.company, prompt: Text("Required"))
                    TextField("Role", text: $draft.role, prompt: Text("iOS Developer"))
                    TextField("Link", text: $draft.link, prompt: Text("Job posting link"))
                    TextField("Video call", text: $draft.meetingLink, prompt: Text("Zoom, Google Meet or Teams link"))
                    TextField("Salary", text: $draft.salary, prompt: Text("Salary range"))
                    TextField("Contact", text: $draft.contact, prompt: Text("Recruiter, Telegram"))
                }

                if let holdUntil = draft.holdUntil {
                    Section {
                        LabeledContent("Waiting for reply until") {
                            Text(holdUntil.formatted(date: .abbreviated, time: .shortened))
                        }
                        Text("The card's own timer is paused while it waits. It goes to the archive when the waiting ends, unless you move it to another column.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Stop waiting") { draft = ExpiryRules.removeHold(draft, now: Date()) }
                    }
                }

                Section {
                    if draft.stage == .offer {
                        LabeledContent("Archived on") {
                            Text(offerArchiveDate.formatted(date: .abbreviated, time: .shortened))
                        }
                    } else {
                        DatePicker("Expiry time", selection: $draft.expiresAt, displayedComponents: [.date, .hourAndMinute])
                    }
                    Text("If the card is still in this column 2 hours after this time, it moves to the archive. Cards in Offer stay for 4 days.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if goesStraightToArchive {
                        Label("This time is more than 2 hours ago, so the card will go straight to the archive.", systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(Palette.danger)
                    }
                    Picker("Stage", selection: $draft.stage) {
                        ForEach(Stage.allCases) { Text($0.title).tag($0) }
                    }
                    LabeledContent("Card color") {
                        HStack(spacing: 10) {
                            ForEach(CardColor.allCases) { color in
                                ColorSwatch(color: color, isSelected: draft.color == color) {
                                    draft.color = color
                                }
                            }
                        }
                    }
                }

                Section {
                    HStack {
                        Picker("Resume", selection: $draft.resumeID) {
                            Text("None").tag(UUID?.none)
                            ForEach(store.resumes) { resume in
                                Text(resume.title).tag(UUID?.some(resume.id))
                            }
                        }
                        Button("Open") {
                            if let resume = store.resume(draft.resumeID) { store.openResume(resume) }
                        }
                        .disabled(store.resume(draft.resumeID) == nil)
                    }
                    Button("Manage resumes…") { openWindow(id: "resumes") }
                        .buttonStyle(.link)
                }

                Section("Job description") {
                    TextEditor(text: $draft.jobDescription)
                        .font(.body)
                        .frame(minHeight: 90)
                }
                Section("Context") {
                    TextEditor(text: $draft.context)
                        .font(.body)
                        .frame(minHeight: 70)
                }
            }
            .formStyle(.grouped)

            HStack {
                if !isNew {
                    Button("Delete", role: .destructive) { confirmDelete = true }
                }
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    store.save(draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
            .padding([.bottom, .horizontal], 20)
        }
        .frame(width: 540, height: 800)
        .confirmationDialog("Delete this vacancy?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) {
                store.delete(draft.id)
                dismiss()
            }
        }
    }

    /// An Offer card is archived 4 days after it entered Offer. For a card that is
    /// only now being switched to Offer, that's 4 days from now.
    private var offerArchiveDate: Date {
        if let saved = store.vacancy(draft.id), saved.stage == .offer { return saved.expiresAt }
        return Date().addingTimeInterval(ExpiryRules.offerLifetime)
    }
}

private struct ColorSwatch: View {
    let color: CardColor
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(color.fill)
                .overlay(Circle().strokeBorder(Color.black.opacity(0.15)))
                .frame(width: 22, height: 22)
                .padding(3)
                .overlay(Circle().strokeBorder(isSelected ? Palette.accent : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(color.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(color.title)
    }
}
