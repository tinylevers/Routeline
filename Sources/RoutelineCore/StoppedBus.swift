import Foundation

/// What a report of "speed 0" means for where a bus is a little later.
///
/// A bus that says it is standing is one of two very different things. Measured on four recorded days in November 2026 (two
/// Thursdays, a Saturday and a Sunday; buses on a trip, compared with the report that came 30 and 60 seconds later):
///
/// - Right after a report in which it was moving, 57 to 60% had moved more than 50 m by 30 seconds later and 83 to 89% by 60
///   seconds (the median distance was 75 m and 245 m): a stop on the way, a light, a bus about to pull out.
/// - Already standing at the report before, only 6 to 10% had moved more than 50 m after 30 seconds and 11 to 16% after 60
///   seconds (the median was 0 m): a bus that waits at the end of its line or is parked.
///
/// Whether the spot was at a stop made no difference. Keeping the first kind still, as the marker did, leaves it behind for
/// as long as the next report takes (it was 90 s apart on many days); moving it ahead by the median distance cut the mean
/// error at the next report by 18 to 19% after 30 s and by 39 to 42% after 60 s, on days it was not fitted on.
public enum StoppedBus {
  /// Speed under which a report counts as standing, in metres per second (the same line the dead reckoning uses).
  public static let standingSpeed = 0.5
  /// A bus that has moved less than this between two reports is the same place, in metres.
  public static let samePlace = 15.0
  /// Two reports further apart than this are not "the report before" (seconds).
  public static let longestGap: TimeInterval = 75
  /// The most a marker is moved ahead, in metres: the data stops at 60 s, so nothing is claimed beyond about a minute and a half.
  public static let maxCreep = 350.0

  /// True when `current` says the bus is standing but `previous`, its own report before, says it was on the move (or the two
  /// are not at the same place): such a bus is probably about to go on, so the marker should creep ahead of the report.
  /// False for a bus that was already standing, one that is not on a trip, or one with no earlier report to judge by.
  public static func isProbablyLeaving(previous: VehicleSample?, current: VehicleSample) -> Bool {
    guard let previous, !current.tripID.isEmpty, !previous.tripID.isEmpty else { return false }
    guard let speed = current.speed, speed < standingSpeed else { return false }  // no speed: nothing is said about standing
    if let before = previous.timestamp, let now = current.timestamp, now.timeIntervalSince(before) > longestGap { return false }
    if (previous.speed ?? 0) >= standingSpeed { return true }
    let moved = Geometry.distance(
      from: Coordinate(latitude: previous.latitude, longitude: previous.longitude),
      to: Coordinate(latitude: current.latitude, longitude: current.longitude))
    return moved >= samePlace
  }

  /// How far ahead of its report a bus that `isProbablyLeaving` has probably gone, `seconds` after the report: nothing for the
  /// first 10 s (it is still at the stop), 75 m at 30 s and 245 m at 60 s (the medians that were measured), then at 5 m/s,
  /// never more than `maxCreep`.
  public static func creepDistance(after seconds: TimeInterval) -> Double {
    switch seconds {
    case ..<10: return 0
    case ..<30: return 75 * (seconds - 10) / 20
    case ..<60: return 75 + 170 * (seconds - 30) / 30
    default: return min(maxCreep, 245 + 5 * (seconds - 60))
    }
  }
}

extension Schedule {
  /// The polyline from where the bus is, forward along its trip's line for `meters`; `nil` when the trip or its line is
  /// unknown or the bus is more than 60 m off the line (a detour: it could be anywhere). Unlike `pathAhead(of:seconds:)`
  /// it does not need the bus to be moving.
  public func pathAhead(of vehicle: VehicleSample, meters: Double) -> [Coordinate]? {
    guard let trip = trips[vehicle.tripID], let shape = shapes[trip.shapeID], shape.count > 1 else { return nil }
    let point = Coordinate(latitude: vehicle.latitude, longitude: vehicle.longitude)
    guard Geometry.distance(from: point, toLine: shape) < 60 else { return nil }
    return Geometry.pathAhead(on: shape, from: point, meters: meters)
  }
}
