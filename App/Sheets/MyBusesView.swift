import RoutelineCore
import SwiftUI

/// Settings > Notifications > the icon next to "Notify me about my buses": the buses the rider takes (each a stop, the routes
/// they take from it, and the days and hours), and when to be told about them. Only the buses that call at a stop in those
/// hours are ever told about.
struct NotificationSettingsView: View {
  @Environment(AppModel.self) private var model
  @State private var editing: WatchRule?

  var body: some View {
    @Bindable var settings = model.settings
    let rules = settings.values.watchRules
    Form {
      Section {
        Toggle("Notify me about my buses", isOn: Binding(
          get: { settings.values.watchEnabled },
          set: { on in Task { await model.setWatchEnabled(on) } }))
      } footer: {
        Text("You choose the buses: a stop, the routes you take from it, and the days and hours. Routeline tells you when one of them is late, early or cancelled, and when the city posts an alert for its route, with one notification for each bus that changes as the bus does and goes away when it has passed. It looks while the app is open and, when iOS allows it, in the background around your hours; there is no server behind this, so iOS decides when that happens, and a notification can come late or not at all. Late means more than \(settings.values.watchLateMinutes) minutes behind the timetable, early more than \(settings.values.watchEarlyMinutes) minutes ahead.")
      }

      if settings.values.watchEnabled {
        Section {
          ForEach(rules) { rule in
            Button { editing = rule } label: { MyBusRow(rule: rule) }
              .buttonStyle(.plain)
          }
          .onDelete { offsets in
            for index in offsets { model.deleteRule(rules[index].id) }
          }
          Button { editing = WatchRule(stopID: "") } label: {
            Label("Add a bus", systemImage: "plus.circle.fill")
          }
        } header: {
          Text("My buses")
        } footer: {
          Text("A bus is a stop with the routes, days and hours you take it. You are told about the buses that call there in those hours, and about nothing else.")
        }

        Section {
          Toggle("A bus is running late", isOn: $settings.values.watchLate)
          if settings.values.watchLate {
            Picker("Late after", selection: $settings.values.watchLateMinutes) {
              ForEach(Preferences.watchLateChoices, id: \.self) { Text("\($0) min").tag($0) }
            }
          }
          Toggle("A bus is running early", isOn: $settings.values.watchEarly)
          if settings.values.watchEarly {
            Picker("Early after", selection: $settings.values.watchEarlyMinutes) {
              ForEach(Preferences.watchEarlyChoices, id: \.self) { Text("\($0) min").tag($0) }
            }
          }
          Toggle("A detour or other alert", isOn: $settings.values.watchAlerts)
        } header: {
          Text("Tell me when")
        } footer: {
          Text("A cancelled bus is always told.")
        }
      }
    }
    .navigationTitle(L10n.string("Notifications"))
    .navigationBarTitleDisplayMode(.inline)
    .sheet(item: $editing) { rule in
      WatchRuleEditor(rule: rule, isNew: !rules.contains { $0.id == rule.id })
    }
    .notificationsDeniedAlert()
  }
}

/// A stop's name with the way its buses go. Two stops of one name on either side of a street are told apart by it.
private struct StopLine: View {
  let stop: Stop?
  var fallback = ""
  var showsCode = false

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(stop?.name ?? fallback).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(2)
      HStack(spacing: 8) {
        if let side = Compass.bound(stop?.facing) { Label(side, systemImage: Compass.symbol(stop?.facing)) }
        if showsCode, let code = stop?.code { Text(code) }
      }
      .font(.caption).foregroundStyle(.secondary)
    }
  }
}

private struct MyBusRow: View {
  @Environment(AppModel.self) private var model
  let rule: WatchRule

