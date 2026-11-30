# Notes for App Review

A draft of the text for App Store Connect (App Review Information > Notes). Routeline shows the buses of Madison Metro Transit
(Madison, Wisconsin) live on an offline map, with every route, stop and timetable.

## Using the app

- No account, sign-in or demo account: the app opens straight onto the map.
- Tap a stop to see its board (live times where a bus reports, timetable times otherwise; the screen says which is which),
  tap a bus to see its trip, use the menu for the service board and the trip planner, and Settings for the options.
- The map is bundled with the app (OpenStreetMap data), so it works offline; live positions need a connection.

## When no buses are on the map

Routeline covers Madison only, and live buses appear only while Metro is running (about 5:00 to midnight Central Time on most
routes, a few trips until 2 or 3 a.m.; the exact times are in the timetable). If you open the app outside those hours, or
from outside Madison, the map shows the routes and stops but no buses ("Live · 0 buses"), and a stop's board shows the
timetable ("No more buses for a while. Service resumes:" with the next trips). Everything except the live buses works the same.
A short screen recording taken during service hours is attached in App Store Connect.

## Permissions (all optional)

- **Location**: not asked at launch. It is asked only when you tap the location button or use "My location" in the trip
  planner. It shows where you are on the map, finds nearby stops and how far they are, and starts a trip from where you are.
  If you decline, everything still works: you search for a stop or place instead, and the planner says "Your location is not
  available. Choose a starting stop or turn on location." The location stays on the phone.
- **Notifications**: asked only when you switch on "Notify me about my buses" (Settings) or set a trip reminder. You choose
  the buses (a stop, the routes you take from it, the days and the hours); Routeline tells you when one of them is late, early
  or cancelled, or when the City posts an alert for its route. They are local notifications: there is no server and no push.
  If you decline, the app says how to allow them in Settings and carries on. A notification needs a late bus on one of your
  stops, so it cannot be shown on demand; the permission request and the settings screens can be seen at Settings > Notify me
  about my buses.
- **Background refresh** (`UIBackgroundModes: fetch`, the task `dev.kosuke.routeline.watch`): used for one thing, to let iOS wake
  the app shortly before the hours of a bus you chose, so that it can check whether that bus is late, early or cancelled and
  show a local notification. It is scheduled only while you have chosen at least one bus, and it can be switched off in iOS
  Settings. iOS decides when it runs, so the app does not promise a notification in time.

## Data

- Timetables and live bus positions, trip predictions and service alerts: the public feeds of the City of Madison, WI, Metro
  Transit (GTFS and GTFS Realtime, no key). The City's terms allow use that assists transit riders or promotes public
  transportation; the credit "Data provided under license granted by City of Madison, WI, Metro Transit" is shown in the
  app (Settings > About), which also says that Routeline is independent of the City and Metro Transit.
- Map: OpenStreetMap contributors (ODbL), a Protomaps build bundled in the app; labels use Noto Sans.
- The app has no account, no analytics, no advertising and no server of its own; nothing about you or your phone is sent to
  the author. The privacy policy is linked in the app (Settings > About) and in App Store Connect.
- Encryption: only the system's HTTPS (`ITSAppUsesNonExemptEncryption` is NO).

## Licence

Routeline is free software under the GNU General Public License, version 3; the source is public. The copy from the App Store
is licensed to you under Apple's standard Licensed Application End User License Agreement (Settings > About says so).
