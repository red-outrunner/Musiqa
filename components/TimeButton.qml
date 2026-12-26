import QtQuick
import QtQuick.Controls
import "TimeFormat.js" as TimeFormat

Button {
    id: root
    property real elapsed: 0
    property real duration: 0
    property bool remaining: false
    text: remaining ? "−" + TimeFormat.duration(Math.max(0, duration - elapsed)) : TimeFormat.duration(elapsed)
    Accessible.name: (remaining ? "Remaining " : "Elapsed ") + text
    Accessible.description: remaining ? "Show elapsed time" : "Show remaining time"
    ToolTip.visible: hovered || visualFocus
    ToolTip.text: Accessible.description
    ToolTip.delay: 400
    padding: 0
    implicitWidth: Math.max(contentItem.implicitWidth, Theme.dp(32))
    implicitHeight: Math.max(contentItem.implicitHeight, Theme.dp(22))
    font.family: Theme.preferences.fontFamily
    font.pointSize: Theme.textSize(9)
    Keys.onReturnPressed: clicked()
    contentItem: Text {
        text: root.text; font: root.font
        color: root.hovered || root.visualFocus ? Theme.accent : Theme.muted
        verticalAlignment: Text.AlignVCenter
    }
    background: Item {}
}
