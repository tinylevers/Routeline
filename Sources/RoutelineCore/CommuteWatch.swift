import Foundation

/// "My bus": the stop where the rider gets on, the routes they take from it, and the days and hours they take them.
///
/// A rider does not care that "D is late" in general; they care about the bus they will catch. A rule names that bus by
/// where and when, and only the trips that call at the stop inside the rule's hours on its days are ever told about.
public struct WatchRule: Sendable, Codable, Hashable, Identifiable {
  public var id: String
  public var stopID: String
  /// The routes watched at the stop; empty means every route that calls there.
  public var routeIDs: [String]
  /// Days of the week, Monday = 0 ... Sunday = 6 (as `ServiceDate.weekdayIndex`).
  public var days: [Int]
  /// The hours the rider takes a bus there, in minutes after midnight, local time. `startMinute` is before `endMinute`.
  public var startMinute: Int
  public var endMinute: Int
  public var enabled: Bool

  public init(
    id: String = UUID().uuidString, stopID: String, routeIDs: [String] = [], days: [Int] = [0, 1, 2, 3, 4],
    startMinute: Int = 7 * 60 + 30, endMinute: Int = 8 * 60 + 30, enabled: Bool = true
  ) {
    self.id = id
    self.stopID = stopID
    self.routeIDs = routeIDs
    self.days = days
    self.startMinute = startMinute
    self.endMinute = endMinute
    self.enabled = enabled
  }

