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
