import Foundation

enum ItemStatus: String, Codable, CaseIterable, Identifiable {
    case needed
    case restocked

    var id: String { rawValue }

    var title: String {
        switch self {
        case .needed: L10n.string( "Needed")
        case .restocked: L10n.string( "Back in stock")
        }
    }
}

struct ShortageItem: Identifiable, Hashable, Codable {
    var id: UUID
    var name: String
    var quantity: Int
    var note: String
    var restockNote: String
    var restockedByName: String
    var restockedByRecordName: String
    var status: ItemStatus
    var addedByName: String
    var addedByRecordName: String
    var createdAt: Date
    var restockedAt: Date?
    var photoData: Data?
    var storeIDs: [UUID]
    var notificationEventID: UUID?
    var timesNeeded = 1

    init(
        id: UUID = UUID(),
        name: String,
        quantity: Int = 1,
        note: String = "",
        restockNote: String = "",
        restockedByName: String = "",
        restockedByRecordName: String = "",
        status: ItemStatus = .needed,
        addedByName: String,
        addedByRecordName: String,
        createdAt: Date = .now,
        restockedAt: Date? = nil,
        photoData: Data? = nil,
        storeIDs: [UUID] = [],
        notificationEventID: UUID? = nil
    ) {
        self.id = id
        self.name = name
        self.quantity = max(1, quantity)
        self.note = note
        self.restockNote = restockNote
        self.restockedByName = restockedByName
        self.restockedByRecordName = restockedByRecordName
        self.status = status
        self.addedByName = addedByName
        self.addedByRecordName = addedByRecordName
        self.createdAt = createdAt
        self.restockedAt = restockedAt
        self.photoData = photoData
        var seen = Set<UUID>()
        self.storeIDs = storeIDs.filter { seen.insert($0).inserted }
        self.notificationEventID = notificationEventID
    }

    enum CodingKeys: String, CodingKey {
        case id, name, quantity, note, restockNote, restockedByName, restockedByRecordName
        case status, addedByName, addedByRecordName, createdAt, restockedAt, photoData, storeIDs
        case notificationEventID, timesNeeded
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        quantity = try container.decode(Int.self, forKey: .quantity)
        status = try container.decode(ItemStatus.self, forKey: .status)
        addedByName = try container.decode(String.self, forKey: .addedByName)
        addedByRecordName = try container.decode(String.self, forKey: .addedByRecordName)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        restockedAt = try container.decodeIfPresent(Date.self, forKey: .restockedAt)
        photoData = try container.decodeIfPresent(Data.self, forKey: .photoData)

        let parsed = ItemNoteCodec.decode(try container.decode(String.self, forKey: .note))
        let savedRestock = try container.decodeIfPresent(String.self, forKey: .restockNote) ?? ""
        let savedBy = try container.decodeIfPresent(String.self, forKey: .restockedByName) ?? ""
        let savedByID = try container.decodeIfPresent(String.self, forKey: .restockedByRecordName) ?? ""
        note = parsed.itemNote
        restockNote = savedRestock.isEmpty ? parsed.restockNote : savedRestock
        restockedByName = savedBy.isEmpty ? parsed.restockedByName : savedBy
        restockedByRecordName = savedByID.isEmpty ? parsed.restockedByRecordName : savedByID
        let savedStores = try container.decodeIfPresent([UUID].self, forKey: .storeIDs) ?? []
        storeIDs = savedStores.isEmpty ? parsed.storeIDs : savedStores
        notificationEventID = try container.decodeIfPresent(UUID.self, forKey: .notificationEventID)
            ?? parsed.notificationEventID
        timesNeeded = max(1, try container.decodeIfPresent(Int.self, forKey: .timesNeeded) ?? 1)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(quantity, forKey: .quantity)
        try container.encode(note, forKey: .note)
        try container.encode(restockNote, forKey: .restockNote)
        try container.encode(restockedByName, forKey: .restockedByName)
        try container.encode(restockedByRecordName, forKey: .restockedByRecordName)
        try container.encode(status, forKey: .status)
        try container.encode(addedByName, forKey: .addedByName)
        try container.encode(addedByRecordName, forKey: .addedByRecordName)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(restockedAt, forKey: .restockedAt)
        try container.encodeIfPresent(photoData, forKey: .photoData)
        try container.encode(storeIDs, forKey: .storeIDs)
        try container.encodeIfPresent(notificationEventID, forKey: .notificationEventID)
        try container.encode(timesNeeded, forKey: .timesNeeded)
    }

    mutating func markNeeded(addedByName: String, addedByRecordName: String) {
        if status == .restocked {
            if timesNeeded < Int.max { timesNeeded += 1 }
            self.addedByName = addedByName
            self.addedByRecordName = addedByRecordName
        }
        status = .needed
        restockedAt = nil
        restockNote = ""
        restockedByName = ""
        restockedByRecordName = ""
    }

    var lastStockActivity: Date { restockedAt ?? createdAt }

    func isExpiredFromStock(at cutoff: Date) -> Bool {
        status == .restocked && lastStockActivity < cutoff
    }

