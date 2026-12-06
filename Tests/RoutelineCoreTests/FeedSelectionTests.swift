import Foundation
import Testing

@testable import RoutelineCore

@Suite struct FeedSelectionTests {
  // The current feed runs 2026-08-16...12-05; the next one, published on 12-02, runs from 12-06.
  private let current = (start: ServiceDate(20_260_816), end: ServiceDate(20_261_205))
  private let nextStart = ServiceDate(20_261_206)

  private func replace(on day: Int) -> Bool {
    FeedSelection.shouldReplace(currentStart: current.start, currentEnd: current.end, newStart: nextStart, today: ServiceDate(day))
  }

  @Test func aFeedPublishedEarlyWaitsForItsFirstDay() {
    #expect(!replace(on: 20_261_202))
    #expect(!replace(on: 20_261_205))  // the current feed's last day
    #expect(replace(on: 20_261_206))
    #expect(replace(on: 20_261_220))
  }

  @Test func aCurrentFeedThatCannotServeTodayGivesWay() {
    // A gap between the two: nothing covers today, so the newer one is no worse.
    #expect(FeedSelection.shouldReplace(currentStart: current.start, currentEnd: ServiceDate(20_261_201), newStart: nextStart, today: ServiceDate(20_261_203)))
  }

  @Test func aFeedThatHasStartedOrHasNoDatesReplaces() {
    #expect(FeedSelection.shouldReplace(currentStart: current.start, currentEnd: current.end, newStart: ServiceDate(20_261_001), today: ServiceDate(20_261_110)))
    #expect(FeedSelection.shouldReplace(currentStart: current.start, currentEnd: current.end, newStart: nil, today: ServiceDate(20_261_110)))
  }

  @Test func coverageUsesBothEnds() {
    #expect(FeedSelection.covers(start: current.start, end: current.end, day: current.start))
    #expect(FeedSelection.covers(start: current.start, end: current.end, day: current.end))
    #expect(!FeedSelection.covers(start: current.start, end: current.end, day: nextStart))
    #expect(!FeedSelection.covers(start: nextStart, end: nil, day: current.end))
    #expect(FeedSelection.covers(start: nil, end: nil, day: current.end))
  }

  @Test func eachRecordedDayIsReadWithTheFeedThatCoversIt() {
    let feeds: [(start: ServiceDate?, end: ServiceDate?)] = [(current.start, current.end), (nextStart, ServiceDate(20_270_306))]
    #expect(FeedSelection.index(for: ServiceDate(20_261_201), among: feeds) == 0)
    #expect(FeedSelection.index(for: ServiceDate(20_261_206), among: feeds) == 1)
    #expect(FeedSelection.index(for: ServiceDate(20_270_401), among: feeds) == 1)  // after both: the newest started one
    #expect(FeedSelection.index(for: ServiceDate(20_260_101), among: feeds) == 1)  // before both: the newest
    #expect(FeedSelection.index(for: ServiceDate(20_261_201), among: []) == nil)
  }
}

@Suite struct LinkHealthTests {
  private func index(_ version: String, trips: [(String, String)], start: Int? = nil, end: Int? = nil) -> TimetableIndex {
    TimetableIndex(feedVersion: version, start: start.map { ServiceDate($0) }, end: end.map { ServiceDate($0) }, trips: trips.map { (trip: $0.0, route: $0.1) })
  }

  @Test func aTripCountsOnlyWithItsRoute() {
    let old = index("S072", trips: [("t1", "A"), ("t2", "B")])
    #expect(old.contains(trip: "t1", route: "A"))
    #expect(!old.contains(trip: "t1", route: "B"))  // the same number on another route is another trip
    let buses = [(trip: "t1", route: "A"), (trip: "t2", route: "A"), (trip: "t9", route: "A")]
    #expect(LinkHealth.rate(of: buses, in: old) == LinkRate(matched: 1, total: 3))
  }

  @Test func theBusesTellWhichTimetableTheyBelongTo() {
    let active = LinkRate(matched: 2, total: 50)
    let next = LinkRate(matched: 50, total: 50)
    #expect(LinkHealth.verdict(active: active, others: [next]) == .mismatch(better: 0))
    #expect(LinkHealth.verdict(active: LinkRate(matched: 50, total: 50), others: [LinkRate(matched: 0, total: 50)]) == .healthy)
    #expect(LinkHealth.verdict(active: active, others: [LinkRate(matched: 3, total: 50)]) == .mismatch(better: nil))
    #expect(LinkHealth.verdict(active: LinkRate(matched: 0, total: 3), others: [next]) == .unknown)  // too few buses to say
  }

  private let zone = TimeZone(identifier: "America/Chicago")!

  private func adopt(on day: Int, nextRate: LinkRate, activeRate: LinkRate, activeEnd: Int = 20_261_205) -> Bool {
    TimetableSwitch.shouldAdopt(
      nextStart: ServiceDate(20_261_206), nextRate: nextRate, activeEnd: ServiceDate(activeEnd), activeRate: activeRate,
      today: ServiceDate(day), in: zone)
  }

  @Test func theNewTimetableTakesOverWhenItHasStartedAndTheBusesBelongToIt() {
    let old = LinkRate(matched: 50, total: 50), none = LinkRate(matched: 0, total: 50)
    #expect(!adopt(on: 20_261_203, nextRate: none, activeRate: old))
    #expect(!adopt(on: 20_261_206, nextRate: none, activeRate: old))  // the live feed has not changed yet: stay (late buses of the night)
    #expect(adopt(on: 20_261_206, nextRate: old, activeRate: none))
    #expect(!adopt(on: 20_261_203, nextRate: old, activeRate: none))  // not started: never, even if the buses fit
    // A revision that keeps the trip numbers fits as well as the one in use: it is newer, so it takes over.
    #expect(adopt(on: 20_261_206, nextRate: old, activeRate: old))
  }

  @Test func withNoBusesToAskTheExpiredOneGivesWayAndAfterTwoDaysAlways() {
    let few = LinkRate(matched: 0, total: 0), old = LinkRate(matched: 50, total: 50), none = LinkRate(matched: 0, total: 50)
    #expect(adopt(on: 20_261_206, nextRate: few, activeRate: few))
    #expect(!adopt(on: 20_261_205, nextRate: few, activeRate: few))  // the old one's last day
    #expect(!adopt(on: 20_261_206, nextRate: none, activeRate: old))
    #expect(adopt(on: 20_261_207, nextRate: none, activeRate: old))  // two days: stop waiting
  }
}
