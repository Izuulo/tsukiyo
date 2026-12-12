pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

// One page's windows in the Super+Tab spread (Spread.qml keeps two: the page shown and the one sliding out).
Item {
    id: layer

    required property Item spread       // Spread
    required property var list
    required property var froms
    required property var slots
    required property bool current

    width: spread.width
    height: spread.height

    StyledText {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: layer.spread.stripBottom / 2
        visible: layer.list.length === 0
        opacity: 0.7 * layer.spread.p
        text: qsTr("No windows on this page")
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.title.medium
    }

    function tile(i: int): Item {
        return rep.itemAt(i);
    }

    Repeater {
        id: rep

        model: ScriptModel {
            values: layer.list
        }

        SpreadWindow {
            required property var modelData
            required property int index

            toplevel: modelData
            spread: layer.spread
            idx: index
            current: layer.current
            from: layer.froms[index] ?? layer.spread.geom(modelData)
            to: layer.slots[index] ?? from
        }
    }
}
