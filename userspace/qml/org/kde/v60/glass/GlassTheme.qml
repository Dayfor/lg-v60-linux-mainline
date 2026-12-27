pragma Singleton
import QtQuick

QtObject {
    id: theme

    // Mode & user-tunable blur/contrast (linked to Home Screen Studio / Accessibility)
    property bool darkMode: false
    property bool highContrast: false
    property real blurIntensity: 0.85   // 0.0 (solid/power-save) .. 1.0 (full frosted glass)
    property bool lowBatteryNoBlur: false

    readonly property bool blurActive: !lowBatteryNoBlur && blurIntensity > 0.05

    // Geometry tokens (matches references 01-38)
    readonly property int cardRadius: 24
    readonly property int tileRadius: 22
    readonly property int pillRadius: 999
    readonly property int sheetRadius: 30
    readonly property int borderWidth: highContrast ? 2 : 1

    // Surface tokens — light frosted glass & OLED-friendly dark frosted glass
    readonly property color glassFill: highContrast
        ? (darkMode ? Qt.rgba(0.06, 0.07, 0.10, 0.94) : Qt.rgba(1.0, 1.0, 1.0, 0.94))
        : (darkMode ? Qt.rgba(0.09, 0.11, 0.16, 0.72) : Qt.rgba(0.95, 0.98, 1.0, 0.68))

    readonly property color glassFillStrong: highContrast
        ? (darkMode ? Qt.rgba(0.05, 0.06, 0.09, 0.97) : Qt.rgba(1.0, 1.0, 1.0, 0.97))
        : (darkMode ? Qt.rgba(0.08, 0.10, 0.14, 0.84) : Qt.rgba(0.96, 0.98, 1.0, 0.82))

    readonly property color glassFillSubtle: darkMode
        ? Qt.rgba(1.0, 1.0, 1.0, 0.09)
        : Qt.rgba(1.0, 1.0, 1.0, 0.45)

    readonly property color specularBorder: darkMode
        ? Qt.rgba(1.0, 1.0, 1.0, 0.18)
        : Qt.rgba(1.0, 1.0, 1.0, 0.62)

    readonly property color innerHighlight: darkMode
        ? Qt.rgba(1.0, 1.0, 1.0, 0.08)
        : Qt.rgba(1.0, 1.0, 1.0, 0.55)

    // Typography tokens
    readonly property color textPrimary: darkMode ? "#F3F6FA" : "#152232"
    readonly property color textSecondary: darkMode ? "#A8B6C8" : "#4A5D72"
    readonly property color textOnAccent: "#FFFFFF"

    // Semantic V60 accent palette (references 05, 06, 07, 15)
    readonly property color accentCyan:   "#00C8F8"
    readonly property color accentBlue:   "#2F80ED"
    readonly property color accentViolet: "#8A4FFF"
    readonly property color accentCoral:  "#FF3B6B"
    readonly property color accentOrange: "#FF7A1A"
    readonly property color accentGreen:  "#22C55E"
    readonly property color accentSlate:  "#64748B"

    // Spacing tokens (408dp logical width on LG V60 @ 2.65 scale)
    readonly property int padSmall: 8
    readonly property int padMedium: 14
    readonly property int padLarge: 20
}