    static func stockExpirationCutoff(now: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .month, value: -6, to: now) ?? .distantPast
    }

    static func rankedRestockedItems(in items: [ShortageItem], cutoff: Date) -> [ShortageItem] {
        items.filter { $0.status == .restocked && !$0.isExpiredFromStock(at: cutoff) }
            .sorted { lhs, rhs in
                if lhs.timesNeeded != rhs.timesNeeded { return lhs.timesNeeded > rhs.timesNeeded }
                if lhs.lastStockActivity != rhs.lastStockActivity { return lhs.lastStockActivity > rhs.lastStockActivity }
                return lhs.id.uuidString < rhs.id.uuidString
            }
    }

    var restockFeedbackLine: String {
        restockFeedbackLine(restockerName: restockedByName)
    }

    func restockFeedbackLine(restockerName: String) -> String {
        let trimmed = restockNote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let by = restockerName.trimmingCharacters(in: .whitespacesAndNewlines)
        if by.isEmpty { return trimmed }
        return "\(by): \(trimmed)"
    }

    func matches(_ query: String, addedBy: String, restockFeedback: String, storeLine: String = "") -> Bool {
        let needle = query.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
        guard !needle.isEmpty else { return true }
        func hit(_ value: String) -> Bool {
            value.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
                .contains(needle)
        }
        return hit(name) || hit(note) || hit(restockNote) || hit(addedBy) || hit(restockFeedback) || hit(storeLine)
    }

    static func nameKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    static func namesMatch(_ a: String, _ b: String) -> Bool {
        let left = nameKey(a)
        return !left.isEmpty && left == nameKey(b)
    }

    /// Local autocomplete only: no records are changed until the user taps Add.
    static func restockedSuggestions(
        in items: [ShortageItem],
        matching query: String,
        preferredAuthorIDs: Set<String>,
        limit: Int = 5
    ) -> [ShortageItem] {
        func searchKey(_ value: String) -> String {
            // Foundation's diacritic folding does not strip Hebrew niqqud.
            // Normalize only for suggestions; preserve the saved name and merge rules.
            let scalars = nameKey(value).unicodeScalars.filter { !CharacterSet.nonBaseCharacters.contains($0) }
            return String(String.UnicodeScalarView(scalars))
        }
        let needle = searchKey(query)
        guard !needle.isEmpty, limit > 0 else { return [] }
        let neededNames = Set(items.filter { $0.status == .needed }.map { searchKey($0.name) })
        let candidates = items.compactMap { item -> (item: ShortageItem, key: String, mine: Bool, rank: Int)? in
            guard item.status == .restocked else { return nil }
            let key = searchKey(item.name)
            guard !key.isEmpty, key.contains(needle), !neededNames.contains(key) else { return nil }
            let mine = !item.addedByRecordName.isEmpty && preferredAuthorIDs.contains(item.addedByRecordName)
            let rank = key == needle ? 0 : key.hasPrefix(needle) ? 1 : 2
            return (item, key, mine, rank)
        }
        let sorted = candidates.sorted { lhs, rhs in
            if lhs.mine != rhs.mine { return lhs.mine }
            if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
            let leftDate = lhs.item.restockedAt ?? lhs.item.createdAt
            let rightDate = rhs.item.restockedAt ?? rhs.item.createdAt
            if leftDate != rightDate { return leftDate > rightDate }
            let nameOrder = lhs.key.localizedStandardCompare(rhs.key)
            if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
            return lhs.item.id.uuidString < rhs.item.id.uuidString
        }
        var seen = Set<String>()
        var suggestions: [ShortageItem] = []
        for candidate in sorted where seen.insert(candidate.key).inserted {
            suggestions.append(candidate.item)
            if suggestions.count == limit { break }
        }
        return suggestions
    }
}

enum ItemNoteCodec {
    /// 1.4 already splits the grocery note from restock JSON at this marker and
    /// ignores unknown JSON keys, so store IDs can live here without showing up
    /// as item text on older phones.
    static let marker = "\u{1E}RESTOCK\u{1E}"

    struct Payload: Equatable {
        var itemNote: String
        var restockNote: String
        var restockedByName: String
        var restockedByRecordName: String
        var storeIDs: [UUID]
        var notificationEventID: UUID? = nil
    }

    private struct RestockJSON: Codable {
        var note: String
        var byName: String
        var byID: String?
        var storeIDs: [String]?
        var notificationEventID: UUID?
    }

    static func decode(_ stored: String) -> Payload {
        guard let range = stored.range(of: marker) else {
            return Payload(
                itemNote: stored,
                restockNote: "",
                restockedByName: "",
                restockedByRecordName: "",
                storeIDs: []
            )
        }
        let itemNote = String(stored[..<range.lowerBound])
        let rest = String(stored[range.upperBound...])
        if let data = rest.data(using: .utf8),
           let json = try? JSONDecoder().decode(RestockJSON.self, from: data) {
            return Payload(
                itemNote: itemNote,
                restockNote: json.note,
                restockedByName: json.byName,
                restockedByRecordName: json.byID ?? "",
                storeIDs: json.storeIDs?.compactMap(UUID.init(uuidString:)) ?? [],
                notificationEventID: json.notificationEventID
            )
        }
        return Payload(
            itemNote: itemNote,
            restockNote: rest,
            restockedByName: "",
            restockedByRecordName: "",
            storeIDs: []
        )
    }

    static func encode(
        itemNote: String,
        restockNote: String,
        restockedByName: String,
        restockedByRecordName: String,
        storeIDs: [UUID] = [],
        notificationEventID: UUID? = nil
    ) -> String {
        let trimmedNote = restockNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedNote.isEmpty, storeIDs.isEmpty, restockedByRecordName.isEmpty,
           restockedByName.isEmpty, notificationEventID == nil {
            return itemNote
        }
        let json = RestockJSON(
            note: trimmedNote,
            byName: restockedByName,
            byID: restockedByRecordName,
            storeIDs: storeIDs.isEmpty ? nil : storeIDs.map(\.uuidString),
            notificationEventID: notificationEventID
        )
        let payload = (try? JSONEncoder().encode(json)).flatMap { String(data: $0, encoding: .utf8) } ?? trimmedNote
        return itemNote + marker + payload
    }
}
