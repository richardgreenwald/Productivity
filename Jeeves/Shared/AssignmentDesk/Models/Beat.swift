import Foundation

/// A thematic beat the writer covers. Drives the agent's research scope.
struct Beat: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String
    var isEnabled: Bool
    var sortOrder: Int

    init(id: UUID = UUID(), name: String, isEnabled: Bool = true, sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.isEnabled = isEnabled
        self.sortOrder = sortOrder
    }

    static let defaults: [Beat] = [
        Beat(name: "American culture", sortOrder: 0),
        Beat(name: "American politics", sortOrder: 1),
        Beat(name: "Intellectual trends", sortOrder: 2),
        Beat(name: "American Catholicism", sortOrder: 3),
        Beat(name: "Higher education", sortOrder: 4)
    ]
}

/// An outlet the writer has a relationship with. The agent uses these to match stories to pubs.
struct TargetPublication: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String
    var relationship: Relationship
    var editorContact: String?
    var sortOrder: Int

    enum Relationship: String, Codable, CaseIterable {
        case columnist
        case regularContributor
        case occasional
        case aspirational

        var label: String {
            switch self {
            case .columnist: return "Columnist"
            case .regularContributor: return "Regular contributor"
            case .occasional: return "Occasional contributor"
            case .aspirational: return "Aspirational"
            }
        }
    }

    init(
        id: UUID = UUID(),
        name: String,
        relationship: Relationship,
        editorContact: String? = nil,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.relationship = relationship
        self.editorContact = editorContact
        self.sortOrder = sortOrder
    }

    static let defaults: [TargetPublication] = [
        TargetPublication(name: "UnHerd", relationship: .columnist, sortOrder: 0),
        TargetPublication(name: "The Baffler", relationship: .columnist, sortOrder: 1),
        TargetPublication(name: "The Daily Beast", relationship: .columnist, sortOrder: 2),
        TargetPublication(name: "America", relationship: .regularContributor, sortOrder: 3),
        TargetPublication(name: "Commonweal", relationship: .regularContributor, sortOrder: 4),
        TargetPublication(name: "The Hedgehog Review", relationship: .regularContributor, sortOrder: 5),
        TargetPublication(name: "The New Atlantis", relationship: .regularContributor, sortOrder: 6)
    ]
}
