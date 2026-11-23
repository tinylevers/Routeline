import BackgroundTasks
import Foundation
import RoutelineCore
import SwiftUI
import UserNotifications

/// Tells the rider when one of their buses is late, early or cancelled, and when the city posts an alert for its route.
///
/// These are local notifications: no server and no paid developer account are involved, so they are only as timely as
/// the app's own checks. Routeline checks every time the live feed updates while it is open, and, when iOS allows it, in the
/// background around the hours the rider takes their buses (see `WatchBackground`). Each bus has one notification, which is
/// changed in place while its delay changes and taken away when the bus recovers or has gone.
@MainActor
final class WatchNotifier {
  private let defaults: UserDefaults
  private let key = "watch.ledger.v1"
  private let deliveredKey = "watch.delivered.v1"
  private var ledger: WatchLedger
  /// The notices that are on the screen or in the Notification Centre, by id.
  private var delivered: [String: DeliveredNotice]

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    ledger = (defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(WatchLedger.self, from: $0) }) ?? WatchLedger()
    delivered = (defaults.data(forKey: deliveredKey).flatMap { try? JSONDecoder().decode([String: DeliveredNotice].self, from: $0) }) ?? [:]
  }

  private func save() {
    if let data = try? JSONEncoder().encode(ledger) { defaults.set(data, forKey: key) }
    if let data = try? JSONEncoder().encode(delivered) { defaults.set(data, forKey: deliveredKey) }
  }

  private static func identifier(_ noticeID: String) -> String { "routeline.watch.\(noticeID)" }

  /// Shows, changes and takes away the notifications for the rider's buses so that they match `notices`. A new one rings; one
  /// that only changes is replaced quietly (no banner, no sound); at most `CommuteWatch.mostAtOnce` are up at a time.
  func deliver(
    notices: [WatchNotice], now: Date, route: (String) -> (name: String, fillHex: String), stopName: (String) -> String, zone: TimeZone
  ) async {
    let result = CommuteWatch.plan(notices: notices, delivered: delivered, now: now)
    delivered = result.delivered
    save()
    let center = UNUserNotificationCenter.current()
    if !result.plan.remove.isEmpty {
      let identifiers = result.plan.remove.map(Self.identifier)
      center.removeDeliveredNotifications(withIdentifiers: identifiers)
      center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }
    guard !(result.plan.post.isEmpty && result.plan.refresh.isEmpty),
      await center.notificationSettings().authorizationStatus == .authorized
    else { return }
    for (notice, quiet) in result.plan.post.map({ ($0, false) }) + result.plan.refresh.map({ ($0, true) }) {
      let style = route(notice.routeID)
      let text = Self.text(for: notice, routeName: style.name, stopName: stopName(notice.stopID), zone: zone)
      let content = UNMutableNotificationContent()
      content.title = text.title
      content.body = text.body
      content.threadIdentifier = "routeline.watch.\(notice.ruleID)"
      if quiet {
        content.interruptionLevel = .passive
        content.userInfo = ["refresh": true]
      } else {
        content.sound = .default
      }
      if notice.kind != .cancelled {
        if let url = NotificationBadge.file(label: style.name + notice.patternNumber, fillHex: style.fillHex, minutes: notice.minutes),
          let attachment = try? UNNotificationAttachment(identifier: "badge", url: url, options: nil)
        {
          content.attachments = [attachment]
        }
      }
      try? await center.add(UNNotificationRequest(identifier: Self.identifier(notice.id), content: content, trigger: nil))
    }
  }

  /// The words of a notification about one of the rider's buses: the route with its pattern number and how far it is from the
  /// timetable in the title ("D2 · 13 min late"), the destination and then the stop with the times in the body.
  nonisolated static func text(for notice: WatchNotice, routeName: String, stopName: String, zone: TimeZone) -> (title: String, body: String) {
    let formatter = DateFormatter()
    formatter.locale = LanguageState.shared.locale
    formatter.timeZone = zone
    formatter.timeStyle = .short
    formatter.dateStyle = .none
    let scheduled = formatter.string(from: notice.scheduled)
    let minutes = abs(notice.minutes)
    let phrase: String
    var times = L10n.string("\(stopName) · timetable \(scheduled)")
    switch notice.kind {
    case .late:
      phrase = L10n.string("\(minutes) min late")
      times = L10n.string("\(stopName) · due \(formatter.string(from: notice.expected)), timetable \(scheduled)")
    case .early:
      phrase = L10n.string("\(minutes) min early")
      times = L10n.string("\(stopName) · due \(formatter.string(from: notice.expected)), timetable \(scheduled)")
    case .cancelled:
      phrase = L10n.string("cancelled")
    }
    let destination = notice.destination.prettyHeadsign
    return ("\(routeName + notice.patternNumber) · \(phrase)", destination.isEmpty ? times : destination + "\n" + times)
  }

  /// Asks for permission the first time; true when notifications may be shown.
  static func authorize() async -> Bool {
    let center = UNUserNotificationCenter.current()
    switch await center.notificationSettings().authorizationStatus {
    case .authorized, .provisional, .ephemeral: return true
    case .notDetermined: return (try? await center.requestAuthorization(options: [.alert, .sound])) == true
    default: return false
    }
  }

  /// Announces the events that the rider has not been told about recently. `route` gives a route's name and its colour (as the
  /// route badge shows it) for the picture that late and early notifications carry.
  func deliver(_ events: [WatchEvent], now: Date, route: (String) -> (name: String, fillHex: String)) async {
    let fresh = ledger.fresh(events, now: now)
    save()
    guard !fresh.isEmpty else { return }
    let center = UNUserNotificationCenter.current()
    guard await center.notificationSettings().authorizationStatus == .authorized else { return }
    for event in fresh {
      let style = route(event.routeID)
      let text = Self.text(for: event, routeName: style.name)
      let content = UNMutableNotificationContent()
      content.title = text.title
      content.body = text.body
      content.sound = .default
      content.threadIdentifier = "routeline.watch.\(event.routeID)"
      if event.kind != .alert {
        let minutes = max(1, Int((Double(event.seconds) / 60).rounded())) * (event.kind == .late ? 1 : -1)
        if let url = NotificationBadge.file(label: style.name + event.patternNumber, fillHex: style.fillHex, minutes: minutes),
          let attachment = try? UNNotificationAttachment(identifier: "badge", url: url, options: nil)
        {
          content.attachments = [attachment]
        }
      }
      try? await center.add(UNNotificationRequest(identifier: "routeline.watch.\(event.id)", content: content, trigger: nil))
    }
  }

  func forget() {
    ledger = WatchLedger()
    delivered = [:]
    save()
  }

  /// The words of a notification, kept to what can be read at a glance and short enough to show whole: the title is the route
  /// with its pattern number and how far it is from the timetable ("D2 · 13 min late"); the body has the destination on one
  /// line and the way and the number of buses on the next. No sentences, no emoji (the colour is in the picture beside it).
  /// An alert keeps the city's own headline.
  nonisolated static func text(for event: WatchEvent, routeName: String) -> (title: String, body: String) {
    let minutes = max(1, Int((Double(event.seconds) / 60).rounded()))
    switch event.kind {
    case .late, .early:
      let late = event.kind == .late
      let phrase = late ? L10n.string("\(minutes) min late") : L10n.string("\(minutes) min early")
      var lines: [String] = []
      let destination = event.destination.prettyHeadsign
      if !destination.isEmpty { lines.append(destination) }
      var details: [String] = []
      if !event.directionName.isEmpty { details.append(AppModel.compassName(event.directionName)) }
      if event.buses > 1 { details.append(L10n.string("\(event.buses) buses")) }
      if !details.isEmpty { lines.append(details.joined(separator: " · ")) }
      return ("\(routeName + event.patternNumber) · \(phrase)", lines.joined(separator: "\n"))
    case .alert:
      let detail = event.detail.trimmingCharacters(in: .whitespacesAndNewlines)
      let body = detail.isEmpty ? L10n.string("Route \(routeName)") : String(detail.prefix(160))
      return (event.headline.isEmpty ? L10n.string("Route \(routeName)") : event.headline, body)
    }
  }
}