  var body: some View {
    let routes = rule.routeIDs.isEmpty ? (model.routesByStop[rule.stopID] ?? []) : rule.routeIDs
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 4) {
        StopLine(stop: model.schedule?.stops[rule.stopID], fallback: rule.stopID)
        HStack(spacing: 4) {
          ForEach(routes.prefix(6), id: \.self) { RouteBadge(routeID: $0, compact: true) }
          if routes.count > 6 { Text(verbatim: "+\(routes.count - 6)").font(.caption).foregroundStyle(.secondary) }
        }
        Text(verbatim: "\(WatchRuleText.days(rule.days)) · \(WatchRuleText.hours(rule))").font(.caption).foregroundStyle(.secondary)
      }
      Spacer(minLength: 8)
      Toggle("On", isOn: Binding(
        get: { rule.enabled },
        set: { on in
          guard let index = model.settings.values.watchRules.firstIndex(where: { $0.id == rule.id }) else { return }
          model.settings.values.watchRules[index].enabled = on
          Task { await model.evaluateWatch() }
        }))
        .labelsHidden()
    }
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }
}

/// The words for a rule's days and hours.
enum WatchRuleText {
  static func days(_ days: [Int]) -> String {
    let set = Set(days)
    if set == [0, 1, 2, 3, 4] { return L10n.string("Weekdays") }
    if set == [5, 6] { return L10n.string("Weekends") }
    if set.count == 7 { return L10n.string("Every day") }
    if set.isEmpty { return L10n.string("No days") }
    return set.sorted().map { shortDay($0) }.joined(separator: ", ")
  }

  /// Monday = 0 ... Sunday = 6, as the rules count them.
  static func shortDay(_ day: Int) -> String { symbols(\.shortWeekdaySymbols)[(day + 1) % 7] }
  static func veryShortDay(_ day: Int) -> String { symbols(\.veryShortWeekdaySymbols)[(day + 1) % 7] }
  static func fullDay(_ day: Int) -> String { symbols(\.weekdaySymbols)[(day + 1) % 7] }

  private static func symbols(_ keyPath: KeyPath<Calendar, [String]>) -> [String] {
    var calendar = Calendar(identifier: .gregorian)
    calendar.locale = LanguageState.shared.locale
    return calendar[keyPath: keyPath]
  }

  static func hours(_ rule: WatchRule) -> String { "\(time(rule.startMinute))–\(time(rule.endMinute))" }

  /// A time of day, in minutes after midnight, as the phone writes times (12 or 24 hours).
  static func time(_ minute: Int) -> String {
    let formatter = DateFormatter()
    formatter.locale = LanguageState.shared.locale
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.timeStyle = .short
    formatter.dateStyle = .none
    return formatter.string(from: Date(timeIntervalSince1970: Double(minute) * 60))
  }
}

