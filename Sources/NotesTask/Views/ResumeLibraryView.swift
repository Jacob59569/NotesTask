import SwiftUI
import UniformTypeIdentifiers
import NotesTaskCore

/// The shared resume library: add several files at once, rename, open, delete.
struct ResumeLibraryView: View {
    @Environment(AppStore.self) private var store
    @State private var importing = false
    @State private var dropTargeted = false
    @State private var failed: [String] = []
    @State private var renaming: Resume?
    @State private var newTitle = ""
    @State private var deleting: Resume?

    init() {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("My resumes").font(.title2.bold())
                Spacer()
                Button { importing = true } label: {
                    Label("Add files…", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            if !store.resumes.isEmpty {
                VStack(spacing: 0) {
                    ForEach(store.resumes) { resume in
                        row(resume)
                        if resume.id != store.resumes.last?.id { Divider() }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
            }

            dropZone

            Text("Double-click a resume to rename it. Files are copied into the app.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(minWidth: 560, minHeight: 420)
        .navigationTitle("My resumes")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { failed = store.addResumes(urls) }
        }
        .alert("Some files were not added", isPresented: Binding(get: { !failed.isEmpty }, set: { if !$0 { failed = [] } })) {
            Button("OK") { failed = [] }
        } message: {
            Text(failed.joined(separator: "\n") + "\n\nPages documents saved as a package can't be read. Export them to PDF first.")
        }
        .alert("Rename resume", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $newTitle)
            Button("Rename") {
                if let r = renaming { store.renameResume(r.id, to: newTitle) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog(
            "Delete \(deleting?.title ?? "resume")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
        ) {
            Button("Delete", role: .destructive) {
                if let r = deleting { store.deleteResume(r.id) }
                deleting = nil
            }
        } message: {
            if let r = deleting {
                let used = store.usageCount(of: r.id)
                Text(used == 0 ? "No cards use it." : "It's used in \(used) \(used == 1 ? "card" : "cards"). They will have no resume.")
            }
        }
    }

    private func row(_ resume: Resume) -> some View {
        let used = store.usageCount(of: resume.id)
        return HStack(spacing: 12) {
            Image(systemName: "doc.text")
                .font(.system(size: 20))
                .foregroundStyle(Palette.danger)
            VStack(alignment: .leading, spacing: 2) {
                Text(resume.title).fontWeight(.semibold)
                Text("\(resume.originalName) · \(ByteCountFormatter.string(fromByteCount: resume.byteSize, countStyle: .file))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(used == 0 ? "not used" : "in \(used) \(used == 1 ? "card" : "cards")")
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.primary.opacity(0.07)))
            Button("Open") { store.openResume(resume) }
            Button { deleting = resume } label: { Image(systemName: "trash") }
                .foregroundStyle(Palette.danger)
                .help("Delete resume")
                .accessibilityLabel("Delete resume")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            newTitle = resume.title
            renaming = resume
        }
    }

    private var dropZone: some View {
        VStack(spacing: 6) {
            Image(systemName: "square.and.arrow.up").font(.system(size: 24))
            Text("Drop several files here at once: PDF, DOCX, Pages")
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minHeight: 100)
        .background(RoundedRectangle(cornerRadius: 10).fill(dropTargeted ? Palette.accent.opacity(0.08) : .clear))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(dropTargeted ? Palette.accent : Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        )
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            failed = store.addResumes(files)
            return true
        } isTargeted: { dropTargeted = $0 }
    }
}
