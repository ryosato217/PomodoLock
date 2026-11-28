import Foundation

public struct SessionRecord: Codable, Equatable, Sendable {
    public var task: String?
    public var startedAt: Date
    public var endedAt: Date

    public init(task: String?, startedAt: Date, endedAt: Date) {
        self.task = task
        self.startedAt = startedAt
        self.endedAt = endedAt
    }
}

/// 完了した作業の記録と、作業名の入力履歴
public struct SessionLog: Codable, Equatable, Sendable {
    public var records: [SessionRecord] = []
    public var recentTasks: [String] = []

    public init() {}

    public mutating func append(_ record: SessionRecord) {
        records.append(record)
        if let task = record.task { remember(task: task) }
    }

    /// 最近使った作業名を先頭に積む（重複は除去、最大20件）
    public mutating func remember(task: String) {
        let trimmed = task.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentTasks.removeAll { $0 == trimmed }
        recentTasks.insert(trimmed, at: 0)
        if recentTasks.count > 20 { recentTasks.removeLast(recentTasks.count - 20) }
    }

    public func suggestions(for query: String, limit: Int = 6) -> [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = q.isEmpty ? recentTasks : recentTasks.filter { $0.localizedCaseInsensitiveContains(q) }
        return Array(matched.prefix(limit))
    }
}
