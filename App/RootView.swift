import SwiftUI

struct RootView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.scenePhase) private var scenePhase

  /// Height of the stop and bus sheets in their resting position.
  private static let detailHeight: CGFloat = 320

  @State private var windowWidth: CGFloat = 0
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    let wide = model.isWide
    let panelShown = wide && WideLayout.showsPanel(mode: model.mode, sheet: model.sheet)
    let leading = panelShown ? WideLayout.leadingInset(forWidth: windowWidth) : 0
    ZStack(alignment: .top) {
      MapContainer(bottomInset: model.sheet?.isDetail == true && !wide ? Self.detailHeight : 0, leadingInset: leading, wide: wide)
        .ignoresSafeArea()
        .accessibilityHidden(model.mode != .map && !wide)
      if model.mode == .map || wide {
        VStack(spacing: 8) {
          // The two chips float over the map and cannot scroll, so they stop growing at the largest ordinary text size: beyond it
          // the focus chip fell apart into single letters. What they say is in the sheets (live summary, routes) at any size.
          StatusPill().dynamicTypeSize(...DynamicTypeSize.xxxLarge)
          // The first launch reads the timetable and draws every route: say so while the map has nothing but the basemap.
          if case .loading = model.phase { LoadingChip().dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
          if model.timetableMismatch != nil || model.timetableUpdating { TimetableChip().dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
          if model.focus.isActive { FocusChip().dynamicTypeSize(...DynamicTypeSize.xxxLarge) }
          if !model.routeChoices.isEmpty { RouteChooser() }
          if case .failed(let message) = model.phase { FailureBanner(message: message) }
        }
        .modifier(StatusColumnStyle(wide: wide, leading: max(leading, WideLayout.panelOrigin)))

        if !wide {
          MenuButton()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
            .padding(.leading, 12)
        }

        Controls()
          .frame(maxWidth: .infinity, alignment: .trailing)
          .padding(.top, 54)
          .padding(.trailing, 12)

        // A stop, a bus or a journey that was put away stays on the map; this is the way back to it.
        if model.mode == .map, model.sheet == nil, model.hasDock {
          Dock()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.trailing, 12)
            .padding(.bottom, 30)
        }
      }
      if wide {
        WideRail()
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .padding(.leading, WideLayout.railMargin)
          .padding(.top, 12)
        if panelShown {
          WidePanel(width: WideLayout.panelWidth(forWidth: windowWidth))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.leading, WideLayout.panelOrigin)
            .padding(.vertical, 12)
            .transition(.opacity)
        }
      } else {
        if model.mode == .info {
          InfoView().background(Color(.systemGroupedBackground).ignoresSafeArea())
        }
        if model.mode == .plan {
          PlanView().background(Color(.systemGroupedBackground).ignoresSafeArea())
        }
        if !model.menuOpen, model.mode == .map || !model.planPushed {
          EdgeSwipeArea()
        }
        MenuDrawer()
      }
    }
    .animation(.snappy(duration: 0.22), value: panelShown)
    .background(GeometryReader { Color.clear.preference(key: WindowWidthKey.self, value: $0.size.width) })
    .background { KeyboardShortcuts() }
    .onPreferenceChange(WindowWidthKey.self) { width in
      windowWidth = width
      model.isWide = WideLayout.isWide(width: width, horizontalSizeClass: sizeClass)
    }
    .onChange(of: sizeClass) { _, _ in model.isWide = WideLayout.isWide(width: windowWidth, horizontalSizeClass: sizeClass) }
    // Swiping a stop or bus sheet down puts it into the dock instead of losing it. The wide layout has a panel instead.
    .sheet(item: Binding(get: { model.isWide ? nil : model.sheet }, set: { if $0 == nil { model.minimizeSheet() } else { model.sheet = $0 } })) { sheet in
      switch sheet {
      case .stop(let id):
        StopSheet(stopID: id).modifier(DetailSheetStyle(height: Self.detailHeight))
      case .bus(let id):
        BusSheet(vehicleID: id).modifier(DetailSheetStyle(height: Self.detailHeight))
      case .trip(let id, let date):
        TripSheet(tripID: id, date: date).modifier(DetailSheetStyle(height: Self.detailHeight))
      case .journey:
        // Swiped down, the journey goes into the dock at the bottom of the map.
        JourneySheet().modifier(DetailSheetStyle(height: Self.detailHeight))
      case .settings:
        // Half height with the map still usable, so a change (colours, marker size) can be watched on the map.
        SettingsView()
          .locationDeniedAlert()
          .presentationDetents([.medium, .large])
          .presentationBackgroundInteraction(.enabled(upThrough: .medium))
          .presentationBackground(Color(.systemGroupedBackground))
      case .routes:
        RoutesSheet().presentationDetents([.medium, .large])
      case .search:
        SearchSheet().presentationDetents([.medium, .large])
      }
    }
    .confirmationDialog(
      model.droppedPin?.name ?? "", isPresented: Binding(get: { model.droppedPin != nil }, set: { if !$0 { model.droppedPin = nil } }),
      titleVisibility: .visible
    ) {
      Button("Directions to here") {
        if let pin = model.droppedPin { model.startDirections(to: pin) }
      }
      Button("Directions from here") {
        if let pin = model.droppedPin { model.startDirections(from: pin) }
      }
      Button("Cancel", role: .cancel) {}
    }
    .locationDeniedAlert()
    .preferredColorScheme(colorScheme)
    .onChange(of: model.settings.values.language) { _, language in LanguageState.shared.apply(language) }
    .onChange(of: scenePhase) { _, phase in
      model.setActive(phase != .background)
      if phase == .background { WatchBackground.schedule(wake: model.nextWatchWake()) }
    }
  }

  private var colorScheme: ColorScheme? {
    switch model.settings.values.appearance {
    case .system: nil
    case .light: .light
    case .dark: .dark
    }
  }
}

