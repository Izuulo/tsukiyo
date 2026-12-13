pragma ComponentBehavior: Bound

// tsukiyo: the strip's wallpaper panel. Right-click a card: its panel (favourite, delete, a scene's own settings).
// The "Scene" chip: the panel for what's playing (also pause / resume and sound). WallScene does the work; a change
// to the playing scene restarts it, a change to another scene is kept for when it plays.

import "items"
import "../../utils/scripts/sceneprops.js" as SceneProps
import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services

Item {
    id: root

    property real maxHeight: 300
    readonly property int columns: Math.max(1, Math.floor((width + Tokens.spacing.small) / 280))
    readonly property real cellWidth: (width - Tokens.spacing.small * (columns - 1)) / columns
    readonly property int cardHeight: 52

    // a right-clicked card: favourite (kept here, as skwd takes a moment) and the two-step delete
    property bool fav: WallScene.target?.favourite ?? false
    property bool confirmDelete: false

    implicitHeight: Math.min(header.implicitHeight + (WallScene.weId && WallScene.rowNames.length > 0 ? Tokens.spacing.medium + grid.implicitHeight : 0), maxHeight)

    Component.onCompleted: WallScene.load()

    // another wallpaper: the panel fades and slides in again
    Connections {
        function onTargetChanged(): void {
            root.fav = WallScene.target?.favourite ?? false;
            root.confirmDelete = false;
            switchAnim.restart();
        }

        target: WallScene
    }

    ParallelAnimation {
        id: switchAnim

        Anim {
            target: body
            property: "opacity"
            from: 0
            to: 1
            type: Anim.DefaultEffects
        }
        Anim {
            target: body
            property: "y"
            from: -Tokens.padding.medium
            to: 0
            type: Anim.DefaultSpatial
        }
    }

    Timer {
        id: confirmTimeout

        interval: 4000
        onTriggered: root.confirmDelete = false
    }

    // a setting's name, left of its control
    component RowLabel: StyledText {
        elide: Text.ElideRight
        font: Tokens.font.body.medium
        color: Colours.palette.m3onSurface
    }

    Item {
        id: body

        width: parent.width
        height: parent.height

        // ── title + pause / sound / favourite / delete ──
        Item {
            id: header

            anchors.left: parent.left
            anchors.right: parent.right
            implicitHeight: Math.max(titleCol.implicitHeight, controls.implicitHeight)

            Column {
                id: titleCol

                anchors.left: parent.left
                anchors.right: controls.left
                anchors.rightMargin: Tokens.spacing.medium
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    width: parent.width
                    spacing: Tokens.spacing.small

                    StyledText {
                        width: Math.min(implicitWidth, parent.width - (playingBadge.visible ? playingBadge.width + parent.spacing : 0))
                        text: WallScene.title || Tr.tr("Nothing playing")
                        elide: Text.ElideRight
                        font: Tokens.font.body.builders.large.weight(Font.Medium).build()
                        color: Colours.palette.m3onSurface
                    }

                    // the right-clicked wallpaper is the one playing
                    StyledRect {
                        id: playingBadge

                        visible: !!WallScene.target && WallScene.isPlaying
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: badgeText.implicitWidth + Tokens.padding.medium * 2
                        implicitHeight: badgeText.implicitHeight + Tokens.padding.extraSmall * 2
                        radius: Tokens.rounding.full
                        color: Colours.palette.m3primaryContainer

                        StyledText {
                            id: badgeText

                            anchors.centerIn: parent
                            text: Tr.tr("Playing")
                            font: Tokens.font.label.small
                            color: Colours.palette.m3onPrimaryContainer
                        }
                    }
                }

                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    text: {
                        if (WallScene.restarting || WallScene.restartQueued)
                            return Tr.tr("Restarting the scene…");
                        if (!WallScene.fetched)
                            return Tr.tr("Reading its settings…");
                        if (WallScene.kind === "static")
                            return Tr.tr("Picture");
                        if (WallScene.kind === "video")
                            return Tr.tr("Video");
                        if (!WallScene.weId)
                            return "";
                        if (WallScene.rowNames.length === 0)
                            return Tr.tr("Wallpaper Engine scene · no settings of its own");
                        return WallScene.isPlaying ? Tr.tr("Wallpaper Engine scene · changes restart it") : Tr.tr("Wallpaper Engine scene · changes apply when it plays");
                    }
                    font: Tokens.font.label.medium
                    color: Colours.palette.m3onSurfaceVariant

                    Behavior on text {
                        SequentialAnimation {
                            Anim {
                                target: subtitleFade
                                property: "opacity"
                                to: 0
                                type: Anim.FastEffects
                            }
                            PropertyAction {}
                            Anim {
                                target: subtitleFade
                                property: "opacity"
                                to: 1
                                type: Anim.FastEffects
                            }
                        }
                    }

                    id: subtitleFade
                }
            }

            Row {
                id: controls

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.spacing.small

                // chips that come and go slide their neighbours along and fade in
                add: Transition {
                    Anim {
                        property: "opacity"
                        from: 0
                        to: 1
                        type: Anim.DefaultEffects
                    }
                    Anim {
                        property: "scale"
                        from: 0.85
                        to: 1
                        type: Anim.FastSpatial
                    }
                }
                move: Transition {
                    Anim {
                        properties: "x"
                        type: Anim.DefaultSpatial
                    }
                }

                FilterChip {
                    visible: !!WallScene.weId && Object.keys(SceneProps.toSave(WallScene.properties, WallScene.values)).length > 0
                    icon: "restart_alt"
                    label: Tr.tr("Defaults")
                    onClicked: WallScene.reset()
                }

                // for every scene, not just this one (rain, snow, scratches drawn as particles)
                FilterChip {
                    visible: !!WallScene.weId
                    on: !WallScene.noParticles
                    icon: "grain"
                    label: WallScene.noParticles ? Tr.tr("No particles") : Tr.tr("Particles")
                    onClicked: WallScene.setNoParticles(!WallScene.noParticles)
                }

                StyledSlider {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: WallScene.isPlaying && !WallScene.muted
                    implicitWidth: 120
                    interactionOnMove: false
                    value: WallScene.volume / 100
                    onInteraction: v => WallScene.setVolume(Math.round(v * 100))
                }

                FilterChip {
                    visible: WallScene.isPlaying
                    on: !WallScene.muted
                    icon: WallScene.muted ? "volume_off" : "volume_up"
                    label: WallScene.muted ? Tr.tr("Muted") : `${WallScene.volume}%`
                    onClicked: WallScene.setMuted(!WallScene.muted)
                }

                FilterChip {
                    visible: WallScene.isPlaying
                    on: WallScene.paused
                    icon: WallScene.paused ? "play_arrow" : "pause"
                    label: WallScene.paused ? Tr.tr("Resume") : Tr.tr("Pause")
                    onClicked: WallScene.setPaused(!WallScene.paused)
                }

                FilterChip {
                    visible: !!WallScene.target && WallMeta.available
                    on: root.fav
                    icon: "favorite"
                    label: root.fav ? Tr.tr("Favourite") : Tr.tr("Add to favourites")
                    onClicked: {
                        WallMeta.toggleFavourite(Object.assign({}, WallScene.target, {
                            favourite: root.fav
                        }));
                        root.fav = !root.fav;
                    }
                }

                // first click arms it (red, for a few seconds), the second deletes for good
                FilterChip {
                    visible: !!WallScene.target
                    icon: root.confirmDelete ? "delete_forever" : "delete"
                    label: root.confirmDelete ? Tr.tr("Delete permanently? Click again") : Tr.tr("Delete")
                    color: root.confirmDelete ? Colours.palette.m3errorContainer : "transparent"
                    border.color: root.confirmDelete ? Colours.palette.m3error : Colours.palette.m3outlineVariant
                    onClicked: {
                        if (!root.confirmDelete) {
                            root.confirmDelete = true;
                            confirmTimeout.restart();
                            return;
                        }
                        root.confirmDelete = false;
                        if (WallMeta.remove(WallScene.target))
                            WallScene.panelOpen = false;
                    }

                    Behavior on implicitWidth {
                        Anim {
                            type: Anim.FastSpatial
                        }
                    }
                }
            }
        }

        // ── the scene's own settings ──
        StyledFlickable {
            id: flick

            visible: !!WallScene.weId
            anchors.top: header.bottom
            anchors.topMargin: Tokens.spacing.medium
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            clip: true
            contentHeight: grid.implicitHeight
            flickableDirection: Flickable.VerticalFlick

            StyledScrollBar.vertical: StyledScrollBar {
                flickable: flick
            }

            Flow {
                id: grid

                width: flick.width
                spacing: Tokens.spacing.small

                // a setting shown or hidden by another one (its condition): the rest glide into place
                move: Transition {
                    Anim {
                        properties: "x,y"
                        type: Anim.DefaultSpatial
                    }
                }

                // keyed by name, so a change of value updates the card in place (its switch / slider animates)
                Repeater {
                    model: ScriptModel {
                        values: WallScene.rowNames
                    }

                    Loader {
                        id: cell

                        required property string modelData
                        required property int index
                        readonly property var row: WallScene.rowMap[modelData] ?? ({
                                type: "text",
                                label: ""
                            })
                        readonly property bool heading: row.type === "text" || row.type === "group"
                        // a choice gets as many columns as its options need on one line (rough: 8 px a letter)
                        readonly property real comboWidth: row.type === "combo" ? 180 + (row.options ?? []).reduce((w, o) => w + ("" + o.label).length * 8 + 48, 0) : 0
                        readonly property int span: heading ? root.columns : row.type === "combo" ? Math.max(Math.min(2, root.columns), Math.min(root.columns, Math.ceil(comboWidth / root.cellWidth))) : (row.type === "textinput" || row.type === "color") ? Math.min(2, root.columns) : 1

                        width: root.cellWidth * span + Tokens.spacing.small * (span - 1)
                        sourceComponent: heading ? headingC : cardC

                        // cards come in one after another
                        opacity: 0
                        scale: 0.96
                        Component.onCompleted: enter.start()

                        SequentialAnimation {
                            id: enter

                            PauseAnimation {
                                duration: Math.max(0, Math.min(cell.index, 12)) * 18
                            }
                            ParallelAnimation {
                                Anim {
                                    target: cell
                                    property: "opacity"
                                    to: 1
                                    type: Anim.DefaultEffects
                                }
                                Anim {
                                    target: cell
                                    property: "scale"
                                    to: 1
                                    type: Anim.FastSpatial
                                }
                            }
                        }

                        Component {
                            id: headingC

                            StyledText {
                                topPadding: Tokens.padding.small
                                text: cell.row.label
                                wrapMode: Text.WordWrap
                                font: cell.row.type === "group" ? Tokens.font.label.large : Tokens.font.label.medium
                                color: Colours.palette.m3onSurfaceVariant
                            }
                        }

                        Component {
                            id: cardC

                            StyledRect {
                                implicitHeight: Math.max(root.cardHeight, control.implicitHeight + Tokens.padding.small * 2)
                                radius: Tokens.rounding.medium
                                color: Colours.layer(Colours.palette.m3surfaceContainer, 2)

                                // a switch card toggles from anywhere on it
                                StateLayer {
                                    visible: cell.row.type === "bool"
                                    radius: parent.radius
                                    color: Colours.palette.m3onSurface
                                    onClicked: WallScene.set(cell.row.name, !cell.row.value)
                                }

                                RowLabel {
                                    id: nameLabel

                                    anchors.left: parent.left
                                    anchors.leftMargin: Tokens.padding.large
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: cell.row.type === "bool" ? parent.width - control.width - Tokens.padding.large * 2 - Tokens.spacing.small : Math.min(implicitWidth, (parent.width - Tokens.padding.large * 2) * 0.4)
                                    text: cell.row.label
                                }

                                Loader {
                                    id: control

                                    anchors.right: parent.right
                                    anchors.rightMargin: Tokens.padding.large
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: cell.row.type === "bool" ? implicitWidth : parent.width - nameLabel.width - Tokens.padding.large * 2 - Tokens.spacing.medium
                                    sourceComponent: ({
                                            bool: boolC,
                                            slider: sliderC,
                                            combo: comboC,
                                            color: colourC,
                                            textinput: textC
                                        })[cell.row.type] ?? null
                                }
                            }
                        }

                        Component {
                            id: boolC

                            StyledSwitch {
                                checked: !!cell.row.value
                                onToggled: {
                                    WallScene.set(cell.row.name, checked);
                                    checked = Qt.binding(() => !!cell.row.value); // follows Defaults again
                                }
                            }
                        }

                        Component {
                            id: sliderC

                            Item {
                                id: sl

                                readonly property var spec: cell.row.slider ?? {
                                    min: 0,
                                    max: 1,
                                    step: 1,
                                    decimals: 0
                                }
                                readonly property real current: Math.max(spec.min, Math.min(spec.max, +cell.row.value || 0))

                                implicitHeight: Math.max(slider.implicitHeight, num.implicitHeight)

                                StyledSlider {
                                    id: slider

                                    anchors.left: parent.left
                                    anchors.right: num.left
                                    anchors.rightMargin: Tokens.spacing.small
                                    anchors.verticalCenter: parent.verticalCenter
                                    interactionOnMove: false
                                    value: (sl.current - sl.spec.min) / (sl.spec.max - sl.spec.min)
                                    onInteraction: v => {
                                        const raw = sl.spec.min + v * (sl.spec.max - sl.spec.min);
                                        const stepped = Math.round(raw / sl.spec.step) * sl.spec.step;
                                        WallScene.set(cell.row.name, +stepped.toFixed(sl.spec.decimals));
                                    }
                                }

                                StyledText {
                                    id: num

                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 44
                                    horizontalAlignment: Text.AlignRight
                                    text: (sl.spec.min + slider.pos * (sl.spec.max - sl.spec.min)).toFixed(sl.spec.decimals)
                                    font: Tokens.font.label.medium
                                    color: Colours.palette.m3onSurfaceVariant
                                }
                            }
                        }

                        Component {
                            id: comboC

                            Flow {
                                layoutDirection: Qt.RightToLeft
                                spacing: Tokens.spacing.small

                                Repeater {
                                    model: cell.row.options

                                    FilterChip {
                                        required property var modelData

                                        anchors.verticalCenter: undefined
                                        on: modelData.value == cell.row.value
                                        label: modelData.label
                                        onClicked: WallScene.set(cell.row.name, modelData.value)
                                    }
                                }
                            }
                        }

                        // colours: the shell's own colours, a hue slider, and the colour now
                        Component {
                            id: colourC

                            Item {
                                id: colourBox

                                readonly property var rgb: SceneProps.parseColour(cell.row.value)
                                readonly property color current: Qt.rgba(rgb[0], rgb[1], rgb[2], 1)

                                function pick(c: color): void {
                                    WallScene.set(cell.row.name, SceneProps.formatColour([c.r, c.g, c.b]));
                                }

                                implicitHeight: 24

                                Row {
                                    id: swatches

                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: Tokens.spacing.extraSmall

                                    Repeater {
                                        model: [Colours.palette.m3primary, Colours.palette.m3secondary, Colours.palette.m3tertiary, Colours.palette.m3error, Colours.palette.m3onSurface, "#ffffff", "#000000"]

                                        StyledRect {
                                            required property color modelData

                                            implicitWidth: 18
                                            implicitHeight: 18
                                            radius: Tokens.rounding.full
                                            color: modelData
                                            border.width: 1
                                            border.color: Colours.palette.m3outlineVariant
                                            scale: dotHover.hovered ? 1.2 : 1

                                            Behavior on scale {
                                                Anim {
                                                    type: Anim.FastSpatial
                                                }
                                            }

                                            HoverHandler {
                                                id: dotHover

                                                cursorShape: Qt.PointingHandCursor
                                            }

                                            TapHandler {
                                                onTapped: colourBox.pick(parent.modelData)
                                            }
                                        }
                                    }
                                }

                                // hue, keeping the colour's saturation and lightness (a grey gets a full-strength hue)
                                StyledSlider {
                                    anchors.left: swatches.right
                                    anchors.leftMargin: Tokens.spacing.medium
                                    anchors.right: now.left
                                    anchors.rightMargin: Tokens.spacing.medium
                                    anchors.verticalCenter: parent.verticalCenter
                                    interactionOnMove: false
                                    value: Math.max(0, colourBox.current.hslHue)
                                    onInteraction: v => {
                                        const c = colourBox.current;
                                        const sat = c.hslSaturation > 0.05 ? c.hslSaturation : 0.8;
                                        const light = c.hslLightness > 0.05 && c.hslLightness < 0.95 ? c.hslLightness : 0.5;
                                        colourBox.pick(Qt.hsla(Math.min(v, 0.999), sat, light, 1));
                                    }
                                }

                                StyledRect {
                                    id: now

                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    implicitWidth: 36
                                    implicitHeight: 22
                                    radius: Tokens.rounding.full
                                    color: colourBox.current
                                    border.width: 1
                                    border.color: Colours.palette.m3outlineVariant
                                }
                            }
                        }

                        Component {
                            id: textC

                            StyledTextField {
                                text: "" + (cell.row.value ?? "")
                                onEditingFinished: {
                                    if (text !== "" + (cell.row.value ?? ""))
                                        WallScene.set(cell.row.name, text);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
