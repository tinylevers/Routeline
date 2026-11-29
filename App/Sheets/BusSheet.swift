import RoutelineCore
import SwiftUI

/// One bus: where it is going next and when it gets there.
struct BusSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  let vehicleID: String

  var body: some View {
    NavigationStack {
      if let vehicle = model.vehicles.first(where: { $0.id == vehicleID }) {
        ScrollViewReader { proxy in
          VStack(spacing: 0) {
            header(vehicle)
            Divider()
            TimelineView(.periodic(from: .now, by: 10)) { context in
              let stops = model.tripStops(of: vehicle, now: context.date)
              let rows = TripStopRows(stops: stops)
              List {
                if model.offRouteVehicleIDs.contains(vehicle.id) {
                  Label("This bus is away from its usual route. A detour is likely.", systemImage: "arrow.triangle.turn.up.right.diamond")
                    .font(.subheadline).foregroundStyle(.orange)
                  ForEach(model.alerts(forRoute: vehicle.routeID)) { AlertRow(alert: $0) }
                }
                if vehicle.tripID.isEmpty {
                  idleNotice(vehicle)
                } else if stops.isEmpty {
                  Text("No stops are known for this bus.").foregroundStyle(.secondary)
                } else {
                  // Every stop to the terminal; the ones the bus has passed are grey.
                  Section("Stops") { rows }
                }
              }
              .listStyle(.plain)
              .task(id: vehicle.id) {
                await Task.yield()
                if let id = rows.anchorID { proxy.scrollTo(id, anchor: .top) }
              }
            }
          }
        }
        .navigationBarHidden(true)
      } else {
        ContentUnavailableView {
          Label("This bus is no longer reporting", systemImage: "bus")
        } actions: {
          Button("Close") { model.clearSelection() }
        }
      }
    }
  }

  private func header(_ vehicle: VehicleSample) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      // With large text the badge and the close button share a row, and the name and the details have the whole width.
      if typeSize.isAccessibilitySize {
        HStack(alignment: .top) {
          badge(vehicle)
          Spacer(minLength: 8)
          closeButton
        }
        titleColumn(vehicle)
      } else {
        HStack(alignment: .top, spacing: 12) {
          badge(vehicle)
          titleColumn(vehicle)
          Spacer(minLength: 8)
          closeButton
        }
      }
      if let stopID = model.returnStopID, let stop = model.schedule?.stops[stopID] {
        Button {
          model.selectStop(stopID)
        } label: {
          Label("Back to \(stop.name)", systemImage: "chevron.backward").font(.footnote.weight(.medium))
        }
      }
    }
    .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
  }

  @ViewBuilder private func badge(_ vehicle: VehicleSample) -> some View {
    if vehicle.tripID.isEmpty {
      Text("!").font(.subheadline.weight(.bold)).foregroundStyle(.white).frame(width: 34, height: 28)
        .background(Color.orange, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    } else {
      RouteBadge(routeID: vehicle.routeID)
    }
  }

  private var closeButton: some View {
    Button { model.clearSelection() } label: {
      Image(systemName: "xmark.circle.fill").font(.title3).symbolRenderingMode(.hierarchical).foregroundStyle(.secondary).frame(width: 36, height: 44)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text("Close"))
  }

  private func titleColumn(_ vehicle: VehicleSample) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(vehicle.tripID.isEmpty ? L10n.string("Not on a trip") : model.headsign(of: vehicle.tripID).prettyHeadsign)
        .font(.title3.weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
      // Every second: the age of the position is a clock, not something to compute once when the sheet opens.
      TimelineView(.periodic(from: .now, by: 1)) { context in
        let age = positionAge(vehicle, at: context.date)
        if typeSize.isAccessibilitySize {
          VStack(alignment: .leading, spacing: 0) {
            Text("Bus \(vehicle.vehicleID)")
            if let age { Text(age).monospacedDigit() }
          }
          .font(.footnote).foregroundStyle(.secondary)
        } else {
          HStack(spacing: 6) {
            Text("Bus \(vehicle.vehicleID)")
            if let age { Text("· \(age)").monospacedDigit() }
          }
          .font(.footnote).foregroundStyle(.secondary)
        }
      }
      if let seconds = model.vehicleDelays[vehicle.id], let label = TimeText.delay(Int(seconds.rounded())) {
        // How far this bus is from its timetable right now.
        Label(label, systemImage: "dot.radiowaves.left.and.right").font(.footnote.weight(.semibold)).foregroundStyle(tripDelayColor(Int(seconds.rounded())))
      }
      if !vehicle.tripID.isEmpty, let next = nextTrip(vehicle) {
        Text("Next trip: \(summary(of: next))").font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  /// A bus with no trip in the city's feed: it is not on a scheduled trip. If the trip updates already give it one, it is
  /// waiting for it (often at a terminal, about to go the other way).
  @ViewBuilder private func idleNotice(_ vehicle: VehicleSample) -> some View {
    if let next = nextTrip(vehicle) {
      Label("Waiting to start: \(summary(of: next))", systemImage: "clock").font(.subheadline)
      Text("Until then it is not taking passengers on a scheduled trip.").font(.footnote).foregroundStyle(.secondary)
    } else {
      Label("This bus is not on a scheduled trip, so do not count on boarding it.", systemImage: "exclamationmark.circle")
        .font(.subheadline).foregroundStyle(.orange)
    }
  }

  private func nextTrip(_ vehicle: VehicleSample) -> NextTrip? {
    guard let schedule = model.schedule else { return nil }
    return BusNextTrip.of(vehicle, predictions: model.predictions, schedule: schedule, now: Date())
  }

  /// "B Fitchburg/Caddis · Southbound · 3:08 PM at Capitol Square".
  private func summary(of next: NextTrip) -> String {
    let text = model.timeText()
    var parts = [(model.route(next.routeID)?.shortName ?? next.routeID) + " " + next.headsign.prettyHeadsign]
    if let way = model.tripDirection(next.tripID) { parts.append(way) }
    let stop = model.schedule?.stops[next.firstStopID]?.name
    parts.append(stop.map { "\(text.clock(next.departure)) @ \($0)" } ?? text.clock(next.departure))
    return parts.joined(separator: " · ")
  }

  private func positionAge(_ vehicle: VehicleSample, at now: Date) -> String? {
    guard let timestamp = vehicle.timestamp else { return nil }
    let seconds = max(0, Int(now.timeIntervalSince(timestamp)))
    return L10n.string("position \(seconds) s old")
  }
}
