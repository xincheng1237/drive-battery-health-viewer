import Foundation

struct HistoryStore: Sendable {
    static let defaultMaxRecords = 200

    var directory: URL
    var maxRecords: Int = defaultMaxRecords

    static var defaultDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("DriveBatteryHealthViewer/History", isDirectory: true)
    }

    func load() throws -> [HistoryRecord] {
        try ensureDirectory()
        let urls = try FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return urls
            .filter { $0.pathExtension == "json" && $0.lastPathComponent.hasSuffix(".hhv.json") }
            .compactMap { try? decoder.decode(HistoryRecord.self, from: Data(contentsOf: $0)) }
            .sorted { $0.snapshot.generatedAt > $1.snapshot.generatedAt }
    }

    @discardableResult
    func save(snapshot: HealthSnapshot, source: HistorySource, exportPath: String? = nil, hideSerials: Bool) throws -> HistoryRecord {
        try ensureDirectory()
        let storedSnapshot = hideSerials ? snapshot.redactingSerialNumbers() : snapshot
        let record = HistoryRecord(source: source, snapshot: storedSnapshot, exportPath: exportPath)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(record).write(to: fileURL(for: record), options: [.atomic])
        pruneExcessRecordsIfNeeded()
        return record
    }

    func delete(_ record: HistoryRecord) throws {
        let url = fileURL(for: record)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func pruneExcessRecordsIfNeeded() {
        guard maxRecords > 0 else { return }
        let manager = FileManager.default
        guard let urls = try? manager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return }
        let historyFiles = urls.filter {
            $0.pathExtension == "json" && $0.lastPathComponent.hasSuffix(".hhv.json")
        }
        guard historyFiles.count > maxRecords else { return }

        let formatter = Self.filenameDateFormatter()
        let entries: [(url: URL, recordDate: Date, modifiedDate: Date)] = historyFiles.compactMap { url in
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey])
            guard values?.isRegularFile != false else { return nil }
            let modified = values?.contentModificationDate ?? .distantPast
            let recordDate = Self.recordDate(fromFilename: url.lastPathComponent, formatter: formatter) ?? modified
            return (url, recordDate, modified)
        }
        guard entries.count > maxRecords else { return }
        let sorted = entries.sorted { lhs, rhs in
            if lhs.recordDate != rhs.recordDate { return lhs.recordDate > rhs.recordDate }
            if lhs.modifiedDate != rhs.modifiedDate { return lhs.modifiedDate > rhs.modifiedDate }
            return lhs.url.lastPathComponent > rhs.url.lastPathComponent
        }
        for entry in sorted.dropFirst(maxRecords) {
            try? manager.removeItem(at: entry.url)
        }
    }

    private static func filenameDateFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss_SSS"
        return formatter
    }

    private static func recordDate(fromFilename name: String, formatter: DateFormatter) -> Date? {
        guard name.hasPrefix("HHV_") else { return nil }
        let withoutPrefix = name.dropFirst(4)
        // "yyyyMMdd_HHmmss_SSS" is 19 characters.
        guard withoutPrefix.count >= 19 else { return nil }
        return formatter.date(from: String(withoutPrefix.prefix(19)))
    }

    private func fileURL(for record: HistoryRecord) -> URL {
        let formatter = Self.filenameDateFormatter()
        let name = "HHV_\(formatter.string(from: record.snapshot.generatedAt))_\(record.id.uuidString).hhv.json"
        return directory.appendingPathComponent(name)
    }
}

extension HealthSnapshot {
    func redactingSerialNumbers() -> HealthSnapshot {
        var copy = self
        copy.drives = drives.map { drive in
            var value = drive
            value.serialNumber = value.serialNumber == nil ? nil : "••••••••"
            return value
        }
        copy.batteries = batteries.map { battery in
            var value = battery
            value.serialNumber = value.serialNumber == nil ? nil : "••••••••"
            return value
        }
        return copy
    }
}
