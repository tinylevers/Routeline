import Foundation
import RoutelineCore

/// Do the recorded buses belong to the timetable that was in force on their service day? The city once changed every trip number
/// at the start of a season, and an app that kept the old timetable showed buses with no trip at all. Run over the recordings,
/// this finds such a day: a day whose buses fit the timetable in force worse than `LinkHealth.fitShare` is a problem.
struct LinkCheck {
  struct Day {
    let day: String
    let feed: String
    let snapshots: Int
    let rate: LinkRate
    let worst: LinkRate
    var isHealthy: Bool { rate.total < LinkHealth.fewestBuses || rate.share >= LinkHealth.fitShare }
  }

  let indices: [TimetableIndex]
  let recordings: Recordings
  let directory: URL
  /// One snapshot in this many is read (the recorder writes about two a minute; the sample is about one an hour).
  var stride = 120

  init(directory: URL) throws {
    var loaded: [TimetableIndex] = []
    for folder in Recordings.dayFolders(in: directory) {
      let zip = folder.appendingPathComponent("mmt_gtfs.zip")
      guard FileManager.default.fileExists(atPath: zip.path) else { continue }
      let index = try TimetableIndex.load(zipAt: zip)
      if !loaded.contains(where: { $0.feedVersion == index.feedVersion }) { loaded.append(index) }
    }
    guard !loaded.isEmpty else { throw CocoaError(.fileNoSuchFile) }
    indices = loaded
    recordings = try Recordings(directory: directory)
    self.directory = directory
  }

  func days() -> [Day] {
    let spans = indices.map { (start: $0.start, end: $0.end) }
    let files = recordings.files(of: .vehicles)
    var byDay: [String: [RecordedFile]] = [:]
    for file in files { byDay[file.url.deletingLastPathComponent().lastPathComponent, default: []].append(file) }
    return byDay.keys.sorted().map { day in
      let dayFiles = byDay[day] ?? []
      var matched = 0, total = 0, worst = LinkRate(matched: 0, total: 0), checked = 0
      var feeds = Set<String>()
      for (offset, file) in dayFiles.enumerated() where offset % stride == 0 {
        guard let snapshot = try? RealtimeDecoder.decode(try gunzip(Data(contentsOf: file.url))) else { continue }
        var here = 0, hereTotal = 0
        for bus in snapshot.vehicles where !bus.tripID.isEmpty {
          // The bus's own service day: the buses that run after midnight still belong to the day before.
          let service = Int(bus.startDate).map(ServiceDate.init) ?? ServiceDate(Int(day.replacingOccurrences(of: "-", with: "")) ?? 0)
          guard let position = FeedSelection.index(for: service, among: spans) else { continue }
          feeds.insert(indices[position].feedVersion)
          hereTotal += 1
          if indices[position].contains(trip: bus.tripID, route: bus.routeID) { here += 1 }
        }
        guard hereTotal >= LinkHealth.fewestBuses else { continue }
        checked += 1
        matched += here
        total += hereTotal
        let rate = LinkRate(matched: here, total: hereTotal)
        if worst.total == 0 || rate.share < worst.share { worst = rate }
      }
      return Day(day: day, feed: feeds.sorted().joined(separator: ", "), snapshots: checked, rate: LinkRate(matched: matched, total: total), worst: worst)
    }
  }

  func markdown() -> String {
    let rows = days()
    var lines = ["| Day | Timetable | Snapshots | Buses found | Worst snapshot |", "| --- | --- | ---: | ---: | ---: |"]
    for day in rows {
      let share = day.rate.total == 0 ? "-" : String(format: "%.1f%%", day.rate.share * 100)
      let worst = day.worst.total == 0 ? "-" : String(format: "%.0f%%", day.worst.share * 100)
      lines.append("| \(day.day) | \(day.feed.isEmpty ? "-" : day.feed) | \(day.snapshots) | \(day.rate.matched)/\(day.rate.total) (\(share)) | \(worst) |")
    }
    let problems = rows.filter { !$0.isHealthy }
    lines.append("")
    lines.append(problems.isEmpty ? "Every day fits the timetable in force." : "PROBLEM: \(problems.map(\.day).joined(separator: ", ")) fit the timetable in force worse than \(Int(LinkHealth.fitShare * 100))%.")
    return lines.joined(separator: "\n")
  }

  var hasProblem: Bool { days().contains { !$0.isHealthy } }
}