/// Adding or changing one of the rider's buses.
struct WatchRuleEditor: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @State private var rule: WatchRule
  @State private var query = ""
  let isNew: Bool

  init(rule: WatchRule, isNew: Bool) {
    _rule = State(initialValue: rule)
    self.isNew = isNew
  }

  private var valid: Bool { !rule.stopID.isEmpty && !rule.days.isEmpty && rule.startMinute < rule.endMinute }

  var body: some View {
    NavigationStack {
      Form {
        stopSection
        if !rule.stopID.isEmpty { routesSection }
        Section {
          HStack(spacing: 6) {
            ForEach(0..<7, id: \.self) { day in dayButton(day) }
          }
          .frame(maxWidth: .infinity)
        } header: {
          Text("Days")
        }
        Section {
          DatePicker("From", selection: minuteBinding(\.startMinute), displayedComponents: .hourAndMinute)
          DatePicker("To", selection: minuteBinding(\.endMinute), displayedComponents: .hourAndMinute)
        } header: {
          Text("Hours")
        } footer: {
          Text(LocalizedStringKey(
            rule.startMinute < rule.endMinute
              ? "You are told about the buses that call at the stop between these times, from half an hour before the first one."
              : "The end has to be after the start."))
        }
        if !isNew {
          Section {
            Button("Delete this bus", role: .destructive) {
              model.deleteRule(rule.id)
              dismiss()
            }
          }
        }
      }
      .navigationTitle(isNew ? L10n.string("Add a bus") : L10n.string("Edit bus"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button("Save") {
            Task { if await model.saveRule(rule) { dismiss() } }
          }
          .disabled(!valid)
        }
      }
    }
    .notificationsDeniedAlert()
  }

  // MARK: Stop

  @ViewBuilder private var stopSection: some View {
    Section {
      if rule.stopID.isEmpty {
        TextField("Stop name or number", text: $query).autocorrectionDisabled()
        ForEach(candidates()) { stop in
          Button {
            rule.stopID = stop.id
            rule.routeIDs = []
            query = ""
          } label: {
            HStack(spacing: 8) {
              StopLine(stop: stop, showsCode: true)
              Spacer(minLength: 8)
              ForEach((model.routesByStop[stop.id] ?? []).prefix(4), id: \.self) { RouteBadge(routeID: $0, compact: true) }
            }
          }
        }
      } else {
        HStack {
          StopLine(stop: model.schedule?.stops[rule.stopID], fallback: rule.stopID, showsCode: true)
          Spacer()
          Button("Change") {
            rule.stopID = ""
            rule.routeIDs = []
          }
        }
      }
    } header: {
      Text("Stop")
    }
  }

  /// What to offer: matches for what is typed, else the favourite and recent stops.
  private func candidates() -> [Stop] {
    guard let schedule = model.schedule else { return [] }
    let needle = query.trimmingCharacters(in: .whitespaces)
    if needle.isEmpty {
      let values = model.settings.values
      var seen = Set<String>()
      return (values.favoriteStops + values.recentStops).compactMap { id in
        guard seen.insert(id).inserted else { return nil }
        return schedule.stops[id]
      }.prefix(8).map { $0 }
    }
    let matches = schedule.stops.values.filter {
      $0.name.localizedStandardContains(needle) || $0.code.localizedCaseInsensitiveCompare(needle) == .orderedSame || $0.code.hasPrefix(needle)
    }
    return Array(matches.sorted { ($0.name, $0.code) < ($1.name, $1.code) }.prefix(20))
  }

  // MARK: Routes

  @ViewBuilder private var routesSection: some View {
    let routes = (model.routesByStop[rule.stopID] ?? []).sorted { (model.route($0)?.shortName ?? $0).localizedStandardCompare(model.route($1)?.shortName ?? $1) == .orderedAscending }
    Section {
      ForEach(routes, id: \.self) { id in
        let selected = rule.routeIDs.contains(id)
        Button {
          if selected { rule.routeIDs.removeAll { $0 == id } } else { rule.routeIDs.append(id) }
          if Set(rule.routeIDs) == Set(routes) { rule.routeIDs = [] }  // all of them is the same as none chosen
        } label: {
          HStack(spacing: 12) {
            RouteBadge(routeID: id)
            Text(model.route(id)?.longName ?? "").font(.subheadline).foregroundStyle(.primary).lineLimit(1)
            Spacer()
            if selected || rule.routeIDs.isEmpty {
              Image(systemName: selected ? "checkmark.circle.fill" : "circle.dashed").foregroundStyle(selected ? Color.accentColor : Color.secondary)
            }
          }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
      }
    } header: {
      Text("Routes")
    } footer: {
      Text("Choose the routes you take from this stop. With none chosen, every route that calls here counts.")
    }
  }

  // MARK: Days and hours

  private func dayButton(_ day: Int) -> some View {
    let selected = rule.days.contains(day)
    return Button {
      if selected { rule.days.removeAll { $0 == day } } else { rule.days.append(day) }
    } label: {
      Text(WatchRuleText.veryShortDay(day))
        .font(.subheadline.weight(.semibold))
        .frame(width: 38, height: 38)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .background(selected ? Color.accentColor : Color.secondary.opacity(0.15), in: Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(WatchRuleText.fullDay(day)))
    .accessibilityAddTraits(selected ? .isSelected : [])
    .frame(maxWidth: .infinity)
  }

  /// A time of day as the picker wants it: a date on a fixed day, read back as minutes after midnight in the same calendar.
  private func minuteBinding(_ keyPath: WritableKeyPath<WatchRule, Int>) -> Binding<Date> {
    let calendar = Calendar.current
    return Binding(
      get: { calendar.date(byAdding: .minute, value: rule[keyPath: keyPath], to: calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))) ?? Date() },
      set: { date in
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        rule[keyPath: keyPath] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
      })
  }
}
