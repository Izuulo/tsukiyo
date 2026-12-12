import QtQuick
import Caelestia.Config
import qs.components
import qs.services

// tsukiyo: first of the status icons (StatusIcons.qml), whether the two monitors' workspaces switch together (WorkspaceLink, Super+K).
// Click toggles. Takes no room when there's nothing to link (no workspace rules, see hypr/hypr-user.lua).
Item {
    id: root

    property color colour: Colours.palette.m3secondary

    implicitWidth: icon.implicitWidth
    implicitHeight: WorkspaceLink.available ? icon.implicitHeight : 0
    visible: WorkspaceLink.available

    MaterialIcon {
        id: icon

        anchors.centerIn: parent
        animate: true
        text: WorkspaceLink.linked ? "link" : "link_off"
        color: WorkspaceLink.linked ? root.colour : Colours.palette.m3outline
        scale: mouse.containsMouse ? 1.15 : 1

        Behavior on scale {
            Anim {}
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: WorkspaceLink.toggle()
    }
}
