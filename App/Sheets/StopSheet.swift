import RoutelineCore
import SwiftUI

/// The board for one stop: what is coming next, live where possible, and a way into the full timetable.
struct StopSheet: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(AppModel.self) private var model
  let stopID: String

  var body: some View {
    NavigationStack {
      if let stop = model.schedule?.stops[stopID] {
        VStack(spacing: 0) {
          header(stop)
          Divider()
          board
        }
        .navigationBarHidden(true)
        .navigationDestination(for: String.self) { id in TimetableView(stopID: id) }
        .navigationDestination(for: PunctualityTarget.self) { PunctualityDetail(target: $0) }
      } else {
        ContentUnavailableView("Stop not found", systemImage: "mappin.slash")
      }
    }
  }

  // MARK: Header

  private func header(_ stop: Stop) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      // With large text the buttons go on a row of their own, so that the name and the way the stop faces have the whole width
      // instead of what the three buttons leave.
      if typeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 6) {
          HStack(spacing: 0) {
            Spacer(minLength: 0)
            // The buttons are icons in frames of a fixed size: at the largest text sizes they would grow out of them and overlap.
            headerButtons(stop).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
          }
          titleColumn(stop)
        }
      } else {
        HStack(alignment: .top, spacing: 12) {
          titleColumn(stop)
          Spacer(minLength: 8)
          headerButtons(stop)
        }
      }
      let routes = model.visibleRoutes(atStop: stop.id)
      if !routes.isEmpty {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 6) { ForEach(routes, id: \.self) { RouteBadge(routeID: $0, compact: true) } }
        }
      }
    }
    .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 10)
  }

  /// The stop's name, and which way it faces and its number (and how far it is), under it.
  private func titleColumn(_ stop: Stop) -> some View {
    VStack(alignment: .leading, spacing: 3) {
    Text(stop.name).font(.title3.weight(.semibold)).lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
    // The same name is often used for the stops on both sides of a street: say which side this is. In a narrow panel
    // the words go on two lines rather than breaking "Eastbound" in the middle.
    let side = Compass.bound(stop.facing)
    let details = HStack(spacing: 6) {
      if !stop.code.isEmpty { Text("Stop \(stop.code)") }
      if let distance = distance(to: stop) { Text("· \(distance)") }
    }
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 6) {
        if let side {
          sideLabel(side, stop)
          Text("·")
        }
        details
      }
      VStack(alignment: .leading, spacing: 2) {
        if let side { sideLabel(side, stop) }
        details
      }
    }
    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
  }

  /// Directions, favourite and close.
  @ViewBuilder private func headerButtons(_ stop: Stop) -> some View {
        Button {
          model.startDirections(to: PlanPoint(name: stop.name, coordinate: Coordinate(latitude: stop.latitude, longitude: stop.longitude), stopID: stop.id))
        } label: {
          Image(systemName: "arrow.triangle.turn.up.right.circle.fill").font(.title2).symbolRenderingMode(.hierarchical)
            .foregroundStyle(Color.accentColor).frame(width: 40, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Directions to here"))
        Button { model.settings.toggleFavorite(stop: stop.id) } label: {
          Image(systemName: model.settings.isFavorite(stop: stop.id) ? "star.fill" : "star")
            .font(.title3).foregroundStyle(model.settings.isFavorite(stop: stop.id) ? Color.orange : .secondary)
            .frame(width: 44, height: 44)
        }
        .accessibilityLabel(model.settings.isFavorite(stop: stop.id) ? Text("Remove from favorites") : Text("Add to favorites"))
        Button { model.clearSelection() } label: {
          Image(systemName: "xmark.circle.fill").font(.title3).symbolRenderingMode(.hierarchical).foregroundStyle(.secondary).frame(width: 36, height: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Close"))
  }

  private func sideLabel(_ side: String, _ stop: Stop) -> some View {
    Label(side, systemImage: Compass.symbol(stop.facing)).foregroundStyle(.primary).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
  }

  private func distance(to stop: Stop) -> String? {
    guard let here = model.location.location else { return nil }
    let meters = here.distance(from: .init(latitude: stop.latitude, longitude: stop.longitude))
    return meters < 20_000 ? TimeText.distance(meters) : nil
  }

  // MARK: Board

  private var board: some View {
    ScrollViewReader { proxy in
      boardList(proxy)
    }
  }

  private static let boardTop = "board-top"

  /// Back to the departures around now: the list goes back to its first row as well as shrinking.
  private func backToNow(_ proxy: ScrollViewProxy) {
    model.resetBoard()
    Task { @MainActor in
      await Task.yield()
      withAnimation { proxy.scrollTo(Self.boardTop, anchor: .top) }
    }
  }

  private func boardList(_ proxy: ScrollViewProxy) -> some View {
    List {
      let alerts = model.alerts(forStop: stopID)
      if !alerts.isEmpty {
        Section {
          ForEach(alerts) { AlertRow(alert: $0) }
        }
      }
      let arrivals = model.boardArrivals
      earlierButtons(proxy).id(Self.boardTop)
      if arrivals.isEmpty {
        Text(LocalizedStringKey(model.schedule == nil ? "Loading timetable…" : "No buses are scheduled here soon."))
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading)
          .listRowSeparator(.hidden)
      } else {
        // A stop served in more than one direction (a terminus, a loop) says which way each bus goes.
        let ways = Dictionary(uniqueKeysWithValues: arrivals.map { ($0.id, model.tripDirection($0.tripID)) })
        let mixed = Set(ways.values.compactMap { $0 }).count > 1
        TimelineView(.periodic(from: .now, by: 10)) { context in
          let firstNotGone = arrivals.first { !$0.hasGone(at: context.date) }?.id
          let firstComing = arrivals.first { !$0.hasGone(at: context.date) && !$0.isUnconfirmed(at: context.date) }?.id
          let anyGone = arrivals.contains { $0.hasGone(at: context.date) }
          VStack(spacing: 0) {
            ForEach(arrivals) { arrival in
              // Where "now" is, when earlier departures are shown above it.
              if arrival.id == firstNotGone, anyGone { nowMarker(context.date) }
              if arrival.id == firstComing {
                if model.arrivalsAreLater {
                  Label("No more buses for a while. Service resumes:", systemImage: "moon.zzz")
                    .font(.footnote).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 10)
                }
              }
              ArrivalRow(arrival: arrival, now: context.date, direction: mixed ? ways[arrival.id] ?? nil : nil)
              if arrival.id != arrivals.last?.id { Divider() }
            }
          }
        }
        .listRowInsets(EdgeInsets())
      }
      HStack(spacing: 16) {
        Button { model.showLaterDepartures() } label: { Label("Later departures", systemImage: "chevron.down").font(.subheadline) }
          .buttonStyle(.borderless)
          .disabled(!model.canShowLaterDepartures)
        if model.boardIsExtended { backToNowButton(proxy) }
      }
      .frame(maxWidth: .infinity)
      reliabilitySection
      if model.hiddenArrivalCount > 0 || model.showHiddenRoutes, !model.hiddenRoutes.isEmpty {
        Toggle(isOn: Bindable(model).showHiddenRoutes) {
          Text("Show hidden routes").font(.footnote)
        }
        .onChange(of: model.showHiddenRoutes) { _, _ in model.refreshArrivals() }
      }
      NavigationLink(value: stopID) {
        Label("Full timetable", systemImage: "calendar.day.timeline.left")
      }
    }
    .listStyle(.plain)
    // Pulling the board down brings it back to the departures around now, with fresh data.
    .refreshable {
      backToNow(proxy)
      model.refreshNow()
      try? await Task.sleep(for: .seconds(1))
    }
  }
}

extension StopSheet {
  /// Earlier departures, above the board: the first tap shows the last hour, each further tap an hour more.
  @ViewBuilder fileprivate func earlierButtons(_ proxy: ScrollViewProxy) -> some View {
    HStack(spacing: 16) {
      Button { model.showEarlierDepartures() } label: {
        Label(model.boardEarlier == 0 ? "Earlier departures" : "Even earlier", systemImage: "chevron.up").font(.subheadline)
      }
      .buttonStyle(.borderless)
      if model.boardIsExtended { backToNowButton(proxy) }
    }
    .frame(maxWidth: .infinity)
  }

  /// Goes back to the departures around now, and to the top of the list.
  fileprivate func backToNowButton(_ proxy: ScrollViewProxy) -> some View {
    Button { backToNow(proxy) } label: { Label("Back to now", systemImage: "clock").font(.subheadline) }
      .buttonStyle(.borderless)
  }

  /// A line across the board at the current time.
  fileprivate func nowMarker(_ now: Date) -> some View {
    HStack(spacing: 8) {
      Rectangle().fill(Color.accentColor.opacity(0.5)).frame(height: 1)
      // The words keep the width they need (large text squeezed them to nothing between the two lines).
      Text("Now · \(model.timeText().clock(now))").font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor).monospacedDigit().fixedSize()
      Rectangle().fill(Color.accentColor.opacity(0.5)).frame(height: 1)
    }
    .padding(.horizontal, 16).padding(.vertical, 6)
  }

  /// How early, on time and late each route has been here at this time of day.
  @ViewBuilder fileprivate var reliabilitySection: some View {
    let routes = model.visibleRoutes(atStop: stopID)
    let matches = routes.compactMap { route in model.reliability(route: route, stop: stopID).map { (route, $0) } }
    if !matches.isEmpty {
      Section {
        // Touching a graph opens the history behind it.
        ForEach(matches, id: \.0) { route, match in
          NavigationLink(value: PunctualityTarget(route: route, stop: stopID, dayType: match.dayType, wholeRoute: match.scope == .route)) {
            ReliabilityRow(routeID: route, match: match)
          }
        }
      } header: {
        Text("Usually at this stop")
      } footer: {
        VStack(alignment: .leading, spacing: 6) {
          Text("Early means more than a minute before the timetable, late more than five minutes after. Ranges next to live times show where the bus turned up in 9 of 10 past cases for predictions this far ahead.")
          if model.punctuality.days < 7 {
            Text("Only \(model.punctuality.days) days have been recorded so far, so these numbers are rough. They improve as recordings accumulate.")
              .foregroundStyle(.orange)
          }
        }
        .font(.footnote)
      }
    } else if model.punctuality.days > 0, !routes.isEmpty {
      Text("Not enough history for this time yet.").font(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden)
    }
  }
}

