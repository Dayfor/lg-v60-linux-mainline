import QtQuick

Rectangle {
    id: root

    property bool strong: false
    property real cardRadius: GlassTheme.cardRadius
    property color fillColor: strong ? GlassTheme.glassFillStrong : GlassTheme.glassFill
    property color strokeColor: GlassTheme.specularBorder

    radius: cardRadius
    color: fillColor
    border.width: GlassTheme.borderWidth
    border.color: strokeColor
    clip: true

    // Subtle specular top sheen (zero per-card GPU blur overhead on Adreno 650)
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.min(parent.height * 0.42, 44)
        radius: parent.radius
        visible: !GlassTheme.highContrast
        gradient: Gradient {
            GradientStop { position: 0.0; color: GlassTheme.innerHighlight }
            GradientStop { position: 1.0; color: "transparent" }
        }
        z: -1
    }
}
