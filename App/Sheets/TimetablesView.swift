import RoutelineCore
import SwiftUI

/// Settings > Data > Timetables: the timetables kept on the phone, which one is in use, how well the buses on the map fit each,
/// and the ways to change it by hand.
struct TimetablesView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var message: LocalizedStringKey?

  var body: some View {
    List {
      Section {
        ForEach(model.timetables) { row($0) }
        if model.timetables.isEmpty { Text("Loading the timetable…").foregroundStyle(.secondary) }
      } header: {
        Text("On this phone")
      } footer: {
        Text("Routeline keeps the timetable in use until the buses on the map belong to a newer one, then switches by itself. If the buses do not fit the one in use, the map says so and offers the others here.")
      }

      Section {
        LabeledContent("Switching") {
          Text(model.pinnedTimetable == nil ? "Automatic" : "Chosen by you")
            .foregroundStyle(model.pinnedTimetable == nil ? Color.secondary : Color.orange)
        }
        if model.pinnedTimetable != nil {
          Button("Choose automatically") { model.chooseTimetableAutomatically() }
            .disabled(model.timetableSwitching != nil)
        }
        if model.timetableSwitchFailed {
          Label("This timetable could not be put into use. The one before is still in use.", systemImage: "exclamationmark.triangle")
            .font(.footnote).foregroundStyle(.orange)
        }
      } footer: {
        if model.pinnedTimetable != nil {
          Text("You chose a timetable, so Routeline keeps it and does not switch by itself. If the buses stop fitting it, the map will say so.")
        } else {
          Text("Routeline switches by itself only when the buses on the map belong to a newer timetable. \"Use this one\" fixes your choice.")
        }
      }

      Section {
        Button {
          Task {
            switch await model.updateTimetableByHand() {
            case .updated: message = "Timetable updated."
            case .upToDate: message = "The timetable is up to date."
            case .failed: message = "Could not reach the server."
            }
          }
        } label: {
          HStack {
            Text("Check for a new timetable")
            if model.timetableUpdating { Spacer(); ProgressView() }
          }
        }
        .disabled(model.timetableUpdating || model.timetableSwitching != nil)
        if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
      }

      let gone = missingItems
      if gone.total > 0 {
        Section {
          if gone.stops > 0 { LabeledContent("Favorite stops", value: "\(gone.stops)") }
          if gone.buses > 0 { LabeledContent("My buses", value: "\(gone.buses)") }
          if gone.trips > 0 { LabeledContent("Saved trips", value: "\(gone.trips)") }
        } header: {
          Text("Not in this timetable")
        } footer: {
          Text("These use a stop that the timetable in use does not have (it was closed or renumbered). They are kept, and work again if the stop returns; choose another stop to replace them.")
        }
      }
    }
    .navigationTitle(L10n.string("Timetables"))
    .navigationBarTitleDisplayMode(.inline)
    .onAppear { model.inspectTimetables(true) }
    .onDisappear { model.inspectTimetables(false) }
  }

  private func row(_ item: AppModel.StoredTimetable) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      // At large text sizes the label goes under the dates; beside them it would squeeze the dates into four short lines.
      let inUse = Text("In use").font(.footnote.weight(.semibold)).foregroundStyle(.green)
      if typeSize.isAccessibilitySize {
        Text(period(item)).font(.body.weight(.medium))
        if item.role == .active { inUse }
      } else {
        HStack {
          Text(period(item)).font(.body.weight(.medium))
          Spacer()
          if item.role == .active { inUse }
        }
      }
      Text(item.feedVersion).font(.footnote).foregroundStyle(.secondary)
      Text(role(item.role)).font(.footnote).foregroundStyle(.secondary)
      if let rate = item.rate, rate.total > 0 {
        Text("Matches \(rate.matched) of \(rate.total) buses now").font(.footnote)
          .foregroundStyle(rate.share >= LinkHealth.healthyShare ? Color.green : Color.orange)
      }
      if model.timetableSwitching == item.role {
        HStack(spacing: 8) {
          ProgressView()
          Text("Putting it into use…").font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.top, 2)
      } else if item.role != .active {
        Button("Use this one") { Task { await model.switchTimetable(to: item.role) } }
          .buttonStyle(.borderless)
          .disabled(model.timetableSwitching != nil)
          .padding(.top, 2)
      }
    }
    .padding(.vertical, 2)
  }

  private func role(_ role: AppModel.TimetableRole) -> LocalizedStringKey {
    switch role {
    case .active: "The timetable Routeline uses now"
    case .next: "Kept for later (the City published it)"
    case .previous: "The one before"
    }
  }

  private func period(_ item: AppModel.StoredTimetable) -> String {
    func text(_ date: ServiceDate?) -> String {
      guard let date else { return "…" }
      let components = DateComponents(year: date.value / 10_000, month: date.value / 100 % 100, day: date.value % 100)
      guard let value = Calendar(identifier: .gregorian).date(from: components) else { return "\(date.value)" }
      return value.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(LanguageState.shared.locale))
    }
    return "\(text(item.start)) – \(text(item.end))"
  }

  /// Favourites, buses and saved trips that use a stop the timetable in use does not have.
  private var missingItems: (stops: Int, buses: Int, trips: Int, total: Int) {
    guard let schedule = model.schedule else { return (0, 0, 0, 0) }
    let values = model.settings.values
    let stops = values.favoriteStops.filter { schedule.stops[$0] == nil }.count
    let buses = values.watchRules.filter { schedule.stops[$0.stopID] == nil }.count
    func missing(_ end: StoredEnd) -> Bool { end.place?.stopID.map { schedule.stops[$0] == nil } ?? false }
    let trips = values.savedTrips.filter { missing($0.from) || missing($0.to) || $0.stops.contains { missing($0.end) } }.count
    return (stops, buses, trips, stops + buses + trips)
  }
}
