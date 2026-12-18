import Foundation

/// Compile with FList/L10n.swift and FList/Models/ShortageItem.swift.
@main
struct StockHistoryTests {
    static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18))!
        let cutoff = ShortageItem.stockExpirationCutoff(now: now, calendar: calendar)
        precondition(cutoff == calendar.date(from: DateComponents(year: 2026, month: 6, day: 18)))
        let older = cutoff.addingTimeInterval(-1)

        func item(_ name: String, status: ItemStatus = .restocked, restockedAt: Date? = nil) -> ShortageItem {
            ShortageItem(name: name, status: status, addedByName: "Alex", addedByRecordName: "alex",
                         createdAt: older, restockedAt: restockedAt)
        }

        var frequent = item("Milk", restockedAt: cutoff)
        frequent.markNeeded(addedByName: "Alex", addedByRecordName: "alex")
        frequent.markNeeded(addedByName: "Alex", addedByRecordName: "alex")
        precondition(frequent.timesNeeded == 2)
        frequent.status = .restocked
        frequent.restockedAt = cutoff
        let recent = item("Eggs", restockedAt: now)
        let boundary = item("Rice", restockedAt: cutoff)
        let expired = item("Flour", restockedAt: older)
        let legacy = item("Pasta")
        let needed = item("Bread", status: .needed)
        precondition(expired.isExpiredFromStock(at: cutoff) && legacy.isExpiredFromStock(at: cutoff))
        precondition(!needed.isExpiredFromStock(at: cutoff) && !boundary.isExpiredFromStock(at: cutoff))
        let ranked = ShortageItem.rankedRestockedItems(
            in: [legacy, boundary, needed, expired, recent, frequent], cutoff: cutoff
        )
        precondition(ranked.map(\.name) == ["Milk", "Eggs", "Rice"])

        let data = try JSONEncoder().encode(frequent)
        let saved = try JSONDecoder().decode(ShortageItem.self, from: data)
        precondition(saved == frequent)
        var oldSnapshot = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        oldSnapshot.removeValue(forKey: "timesNeeded")
        let oldData = try JSONSerialization.data(withJSONObject: oldSnapshot)
        let decodedLegacy = try JSONDecoder().decode(ShortageItem.self, from: oldData)
        precondition(decodedLegacy.timesNeeded == 1)
        print("Passed stock demand, expiration, and snapshot compatibility checks")
    }
}
