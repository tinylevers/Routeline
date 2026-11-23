import Foundation
import RoutelineCore
import Testing

@testable import Routeline

@Suite struct WatchNotifierTests {
  private func event(_ kind: WatchKind, seconds: Int = 0, buses: Int = 0, headline: String = "", detail: String = "") -> WatchEvent {
    WatchEvent(kind: kind, routeID: "A", buses: buses, seconds: seconds, alertID: "x", headline: headline, detail: detail)
  }

  @Test func lateAndEarlyMessagesAreAColourTheBusAndMinutes() {
    let late = WatchNotifier.text(for: event(.late, seconds: 600, buses: 2), routeName: "B")
    #expect(late.title == "B · 10 min late")
    #expect(late.body == "2 buses")
    let early = WatchNotifier.text(for: event(.early, seconds: 200, buses: 1), routeName: "B")
    #expect(early.title == "B · 3 min early")
    #expect(early.body.isEmpty)
  }

  @Test func aLateOrEarlyBusSaysWhichDestinationAndWay() {
    let late = WatchEvent(
      kind: .late, routeID: "D", buses: 1, seconds: 600, alertID: "", headline: "", detail: "", headsign: "2-EPIC CAMPUS", directionName: "Eastbound")
    let text = WatchNotifier.text(for: late, routeName: "D")
    #expect(text.title == "D2 · 10 min late")
    #expect(text.body == "Epic Campus\nEastbound")
    let early = WatchEvent(
      kind: .early, routeID: "D", buses: 3, seconds: 200, alertID: "", headline: "", detail: "", headsign: "1-UW HOSPITAL", directionName: "Westbound")
    let other = WatchNotifier.text(for: early, routeName: "D")
    #expect(other.title == "D1 · 3 min early")
    #expect(other.body == "UW Hospital\nWestbound · 3 buses")
    #expect(text.title != other.title)
  }

  @MainActor @Test func theRidersBusesSurviveAReset() {
    let defaults = UserDefaults(suiteName: "routeline-tests-\(UUID().uuidString)")!
    let settings = AppSettings(defaults: defaults)
    let rule = WatchRule(id: "r1", stopID: "1277", routeIDs: ["D"])
    settings.values.watchRules = [rule]
    settings.values.watchLateMinutes = 10
    settings.reset()
    #expect(settings.values.watchRules == [rule])
    #expect(settings.values.isWatchingAnything)
    settings.values.watchRules[0].enabled = false
    #expect(!settings.values.isWatchingAnything)
  }

  @Test func theRulesAreSavedAndReadBackWithOldSettingsIgnored() throws {
    var prefs = Preferences()
    prefs.watchRules = [WatchRule(id: "r1", stopID: "1277", routeIDs: ["D", "L"], days: [0, 1, 2], startMinute: 450, endMinute: 510)]
    let data = try JSONEncoder().encode(prefs)
    #expect(try JSONDecoder().decode(Preferences.self, from: data).watchRules == prefs.watchRules)
    // Settings saved by an earlier version, which watched whole routes, still load; those routes are simply not carried over.
    let old = Data(#"{"watchEnabled": true, "watchedRoutes": ["D"], "watchedLines": [{"routeID": "D", "headsign": "2-EPIC CAMPUS"}]}"#.utf8)
    let loaded = try JSONDecoder().decode(Preferences.self, from: old)
    #expect(loaded.watchEnabled && loaded.watchRules.isEmpty && !loaded.isWatchingAnything)
  }

  private func notice(_ kind: WatchNotice.Kind, minutes: Int, headsign: String = "2-EPIC CAMPUS") -> WatchNotice {
    let scheduled = Date(timeIntervalSince1970: 1_800_000_000)
    return WatchNotice(
      id: "r1|t1", ruleID: "r1", stopID: "1277", routeID: "D", headsign: headsign, kind: kind, scheduled: scheduled,
      expected: scheduled.addingTimeInterval(Double(minutes) * 60), minutes: minutes)
  }

  @Test func aNoticeNamesTheBusTheStopAndHowFarItIs() {
    let zone = TimeZone(identifier: "America/Chicago")!
    let late = WatchNotifier.text(for: notice(.late, minutes: 10), routeName: "D", stopName: "N Sherman at Melrose", zone: zone)
    #expect(late.title == "D2 · 10 min late")
    #expect(late.body.hasPrefix("Epic Campus\nN Sherman at Melrose · due "))
    let early = WatchNotifier.text(for: notice(.early, minutes: -3), routeName: "D", stopName: "N Sherman at Melrose", zone: zone)
    #expect(early.title == "D2 · 3 min early")
    let cancelled = WatchNotifier.text(for: notice(.cancelled, minutes: 0), routeName: "D", stopName: "N Sherman at Melrose", zone: zone)
    #expect(cancelled.title == "D2 · cancelled")
    #expect(!cancelled.body.contains("due"))
    #expect(late.title != early.title && late.title != cancelled.title)
  }

  @Test func aNoticeWithoutAPatternNumberOrDestinationStillReads() {
    let zone = TimeZone(identifier: "America/Chicago")!
    let plain = WatchNotifier.text(for: notice(.late, minutes: 6, headsign: ""), routeName: "J", stopName: "Capitol Square", zone: zone)
    #expect(plain.title == "J · 6 min late")
    #expect(plain.body.hasPrefix("Capitol Square · due "))
  }

  @Test func daysAreWordedForTheRidersWeek() {
    #expect(WatchRuleText.days([0, 1, 2, 3, 4]) == L10n.string("Weekdays"))
    #expect(WatchRuleText.days([6, 5]) == L10n.string("Weekends"))
    #expect(WatchRuleText.days([0, 1, 2, 3, 4, 5, 6]) == L10n.string("Every day"))
    #expect(WatchRuleText.days([]) == L10n.string("No days"))
    #expect(WatchRuleText.days([0, 2]).contains(","))
    #expect(WatchRuleText.shortDay(0) != WatchRuleText.shortDay(1))
  }

  @Test func aThresholdOutsideTheChoicesFallsBackToTheDefault() throws {
    let json = Data(#"{"watchLateMinutes": 7, "watchEarlyMinutes": 3}"#.utf8)
    let prefs = try JSONDecoder().decode(Preferences.self, from: json)
    #expect(prefs.watchLateMinutes == 5)
    #expect(prefs.watchEarlyMinutes == 3)
  }

  @Test func alertsUseTheirOwnHeadlineAndAShortenedText() {
    let long = String(repeating: "detour ", count: 60)
    let text = WatchNotifier.text(for: event(.alert, headline: "A - State detour", detail: long), routeName: "A")
    #expect(text.title == "A - State detour")
    #expect(text.body.count <= 160)
  }

  @Test func anAlertWithoutTextStillSaysWhichRoute() {
    let text = WatchNotifier.text(for: event(.alert), routeName: "J")
    #expect(text.title.contains("J"))
    #expect(text.body.contains("J"))
  }

  @MainActor @Test func switchingNotificationsOffIsPartOfAReset() {
    let defaults = UserDefaults(suiteName: "routeline-tests-\(UUID().uuidString)")!
    let settings = AppSettings(defaults: defaults)
    settings.values.watchRules = [WatchRule(id: "r1", stopID: "1277")]
    settings.values.watchEnabled = true
    settings.reset()
    #expect(settings.values.watchRules.count == 1)
    #expect(!settings.values.watchEnabled)
  }
}
