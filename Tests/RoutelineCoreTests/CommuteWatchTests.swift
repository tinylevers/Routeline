import Foundation
import Testing

@testable import RoutelineCore

@Suite struct CommuteWatchTests {
  let schedule: Schedule

  init() throws { schedule = try Schedule.load(directory: try makeFeed()) }

  /// 2026-10-05 is a Monday; the one trip that calls at s1 in the morning (t1, route A) leaves at 08:00.
  private func at(_ h: Int, _ m: Int, day: Int = 5) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = schedule.timeZone
    return calendar.date(from: DateComponents(year: 2026, month: 10, day: day, hour: h, minute: m))!
  }

  private func bus(trip: String = "t1") -> VehicleSample {
    VehicleSample(
      entityID: "1", vehicleID: "v1", label: "", tripID: trip, routeID: "A", directionID: nil, startDate: "",
      latitude: 43.07, longitude: -89.40, bearing: nil, speed: nil, timestamp: nil, currentStopSequence: nil, stopID: "")
  }

  private func prediction(at time: Date, relationship: String = "SCHEDULED") -> TripPrediction {
    TripPrediction(
      entityID: "1", tripID: "t1", routeID: "A", directionID: nil, startDate: "", startTime: "",
      scheduleRelationship: relationship, vehicleID: "v1", timestamp: nil, delay: nil,
      stops: [StopPrediction(stopID: "s1", sequence: 1, arrival: time, arrivalDelay: nil, departure: nil, departureDelay: nil, skipped: false)])
  }

  private let morning = WatchRule(id: "r1", stopID: "s1", days: [0, 1, 2, 3, 4], startMinute: 7 * 60 + 30, endMinute: 8 * 60 + 30)

  private func notices(
    _ rules: [WatchRule]? = nil, now: Date, predictions: [TripPrediction], vehicles: [VehicleSample]? = nil
  ) -> [WatchNotice] {
    CommuteWatch.notices(
      rules: rules ?? [morning], schedule: schedule, predictions: predictions, vehicles: vehicles ?? [bus()], now: now,
      lateAfter: 5 * 60, earlyAfter: 2 * 60, kinds: [.late, .early, .cancelled])
  }

  // MARK: The rule

  @Test func aRuleCoversTheBusesOfItsDaysAndHours() {
    #expect(morning.covers(at(8, 0), in: schedule.timeZone))  // Monday 08:00
    #expect(!morning.covers(at(9, 0), in: schedule.timeZone))  // after the hours
    #expect(!morning.covers(at(8, 0, day: 10), in: schedule.timeZone))  // Saturday
    #expect(WatchRule(stopID: "s1", days: [5], startMinute: 0, endMinute: 1439).covers(at(8, 0, day: 10), in: schedule.timeZone))
    #expect(WatchRule(stopID: "s1", days: [6], startMinute: 0, endMinute: 1439).covers(at(8, 0, day: 11), in: schedule.timeZone))
  }

  @Test func aRuleOpensHalfAnHourBeforeItsFirstBusAndStaysOpenForTheLastOneRunningLate() {
    let zone = schedule.timeZone
    #expect(!morning.isOpen(at: at(6, 59), in: zone))
    #expect(morning.isOpen(at: at(7, 0), in: zone))
    #expect(morning.isOpen(at: at(8, 50), in: zone))
    #expect(!morning.isOpen(at: at(8, 51), in: zone))
    #expect(!morning.isOpen(at: at(8, 0, day: 10), in: zone))
  }

  @Test func theNextOpeningSkipsTheDaysTheRiderDoesNotRide() throws {
    let zone = schedule.timeZone
    // Friday 2026-10-09 evening: the next weekday morning is Monday the 12th, at 07:00.
    #expect(morning.nextOpening(after: at(18, 0, day: 9), in: zone) == at(7, 0, day: 12))
    // Monday 05:00: the same morning.
    #expect(morning.nextOpening(after: at(5, 0), in: zone) == at(7, 0))
    #expect(WatchRule(stopID: "s1", days: [], enabled: true).nextOpening(after: at(5, 0), in: zone) == nil)
    var off = morning
    off.enabled = false
    #expect(off.nextOpening(after: at(5, 0), in: zone) == nil)
  }

  // MARK: What is worth telling

  @Test func aLateBusOfTheRuleIsTold() throws {
    let result = notices(now: at(7, 45), predictions: [prediction(at: at(8, 7))])
    let notice = try #require(result.first)
    #expect(result.count == 1)
    #expect(notice.kind == .late && notice.minutes == 7)
    #expect(notice.routeID == "A" && notice.stopID == "s1")
    #expect(notice.scheduled == at(8, 0) && notice.expected == at(8, 7))
    #expect(notice.id.hasPrefix("r1|"))
  }

  @Test func anEarlyBusAndACancelledOneAreToldToo() throws {
    #expect(try #require(notices(now: at(7, 45), predictions: [prediction(at: at(7, 57))]).first).minutes == -3)
    let cancelled = try #require(notices(now: at(7, 45), predictions: [prediction(at: at(8, 0), relationship: "CANCELED")]).first)
    #expect(cancelled.kind == .cancelled && cancelled.minutes == 0)
  }

  @Test func aBusThatIsNotOffEnoughIsNotMentioned() {
    #expect(notices(now: at(7, 45), predictions: [prediction(at: at(8, 3))]).isEmpty)  // 3 min late, 5 needed
    #expect(notices(now: at(7, 45), predictions: [prediction(at: at(7, 59))]).isEmpty)  // 1 min early, 2 needed
  }

  @Test func nothingIsSaidWhenThereIsNothingLive() {
    // No bus on the trip: the timetable is all there is.
    #expect(notices(now: at(7, 45), predictions: [prediction(at: at(8, 7))], vehicles: []).isEmpty)
    #expect(notices(now: at(7, 45), predictions: [], vehicles: [bus()]).isEmpty)
  }

  @Test func onlyTheRulesBusesInTheRulesHoursAreToldAbout() {
    let late = [prediction(at: at(8, 7))]
    #expect(notices([WatchRule(id: "x", stopID: "s1", startMinute: 6 * 60, endMinute: 7 * 60)], now: at(6, 40), predictions: late).isEmpty)
    #expect(notices([WatchRule(id: "x", stopID: "s1", routeIDs: ["B"])], now: at(7, 45), predictions: late).isEmpty)
    #expect(notices([WatchRule(id: "x", stopID: "s1", routeIDs: ["A"])], now: at(7, 45), predictions: late).count == 1)
    #expect(notices([WatchRule(id: "x", stopID: "s2")], now: at(7, 45), predictions: late).isEmpty)  // s2 is nobody's boarding stop
    #expect(notices([morning], now: at(7, 45, day: 10), predictions: late).isEmpty)  // Saturday
  }

  @Test func nothingIsToldBeforeTheRuleOpensOrAfterItCloses() {
    let late = [prediction(at: at(8, 7))]
    #expect(notices(now: at(6, 30), predictions: late).isEmpty)
    #expect(notices(now: at(9, 30), predictions: late).isEmpty)
  }

  @Test func aDisabledRuleSaysNothing() {
    var off = morning
    off.enabled = false
    #expect(notices([off], now: at(7, 45), predictions: [prediction(at: at(8, 7))]).isEmpty)
  }

  @Test func theKindsTheRiderTurnedOffAreLeftOut() {
    let result = CommuteWatch.notices(
      rules: [morning], schedule: schedule, predictions: [prediction(at: at(8, 7))], vehicles: [bus()], now: at(7, 45),
      lateAfter: 5 * 60, earlyAfter: 2 * 60, kinds: [.early, .cancelled])
    #expect(result.isEmpty)
  }

  // MARK: What to show

  private func notice(_ id: String, minutes: Int, kind: WatchNotice.Kind = .late, at minute: Int = 0) -> WatchNotice {
    WatchNotice(
      id: id, ruleID: "r1", stopID: "s1", routeID: "A", headsign: "East", kind: kind, scheduled: at(8, minute),
      expected: at(8, minute).addingTimeInterval(Double(minutes) * 60), minutes: minutes)
  }

  @Test func aNewNoticeIsShownOnceAndThenLeftAlone() {
    let first = CommuteWatch.plan(notices: [notice("a", minutes: 7)], delivered: [:], now: at(7, 45))
    #expect(first.plan.post.map(\.id) == ["a"])
    #expect(first.plan.refresh.isEmpty && first.plan.remove.isEmpty)
    let again = CommuteWatch.plan(notices: [notice("a", minutes: 7)], delivered: first.delivered, now: at(7, 46))
    #expect(again.plan == WatchPlan())
  }

  @Test func aNoticeThatChangedIsReplacedQuietlyNotShownAgain() {
    let first = CommuteWatch.plan(notices: [notice("a", minutes: 7)], delivered: [:], now: at(7, 45))
    let a = CommuteWatch.plan(notices: [notice("a", minutes: 8)], delivered: first.delivered, now: at(7, 46))
    #expect(a.plan == WatchPlan())  // one minute more: not worth a change
    let b = CommuteWatch.plan(notices: [notice("a", minutes: 10)], delivered: first.delivered, now: at(7, 47))
    #expect(b.plan.post.isEmpty && b.plan.refresh.map(\.minutes) == [10])
    let c = CommuteWatch.plan(notices: [notice("a", minutes: 0, kind: .cancelled)], delivered: first.delivered, now: at(7, 47))
    #expect(c.plan.refresh.map(\.kind) == [.cancelled])
  }

  @Test func aNoticeThatIsNoLongerTrueIsTakenAway() {
    let first = CommuteWatch.plan(notices: [notice("a", minutes: 7), notice("b", minutes: 6, at: 10)], delivered: [:], now: at(7, 45))
    let later = CommuteWatch.plan(notices: [notice("b", minutes: 6, at: 10)], delivered: first.delivered, now: at(7, 55))
    #expect(later.plan.remove == ["a"])
    #expect(later.delivered.keys.sorted() == ["b"])
  }

  @Test func openingTheAppAfterAWhileNeverShowsAPileOfNotices() {
    // Five buses are late at once: three are shown, the others follow as those pass.
    let many = (0..<5).map { notice("n\($0)", minutes: 9, at: $0 * 5) }
    let first = CommuteWatch.plan(notices: many, delivered: [:], now: at(7, 45))
    #expect(first.plan.post.map(\.id) == ["n0", "n1", "n2"])
    let next = CommuteWatch.plan(notices: Array(many.dropFirst(1)), delivered: first.delivered, now: at(7, 50))
    #expect(next.plan.remove == ["n0"])
    #expect(next.plan.post.map(\.id) == ["n3"])
  }

  @Test func theRecordOfWhatWasShownIsForgottenAfterAWhile() {
    let first = CommuteWatch.plan(notices: [notice("a", minutes: 7)], delivered: [:], now: at(7, 45))
    let much = CommuteWatch.plan(notices: [], delivered: first.delivered, now: at(7, 45).addingTimeInterval(7 * 3600))
    #expect(much.delivered.isEmpty)
  }
}
