import Foundation
import ZIPFoundation

/// What it takes to tell which timetable the live buses belong to: the feed's dates and its trips. Reading it costs a small part
/// of loading a whole timetable, so every timetable kept on the phone can be held against the buses on the map.
public struct TimetableIndex: Sendable {
  public let feedVersion: String
  public let start: ServiceDate?
  public let end: ServiceDate?
  private let trips: Set<String>

  public var tripCount: Int { trips.count }

  public init(feedVersion: String, start: ServiceDate?, end: ServiceDate?, trips: [(trip: String, route: String)]) {
    self.feedVersion = feedVersion
    self.start = start
    self.end = end
    self.trips = Set(trips.map { Self.key($0.trip, $0.route) })
  }

  /// The same trip number can belong to another route in the next timetable, so a trip counts only with its route.
  private static func key(_ trip: String, _ route: String) -> String { trip + "\u{1F}" + route }

  public func contains(trip: String, route: String) -> Bool { trips.contains(Self.key(trip, route)) }

  public static func load(zipAt url: URL) throws -> TimetableIndex {
    guard let archive = try? Archive(url: url, accessMode: .read, pathEncoding: nil) else { throw ScheduleError.unreadableArchive(url) }
    func file(_ name: String) -> Data? {
      guard let entry = archive[name] else { return nil }
      var data = Data()
      return (try? archive.extract(entry) { data.append($0) }) == nil ? nil : data
    }
    var version = ""
    var start: ServiceDate?
    var end: ServiceDate?
    if let data = file("feed_info.txt") {
      let info = CSVFile(data: data)
      info.forEachRow { row in
        version = row.string(info.header["feed_version"])
        start = row.int(info.header["feed_start_date"]).map(ServiceDate.init)
        end = row.int(info.header["feed_end_date"]).map(ServiceDate.init)
      }
    }
    guard let data = file("trips.txt") else { throw ScheduleError.missingFile("trips.txt") }
    let tripsFile = CSVFile(data: data)
    var trips: [(trip: String, route: String)] = []
    tripsFile.forEachRow { row in
      trips.append((row.string(tripsFile.header["trip_id"]), row.string(tripsFile.header["route_id"])))
    }
    return TimetableIndex(feedVersion: version, start: start, end: end, trips: trips)
  }
}

/// How many of the buses that report a trip are in a timetable.
public struct LinkRate: Sendable, Equatable {
  public let matched: Int
  public let total: Int
  public init(matched: Int, total: Int) {
    self.matched = matched
    self.total = total
  }
  public var share: Double { total == 0 ? 0 : Double(matched) / Double(total) }
}

public enum LinkHealth {
  /// Fewer buses than this say nothing: the middle of the night, or a feed that is not answering.
  public static let fewestBuses = 5
  /// With the right timetable every bus on a trip is found (112 of 112 on a weekday afternoon); below this, the buses belong to
  /// another one.
  public static let healthyShare = 0.6
  /// A timetable that this many of the buses are found in is the one they belong to.
  public static let fitShare = 0.7

  public static func rate(of buses: [(trip: String, route: String)], in index: TimetableIndex) -> LinkRate {
    LinkRate(matched: buses.filter { index.contains(trip: $0.trip, route: $0.route) }.count, total: buses.count)
  }

  public enum Verdict: Equatable, Sendable {
    /// Too few buses to tell.
    case unknown
    case healthy
    /// The buses do not belong to the timetable in use. `better` is the index (in the list of the others) of one that they do.
    case mismatch(better: Int?)
  }

  public static func verdict(active: LinkRate, others: [LinkRate]) -> Verdict {
    guard active.total >= fewestBuses else { return .unknown }
    if active.share >= healthyShare { return .healthy }
    let fits = others.enumerated().filter { $0.element.total >= fewestBuses && $0.element.share >= fitShare }
    return .mismatch(better: fits.max { $0.element.share < $1.element.share }?.offset)
  }
}

/// When a timetable that has been kept aside takes over by itself. The live buses decide, not the calendar: the City's live feed
/// changes to the new trip numbers on its own schedule, and until it does the new timetable would match nothing.
public enum TimetableSwitch {
  public static func shouldAdopt(
    nextStart: ServiceDate?, nextRate: LinkRate, activeEnd: ServiceDate?, activeRate: LinkRate, today: ServiceDate, in zone: TimeZone
  ) -> Bool {
    if let nextStart, today < nextStart { return false }
    let expired = activeEnd.map { $0 < today } ?? false
    // The buses now belong to the new one.
    if nextRate.total >= LinkHealth.fewestBuses, nextRate.share >= LinkHealth.fitShare, nextRate.share >= activeRate.share { return true }
    // The old one has run out and nothing contradicts the new one (no buses to ask): stop boards for tomorrow need it.
    if expired, activeRate.total < LinkHealth.fewestBuses, nextRate.total < LinkHealth.fewestBuses { return true }
    // Left alone for two days after its end, a timetable is not coming back.
    if let activeEnd, expired, days(from: activeEnd, to: today, in: zone) >= 2 { return true }
    return false
  }

  public static func days(from a: ServiceDate, to b: ServiceDate, in zone: TimeZone) -> Int {
    Int((b.midnight(in: zone).timeIntervalSince(a.midnight(in: zone)) / 86_400).rounded())
  }
}