struct ArrivalRow: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  let arrival: Arrival
  let now: Date
  /// The trip's direction ("Southbound"), shown only where a stop is served in more than one direction.
  var direction: String? = nil

  var body: some View {
    let text = model.timeText()
    // With the timetable's time first, the time at the right is the timetable's, and what is live (the countdown, how late
    // or early) goes under it: a live time never replaces the timetable's.
    let full = model.settings.values.showDelayDetails && model.settings.values.showScheduledTimes
    let gone = arrival.hasGone(at: now)
    Button {
      if let vehicle = arrival.vehicle {
        model.selectBus(vehicle.id)
      } else {
        model.selectTrip(arrival.tripID, on: arrival.serviceDate)
      }
    } label: {
      // Side by side, as a board should be compact; the destination and the live status wrap when the panel is narrow (the
      // iPad's is 340 points wide). With the largest text sizes the times go under them, so that nothing is squeezed.
      Group {
        if typeSize.isAccessibilitySize {
          VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
              RouteBadge(routeID: arrival.routeID)
              destination(large: true)
            }
            times(text, full: full, gone: gone).frame(maxWidth: .infinity, alignment: .trailing)
          }
        } else {
          HStack(spacing: 12) {
            RouteBadge(routeID: arrival.routeID)
            destination(large: false)
            Spacer(minLength: 8)
            times(text, full: full, gone: gone).fixedSize()
          }
        }
      }
      // A row keeps the height its text needs: the board is one list row, and a row that was given less would cut its lines.
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 16).padding(.vertical, 10)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .opacity(gone ? 0.6 : 1)
    .accessibilityElement(children: .combine)
  }
}

