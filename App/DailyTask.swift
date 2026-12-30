import Foundation
import SwiftData

@Model
final class DailyTask {
    var title: String
    var scheduledAt: Date
    var isDone = false
    var completedAt: Date?

    init(title: String, scheduledAt: Date) {
        self.title = title
        self.scheduledAt = scheduledAt
    }
}
