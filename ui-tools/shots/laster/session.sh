#!/bin/zsh
# session.sh '<harness json or ->' <wait-s> <name> <count> <interval-s>
# Writes Documents/hjem_state.json (or removes it for '-'), hot-restarts the
# app through flutter run's pid file, waits, then bursts screenshots.
D=${0:a:h}
DOCS=/Users/adityasudhakarchawale/Library/Developer/CoreSimulator/Devices/7EEDD394-5A25-4F02-AF55-4183737EAB3E/data/Containers/Data/Application/C770DF6A-384E-466E-873A-67C02E4A5CC6/Documents
PID=$(cat /private/tmp/claude-501/-Users-adityasudhakarchawale-Desktop-Hare/76739409-20f7-49f1-b238-a6936ab2b92f/scratchpad/flutter.pid)
if [[ "$1" == "-" ]]; then rm -f "$DOCS/hjem_state.json" "$DOCS/kunde_state.json"; else rm -f "$DOCS/kunde_state.json"; print -r -- "$1" > "$DOCS/hjem_state.json"; fi
kill -USR2 $PID
sleep $2
$D/burst.sh $3 $4 $5
rm -f "$DOCS/hjem_state.json"
