import Foundation
import Testing

@testable import RoutelineCore

@Suite struct StoppedBusTests {
  private let start = Date(timeIntervalSince1970: 1_800_000_000)

  private func report(
    speed: Double?, at seconds: TimeInterval = 0, lat: Double = 43.07, trip: String = "t1", timestamped: Bool = true
  ) -> VehicleSample {
    VehicleSample(
      entityID: "v1", vehicleID: "v1", label: "", tripID: trip, routeID: "A", directionID: nil, startDate: "",
      latitude: lat, longitude: -89.4, bearing: nil, speed: speed, timestamp: timestamped ? start.addingTimeInterval(seconds) : nil,
      currentStopSequence: nil, stopID: "")
  }

  @Test func aBusThatStoppedAfterMovingIsAboutToLeave() {
    #expect(StoppedBus.isProbablyLeaving(previous: report(speed: 8), current: report(speed: 0, at: 30)))
    // Standing now, and the earlier report was a different place: it has been moving in between.
    let later = report(speed: 0, at: 30, lat: 43.0705)  // about 55 m north
    #expect(StoppedBus.isProbablyLeaving(previous: report(speed: 0), current: later))
  }

  @Test func aBusThatWasAlreadyStandingStaysWhereItIs() {
    #expect(!StoppedBus.isProbablyLeaving(previous: report(speed: 0), current: report(speed: 0, at: 30)))
    // A few metres of GPS noise is not movement.
    #expect(!StoppedBus.isProbablyLeaving(previous: report(speed: 0), current: report(speed: 0, at: 30, lat: 43.07002)))
  }

  @Test func onlyWhatTheDataCanSayIsEstimated() {
    // A moving bus is the dead reckoning's business, not this one.
    #expect(!StoppedBus.isProbablyLeaving(previous: report(speed: 8), current: report(speed: 7, at: 30)))
    // No earlier report (the first time a bus is seen), or the earlier one is too old to count.
    #expect(!StoppedBus.isProbablyLeaving(previous: nil, current: report(speed: 0)))
    #expect(!StoppedBus.isProbablyLeaving(previous: report(speed: 8), current: report(speed: 0, at: 200)))
    // Not on a trip: out of service or waiting.
    #expect(!StoppedBus.isProbablyLeaving(previous: report(speed: 8), current: report(speed: 0, at: 30, trip: "")))
    #expect(!StoppedBus.isProbablyLeaving(previous: report(speed: 8, trip: ""), current: report(speed: 0, at: 30)))
    // A report without a speed is not a report of standing; without timestamps the gap cannot be judged and is not held against it.
    #expect(!StoppedBus.isProbablyLeaving(previous: report(speed: 8), current: report(speed: nil, at: 30)))
    #expect(StoppedBus.isProbablyLeaving(previous: report(speed: 8, timestamped: false), current: report(speed: 0, timestamped: false)))
  }

  @Test func theDistanceFollowsWhatWasMeasured() {
    #expect(StoppedBus.creepDistance(after: 0) == 0)
    #expect(StoppedBus.creepDistance(after: 9.9) == 0)
    #expect(abs(StoppedBus.creepDistance(after: 30) - 75) < 0.001)
    #expect(abs(StoppedBus.creepDistance(after: 60) - 245) < 0.001)
    // Rising all the way, and never past the cap.
    var last = -1.0
    for seconds in stride(from: 0.0, through: 200, by: 5) {
      let distance = StoppedBus.creepDistance(after: seconds)
      #expect(distance >= last)
      #expect(distance <= StoppedBus.maxCreep)
      last = distance
    }
    #expect(StoppedBus.creepDistance(after: 1_000) == StoppedBus.maxCreep)
  }
}
