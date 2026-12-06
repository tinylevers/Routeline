# App Store listing

The text and answers for App Store Connect. Limits are Apple's; the counts below were checked when this was written.
Nothing here has been uploaded. The notes for App Review are in `app-review-notes.md`.

## App information

| Field | Value | Limit |
| --- | --- | --- |
| Name | Routeline: Live Bus Map | 23 / 30 |
| Subtitle | Offline map, live buses | 23 / 30 |
| Primary category | Navigation | |
| Secondary category | Travel | |
| Languages | The app can be shown in English and Japanese. The listing is in English only for the first submission (a Japanese listing can be added later). | |
| Price | Free | |
| Content rights | Contains third-party content (see below) | |

The name and subtitle do not repeat each other, and the keywords below leave out every word already in them (App Store search
indexes the name, subtitle and category as well).

## Promotional text (170)

See every Madison bus route and stop on an offline map, watch the buses move, and know whether the next time is live or from the timetable. No account, no ads.

## Description (4000)

Routeline shows where the buses are in Madison, Wisconsin, and when the next one really comes. It is built to be fast: the map is in the app, so it is there at once, with every route, every stop and the buses moving on it.

LIVE, AND HONEST ABOUT IT
- Every route and stop on an offline map: no tiles to download, and the map works without a connection.
- Live buses on the map. A position is about half a minute old when it reaches your phone, and Routeline says how old it is.
- At any stop, the next buses. Where a bus is reporting you see how late or early it is; otherwise you see the timetable, and every time is marked as live or from the timetable. A trip no bus has been seen on yet stays in the list instead of vanishing.
- Earlier and later departures are one tap away, and a trip with no bus yet opens its own timetable.

FOLLOW A BUS
- Tap a bus to see its line on the map and every stop to the end of its trip, with the stops it has passed greyed out.
- Pick a route to see only its buses and stops, one direction or both, or narrow it to one destination.

PLAN A TRIP
- Walking, transfers and live delays are taken into account, with leave now, depart at and arrive by. Add a stop on the way with the time you stay there, save the places and trips you use often, and start from where you are or from any stop or place.
- On an iPad the stop, the bus, the planner and the settings sit in a panel beside the one map.

YOUR OWN BUSES
- Choose a stop, the routes you take from it and the hours you ride. Routeline can tell you when one of those buses is late, early or cancelled, and when the city posts an alert for its route. Notifications come from your phone, without a server of ours, and iOS decides when the app may check in the background, so a notification can come late or not at all.

SERVICE INFORMATION
- Detours, cancellations and delays on one screen, with the routes they affect shown on the map.
- How punctual each route and stop has been at this time of week, from recorded bus positions.

LIGHT AND PRIVATE
- No account, no ads, no analytics. Your location, favourites and saved places stay on your phone.
- Live positions are small downloads (about 7 KB), and the larger arrival predictions can be slowed on mobile data. A data meter shows what the app has used.
- English and Japanese. Free software under the GNU General Public License, with the source code public.

Routeline covers the bus network of Madison, Wisconsin. Timetables and live bus data come from the City's public feeds, and the map is OpenStreetMap data. Routeline is an independent app: it is not made or endorsed by the transit agency.

## Keywords (100 bytes)

    transit,timetable,schedule,arrivals,departures,stops,planner,commute,tracker,Madison,Wisconsin

94 bytes. Comma-separated, no spaces, every keyword at least 3 characters. No trademarks, no other app or company names.

## URLs

- Support URL, marketing URL and privacy policy URL: the pages the app links from Settings > About (the website's Routeline
  page, its support form and its privacy policy). Use the same three addresses in App Store Connect.

## Age rating

Every question is answered "None" / "No": no violence, sexual content, profanity, horror, alcohol, tobacco or drugs,
gambling, contests, medical information, mature themes, user-generated content, messaging, advertising, parental controls
or age assurance, and no unrestricted web access (the links in About open the system browser; the app has no web view of
its own). The result is 4+.

## App Privacy

"Data not collected." Routeline has no account, no analytics, no advertising and no server of its own. The phone asks the
City's public feeds for timetables and bus positions, and the request carries nothing about the person. Location is used
only on the phone (nearby stops, the start of a trip) and is never sent anywhere. Favourites, saved places and the buses
you chose to be told about stay on the phone. The privacy policy says so in the same words.

## Export compliance

The app uses only the system's own HTTPS (`ITSAppUsesNonExemptEncryption` is `false` in `project.yml`), so the encryption
questions are answered "no non-exempt encryption" and are not asked again on each upload.

## Content rights

Answer "Yes, it contains third-party content", and that Routeline has the rights to use it:

- Timetables, live positions, trip predictions and service alerts: the City of Madison's public GTFS and GTFS Realtime
  feeds. The City's terms allow use that helps transit riders or promotes public transportation, and ask for the credit
  that Settings > About shows.
- Map: OpenStreetMap contributors, under the Open Database Licence (ODbL), shown in Settings > About and in the map's
  information button.
- Map labels: Noto Sans (SIL Open Font License).

## Notes for App Review

A short version goes into the "Notes" field; the full text is `app-review-notes.md`. In short: no sign-in is needed; live
buses appear only while the service runs (about 5:00 to midnight Central Time) and only in Madison, so outside those hours
the app shows the routes, stops and timetables with "Live · 0 buses"; location and notifications are asked only when the
person uses a feature that needs them; a short screen recording taken during service hours is attached.

## Screenshots

Taken on a simulator or a device during service hours, so that buses are on the map, with no real personal information (no
real location, saved place, favourite or name; use the app's own stops and a made-up place name).

| Device | Size | Count |
| --- | --- | --- |
| iPhone with Dynamic Island, 6.3" (required) | 1206 x 2622 (or 1179 x 2556) | 5 to 8 |
| iPhone 6.9" (optional, accepted) | 1320 x 2868 | the same set, only if wanted |
| iPad 13" | 2064 x 2752 (or 2048 x 2732) | 3 to 5 |

Order: 1. the map with every route and the buses; 2. a stop board (live and timetable times marked); 3. a bus and its stops;
4. the trip planner with a result; 5. the service board; 6. on the iPad, the wide layout with a panel beside the map.
Both the light and the dark appearance can be shown; the first three should be the light ones. Captions, if used, say what the
screen does, in English and Japanese, and never claim more than the app does.
