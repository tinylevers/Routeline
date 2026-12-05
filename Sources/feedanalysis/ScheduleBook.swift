import Foundation
import RoutelineCore

/// Every timetable kept with the recordings. The city publishes the next season's before it starts, so a recorded day has to be
/// read with the one in force on that day: with the newest one alone, the days before its start matched no trip at all.
struct ScheduleBook {
  /// Distinct feeds, oldest first.
  let schedules: [Schedule]

  init(directory: URL) throws {
    var loaded: [Schedule] = []
    for folder in Recordings.dayFolders(in: directory) {
      let zip = folder.appendingPathComponent("mmt_gtfs.zip")
      guard FileManager.default.fileExists(atPath: zip.path) else { continue }
      let schedule = try Schedule.load(zipAt: zip)
      if !loaded.contains(where: { $0.feedVersion == schedule.feedVersion }) { loaded.append(schedule) }
    }
    guard !loaded.isEmpty else { throw CocoaError(.fileNoSuchFile) }
    schedules = loaded
  }

  var timeZone: TimeZone { schedules[schedules.count - 1].timeZone }

  func schedule(for day: ServiceDate) -> Schedule {
    let index = FeedSelection.index(for: day, among: schedules.map { (start: $0.feedStart, end: $0.feedEnd) })
    return schedules[index ?? schedules.count - 1]
  }

  func schedule(at date: Date) -> Schedule { schedule(for: ServiceDate(date, in: timeZone)) }
}
