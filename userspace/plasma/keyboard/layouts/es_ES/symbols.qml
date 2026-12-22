// Copyright (C) 2021 The Qt Company Ltd.
// SPDX-License-Identifier: LicenseRef-Qt-Commercial OR GPL-3.0-only

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.VirtualKeyboard
import QtQuick.VirtualKeyboard.Components
import org.kde.plasma.keyboard.lib as PlasmaKeyboard

KeyboardLayoutLoader {
    id: symLoader
    property bool secondPage
    property string _navToken: ""
    onVisibleChanged: if (!visible) secondPage = false
    sourceComponent: secondPage ? page2 : page1

    function readNavToken(forceReload) {
        if (!forceReload && _navToken.length > 0)
            return _navToken
        try {
            var rt = new XMLHttpRequest()
            rt.open("GET", "file:///run/user/1000/v60-nav-back.token", false)
            rt.send()
            if (rt.responseText)
                _navToken = rt.responseText.trim()
        } catch (e) {}
        return _navToken
    }

    function sendSymKey(k, retried) {
        var tok = readNavToken(!!retried)
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "http://127.0.0.1:18923/key?k=" + k + "&m=0&token=" + encodeURIComponent(tok), true)
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE) {
                if (xhr.status === 403 && !retried) {
                    _navToken = ""
                    sendSymKey(k, true)
                } else if (xhr.status !== 200) {
                    InputContext.sendKeyClick(k, "", 0)
                }
            }
        }
        xhr.send()
    }

    component SymFnKey : BaseKey {
        functionKey: true
        noKeyEvent: true
        highlighted: true
        keyPanelDelegate: PlasmaKeyboard.BreezeKeyPanel {
            QQC2.Label {
                anchors.fill: parent
                anchors.margins: 4
                text: control ? control.displayText : ""
                color: PlasmaKeyboard.BreezeConstants.keyTextColor
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                fontSizeMode: Text.Fit
                minimumPixelSize: 8
                font.family: PlasmaKeyboard.BreezeConstants.fontFamily
                font.weight: Font.Medium
                font.pixelSize: 38 * PlasmaKeyboard.BreezeConstants.scaleHint
            }
        }
        onClicked: symLoader.sendSymKey(key, false)
    }

    Component {
        id: page1
        KeyboardLayout {
            keyWeight: 160
            readonly property real normalKeyWidth: normalKey.width
            readonly property real functionKeyWidth: mapFromItem(normalKey, normalKey.width / 2, 0).x
            KeyboardRow {
                keyWeight: 120
                SymFnKey { key: Qt.Key_F1; displayText: "F1" }
                SymFnKey { key: Qt.Key_F2; displayText: "F2" }
                SymFnKey { key: Qt.Key_F3; displayText: "F3" }
                SymFnKey { key: Qt.Key_F4; displayText: "F4" }
                SymFnKey { key: Qt.Key_F5; displayText: "F5" }
                SymFnKey { key: Qt.Key_F6; displayText: "F6" }
                SymFnKey { key: Qt.Key_F7; displayText: "F7" }
                SymFnKey { key: Qt.Key_F8; displayText: "F8" }
                SymFnKey { key: Qt.Key_F9; displayText: "F9" }
                SymFnKey { key: Qt.Key_F10; displayText: "F10" }
            }
            KeyboardRow {
                Key {
                    key: Qt.Key_1
                    text: "1"
                }
                Key {
                    id: normalKey
                    key: Qt.Key_2
                    text: "2"
                }
                Key {
                    key: Qt.Key_3
                    text: "3"
                }
                Key {
                    key: Qt.Key_4
                    text: "4"
                }
                Key {
                    key: Qt.Key_5
                    text: "5"
                }
                Key {
                    key: Qt.Key_6
                    text: "6"
                }
                Key {
                    key: Qt.Key_7
                    text: "7"
                }
                Key {
                    key: Qt.Key_8
                    text: "8"
                }
                Key {
                    key: Qt.Key_9
                    text: "9"
                }
                Key {
                    key: Qt.Key_0
                    text: "0"
                }
            }
            KeyboardRow {
                Key {
                    key: Qt.Key_At
                    text: "@"
                }
                Key {
                    key: Qt.Key_NumberSign
                    text: "#"
                }
                Key {
                    key: Qt.Key_Percent
                    text: "%"
                }
                Key {
                    key: Qt.Key_Ampersand
                    text: "&"
                }
                Key {
                    key: Qt.Key_Asterisk
                    text: "*"
                }
                Key {
                    key: Qt.Key_Underscore
                    text: "_"
                }
                Key {
                    key: Qt.Key_Minus
                    text: "-"
                }
                Key {
                    key: Qt.Key_Plus
                    text: "+"
                }
                Key {
                    key: Qt.Key_ParenLeft
                    text: "("
                }
                Key {
                    key: Qt.Key_ParenRight
                    text: ")"
                }
            }
            KeyboardRow {
                Key {
                    displayText: "1/2"
                    functionKey: true
                    onClicked: secondPage = !secondPage
                    highlighted: true
                }
                Key {
                    key: Qt.Key_QuoteDbl
                    text: '"'
                }
                Key {
                    key: Qt.Key_Less
                    text: "<"
                }
                Key {
                    key: Qt.Key_Greater
                    text: ">"
                }
                Key {
                    key: Qt.Key_Apostrophe
                    text: "'"
                }
                Key {
                    key: Qt.Key_Colon
                    text: ":"
                }
                Key {
                    key: Qt.Key_Slash
                    text: "/"
                }
                Key {
                    key: Qt.Key_exclamdown
                    text: "¡"
                    alternativeKeys: "¡!"
                }
                Key {
                    key: Qt.Key_questiondown
                    text: "¿"
                    alternativeKeys: "¿?"
                }
                BackspaceKey {
                }
            }
            KeyboardRow {
                SymbolModeKey {
                    weight: functionKeyWidth
                    Layout.fillWidth: false
                    displayText: "ABC"
                }
                ChangeLanguageKey {
                    weight: normalKeyWidth
                    Layout.fillWidth: false
                }
                Key {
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
                Key {
                    key: Qt.Key_Period
                    weight: normalKeyWidth
                    Layout.fillWidth: false
                    text: "."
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
    }
    Component {
        id: page2
        KeyboardLayout {
            keyWeight: 160
            readonly property real normalKeyWidth: normalKey.width
            readonly property real functionKeyWidth: mapFromItem(normalKey, normalKey.width / 2, 0).x
            KeyboardRow {
                keyWeight: 120
                SymFnKey { key: Qt.Key_Meta; displayText: "Win" }
                SymFnKey { key: Qt.Key_Home; displayText: "Ini" }
                SymFnKey { key: Qt.Key_End; displayText: "Fin" }
                SymFnKey { key: Qt.Key_PageUp; displayText: "ReP" }
                SymFnKey { key: Qt.Key_PageDown; displayText: "AvP" }
                SymFnKey { key: Qt.Key_Insert; displayText: "Ins" }
                SymFnKey { key: Qt.Key_Print; displayText: "Imp" }
                SymFnKey { key: Qt.Key_F11; displayText: "F11" }
                SymFnKey { key: Qt.Key_F12; displayText: "F12" }
            }
            KeyboardRow {
                Key {
                    key: Qt.Key_AsciiTilde
                    text: "~"
                }
                Key {
                    id: normalKey
                    key: Qt.Key_Agrave
                    text: "`"
                }
                Key {
                    key: Qt.Key_Bar
                    text: "|"
                }
                Key {
                    key: Qt.Key_periodcentered
                    text: "·"
                }
                Key {
                    key: 0x221A
                    text: "√"
                }
                Key {
                    key: Qt.Key_division
                    text: "÷"
                }
                Key {
                    key: Qt.Key_multiply
                    text: "×"
                }
                Key {
                    key: Qt.Key_onehalf
                    text: "½"
                    alternativeKeys: "¼⅓½¾⅞"
                }
                Key {
                    key: Qt.Key_BraceLeft
                    text: "{"
                }
                Key {
                    key: Qt.Key_BraceRight
                    text: "}"
                }
            }
            KeyboardRow {
                Key {
                    key: Qt.Key_Dollar
                    text: "$"
                }
                Key {
                    key: 0x20AC
                    text: "€"
                }
                Key {
                    key: Qt.Key_sterling
                    text: "£"
                }
                Key {
                    key: 0xA2
                    text: "¢"
                }
                Key {
                    key: 0xA5
                    text: "¥"
                }
                Key {
                    key: Qt.Key_AsciiCircum
                    text: "^"
                }
                Key {
                    key: Qt.Key_Equal
                    text: "="
                }
                Key {
                    key: Qt.Key_section
                    text: "§"
                }
                Key {
                    key: Qt.Key_BracketLeft
                    text: "["
                }
                Key {
                    key: Qt.Key_BracketRight
                    text: "]"
                }
            }
            KeyboardRow {
                Key {
                    displayText: "2/2"
                    functionKey: true
                    onClicked: secondPage = !secondPage
                    highlighted: true
                }
                Key {
                    key: 0x2122
                    text: '™'
                }
                Key {
                    key: 0x00AE
                    text: '®'
                }
                Key {
                    key: Qt.Key_guillemotleft
                    text: '«'
                }
                Key {
                    key: Qt.Key_guillemotright
                    text: '»'
                }
                Key {
                    key: Qt.Key_Semicolon
                    text: ";"
                }
                Key {
                    key: 0x201C
                    text: '“'
                }
                Key {
                    key: 0x201D
                    text: '”'
                }
                Key {
                    key: Qt.Key_Backslash
                    text: "\\"
                }
                BackspaceKey {
                }
            }
            KeyboardRow {
                SymbolModeKey {
                    weight: functionKeyWidth
                    Layout.fillWidth: false
                    displayText: InputContext.inputEngine.inputMode === InputEngine.InputMode.Cyrillic ? "АБВ" : "ABC"
                }
                ChangeLanguageKey {
                    weight: normalKeyWidth
                    Layout.fillWidth: false
                }
                Key {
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
                Key {
                    key: 0x2026
                    weight: normalKeyWidth
                    Layout.fillWidth: false
                    text: "\u2026"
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
    }
}