  private static func position(of moment: Date, in timeZone: TimeZone) -> (weekday: Int, minute: Int) {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let parts = calendar.dateComponents([.weekday, .hour, .minute], from: moment)
    // Calendar counts Sunday as 1; the rule counts Monday as 0.
    return (((parts.weekday ?? 2) + 5) % 7, (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
  }

  /// True when a trip that calls at the stop at `scheduled` is one of the rider's buses: a day they ride, inside their hours.
  public func covers(_ scheduled: Date, in timeZone: TimeZone) -> Bool {
    let place = Self.position(of: scheduled, in: timeZone)
    return days.contains(place.weekday) && place.minute >= startMinute && place.minute <= endMinute
  }

  /// True from `CommuteWatch.lookAhead` before the first bus until `CommuteWatch.openingGrace` after the last one: the only
  /// time the app needs fresh predictions for this rule, or has anything to say about it.
  public func isOpen(at now: Date, in timeZone: TimeZone) -> Bool {
    let place = Self.position(of: now, in: timeZone)
    guard days.contains(place.weekday) else { return false }
    let early = startMinute - Int(CommuteWatch.lookAhead / 60)
    let late = endMinute + Int(CommuteWatch.openingGrace / 60)
    return place.minute >= early && place.minute <= late
  }

  /// When the rule next opens after `now`, or `nil` when it never does (no days, or disabled).
  public func nextOpening(after now: Date, in timeZone: TimeZone) -> Date? {
    guard enabled, !days.isEmpty else { return nil }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let opening = startMinute - Int(CommuteWatch.lookAhead / 60)
    for offset in 0...8 {
      guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
      let place = Self.position(of: day, in: timeZone)
      guard days.contains(place.weekday) else { continue }
      var parts = calendar.dateComponents([.year, .month, .day], from: day)
      parts.hour = max(0, opening) / 60
      parts.minute = max(0, opening) % 60
      if let moment = calendar.date(from: parts), moment > now { return moment }
    }
    return nil
  }
}

/// Something worth telling the rider about one of their buses.
public struct WatchNotice: Sendable, Hashable, Identifiable {
  public enum Kind: String, Sendable, Codable { case late, early, cancelled }

  /// One per rule and trip: showing it again replaces the earlier one instead of adding another.
  public let id: String
  public let ruleID: String
  public let stopID: String
  public let routeID: String
  public let headsign: String
  public let kind: Kind
  public let scheduled: Date
  public let expected: Date
  /// Minutes from the timetable, rounded: positive when late, negative when early, 0 for a cancelled trip.
  public let minutes: Int

  public init(
    id: String, ruleID: String, stopID: String, routeID: String, headsign: String, kind: Kind, scheduled: Date, expected: Date, minutes: Int
  ) {
    self.id = id
    self.ruleID = ruleID
    self.stopID = stopID
    self.routeID = routeID
    self.headsign = headsign
    self.kind = kind
    self.scheduled = scheduled
    self.expected = expected
    self.minutes = minutes
  }

  /// "2" for "2-EPIC CAMPUS": the number that tells the destinations of a route apart.
  public var patternNumber: String {
    guard let dash = headsign.firstIndex(of: "-"), dash != headsign.startIndex, headsign[..<dash].allSatisfy(\.isNumber) else { return "" }
    return String(headsign[..<dash])
  }

  /// The destination without its number ("EPIC CAMPUS").
  public var destination: String {
    guard !patternNumber.isEmpty, let dash = headsign.firstIndex(of: "-") else { return headsign }
    return String(headsign[headsign.index(after: dash)...])
  }
}

/// A notice that has been shown, so that it is not shown twice and can be updated or taken away.
public struct DeliveredNotice: Sendable, Codable, Hashable {
  public let id: String
  public let kind: WatchNotice.Kind
  public let minutes: Int
  public let at: Date
}

/// What to do with the notifications now: show these as new, quietly change these, take these away.
public struct WatchPlan: Sendable, Equatable {
  public var post: [WatchNotice] = []
  public var refresh: [WatchNotice] = []
  public var remove: [String] = []
}

public enum CommuteWatch {
  /// How long before its timetable time a bus is looked at: a rider can still act on news this early.
  public static let lookAhead: TimeInterval = 30 * 60
  /// How long after the last bus of a rule the rule stays open, for a bus that runs late.
  public static let openingGrace: TimeInterval = 20 * 60
  /// A shown notice is changed only when its minutes moved at least this much, so that it does not flicker.
  public static let changeMinutes = 2
  /// The most notices on the screen at one time; the rest follow as the earlier buses pass or recover.
  public static let mostAtOnce = 3
  /// A record of what was shown is forgotten after this long.
  public static let forgetAfter: TimeInterval = 6 * 3600

  /// The notices for the riders' rules at `now`: buses that call at a watched stop inside its rule's hours, within
  /// `lookAhead`, that have a bus on them and are at least `lateAfter` seconds late or `earlyAfter` early, or are cancelled.
  /// A bus the feed knows nothing about is not mentioned: there is nothing to say.
  public static func notices(
    rules: [WatchRule], schedule: Schedule, predictions: [TripPrediction], vehicles: [VehicleSample], now: Date,
    lateAfter: TimeInterval, earlyAfter: TimeInterval, kinds: Set<WatchNotice.Kind>
  ) -> [WatchNotice] {
    let zone = schedule.timeZone
    var result: [WatchNotice] = []
    for rule in rules where rule.enabled && rule.isOpen(at: now, in: zone) {
      let routes = Set(rule.routeIDs)
      let arrivals = Arrivals.upcoming(
        schedule: schedule, stopID: rule.stopID, now: now, window: lookAhead, predictions: predictions, vehicles: vehicles, limit: 30)
      for arrival in arrivals where !arrival.hasGone(at: now) {
        guard routes.isEmpty || routes.contains(arrival.routeID), rule.covers(arrival.scheduled, in: zone) else { continue }
        let kind: WatchNotice.Kind
        var minutes = 0
        if arrival.cancelled {
          kind = .cancelled
        } else if let delay = arrival.delay {
          if Double(delay) >= lateAfter {
            kind = .late
          } else if Double(delay) <= -earlyAfter {
            kind = .early
          } else {
            continue
          }
          minutes = Int((Double(delay) / 60).rounded())
        } else {
          continue
        }
        guard kinds.contains(kind) else { continue }
        result.append(
          WatchNotice(
            id: "\(rule.id)|\(arrival.id)", ruleID: rule.id, stopID: rule.stopID, routeID: arrival.routeID, headsign: arrival.headsign,
            kind: kind, scheduled: arrival.scheduled, expected: arrival.expected, minutes: minutes))
      }
    }
    return result.sorted { ($0.expected, $0.id) < ($1.expected, $1.id) }
  }

  /// Decides what to show. A notice that is new is shown, soonest bus first, while fewer than `mostAtOnce` are on the screen;
  /// one that was shown and has changed kind or moved by `changeMinutes` or more is replaced quietly; one that is no longer
  /// a notice (the bus recovered, or has passed) is taken away. Returns the record to keep.
  public static func plan(
    notices: [WatchNotice], delivered: [String: DeliveredNotice], now: Date
  ) -> (plan: WatchPlan, delivered: [String: DeliveredNotice]) {
    var record = delivered.filter { now.timeIntervalSince($0.value.at) < forgetAfter }
    var plan = WatchPlan()
    let current = Set(notices.map(\.id))
    plan.remove = record.keys.filter { !current.contains($0) }.sorted()
    for id in plan.remove { record[id] = nil }
    var room = max(0, mostAtOnce - record.count)
    for notice in notices {
      if let old = record[notice.id] {
        if old.kind != notice.kind || abs(old.minutes - notice.minutes) >= changeMinutes {
          plan.refresh.append(notice)
          record[notice.id] = DeliveredNotice(id: notice.id, kind: notice.kind, minutes: notice.minutes, at: now)
        }
      } else if room > 0 {
        room -= 1
        plan.post.append(notice)
        record[notice.id] = DeliveredNotice(id: notice.id, kind: notice.kind, minutes: notice.minutes, at: now)
      }
    }
    return (plan, record)
  }
}