extension ArrivalRow {
  /// The destination, with the way a bus goes (at a terminus, where both directions stop) after it, and the live status under it.
  /// With `large` text the way goes under the destination instead, and every line may take as many lines as it needs.
  @ViewBuilder fileprivate func destination(large: Bool) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      let headsign = Text(arrival.headsign.prettyHeadsign).font(.body)
      let way = direction.map { Text($0).font(.caption).foregroundStyle(.secondary) }
      if large {
        headsign.fixedSize(horizontal: false, vertical: true)
        if let way { way.fixedSize(horizontal: false, vertical: true) }
      } else if let way {
        // Beside the destination when both fit on a line; under it, with the destination free to wrap, when they do not.
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            headsign.lineLimit(1)
            way.lineLimit(1)
          }
          VStack(alignment: .leading, spacing: 0) {
            headsign.fixedSize(horizontal: false, vertical: true)
            way.fixedSize(horizontal: false, vertical: true)
          }
        }
      } else {
        headsign.lineLimit(2)
      }
      LiveStatus(
        arrival: arrival, showDelay: model.settings.values.showDelayDetails, scheduled: nil, untracked: arrival.vehicle == nil,
        unconfirmed: arrival.isUnconfirmed(at: now), departed: arrival.hasGone(at: now))
    }
  }

  /// The right side of the row: the time of a bus that has gone, of a trip no bus has been seen on, the timetable's time with the
  /// live one under it, or the live time with its range.
  @ViewBuilder fileprivate func times(_ text: TimeText, full: Bool, gone: Bool) -> some View {
    if gone {
      Text(text.clock(arrival.expected)).font(.title3).foregroundStyle(.secondary).monospacedDigit()
    } else if arrival.isUnconfirmed(at: now) {
      unconfirmedTimes(text)
    } else if full {
      fullTimes(text)
    } else {
      VStack(alignment: .trailing, spacing: 1) {
        Text(text.arrival(arrival, now: now))
          .font(.title3.weight(arrival.status == .live ? .semibold : .regular)).monospacedDigit()
        if let window = model.window(for: arrival, now: now),
          let range = model.settings.values.arrivalStyle == .countdown && arrival.minutes(from: now) < 60
            ? TimeText.minuteRange(earliest: window.earliest, latest: window.latest, now: now)
            : text.clockRange(earliest: window.earliest, latest: window.latest)
        {
          // Where the bus has turned up in 9 of 10 past cases for a prediction this far ahead.
          Text(range).font(.caption).foregroundStyle(.secondary).monospacedDigit()
        } else if model.settings.values.arrivalStyle == .countdown, arrival.minutes(from: now) < 60 {
          Text(text.clock(arrival.expected)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
        }
      }
    }
  }
}

