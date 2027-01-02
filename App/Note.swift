import Foundation
import SwiftData

@Model
final class Note {
    var title = ""
    var text = ""
    var updatedAt = Date.now
    var project: Project?

    init() {}
}
