import RoutelineCore
import SwiftUI

/// Find a stop by name or by the number printed on its sign.
struct SearchSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var query = ""
  /// The wide layout (with a keyboard): the result Return opens, moved by the arrow keys, and the field taking the keys at once.
  @State private var highlighted = 0
  @State private var searching = false

  var body: some View {
    NavigationStack {
      List {
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
          let favorites = model.settings.values.favoriteStops.compactMap { model.schedule?.stops[$0] }
          if !favorites.isEmpty { Section("Favorites") { ForEach(favorites) { row($0) } } }
          let recents = model.settings.values.recentStops.compactMap { model.schedule?.stops[$0] }
            .filter { !model.settings.isFavorite(stop: $0.id) }
          if !recents.isEmpty { Section("Recent") { ForEach(recents) { row($0) } } }
          let nearby = nearbyStops()
          if !nearby.isEmpty { Section("Nearby") { ForEach(nearby) { row($0) } } }
          if favorites.isEmpty, recents.isEmpty, nearby.isEmpty {
            Text("Search by stop name or stop number.").foregroundStyle(.secondary)
          }
        } else {
          let results = search(query)
          if results.isEmpty {
            ContentUnavailableView.search(text: query)
          } else {
            ForEach(Array(results.enumerated()), id: \.element.id) { index, stop in
              row(stop).listRowBackground(model.isWide && index == min(highlighted, results.count - 1) ? Color.accentColor.opacity(0.14) : nil)
            }
          }
        }
      }
      .navigationTitle(L10n.string("Find a stop"))
      .navigationBarTitleDisplayMode(.inline)
      .appSearchable(
        text: $query, prompt: L10n.string("Stop name or number"), isPresented: $searching, autoFocus: model.isWide,
        onMove: model.isWide ? { delta in highlighted = max(0, min(highlighted + delta, search(query).count - 1)) } : nil)
      .textInputAutocapitalization(.never)
      .onAppear { if model.isWide { searching = true } }
      .onChange(of: query) { _, _ in highlighted = 0 }
      .onSubmit(of: [.search, .text]) {
        guard model.isWide else { return }
        let results = search(query)
        if !results.isEmpty { choose(results[min(highlighted, results.count - 1)].id) }
      }
      .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { if model.isWide { model.sheet = nil } else { dismiss() } } } }
    }
  }

  private func row(_ stop: Stop) -> some View {
    let large = typeSize.isAccessibilitySize
    let badges = (model.routesByStop[stop.id] ?? []).prefix(8)
    // With large text the way the stop faces and its number go under the name instead of squeezing beside it.
    let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
    return Button {
      choose(stop.id)
    } label: {
      layout {
        VStack(alignment: .leading, spacing: 3) {
          Text(stop.name).font(.body).foregroundStyle(.primary)
          if large {
            FlowLayout(spacing: 4) { ForEach(Array(badges), id: \.self) { RouteBadge(routeID: $0, compact: true) } }
          } else {
            HStack(spacing: 4) { ForEach(Array(badges), id: \.self) { RouteBadge(routeID: $0, compact: true) } }
          }
        }
        if !large { Spacer(minLength: 8) }
        VStack(alignment: large ? .leading : .trailing, spacing: 2) {
          if let side = Compass.bound(stop.facing) {
            Label(side, systemImage: Compass.symbol(stop.facing)).font(.caption).foregroundStyle(.secondary)
          }
          if !stop.code.isEmpty { Text(stop.code).font(.caption).foregroundStyle(.secondary).monospacedDigit() }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  /// Opens the stop and puts the keyboard away: in the wide layout the panel changes in place, so nothing else would close it.
  private func choose(_ id: String) {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    model.selectStop(id)
  }

  private func search(_ query: String) -> [Stop] {
    guard let schedule = model.schedule else { return [] }
    let needle = query.trimmingCharacters(in: .whitespaces)
    let matches = schedule.stops.values.filter {
      $0.name.localizedStandardContains(needle) || $0.code.localizedCaseInsensitiveCompare(needle) == .orderedSame
        || $0.code.hasPrefix(needle)
    }
    return Array(matches.sorted { ($0.name, $0.code) < ($1.name, $1.code) }.prefix(60))
  }

  private func nearbyStops() -> [Stop] {
    guard let schedule = model.schedule, let here = model.location.location else { return [] }
    return schedule.stops.values
      .map { ($0, here.distance(from: .init(latitude: $0.latitude, longitude: $0.longitude))) }
      .filter { $0.1 < 800 }.sorted { $0.1 < $1.1 }.prefix(6).map(\.0)
  }
}
