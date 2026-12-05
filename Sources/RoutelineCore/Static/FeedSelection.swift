import Foundation

/// Which of two timetables to use on a given day. The city publishes the next season's timetable days before it starts, and a
/// timetable that has not started yet has no service at all: switching to it early empties every stop board and leaves the
/// live buses, whose trip numbers belong to the current one, unmatched.
public enum FeedSelection {
  /// True when a feed with these dates has service on `day`. A feed without dates is taken to cover any day.
  public static func covers(start: ServiceDate?, end: ServiceDate?, day: ServiceDate) -> Bool {
    if let start, day < start { return false }
    if let end, end < day { return false }
    return true
  }

  /// Whether a timetable with the new dates should replace the current one today. One that has already started always does;
  /// one that starts later does only when the current one cannot serve today either.
  public static func shouldReplace(
    currentStart: ServiceDate?, currentEnd: ServiceDate?, newStart: ServiceDate?, today: ServiceDate
  ) -> Bool {
    guard let newStart, today < newStart else { return true }
    return !covers(start: currentStart, end: currentEnd, day: today)
  }

  /// The feed to read a recorded day with: the newest one that covers it, else the newest one that had started, else the
  /// newest. `feeds` is ordered oldest first.
  public static func index(for day: ServiceDate, among feeds: [(start: ServiceDate?, end: ServiceDate?)]) -> Int? {
    if let index = feeds.lastIndex(where: { covers(start: $0.start, end: $0.end, day: day) }) { return index }
    if let index = feeds.lastIndex(where: { feed in feed.start.map { $0 <= day } ?? true }) { return index }
    return feeds.isEmpty ? nil : feeds.count - 1
  }
}
