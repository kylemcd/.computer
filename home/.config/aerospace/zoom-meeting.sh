#!/bin/bash
# Lay out a Zoom meeting. The Zoom [[on-window-detected]] callback in
# aerospace.toml runs this for every new Zoom window.
#
# When a meeting window ("Zoom Meeting") is open:
#   - minimize Zoom's main "Zoom Workplace" window, so only the call stays up
#   - open Granola if its main window isn't open (in the background, without
#     taking focus)
#   - put Granola on the call's workspace, to the right of the call, 500pt wide
#
# The layout runs once per meeting window. Zoom opens more windows during a
# call (chat, the share toolbar), and each one runs this script again. Doing
# the layout once means those windows don't undo a resize you made by hand.
set -u

AS=$(command -v aerospace || echo /opt/homebrew/bin/aerospace)
ZOOM_ID=us.zoom.xos
GRANOLA_ID=com.granola.app
# AeroSpace's resize width includes half of the 8pt inner gap, so 504 gives a
# 500pt window. 500pt is also as narrow as Granola goes.
GRANOLA_WIDTH=504
FALLBACK_WORKSPACE=z
STATE_DIR="$HOME/.local/state/computer"
LAST_MEETING="$STATE_DIR/zoom-meeting-last-window"
LOCK="$STATE_DIR/zoom-meeting.lock"
LOG="$STATE_DIR/zoom-meeting.log"

# AeroSpace sets these for callbacks. An aerospace command without --window-id
# would act on the window that ran the callback, not the one meant here.
TRIGGER_WINDOW="${AEROSPACE_WINDOW_ID:-}"
unset AEROSPACE_WINDOW_ID AEROSPACE_WORKSPACE

mkdir -p "$STATE_DIR"
log() { echo "$(date '+%F %T') [$$] $*" >>"$LOG"; }

# "<id>|<workspace>|<title>" for each Zoom window. The title is last, so a "|"
# in a title can't move the other fields.
zoom_windows() {
  "$AS" list-windows --monitor all --app-bundle-id "$ZOOM_ID" \
    --format '%{window-id}|%{workspace}|%{window-title}' 2>/dev/null
}

meeting_window() {
  zoom_windows | awk -F'|' '$3 ~ /^Zoom (Meeting|Webinar)$/ { print $1 "|" $2; exit }'
}

main_zoom_windows() {
  zoom_windows | awk -F'|' '$3 ~ /^Zoom( Workplace)?$/ { print $1 }'
}

# Granola's main window. Its "Nub" and its popups are floating; leave those.
granola_window() {
  "$AS" list-windows --monitor all --app-bundle-id "$GRANOLA_ID" \
    --format '%{window-id}|%{window-layout}|%{window-title}' 2>/dev/null \
    | awk -F'|' '$2 != "floating" && $3 == "Granola" { print $1; exit }'
}

# The window that ran this may be the meeting window before Zoom gives it its
# title, so wait a few seconds for one.
meeting=""
for _ in $(seq 1 25); do
  meeting=$(meeting_window)
  [ -n "$meeting" ] && break
  sleep 0.2
done
[ -z "$meeting" ] && exit 0

# Several Zoom windows open at once when a call starts. Do the work one run at
# a time. A lock older than a minute is left over from a run that was killed.
find "$LOCK" -maxdepth 0 -mmin +1 -exec rmdir {} \; 2>/dev/null
locked=0
for _ in $(seq 1 150); do
  if mkdir "$LOCK" 2>/dev/null; then locked=1; break; fi
  sleep 0.2
done
[ "$locked" = 1 ] || { log "lock busy, giving up"; exit 0; }
trap 'rmdir "$LOCK" 2>/dev/null' EXIT

meeting=$(meeting_window)
[ -z "$meeting" ] && exit 0
meeting_id=${meeting%%|*}
meeting_ws=${meeting#*|}
[ -n "$meeting_ws" ] || meeting_ws=$FALLBACK_WORKSPACE

# Zoom can show its main window after the call is already laid out (for
# example when a meeting link starts Zoom). Hide it when it is the window
# that ran this script.
if [ -n "$TRIGGER_WINDOW" ] && main_zoom_windows | grep -qx "$TRIGGER_WINDOW"; then
  log "late main window $TRIGGER_WINDOW: minimize"
  "$AS" macos-native-minimize --window-id "$TRIGGER_WINDOW" >/dev/null 2>&1
fi

[ "$(cat "$LAST_MEETING" 2>/dev/null)" = "$meeting_id" ] && exit 0
log "meeting window $meeting_id on workspace $meeting_ws"

for w in $(main_zoom_windows); do
  log "main window $w: minimize"
  "$AS" macos-native-minimize --window-id "$w" >/dev/null 2>&1
done

granola=$(granola_window)
if [ -z "$granola" ]; then
  log "open Granola"
  open -g -b "$GRANOLA_ID"
  for _ in $(seq 1 75); do
    sleep 0.2
    granola=$(granola_window)
    [ -n "$granola" ] && break
  done
fi

if [ -n "$granola" ]; then
  log "Granola window $granola: right of the call on $meeting_ws, width ${GRANOLA_WIDTH}"
  "$AS" move-node-to-workspace --window-id "$granola" "$meeting_ws" >/dev/null 2>&1
  # Move right until it is the rightmost window on the workspace.
  for _ in $(seq 1 10); do
    "$AS" move --window-id "$granola" --boundaries workspace \
      --boundaries-action fail right >/dev/null 2>&1 || break
  done
  "$AS" resize --window-id "$granola" width "$GRANOLA_WIDTH" >/dev/null 2>&1
else
  log "no Granola window after 15s"
fi

echo "$meeting_id" >"$LAST_MEETING"
