import Foundation
import SwiftData

@Model
final class Tag {
    var id: UUID
    var name: String
    var colorHex: String

    @Relationship(deleteRule: .nullify, inverse: \StudySet.tags)
    var sets: [StudySet]

    init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "#10B981"
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.sets = []
    }
}
