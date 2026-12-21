import Core
import Foundation
import Observation
import SwiftData

public struct HistoryItem: Identifiable, Sendable, Equatable {
    public let id: PersistentIdentifier
    public let record: DictationRecord
}

/// What a deletion took away, so anything that remembers a dictation elsewhere can forget it too.
public enum HistoryDeletion: Equatable, Sendable {
    case all
    case entries(finalTexts: [String])

    /// Whether a dictation with this text went with it.
    public func removes(_ text: String) -> Bool {
        switch self {
        case .all: true
        case .entries(let texts): texts.contains(text)
        }
    }
}

/// Private, local dictation history. Failures are logged and never affect dictation.
@MainActor @Observable
public final class HistoryStore {
    private static let log = Log.logger("History")

    public nonisolated static var defaultURL: URL {
        AppPaths.file("History.store")
    }

    /// Bumped on every change so SwiftUI views re-query.
    public private(set) var revision = 0
    /// Called after entries are deleted: by the user, Delete All, or retention.
    @ObservationIgnored public var onDelete: (@MainActor (HistoryDeletion) -> Void)?
    @ObservationIgnored private let container: ModelContainer
    private var context: ModelContext { container.mainContext }

    public init(inMemory: Bool = false, url: URL = HistoryStore.defaultURL) throws {
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        } else {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            configuration = ModelConfiguration(url: url)
        }
        container = try ModelContainer(for: HistoryEntry.self, configurations: configuration)
    }

    public func add(_ record: DictationRecord, retention: HistoryRetention) {
        guard retention != .off else { return }
        context.insert(HistoryEntry(record))
        save()
    }

    public func items(matching query: String) -> [HistoryItem] {
        let descriptor = FetchDescriptor<HistoryEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        let entries = (try? context.fetch(descriptor)) ?? []
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        return entries
            .filter { trimmed.isEmpty
                || $0.finalText.localizedCaseInsensitiveContains(trimmed)
                || $0.rawText.localizedCaseInsensitiveContains(trimmed) }
            .map { HistoryItem(id: $0.persistentModelID, record: $0.record) }
    }

    /// Reads only the stats window, so it stays fast with Forever retention.
    /// The same 7 calendar days as the Stats tab's "7 days" (today and the 6 days before).
    public func stats(now: Date = Date(), calendar: Calendar = .current) -> DictationStats {
        let start = HistoryPeriod.week.start(now: now, calendar: calendar)
            ?? now.addingTimeInterval(-DictationStats.window)
        let descriptor = FetchDescriptor<HistoryEntry>(predicate: #Predicate { $0.date >= start })
        let records = ((try? context.fetch(descriptor)) ?? []).map(\.record)
        return DictationStats.compute(records, now: now, window: now.timeIntervalSince(start))
    }

    /// The newest dictation, read alone (for "Paste last dictation").
    public func latest() -> DictationRecord? {
        var descriptor = FetchDescriptor<HistoryEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first?.record
    }

    /// Whether "Paste last dictation" must forget `text` after this deletion: an entry with that
    /// text went, and the newest one left isn't the same dictation. Deleting an older entry that
    /// happens to have the same text ("Thanks.") keeps it.
    public func forgets(_ text: String, after deletion: HistoryDeletion) -> Bool {
        guard deletion.removes(text) else { return false }
        if case .all = deletion { return true }
        return latest()?.finalText != text
    }

    public func delete(_ id: PersistentIdentifier) {
        // Fetched, not `model(for:)`: that returns a stale object for an entry retention
        // already deleted, and touching it crashes.
        var descriptor = FetchDescriptor<HistoryEntry>(predicate: #Predicate { $0.persistentModelID == id })
        descriptor.fetchLimit = 1
        guard let entry = try? context.fetch(descriptor).first else { return }
        let text = entry.finalText
        context.delete(entry)
        save()
        onDelete?(.entries(finalTexts: [text]))
    }

    public func deleteAll() {
        let hadEntries = ((try? context.fetchCount(FetchDescriptor<HistoryEntry>())) ?? 1) > 0
        do { try context.delete(model: HistoryEntry.self) } catch {
            Self.log.error("could not clear history: \(error.localizedDescription, privacy: .public)")
        }
        save()
        if hadEntries { onDelete?(.all) }
    }

    /// Deletes entries the retention setting no longer allows (all of them for `.off`).
    public func apply(retention: HistoryRetention, now: Date = Date()) {
        guard let cutoff = retention.cutoff(now: now) else { return }
        if retention == .off { return deleteAll() }
        let descriptor = FetchDescriptor<HistoryEntry>(predicate: #Predicate { $0.date < cutoff })
        let expired = (try? context.fetch(descriptor)) ?? []
        guard !expired.isEmpty else { return }   // runs every minute: don't redraw for nothing
        let texts = expired.map(\.finalText)
        for entry in expired { context.delete(entry) }
        save()
        onDelete?(.entries(finalTexts: texts))
    }

    private func save() {
        do { try context.save() } catch {
            Self.log.error("could not save history: \(error.localizedDescription, privacy: .public)")
        }
        revision += 1
    }
}
