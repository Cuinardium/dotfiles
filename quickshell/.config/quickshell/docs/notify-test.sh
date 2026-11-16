#!/usr/bin/env bash
# Manual test for the notification server features notify-send can't reach:
# inline replies (KDE's "inline-reply" action) and a "default" action.
# Prints the ActionInvoked / NotificationReplied signals the shell sends back.
#
#   docs/notify-test.sh reply     # card with a "Reply" pill
#   docs/notify-test.sh default   # click the card body to invoke "default"
#   docs/notify-test.sh progress  # a download bar that fills up
set -euo pipefail

dest=(--session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications)

notify() { # replaces_id summary body actions hints timeout
    gdbus call "${dest[@]}" --method org.freedesktop.Notifications.Notify \
        "notify-test" "$1" "dialog-information" "$2" "$3" "$4" "$5" "$6" |
        sed -E 's/^\(uint32 ([0-9]+),\)$/\1/'
}

case "${1:-reply}" in
reply)
    notify 0 "Alice" "are we still on for tonight?" \
        "['inline-reply', 'Reply', 'default', 'Open']" \
        "{'x-kde-reply-placeholder-text': <'Reply to Alice'>}" 0 >/dev/null
    ;;
default)
    notify 0 "Clickable" "clicking the body invokes the default action" \
        "['default', 'Open', 'later', 'Later']" "{}" 0 >/dev/null
    ;;
progress)
    id=$(notify 0 "Downloading" "file.iso" "[]" "{'value': <0>}" 0)
    for v in 10 25 40 55 70 85 100; do
        sleep 0.5
        notify "$id" "Downloading" "file.iso" "[]" "{'value': <$v>}" 0 >/dev/null
    done
    exit 0
    ;;
*)
    echo "usage: $0 reply|default|progress" >&2
    exit 1
    ;;
esac

echo "Waiting for the shell's answer (Ctrl-C to stop)..."
gdbus monitor --session --dest org.freedesktop.Notifications |
    grep --line-buffered -E 'ActionInvoked|NotificationReplied|NotificationClosed'
