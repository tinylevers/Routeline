#!/usr/bin/env bash
# Build data/punctuality/punctuality.json (how punctual each route and stop is, and how accurate live predictions are)
# from the recordings in data/feeds/. The app bundles this file. With no recordings it writes an empty table, so the
# app still builds and simply shows no statistics.
#
#   tools/build_punctuality.sh            # add new days to the observation database and export
#   tools/build_punctuality.sh --force    # redo every day
#
# A launchd job (data/launchd/dev.kosuke.routeline.punctuality.plist) runs this every night at 04:30.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p data/punctuality
if ls data/feeds/*/mmt_gtfs.zip >/dev/null 2>&1; then
  # --force-resolved-versions: a plain build rewrites the tracked Package.resolved (it drops the MapLibre pin that only the
  # app uses), and the nightly job would leave the working tree dirty every morning.
  swift build -c release --product feedanalysis --force-resolved-versions 2>&1 | tail -n 1
  .build/release/feedanalysis punctuality data/feeds data/punctuality/punctuality.json ${1:+"$1"}
  # Do the recorded buses of every day belong to the timetable that was in force on it? When the city renumbers its trips at the
  # start of a season, an app that holds the old timetable shows buses with no trip. This only reports (it never stops the job).
  if ! .build/release/feedanalysis links data/feeds > data/punctuality/links.md 2>&1; then
    echo "WARNING: some recorded days do not fit the timetable in force; see data/punctuality/links.md" >&2
  fi
else
  echo '{"generated":"1970-01-01T00:00:00Z","firstDay":"","lastDay":"","days":0,"observations":0,"routeCells":{},"stopCells":{},"predictionBins":[]}' > data/punctuality/punctuality.json
  echo "no recordings yet: wrote an empty table"
fi
