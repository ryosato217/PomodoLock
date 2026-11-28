import Foundation

/// CLI・MCP で受け取る時刻の解釈。「13:00」（今日のその時刻）と ISO 8601 の日時を受け付ける
public enum TimeInput {
    public static func parse(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if let date = ControlJSON.parseDate(trimmed) { return date }
        let parts = trimmed.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
              (0...24).contains(hour), (0...59).contains(minute), parts[1].count == 2 else { return nil }
        let startOfDay = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .minute, value: hour * 60 + minute, to: startOfDay)
    }

    /// 「13:00-14:00」のような時間帯
    public static func parseRange(_ text: String, now: Date = Date(), calendar: Calendar = .current) -> (Date, Date)? {
        let sides = text.split(whereSeparator: { "-–〜~".contains($0) }).map(String.init)
        guard sides.count == 2,
              let start = parse(sides[0], now: now, calendar: calendar),
              let end = parse(sides[1], now: now, calendar: calendar) else { return nil }
        return (start, end)
    }
}
