// Extended Spanish layout for plasma-keyboard with customizable shortcuts bar:
// - Top bar supports single keys and multi-modifier key combinations
// - Active modifiers visibly highlight with Kirigami.Theme.highlightColor
// - "+" mode lets you combine any modifiers (Ctrl/Alt/Shf/Win) + any key

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Components
import QtQuick.Layouts
import QtCore
import org.kde.kirigami as Kirigami
import org.kde.plasma.keyboard.lib as PlasmaKeyboard

KeyboardLayout {
    id: layoutRoot
    inputMode: InputEngine.InputMode.Latin
    keyWeight: 160
    readonly property real normalKeyWidth: normalKey.width
    readonly property real functionKeyWidth: mapFromItem(normalKey, normalKey.width / 2, 0).x

    property bool ctrlActive: false
    property bool altActive: false
    property bool shiftActive: false
    property bool metaActive: false

    property bool addMode: false
    property bool editMode: false

    property bool newCtrl: false
    property bool newAlt: false
    property bool newShift: false
    property bool newMeta: false

    property var shortcutItems: []
    property var _activeXhrs: []

    readonly property var specialKeyDefs: [
        { label: "Esc", key: Qt.Key_Escape },
        { label: "Tab", key: Qt.Key_Tab },
        { label: "Supr", key: Qt.Key_Delete },
        { label: "Ini", key: Qt.Key_Home },
        { label: "Fin", key: Qt.Key_End },
        { label: "ReP", key: Qt.Key_PageUp },
        { label: "AvP", key: Qt.Key_PageDown },
        { label: "Ins", key: Qt.Key_Insert },
        { label: "←", key: Qt.Key_Left },
        { label: "↓", key: Qt.Key_Down },
        { label: "↑", key: Qt.Key_Up },
        { label: "→", key: Qt.Key_Right },
        { label: "Esp", key: Qt.Key_Space },
        { label: "Ent", key: Qt.Key_Return },
        { label: "F1", key: Qt.Key_F1 },
        { label: "F2", key: Qt.Key_F2 },
        { label: "F3", key: Qt.Key_F3 },
        { label: "F4", key: Qt.Key_F4 },
        { label: "F5", key: Qt.Key_F5 },
        { label: "F6", key: Qt.Key_F6 },
        { label: "F7", key: Qt.Key_F7 },
        { label: "F8", key: Qt.Key_F8 },
        { label: "F9", key: Qt.Key_F9 },
        { label: "F10", key: Qt.Key_F10 },
        { label: "F11", key: Qt.Key_F11 },
        { label: "F12", key: Qt.Key_F12 },
        { label: "Ctrl", type: "ctrl" },
        { label: "Alt", type: "alt" },
        { label: "Shf", type: "shift" },
        { label: "Win", type: "meta" }
    ]

    Settings {
        id: shortcutSettings
        category: "V60Shortcuts"
        property string itemsJson: ""
    }

    function defaultShortcuts() {
        return [
            { label: "Esc", key: Qt.Key_Escape, mods: 0 },
            { label: "Tab", key: Qt.Key_Tab, mods: 0 },
            { label: "Ctrl", type: "ctrl" },
            { label: "Alt", type: "alt" },
            { label: "Supr", key: Qt.Key_Delete, mods: 0 },
            { label: "←", key: Qt.Key_Left, mods: 0 },
            { label: "↓", key: Qt.Key_Down, mods: 0 },
            { label: "↑", key: Qt.Key_Up, mods: 0 },
            { label: "→", key: Qt.Key_Right, mods: 0 }
        ]
    }

    function loadShortcuts() {
        if (shortcutSettings.itemsJson && shortcutSettings.itemsJson.length > 0) {
            try {
                var parsed = JSON.parse(shortcutSettings.itemsJson)
                if (Array.isArray(parsed) && parsed.length > 0) {
                    shortcutItems = parsed
                    return
                }
            } catch (e) {}
        }
        shortcutItems = defaultShortcuts()
    }

    function saveShortcuts() {
        shortcutSettings.itemsJson = JSON.stringify(shortcutItems)
    }

    function anyModActive() {
        return ctrlActive || altActive || shiftActive || metaActive
    }

    function clearMods() {
        ctrlActive = false
        altActive = false
        shiftActive = false
        metaActive = false
    }

    function activeModsMask() {
        return (ctrlActive ? Qt.ControlModifier : 0)
             | (altActive ? Qt.AltModifier : 0)
             | (shiftActive || InputContext.uppercase ? Qt.ShiftModifier : 0)
             | (metaActive ? Qt.MetaModifier : 0)
    }

    function addShortcut(keyCode, keyLabel) {
        var mods = (newCtrl ? Qt.ControlModifier : 0)
                 | (newAlt ? Qt.AltModifier : 0)
                 | (newShift ? Qt.ShiftModifier : 0)
                 | (newMeta ? Qt.MetaModifier : 0)
        var prefix = (newCtrl ? "C+" : "")
                   + (newAlt ? "A+" : "")
                   + (newShift ? "S+" : "")
                   + (newMeta ? "W+" : "")
        var kText = keyLabel.length === 1 ? keyLabel.toUpperCase() : keyLabel
        var next = shortcutItems.slice()
        next.push({ label: prefix + kText, key: keyCode, mods: mods })
        shortcutItems = next
        saveShortcuts()
        newCtrl = false
        newAlt = false
        newShift = false
        newMeta = false
        addMode = false
    }

    function addModifierToggle(modType, modLabel) {
        var next = shortcutItems.slice()
        next.push({ label: modLabel, type: modType })
        shortcutItems = next
        saveShortcuts()
        addMode = false
    }

    function resetShortcuts() {
        shortcutItems = defaultShortcuts()
        saveShortcuts()
        editMode = false
    }

    function removeShortcut(idx) {
        if (idx < 0 || idx >= shortcutItems.length)
            return
        var next = shortcutItems.slice()
        next.splice(idx, 1)
        if (next.length === 0)
            next = defaultShortcuts()
        shortcutItems = next
        saveShortcuts()
    }

    property string _navToken: ""

    function _readNavToken(forceReload) {
        if (!forceReload && _navToken.length > 0)
            return _navToken
        try {
            var r = new XMLHttpRequest()
            r.open("GET", "file:///run/user/1000/v60-nav-back.token", false)
            r.send()
            if (r.responseText)
                _navToken = r.responseText.trim()
        } catch (e) {}
        return _navToken
    }

    function sendCombo(keyCode, mods, retried) {
        if (!keyCode)
            return
        var m = mods || 0
        var tok = _readNavToken(!!retried)
        var xhr = new XMLHttpRequest()
        _activeXhrs.push(xhr)
        xhr.open("GET", "http://127.0.0.1:18923/key?k=" + keyCode + "&m=" + m + "&token=" + encodeURIComponent(tok), true)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                var idx = _activeXhrs.indexOf(xhr)
                if (idx >= 0)
                    _activeXhrs.splice(idx, 1)
                if (xhr.status === 403 && !retried) {
                    _navToken = ""
                    sendCombo(keyCode, m, true)
                    return
                }
                if (xhr.status !== 200) {
                    console.warn("sendCombo fallback:", keyCode, m, "status:", xhr.status)
                    InputContext.sendKeyClick(keyCode, "", m)
                }
            }
        }
        xhr.send()
    }

    function sendWithMods(keyCode) {
        sendCombo(keyCode, activeModsMask())
        clearMods()
    }

    Component.onCompleted: loadShortcuts()

    component ComboKey : Key {
        noKeyEvent: layoutRoot.addMode || layoutRoot.anyModActive()
        onClicked: {
            if (layoutRoot.addMode)
                layoutRoot.addShortcut(key, displayText)
            else if (layoutRoot.anyModActive())
                layoutRoot.sendWithMods(key)
        }
    }

    component BarButton : Item {
        id: barBtn
        property string label: ""
        property bool isActive: false
        property bool isDanger: false
        property bool isAddMode: false
        signal clicked()

        Kirigami.ShadowedRectangle {
            anchors.fill: parent
            anchors.margins: PlasmaKeyboard.BreezeConstants.keyBackgroundMargin
            radius: PlasmaKeyboard.BreezeConstants.buttonRadius
            border.width: 1
            border.color: {
                if (barBtn.isDanger)
                    return "#e74c3c"
                if (barBtn.isActive)
                    return Kirigami.Theme.highlightColor
                return Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.40)
            }
            color: {
                if (barMouse.pressed)
                    return PlasmaKeyboard.BreezeConstants.normalKeyPressedBackgroundColor
                if (barBtn.isDanger)
                    return "#922b21"
                if (barBtn.isActive)
                    return PlasmaKeyboard.BreezeConstants.popupHighlightBorderColor
                var base = PlasmaKeyboard.BreezeConstants.primaryColor
                var hl = Kirigami.Theme.highlightColor
                var alpha = barBtn.isAddMode ? 0.25 : 0.14
                return Qt.tint(Qt.darker(base, 1.15), Qt.rgba(hl.r, hl.g, hl.b, alpha))
            }
            shadow.color: Qt.rgba(0, 0, 0, 0.35)
            shadow.size: 4
            shadow.yOffset: 1

            QQC2.Label {
                anchors.fill: parent
                anchors.margins: 4
                text: barBtn.label
                color: PlasmaKeyboard.BreezeConstants.keyTextColor
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                fontSizeMode: Text.Fit
                minimumPixelSize: 8
                font.family: PlasmaKeyboard.BreezeConstants.fontFamily
                font.weight: barBtn.isActive ? Font.Bold : Font.Medium
                font.pixelSize: 38 * PlasmaKeyboard.BreezeConstants.scaleHint
            }
        }
        MouseArea {
            id: barMouse
            anchors.fill: parent
            onClicked: barBtn.clicked()
        }
    }

    KeyboardRow {
        keyWeight: 120

        // Normal & Edit mode bar
        ListView {
            visible: !layoutRoot.addMode
            Layout.fillWidth: true
            Layout.fillHeight: true
            orientation: ListView.Horizontal
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: layoutRoot.shortcutItems
            delegate: BarButton {
                width: Math.max(ListView.view.width / Math.min(Math.max(layoutRoot.shortcutItems.length, 1), 7), 40)
                height: ListView.view.height
                label: layoutRoot.editMode ? ("× " + modelData.label) : modelData.label
                isDanger: layoutRoot.editMode
                isActive: {
                    if (layoutRoot.editMode)
                        return false
                    if (modelData.type === "ctrl")
                        return layoutRoot.ctrlActive
                    if (modelData.type === "alt")
                        return layoutRoot.altActive
                    if (modelData.type === "shift")
                        return layoutRoot.shiftActive
                    if (modelData.type === "meta")
                        return layoutRoot.metaActive
                    return false
                }
                onClicked: {
                    if (layoutRoot.editMode) {
                        layoutRoot.removeShortcut(index)
                        return
                    }
                    if (modelData.type === "ctrl") {
                        layoutRoot.ctrlActive = !layoutRoot.ctrlActive
                    } else if (modelData.type === "alt") {
                        layoutRoot.altActive = !layoutRoot.altActive
                    } else if (modelData.type === "shift") {
                        layoutRoot.shiftActive = !layoutRoot.shiftActive
                    } else if (modelData.type === "meta") {
                        layoutRoot.metaActive = !layoutRoot.metaActive
                    } else {
                        layoutRoot.sendCombo(modelData.key, (modelData.mods || 0) | layoutRoot.activeModsMask())
                        layoutRoot.clearMods()
                    }
                }
            }
        }

        BarButton {
            visible: !layoutRoot.addMode && layoutRoot.editMode
            Layout.preferredWidth: Math.max(layoutRoot.width / 11, 32)
            Layout.fillHeight: true
            label: "↺"
            onClicked: layoutRoot.resetShortcuts()
        }

        BarButton {
            visible: !layoutRoot.addMode
            Layout.preferredWidth: Math.max(layoutRoot.width / 11, 32)
            Layout.fillHeight: true
            label: "+"
            onClicked: {
                layoutRoot.editMode = false
                layoutRoot.newCtrl = false
                layoutRoot.newAlt = false
                layoutRoot.newShift = false
                layoutRoot.newMeta = false
                layoutRoot.addMode = true
            }
        }

        BarButton {
            visible: !layoutRoot.addMode
            Layout.preferredWidth: Math.max(layoutRoot.width / 11, 32)
            Layout.fillHeight: true
            label: layoutRoot.editMode ? "✓" : "✎"
            isActive: layoutRoot.editMode
            onClicked: layoutRoot.editMode = !layoutRoot.editMode
        }

        // Add shortcut mode bar
        BarButton {
            visible: layoutRoot.addMode
            Layout.preferredWidth: Math.max(layoutRoot.width / 11, 32)
            Layout.fillHeight: true
            label: "✕"
            isDanger: true
            onClicked: layoutRoot.addMode = false
        }

        BarButton {
            visible: layoutRoot.addMode
            Layout.preferredWidth: Math.max(layoutRoot.width / 11, 32)
            Layout.fillHeight: true
            label: "Ctrl"
            isAddMode: true
            isActive: layoutRoot.newCtrl
            onClicked: layoutRoot.newCtrl = !layoutRoot.newCtrl
        }

        BarButton {
            visible: layoutRoot.addMode
            Layout.preferredWidth: Math.max(layoutRoot.width / 11, 32)
            Layout.fillHeight: true
            label: "Alt"
            isAddMode: true
            isActive: layoutRoot.newAlt
            onClicked: layoutRoot.newAlt = !layoutRoot.newAlt
        }

        BarButton {
            visible: layoutRoot.addMode
            Layout.preferredWidth: Math.max(layoutRoot.width / 11, 32)
            Layout.fillHeight: true
            label: "Shf"
            isAddMode: true
            isActive: layoutRoot.newShift
            onClicked: layoutRoot.newShift = !layoutRoot.newShift
        }

        BarButton {
            visible: layoutRoot.addMode
            Layout.preferredWidth: Math.max(layoutRoot.width / 11, 32)
            Layout.fillHeight: true
            label: "Win"
            isAddMode: true
            isActive: layoutRoot.newMeta
            onClicked: layoutRoot.newMeta = !layoutRoot.newMeta
        }

        ListView {
            visible: layoutRoot.addMode
            Layout.fillWidth: true
            Layout.fillHeight: true
            orientation: ListView.Horizontal
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: layoutRoot.specialKeyDefs
            delegate: BarButton {
                width: Math.max(ListView.view.width / 4, 44)
                height: ListView.view.height
                label: modelData.label
                isAddMode: true
                onClicked: {
                    if (modelData.type)
                        layoutRoot.addModifierToggle(modelData.type, modelData.label)
                    else
                        layoutRoot.addShortcut(modelData.key, modelData.label)
                }
            }
        }
    }

    KeyboardRow {
        ComboKey {
            key: Qt.Key_Q
            text: "q"
        }
        ComboKey {
            id: normalKey
            key: Qt.Key_W
            text: "w"
        }
        ComboKey {
            key: Qt.Key_E
            text: "e"
            alternativeKeys: "ēęėëeêèé"
        }
        ComboKey {
            key: Qt.Key_R
            text: "r"
        }
        ComboKey {
            key: Qt.Key_T
            text: "t"
        }
        ComboKey {
            key: Qt.Key_Y
            text: "y"
        }
        ComboKey {
            key: Qt.Key_U
            text: "u"
            alternativeKeys: "üûuùú"
        }
        ComboKey {
            key: Qt.Key_I
            text: "i"
            alternativeKeys: "ïįîiìí"
        }
        ComboKey {
            key: Qt.Key_O
            text: "o"
            alternativeKeys: "öõôoòóº"
        }
        ComboKey {
            key: Qt.Key_P
            text: "p"
        }
    }
    KeyboardRow {
        ComboKey {
            key: Qt.Key_A
            text: "a"
            alternativeKeys: "äãaâàáª"
            weight: normalKeyWidth
            Layout.fillWidth: false
        }
        ComboKey {
            key: Qt.Key_S
            text: "s"
        }
        ComboKey {
            key: Qt.Key_D
            text: "d"
        }
        ComboKey {
            key: Qt.Key_F
            text: "f"
        }
        ComboKey {
            key: Qt.Key_G
            text: "g"
        }
        ComboKey {
            key: Qt.Key_H
            text: "h"
        }
        ComboKey {
            key: Qt.Key_J
            text: "j"
        }
        ComboKey {
            key: Qt.Key_K
            text: "k"
        }
        ComboKey {
            key: Qt.Key_L
            text: "l"
        }
        ComboKey {
            key: Qt.Key_Ntilde
            text: "ñ"
            weight: normalKeyWidth
            Layout.fillWidth: false
        }
    }
    KeyboardRow {
        ShiftKey {
            weight: functionKeyWidth
            Layout.fillWidth: false
        }
        ComboKey {
            key: Qt.Key_Z
            text: "z"
        }
        ComboKey {
            key: Qt.Key_X
            text: "x"
        }
        ComboKey {
            key: Qt.Key_C
            text: "c"
            alternativeKeys: "čcçć"
        }
        ComboKey {
            key: Qt.Key_V
            text: "v"
        }
        ComboKey {
            key: Qt.Key_B
            text: "b"
        }
        ComboKey {
            key: Qt.Key_N
            text: "n"
        }
        ComboKey {
            key: Qt.Key_M
            text: "m"
        }
        BackspaceKey {
            weight: functionKeyWidth
            Layout.fillWidth: false
        }
    }
    KeyboardRow {
        SymbolModeKey {
            weight: functionKeyWidth
            Layout.fillWidth: false
        }
        ChangeLanguageKey {
            weight: normalKeyWidth
            Layout.fillWidth: false
        }
        ComboKey {
            key: Qt.Key_Comma
            weight: normalKeyWidth
            Layout.fillWidth: false
            text: ","
            smallText: "\u2699"
            smallTextVisible: keyboard.isFunctionPopupListAvailable()
            highlighted: true
        }
        SpaceKey {
        }
        ComboKey {
            key: Qt.Key_Period
            weight: normalKeyWidth
            Layout.fillWidth: false
            text: "."
            alternativeKeys: "!¿¡.?"
            smallText: "¡¿"
            smallTextVisible: true
            highlighted: true
        }
        HideKeyboardKey {
            weight: normalKeyWidth
            Layout.fillWidth: false
        }
        EnterKey {
            weight: functionKeyWidth
            Layout.fillWidth: false
        }
    }
}