/// The status pill, focus chip and route chooser at the top: across the phone with 60 points at each side, or in the wide layout
/// centred over the part of the map the panel and the buttons leave free, and never wider than 560 points.
private struct StatusColumnStyle: ViewModifier {
  let wide: Bool
  let leading: CGFloat

  @ViewBuilder func body(content: Content) -> some View {
    if wide {
      content.frame(maxWidth: 560).padding(.top, 8).padding(.leading, leading).padding(.trailing, 72)
    } else {
      content.padding(.top, 8).padding(.horizontal, 60)
    }
  }
}

/// A bottom sheet that leaves the map usable above it.
private struct DetailSheetStyle: ViewModifier {
  let height: CGFloat

  func body(content: Content) -> some View {
    content
      // The map's buttons work with this sheet up, and an alert cannot come from the view under a sheet: it comes from the sheet.
      .locationDeniedAlert()
      .presentationDetents([.height(height), .large])
      .presentationBackgroundInteraction(.enabled(upThrough: .height(height)))
      .presentationDragIndicator(.visible)
      .presentationContentInteraction(.scrolls)
      .presentationBackground(Color(.systemBackground))
  }
}

private struct Controls: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    VStack(spacing: 10) {
      CircleButton(systemName: "magnifyingglass", label: "Find a stop") { model.sheet = .search }
      CircleButton(systemName: "line.3.horizontal.decrease", label: "Routes") { model.sheet = .routes }
      CircleButton(systemName: model.location.isAuthorized ? "location.fill" : "location", label: "My location") {
        model.locateMe()
      }
    }
  }
}

/// One line that says how current the buses on the map are. "Live" is only true to a point: positions are about
/// half a minute old when they arrive, so the line reports their age, not the time of the last request.
private struct StatusPill: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    @Bindable var model = model
    // Tapping it opens the details of the live feed (how old, how many buses, how many late) and a way to refresh.
    Button { model.liveSummaryOpen.toggle() } label: {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        let age = model.positionAge(at: context.date)
        let offline = model.isOffline
        let late = offline || model.liveFailing || (age ?? 0) > 90
        HStack(spacing: 8) {
          Circle().fill(model.lastLiveUpdate == nil && !offline ? Color.gray : (late ? Color.orange : Color.green)).frame(width: 8, height: 8)
          // One line whatever the numbers are: the text shrinks a little rather than wrapping.
          Text(LiveStatusText.pill(age: age, buses: model.vehicles.count, offline: offline, failing: model.liveFailing, late: late))
            .font(.footnote.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.regularMaterial, in: Capsule())
        .accessibilityElement(children: .combine)
      }
    }
    .buttonStyle(.plain)
    .accessibilityHint(Text("Shows details of the live buses"))
    .popover(isPresented: $model.liveSummaryOpen, attachmentAnchor: .point(.bottom), arrowEdge: .top) {
      LiveSummary().presentationCompactAdaptation(.popover)
    }
    .onChange(of: model.liveSummaryOpen) { _, open in if open { model.ensurePredictions() } }
  }
}

