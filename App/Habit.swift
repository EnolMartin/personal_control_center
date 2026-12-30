import Foundation
import SwiftData

@Model
final class Habit {
    var name: String
    var createdAt = Date.now
    var days: [Int] = []

    init(name: String) { self.name = name }

    static func key(_ date: Date) -> Int {
        let calendar = Calendar.current
        return calendar.component(.year, from: date) * 10000
            + calendar.component(.month, from: date) * 100
            + calendar.component(.day, from: date)
    }
}
