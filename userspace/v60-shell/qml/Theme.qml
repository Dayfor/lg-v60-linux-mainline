pragma Singleton
import QtQuick

QtObject {
    // AOSP / Android GSI Material 3 Core Tokens
    property bool dark: Shell.darkMode
    property color accent: Shell.accentColor

    readonly property color bg: dark ? "#0D0F12" : "#F6F7FB"
    readonly property color surface: dark ? "#181B20" : "#FFFFFF"
    readonly property color surfaceHigh: dark ? "#23272E" : "#ECEEF4"
    readonly property color textPrimary: dark ? "#F1F3F6" : "#111318"
    readonly property color textSecondary: dark ? "#9AA3B0" : "#5B6370"
    readonly property color accentText: "#FFFFFF"
    readonly property color outline: dark ? "#2F3540" : "#D6DAE3"

    readonly property int radiusSm: 12
    readonly property int radiusMd: 20
    readonly property int radiusLg: 28
    readonly property int radiusPill: 999

    readonly property int barHeight: 34
    readonly property int navHeight: 38
}