/// Says what the map is limited to, and lets the rider change the direction or go back to all routes.
/// A thin strip along the left edge: swiping right from it opens the menu, like the hamburger button.
private struct EdgeSwipeArea: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Color.clear
      .frame(width: 22)
      .frame(maxHeight: .infinity)
      .contentShape(Rectangle())
      .gesture(
        DragGesture(minimumDistance: 8)
          .onEnded { value in
            if value.translation.width > 40, abs(value.translation.height) < value.translation.width {
              withAnimation(.snappy(duration: 0.28)) { model.menuOpen = true }
            }
          }
      )
      .frame(maxWidth: .infinity, alignment: .leading)
      .ignoresSafeArea()
      .accessibilityHidden(true)
  }
}

/// Which route did you mean? Shown when a tap lands on lines of several routes.
private struct RouteChooser: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("Which route?").font(.footnote.weight(.semibold))
        Spacer()
        Button { model.routeChoices = [] } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
          .accessibilityLabel(Text("Close"))
      }
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          ForEach(model.routeChoices, id: \.self) { id in
            Button { model.focusRoute(id, direction: nil, fit: false) } label: {
              HStack(spacing: 6) {
                RouteBadge(routeID: id)
                if model.fleet(route: id).total > 0 {
                  FleetCounts(route: id)
                } else {
                  Text("0").font(.footnote.weight(.medium)).foregroundStyle(.secondary).monospacedDigit()
                    .accessibilityLabel(Text("0 buses now"))
                }
              }
              .padding(.horizontal, 8)
              .padding(.vertical, 4)
              .background(Color.primary.opacity(0.06), in: Capsule())
            }
            .buttonStyle(.plain)
          }
        }
      }
    }
    .padding(12)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
  }
}

/// Shown while the timetable is being read: the map is not blank by mistake, it is loading.
private struct LoadingChip: View {
  var body: some View {
    HStack(spacing: 8) {
      ProgressView().controlSize(.small)
      Text("Loading routes and stops…").font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 7)
    .background(.regularMaterial, in: Capsule())
    .accessibilityElement(children: .combine)
  }
}

/// Says that the buses on the map are not in the timetable in use (they would show as a bare letter), and what can be done.
private struct TimetableChip: View {
  @Environment(AppModel.self) private var model
  @State private var asking = false

  var body: some View {
    let mismatch = model.timetableMismatch
    Button {
      asking = true
    } label: {
      HStack(spacing: 8) {
        if model.timetableUpdating {
          ProgressView().controlSize(.small)
          Text("Updating the timetable…")
        } else {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
          Text("Buses do not match this timetable")
        }
      }
      .font(.footnote.weight(.medium)).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.75)
      .padding(.horizontal, 12)
      .padding(.vertical, 7)
      .background(.regularMaterial, in: Capsule())
    }
    .buttonStyle(.plain)
    .disabled(model.timetableUpdating)
    .confirmationDialog(
      L10n.string("The buses on the map are not in this timetable"), isPresented: $asking, titleVisibility: .visible
    ) {
      if let mismatch, let better = mismatch.better, let target = model.timetables.first(where: { $0.role == better }) {
        Button(L10n.string("Switch to the timetable of \(Self.period(target)) (\(mismatch.betterRate?.matched ?? 0) of \(mismatch.betterRate?.total ?? 0) buses match)")) {
          // The buses say which one is right, so this is not a pin: the next change of season still moves on by itself.
          Task { await model.switchTimetable(to: better, byHand: false) }
        }
      }
      Button("Update the timetable") { Task { _ = await model.updateTimetableByHand() } }
      // Not a cancel button: a dialog shown as a popover leaves those out, and the choice must stay on screen.
      Button("Keep this timetable") { model.dismissTimetableMismatch() }
    } message: {
      if let mismatch {
        Text("Only \(mismatch.activeRate.matched) of \(mismatch.activeRate.total) buses are in it. The City may have published a new timetable.")
      }
    }
  }

  private static func period(_ item: AppModel.StoredTimetable) -> String {
    guard let date = item.start else { return item.feedVersion }
    let components = DateComponents(year: date.value / 10_000, month: date.value / 100 % 100, day: date.value % 100)
    guard let value = Calendar(identifier: .gregorian).date(from: components) else { return item.feedVersion }
    return value.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(LanguageState.shared.locale))
  }
}

