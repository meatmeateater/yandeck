import Foundation
import SwiftData

@Model
final class Folder {
    var id: UUID
    var name: String
    var colorHex: String
    var iconName: String
    var createdAt: Date

    @Relationship(deleteRule: .nullify, inverse: \StudySet.folder)
    var sets: [StudySet]

    init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "#4463F2",
        iconName: String = "folder.fill",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.iconName = iconName
        self.createdAt = createdAt
        self.sets = []
    }
}
