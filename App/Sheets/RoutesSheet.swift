import RoutelineCore
import SwiftUI

/// All routes: look at one on its own, hide the ones you never use, and keep favourites at the top.
struct RoutesSheet: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    NavigationStack {
      List {
        let favorites = model.orderedRoutes.filter { model.settings.isFavorite(route: $0.id) }
        if !favorites.isEmpty {
          Section("Favorites") { ForEach(favorites) { row($0) } }
        }
        Section {
          ForEach(model.orderedRoutes) { row($0) }
        } header: {
          Text("All routes")
        } footer: {
          Text("Tap a route, or one of its directions, to see only that and its stops. Use the switch to hide a route from the map. Swipe left on a route to be notified about it. Next to the bus: red is late (over 5 minutes), green on time, blue early (over 2 minutes). A triangle marks a route with an alert.")
        }
      }
      .navigationTitle(L10n.string("Routes"))
      .navigationBarTitleDisplayMode(.inline)
      .onAppear {
        model.refreshOutlooks()
        model.ensurePredictions()
      }
      .notificationsDeniedAlert()
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Menu {
            Button("Show all routes") { model.settings.values.hiddenRoutes = [] }
            Button("Hide all routes") { model.settings.values.hiddenRoutes = Set(model.orderedRoutes.map(\.id)) }
          } label: { Label("More", systemImage: "ellipsis.circle") }
        }
        ToolbarItem(placement: .topBarTrailing) { Button("Done") { if model.isWide { model.sheet = nil } else { dismiss() } } }
      }
    }
  }

  /// How many buses are running, with how many of them are late, on time and early, to the right of the name; nothing
  /// when there are none (the reason goes under the name instead).
  @ViewBuilder private func count(route: String, direction: Int?) -> some View {
    FleetCounts(route: route, direction: direction)
  }

  /// Why there are no buses (not running today, between trips, ...): nothing is wrong, but it is worth a line.
  @ViewBuilder private func reason(route: String, direction: Int?) -> some View {
    let status = model.liveStatus(route: route, direction: direction)
    if !status.isRunning {
      Text(status.text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
  }

  private var alertIcon: some View {
    Image(systemName: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange).accessibilityLabel(Text("Alert"))
  }

  /// One route: a header that shows both directions, and one line per direction (they often use different streets).
  /// The number of buses sits at the right of each line, so that a row takes two or three lines, not six.
  private func row(_ route: Route) -> some View {
    let hidden = model.settings.values.hiddenRoutes.contains(route.id)
    let variants = model.variants(of: route.id)
    let focused = model.focus.routes == [route.id]
    let large = typeSize.isAccessibilitySize
    // With large text the switch goes under the route instead of taking the width the name needs.
    let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
    let shown = Binding(get: { !hidden }, set: { model.settings.setRoute(route.id, hidden: !$0) })
    return layout {
      VStack(alignment: .leading, spacing: large ? 16 : 6) {
        Button {
          model.settings.setRoute(route.id, hidden: false)
          model.focusRoute(route.id)
          dismiss()
        } label: {
          HStack(alignment: .top, spacing: 12) {
            RouteBadge(routeID: route.id)
            VStack(alignment: .leading, spacing: 2) {
              let name = Text(route.longName.isEmpty ? L10n.string("Both directions") : route.longName).font(.subheadline)
                .foregroundStyle(focused && model.focus.direction == nil ? Color.blue : Color.primary)
              let alert = model.alertRouteIDs.contains(route.id)
              if large {
                name
                HStack(spacing: 6) {
                  if alert { alertIcon }
                  count(route: route.id, direction: nil)
                }
              } else {
                HStack(spacing: 6) {
                  name.lineLimit(2)
                  if alert { alertIcon }
                  Spacer(minLength: 4)
                  count(route: route.id, direction: nil)
                }
              }
              reason(route: route.id, direction: nil)
              if model.liveStatus(route: route.id, direction: nil).isRunning, let match = model.reliability(route: route.id, stop: nil) {
                Text("Usually \(Int((match.cell.onTimeShare * 100).rounded()))% on time right now").font(.caption).foregroundStyle(.secondary)
              }
            }
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        ForEach(variants, id: \.direction) { variant in
          Button {
            model.settings.setRoute(route.id, hidden: false)
            model.focusRoute(route.id, direction: variant.direction)
            dismiss()
          } label: {
            VStack(alignment: .leading, spacing: 2) {
              let title = Label(model.directionTitle(route: route.id, direction: variant.direction), systemImage: model.directionSymbol(route: route.id, direction: variant.direction))
                .font(.footnote)
                .multilineTextAlignment(.leading)
                .foregroundStyle(focused && model.focus.direction == variant.direction ? Color.blue : Color.primary)
              if large {
                title
                count(route: route.id, direction: variant.direction)
              } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                  title.lineLimit(1)
                  Spacer(minLength: 4)
                  count(route: route.id, direction: variant.direction)
                }
              }
              reason(route: route.id, direction: variant.direction).padding(.leading, 26)
            }
            .padding(.leading, large ? 12 : 46)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
      .opacity(hidden ? 0.4 : 1)
      if large {
        Toggle("Show \(route.shortName) on the map", isOn: shown)
      } else {
        Toggle("Show \(route.shortName) on the map", isOn: shown).labelsHidden()
      }
    }
    .swipeActions(edge: .leading) {
      Button {
        model.settings.toggleFavorite(route: route.id)
      } label: {
        model.settings.isFavorite(route: route.id) ? Label("Unfavorite", systemImage: "star.slash") : Label("Favorite", systemImage: "star")
      }
      .tint(.orange)
    }
  }
}