private struct FocusChip: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let focus = model.focus
    let single = focus.routes.count == 1 ? focus.routes.first : nil
    // A route with two directions or several destinations can be narrowed from the chip.
    let choices = single != nil && focus.label == nil && model.variants(of: single!).count > 1
    HStack(spacing: 8) {
      if model.focusReturn != nil {
        Button { model.returnFromFocus() } label: {
          Image(systemName: "chevron.backward.circle.fill").font(.title3).symbolRenderingMode(.hierarchical).foregroundStyle(.blue)
            .frame(width: 30, height: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Back"))
      }
      if choices, let single {
        // The whole chip opens the choices, not only the small arrows.
        Menu { choiceMenu(route: single, focus: focus) } label: {
          HStack(spacing: 8) {
            label(focus, single: single)
            Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.blue)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text("Choose a direction or destination"))
      } else {
        label(focus, single: single)
      }
      Button { model.clearFocus() } label: {
        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).frame(width: 30, height: 36).contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("Show all routes"))
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 2)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
  }

  private func label(_ focus: MapFocus, single: String?) -> some View {
    HStack(spacing: 8) {
      if let single { RouteBadge(routeID: single, compact: true) }
      VStack(alignment: .leading, spacing: 3) {
        Text(title(focus, single: single)).font(.footnote.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
        if let single, focus.label == nil {
          // Which way, how many buses, and how many of them are late (red), on time (green) and early (blue).
          ForEach(model.variants(of: single).map(\.direction).filter { focus.direction == nil || focus.direction == $0 }, id: \.self) { direction in
            directionLine(route: single, direction: direction, headsign: focus.headsign)
          }
          legend
        }
        if focus.isAlert {
          // The dashes are the only sign of a detour on the map: say what they mean, and what is not known.
          Text("Dashed line: the route has an alert. The city does not publish which streets a detour uses; see the details link.")
            .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  private func directionLine(route: String, direction: Int, headsign: String?) -> some View {
    HStack(spacing: 5) {
      Image(systemName: model.directionSymbol(route: route, direction: direction)).font(.caption2)
      Text(model.directionName(route: route, direction: direction)).font(.caption2).lineLimit(1)
      if model.fleet(route: route, direction: direction, headsign: headsign).total > 0 {
        FleetCounts(route: route, direction: direction, headsign: headsign)
      } else {
        Text(model.liveStatus(route: route, direction: direction).text).font(.caption2).lineLimit(1)
      }
    }
    .foregroundStyle(.secondary)
  }

  /// What the rings on the map mean.
  private var legend: some View {
    HStack(spacing: 10) {
      HStack(spacing: 4) {
        Circle().strokeBorder(Color.purple, lineWidth: 2).frame(width: 9, height: 9)
        Text("First stop")
      }
      HStack(spacing: 4) {
        Circle().strokeBorder(Color.primary, lineWidth: 2).frame(width: 9, height: 9)
        Text("Last stop")
      }
    }
    .font(.caption2)
    .foregroundStyle(.secondary)
  }

  /// Both directions, then each direction with its destinations underneath (D1, D2, ...).
  @ViewBuilder private func choiceMenu(route: String, focus: MapFocus) -> some View {
    Button { model.setFocusDirection(nil) } label: {
      Label("Both directions", systemImage: focus.direction == nil ? "checkmark" : "arrow.left.arrow.right")
    }
    ForEach(model.variants(of: route), id: \.direction) { variant in
      let patterns = model.patterns(of: route, direction: variant.direction)
      let wholeDirection = focus.direction == variant.direction && focus.headsign == nil
      Section(model.directionName(route: route, direction: variant.direction)) {
        Button { model.setFocusDirection(variant.direction) } label: {
          Label(
            patterns.isEmpty ? model.directionTitle(route: route, direction: variant.direction) : L10n.string("All destinations"),
            systemImage: wholeDirection ? "checkmark" : model.directionSymbol(route: route, direction: variant.direction))
        }
        ForEach(patterns) { pattern in
          Button { model.setFocusPattern(pattern) } label: {
            if focus.direction == pattern.direction, focus.headsign == pattern.headsign {
              Label(model.patternTitle(pattern), systemImage: "checkmark")
            } else {
              Text(model.patternTitle(pattern))
            }
          }
        }
      }
    }
  }

  private func title(_ focus: MapFocus, single: String?) -> String {
    if let label = focus.label { return label }
    guard let single else { return L10n.string("Showing only these routes") }
    if let direction = focus.direction {
      if let headsign = focus.headsign, let pattern = model.patterns(of: single, direction: direction).first(where: { $0.headsign == headsign }) {
        return model.patternTitle(pattern)
      }
      return model.directionTitle(route: single, direction: direction)
    }
    return L10n.string("Both directions")
  }
}

private struct FailureBanner: View {
  @Environment(AppModel.self) private var model
  let message: String

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text("The timetable could not be loaded").font(.footnote.weight(.semibold))
      Text(message).font(.caption).foregroundStyle(.secondary)
      Button("Try again") { Task { await model.retry() } }.font(.footnote.weight(.semibold))
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
  }
}