/// Checks the routes the rider watches now and then while the app is in the background.
///
/// iOS decides when (and whether) this runs: typically no more often than every 15 minutes, less often when the phone
/// is idle or the battery is low, and rarely for an app that is not opened regularly. It is a best effort, not an alarm.
enum WatchBackground {
  static let identifier = "dev.kosuke.routeline.watch"

  /// Must be called before the app finishes launching.
  @MainActor static func register(_ model: AppModel) {
    BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
      guard let task = task as? BGAppRefreshTask else { return }
      let work = Task { @MainActor in
        await model.runBackgroundWatch()
        schedule(wake: model.nextWatchWake())
        task.setTaskCompleted(success: true)
      }
      task.expirationHandler = { work.cancel() }
    }
  }

  /// Asks iOS for the next check, no earlier than `wake` (the time the rider's next hours open, or a quarter of an hour from
  /// now while they are open), or cancels it when nothing is watched (`wake` is nil).
  static func schedule(wake: Date?) {
    guard let wake else {
      BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
      return
    }
    let request = BGAppRefreshTaskRequest(identifier: identifier)
    request.earliestBeginDate = max(wake, Date(timeIntervalSinceNow: 60))
    try? BGTaskScheduler.shared.submit(request)
  }
}

extension View {
  /// Explains how to allow notifications after the rider asked for one while they are off.
  func notificationsDeniedAlert() -> some View { modifier(NotificationsDeniedAlert()) }
}

private struct NotificationsDeniedAlert: ViewModifier {
  @Environment(AppModel.self) private var model

  func body(content: Content) -> some View {
    content.alert(
      "Notifications are turned off", isPresented: Binding(get: { model.notificationsDenied }, set: { model.notificationsDenied = $0 })
    ) {
      if let url = URL(string: UIApplication.openSettingsURLString) {
        Button("Open Settings") { UIApplication.shared.open(url) }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Allow notifications for Routeline in the iPhone's Settings to get these messages.")
    }
  }
}