extension ArrivalRow {
  /// The right side of a trip whose time has passed with no bus seen: the timetable's time, and how long ago that was.
  @ViewBuilder fileprivate func unconfirmedTimes(_ text: TimeText) -> some View {
    VStack(alignment: .trailing, spacing: 1) {
      Text(text.clock(arrival.scheduled)).font(.title3).monospacedDigit()
      let minutes = Int(now.timeIntervalSince(arrival.scheduled) / 60)
      Text(minutes < 1 ? L10n.string("Due now") : L10n.string("Due \(minutes) min ago"))
        .font(.caption.weight(.semibold)).foregroundStyle(.orange).monospacedDigit()
    }
  }

  /// The right side of a row that leads with the timetable: its time, then, for a bus that is live (or soon due), the
  /// countdown to when it is expected, coloured by how late or early it is.
  @ViewBuilder fileprivate func fullTimes(_ text: TimeText) -> some View {
    VStack(alignment: .trailing, spacing: 1) {
      Text(text.clock(arrival.scheduled)).font(.title3).monospacedDigit()
      let minutes = arrival.minutes(from: now)
      if arrival.status == .live {
        // Live: when it is expected, as a countdown when near and as a clock time otherwise.
        let expected = model.settings.values.arrivalStyle == .countdown && minutes < 60 ? text.arrival(arrival, now: now) : text.clock(arrival.expected)
        Text(expected).font(.caption.weight(.semibold)).foregroundStyle(liveColor).monospacedDigit()
      } else if model.settings.values.arrivalStyle == .countdown, minutes < 60 {
        Text(text.arrival(arrival, now: now)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
      }
      if let window = model.window(for: arrival, now: now),
        let range = model.settings.values.arrivalStyle == .countdown && minutes < 60
          ? TimeText.minuteRange(earliest: window.earliest, latest: window.latest, now: now)
          : text.clockRange(earliest: window.earliest, latest: window.latest)
      {
        Text(range).font(.caption2).foregroundStyle(.secondary).monospacedDigit()
      }
    }
  }

  private var liveColor: Color {
    guard let delay = arrival.delay else { return .green }
    if delay > 300 { return .red }
    if delay > 90 { return .orange }
    if delay < -90 { return .blue }
    return .green
  }
}

/// A service alert such as a detour. The headline always shows; the details open on tap.
struct AlertRow: View {
  let alert: ServiceAlert
  @State private var expanded = false

  var body: some View {
    Button {
      if !alert.detail.isEmpty { withAnimation(.snappy) { expanded.toggle() } }
    } label: {
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        VStack(alignment: .leading, spacing: 4) {
          Text(alert.header).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
          if expanded, !alert.detail.isEmpty {
            Text(alert.detail).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.leading)
            if let url = alert.url {
              Link(destination: url) { Label("Detour details", systemImage: "arrow.up.right.square") }
                .font(.footnote.weight(.medium))
            }
          }
        }
        Spacer(minLength: 0)
        if !alert.detail.isEmpty {
          Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(.secondary)
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityHint(alert.detail.isEmpty ? Text("") : Text("Shows details"))
  }
}
