import Foundation

/// Board columns, in order. Raw values are stored on disk: never rename them.
public enum Stage: String, Codable, CaseIterable, Identifiable, Sendable {
    case screening
    case techInterview
    case liveCoding
    case offer

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .screening: return "Screening"
        case .techInterview: return "Tech interview"
        case .liveCoding: return "Live coding"
        case .offer: return "Offer"
        }
    }

    /// Column index, 0...3.
    public var index: Int { Stage.allCases.firstIndex(of: self)! }
}

/// Card colors the user can pick. The palette itself lives in the UI layer.
public enum CardColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case white, blue, yellow, pink, green, lilac

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .white: return "White"
        case .blue: return "Blue"
        case .yellow: return "Yellow"
        case .pink: return "Pink"
        case .green: return "Green"
        case .lilac: return "Lilac"
        }
    }
}

/// One vacancy card.
///
/// `expiresAt` is the card's expiry time. For regular stages the card is archived
/// 2 hours after it; for Offer, `expiresAt` is set to the moment the card entered
/// Offer plus 4 days and the card is archived right at it (see `ExpiryRules`).
public struct Vacancy: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var company: String
    public var role: String
    public var link: String
    /// Zoom / Google Meet / Teams link for the next call.
    public var meetingLink: String
    public var salary: String
    public var contact: String
    public var jobDescription: String
    public var context: String
    public var color: CardColor
    public var stage: Stage
    public var expiresAt: Date
    public var stageEnteredAt: Date
    public var resumeID: UUID?
    public var createdAt: Date
    /// "On hold" until this moment: the card turns gray and goes to the archive when
    /// the hold ends. Moving the card to another column clears it.
    public var holdUntil: Date?
    /// When the waiting started. The card's own timer is frozen from this moment and
    /// resumes with the same time left if the waiting is stopped.
    public var holdStartedAt: Date?
    /// Set when the user archives the card by hand.
    public var archivedManuallyAt: Date?

    public init(
        id: UUID = UUID(),
        company: String = "",
        role: String = "",
        link: String = "",
        meetingLink: String = "",
        salary: String = "",
        contact: String = "",
        jobDescription: String = "",
        context: String = "",
        color: CardColor = .white,
        stage: Stage = .screening,
        expiresAt: Date,
        stageEnteredAt: Date = Date(),
        resumeID: UUID? = nil,
        createdAt: Date = Date(),
        holdUntil: Date? = nil,
        holdStartedAt: Date? = nil,
        archivedManuallyAt: Date? = nil
    ) {
        self.id = id
        self.company = company
        self.role = role
        self.link = link
        self.meetingLink = meetingLink
        self.salary = salary
        self.contact = contact
        self.jobDescription = jobDescription
        self.context = context
        self.color = color
        self.stage = stage
        self.expiresAt = expiresAt
        self.stageEnteredAt = stageEnteredAt
        self.resumeID = resumeID
        self.createdAt = createdAt
        self.holdUntil = holdUntil
        self.holdStartedAt = holdStartedAt
        self.archivedManuallyAt = archivedManuallyAt
    }

    /// The link as a URL, adding https:// when the user pasted it without a scheme.
    public var url: URL? { Self.webURL(link) }

    /// The video call link as a URL.
    public var meetingURL: URL? { Self.webURL(meetingLink) }

    static func webURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return URL(string: trimmed.contains("://") ? trimmed : "https://" + trimmed)
    }

    /// Case-insensitive search across the card's text fields.
    public func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return true }
        return [company, role, contact, salary, jobDescription, context]
            .contains { $0.localizedCaseInsensitiveContains(q) }
    }
}

/// A resume file in the shared library. The file itself is stored by the app
/// under `resumes/<fileName>`, where the name is a hash of its content.
public struct Resume: Identifiable, Hashable, Codable, Sendable {
    public var id: UUID
    public var title: String
    public var fileName: String
    public var originalName: String
    public var byteSize: Int64
    public var addedAt: Date

    public init(id: UUID = UUID(), title: String, fileName: String, originalName: String, byteSize: Int64, addedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.fileName = fileName
        self.originalName = originalName
        self.byteSize = byteSize
        self.addedAt = addedAt
    }
}

/// Everything the app stores, written as one JSON file.
public struct LibraryData: Codable, Sendable, Equatable {
    public var version: Int
    public var vacancies: [Vacancy]
    public var resumes: [Resume]

    public init(version: Int = 1, vacancies: [Vacancy] = [], resumes: [Resume] = []) {
        self.version = version
        self.vacancies = vacancies
        self.resumes = resumes
    }
}

// Tolerant decoding: a file written by an older version (missing fields) still loads.
extension Vacancy: Codable {
    enum CodingKeys: String, CodingKey {
        case id, company, role, link, meetingLink, salary, contact, jobDescription, context, color
        case stage, expiresAt, stageEnteredAt, resumeID, createdAt, holdUntil, holdStartedAt, archivedManuallyAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let created = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.init(
            id: try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID(),
            company: try c.decodeIfPresent(String.self, forKey: .company) ?? "",
            role: try c.decodeIfPresent(String.self, forKey: .role) ?? "",
            link: try c.decodeIfPresent(String.self, forKey: .link) ?? "",
            meetingLink: try c.decodeIfPresent(String.self, forKey: .meetingLink) ?? "",
            salary: try c.decodeIfPresent(String.self, forKey: .salary) ?? "",
            contact: try c.decodeIfPresent(String.self, forKey: .contact) ?? "",
            jobDescription: try c.decodeIfPresent(String.self, forKey: .jobDescription) ?? "",
            context: try c.decodeIfPresent(String.self, forKey: .context) ?? "",
            color: try c.decodeIfPresent(CardColor.self, forKey: .color) ?? .white,
            stage: try c.decodeIfPresent(Stage.self, forKey: .stage) ?? .screening,
            expiresAt: try c.decodeIfPresent(Date.self, forKey: .expiresAt) ?? created,
            stageEnteredAt: try c.decodeIfPresent(Date.self, forKey: .stageEnteredAt) ?? created,
            resumeID: try c.decodeIfPresent(UUID.self, forKey: .resumeID),
            createdAt: created,
            holdUntil: try c.decodeIfPresent(Date.self, forKey: .holdUntil),
            holdStartedAt: try c.decodeIfPresent(Date.self, forKey: .holdStartedAt),
            archivedManuallyAt: try c.decodeIfPresent(Date.self, forKey: .archivedManuallyAt)
        )
    }
}
