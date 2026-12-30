import QtQuick

// A colour of the wallpaper's palette giving way to the next one's. In its own
// file: declared inside Theme, reloading a running shell fails to find it.
ColorAnimation {
    duration: Tokens.appearance.animDurations.large
}
