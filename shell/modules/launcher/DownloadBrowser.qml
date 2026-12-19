pragma ComponentBehavior: Bound

// Izuulo/caelestia: the download window = the launcher drawer's "download" state (`>download `, opened from the strip's
// download button). Search + source switch + filters on top, a thumbnail grid below, Download / Download & apply for the
// picked one. Stills = Wallhaven, Animated = Steam Workshop; Wallhaven.qml / Workshop.qml do the searching and
// downloading (skwd-daemon imports what comes in). Esc goes back to the strip.

import "items"
import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services

Item {
    id: root

    required property var screenState

    property string source: "wallhaven" // "wallhaven" (Stills) | "workshop" (Animated)
    readonly property bool wallhaven: source === "wallhaven"
    readonly property var entries: wallhaven ? WallMeta.wallhavenEntries : WallMeta.workshopEntries
    readonly property var picked: grid.currentIndex >= 0 && grid.currentIndex < entries.length ? entries[grid.currentIndex] : null
    readonly property string pickedState: picked ? WallMeta.remoteState(picked) : ""
    readonly property string statusText: {
        if (wallhaven) {
            if (Wallhaven.error)
                return Wallhaven.error;
            if (Wallhaven.loading && !entries.length)
                return Tr.tr("searching wallhaven.cc…");
        } else {
            if (Workshop.error)
                return Workshop.error;
            if (Workshop.loading && !entries.length)
                return Tr.tr("searching the Workshop…");
            if (Workshop.message && Workshop.message !== "Download complete")
                return Workshop.message;
        }
        if (showingDetail)
            return Tr.tr("%1 of %2  ·  ← → browse  ·  ↵ download + apply  ·  shift ↵ download  ·  esc back to results").arg(grid.currentIndex + 1).arg(entries.length);
        return entries.length ? Tr.tr("%1 results  ·  ↵ download + apply  ·  shift ↵ download  ·  esc back").arg(entries.length) : Tr.tr("No results");
    }

    readonly property var sorts: [
        {
            id: "toplist",
            label: Tr.tr("Toplist")
        },
        {
            id: "date_added",
            label: Tr.tr("Latest")
        },
        {
            id: "relevance",
            label: Tr.tr("Relevance")
        }
    ]
    readonly property var cats: [Tr.tr("General"), Tr.tr("Anime"), Tr.tr("People")]
    // Wallhaven advanced filters (the second row): purity bits are sfw / sketchy / nsfw
    property bool advanced: false
    readonly property var ratingNames: [Tr.tr("Everyone"), Tr.tr("Questionable"), Tr.tr("Mature")]
    readonly property var periods: [
        {
            d: 1,
            label: Tr.tr("1d")
        },
        {
            d: 7,
            label: Tr.tr("1w")
        },
        {
            d: 30,
            label: Tr.tr("1M")
        },
        {
            d: 90,
            label: Tr.tr("3M")
        },
        {
            d: 365,
            label: Tr.tr("1y")
        }
    ]
    readonly property var purities: [Tr.tr("SFW"), Tr.tr("Sketchy"), Tr.tr("NSFW")]
    readonly property var atleasts: [
        {
            v: "",
            label: Tr.tr("Any")
        },
        {
            v: "1920x1080",
            label: "1080p"
        },
        {
            v: "2560x1440",
            label: "1440p"
        },
        {
            v: "3840x2160",
            label: "4K"
        }
    ]
    readonly property var ratioList: [
        {
            v: "",
            label: Tr.tr("Any")
        },
        {
            v: "16x9",
            label: "16:9"
        },
        {
            v: "16x10",
            label: "16:10"
        },
        {
            v: "21x9",
            label: "21:9"
        },
        {
            v: "32x9",
            label: "32:9"
        },
        {
            v: "4x3",
            label: "4:3"
        }
    ]
    readonly property var wsSorts: [
        {
            id: "trend",
            label: Tr.tr("Trending")
        },
        {
            id: "new",
            label: Tr.tr("New")
        },
        {
            id: "toprated",
            label: Tr.tr("Top rated")
        },
        {
            id: "popular",
            label: Tr.tr("Popular")
        }
    ]

    // Izuulo/caelestia: a Wallhaven picture smaller than one of the monitors asks before it downloads.
    // null = no question open, else { apply: bool, text: string }.
    property var lowRes: null

    // native pixels, not logical: a scaled 4K monitor still wants a 4K picture
    function shortMonitors(entry): list<string> {
        const m = /(\d+)\s*[x×]\s*(\d+)/i.exec(entry?.resolution ?? "");
        if (!m)
            return [];
        const w = parseInt(m[1]), h = parseInt(m[2]);
        return Quickshell.screens.map(s => ({
                    name: s.name,
                    w: Math.round(s.width * s.devicePixelRatio),
                    h: Math.round(s.height * s.devicePixelRatio)
                })).filter(o => w < o.w || h < o.h).map(o => `${o.name} (${o.w}×${o.h})`);
    }

    // Izuulo/caelestia: a click on a thumbnail opens it big, taking over the grid's place (search + filters stay on top).
    property bool detailOpen: false
    readonly property bool showingDetail: detailOpen && picked !== null

    function formatDate(v): string {
        if (!v)
            return "";
        const d = typeof v === "number" ? new Date(v * 1000) : new Date(String(v).replace(" ", "T"));
        return isNaN(d.getTime()) ? "" : Qt.formatDate(d, "d MMM yyyy");
    }

    function capital(s: string): string {
        return s ? s.charAt(0).toUpperCase() + s.slice(1) : "";
    }

    // [{ label, value }] for the picked one: what the source gives us, empty values left out
    readonly property var detailStats: {
        const e = picked;
        if (!e)
            return [];
        const st = e.stats ?? {};
        let rows;
        if (e.type === "wallhaven") {
            const short = shortMonitors(e);
            rows = [
                {
                    label: Tr.tr("Resolution"),
                    value: (e.resolution ?? "").replace(/x/i, " × ")
                },
                {
                    label: Tr.tr("Fits your screens"),
                    value: e.resolution ? (short.length ? Tr.tr("Soft on %1").arg(short.join(", ")) : Tr.tr("Sharp on all")) : ""
                },
                {
                    label: Tr.tr("Ratio"),
                    value: st.ratio ? Number(st.ratio).toFixed(2) + ":1" : ""
                },
                {
                    label: Tr.tr("File"),
                    value: [(st.fileType ?? "").replace("image/", "").toUpperCase(), st.size ? Workshop.size(st.size) : ""].filter(x => x).join(" · ")
                },
                {
                    label: Tr.tr("Views"),
                    value: st.views ? Workshop.count(st.views) : ""
                },
                {
                    label: Tr.tr("Favourites"),
                    value: st.favourites ? Workshop.count(st.favourites) : ""
                },
                {
                    label: Tr.tr("Category"),
                    value: capital(st.category ?? "")
                },
                {
                    label: Tr.tr("Rating"),
                    value: (st.purity ?? "").toUpperCase()
                },
                {
                    label: Tr.tr("Uploaded"),
                    value: formatDate(st.created)
                }
            ];
        } else {
            rows = [
                {
                    label: Tr.tr("Type"),
                    value: capital(st.kind ?? "")
                },
                {
                    label: Tr.tr("Size"),
                    value: st.size ? Workshop.size(st.size) : ""
                },
                {
                    label: Tr.tr("Subscribers"),
                    value: st.subscriptions ? Workshop.count(st.subscriptions) : ""
                },
                {
                    label: Tr.tr("Favourites"),
                    value: st.favourites ? Workshop.count(st.favourites) : ""
                },
                {
                    label: Tr.tr("Views"),
                    value: st.views ? Workshop.count(st.views) : ""
                },
                {
                    label: Tr.tr("Created"),
                    value: formatDate(st.created)
                },
                {
                    label: Tr.tr("Updated"),
                    value: st.updated && st.updated !== st.created ? formatDate(st.updated) : ""
                }
            ];
        }
        return rows.filter(r => r.value);
    }

    signal closeRequested

    onSourceChanged: {
        detailOpen = false;
        grid.currentIndex = 0;
        grid.positionViewAtBeginning();
    }

    // a new search empties the results: back to the grid
    onEntriesChanged: if (!entries.length)
        detailOpen = false

    function loadMore(): void {
        if (wallhaven)
            Wallhaven.loadMore();
        else
            Workshop.loadMore();
    }

    // ↵ = download + apply (the wallpaper changes once it is here), shift ↵ = download only
    function download(andApply: bool): void {
        if (!picked || lowRes)
            return;
        if (wallhaven && pickedState !== "local") {
            const short = shortMonitors(picked);
            if (short.length) {
                lowRes = {
                    apply: andApply,
                    text: Tr.tr("This one is %1, smaller than %2. It will look soft or stretched there.").arg(picked.resolution.replace(/x/i, "×")).arg(short.join(Tr.tr(" and ")))
                };
                return;
            }
        }
        startDownload(andApply);
    }

    function startDownload(andApply: bool): void {
        if (andApply) {
            WallMeta.apply(picked); // the window stays open: the thumbnail shows the progress, the wallpaper changes once it is here
        } else {
            WallMeta.download(picked);
        }
    }

    Component.onCompleted: field.forceActiveFocus()

    // the window owns the services while it is open (the Bindings give the old values back when it closes)
    Binding {
        target: WallMeta
        property: "remote"
        value: root.source
    }

    Binding {
        target: Wallhaven
        property: "query"
        value: field.text
        when: root.wallhaven
    }

    Binding {
        target: Workshop
        property: "query"
        value: field.text
        when: !root.wallhaven
    }

    Item {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Tokens.padding.large
        implicitHeight: bar.implicitHeight + filters.implicitHeight + Tokens.spacing.medium + (adv.visible ? adv.implicitHeight + Tokens.spacing.medium : advWs.visible ? advWs.implicitHeight + Tokens.spacing.medium : 0)
        height: implicitHeight

        Item {
            id: bar

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            implicitHeight: field.implicitHeight
            height: implicitHeight

            IconButton {
                id: closeButton

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                type: IconButton.Text
                onClicked: root.closeRequested()
            }

            Row {
                id: switcher

                anchors.right: closeButton.left
                anchors.rightMargin: Tokens.spacing.medium
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.spacing.small

                FilterChip {
                    on: root.wallhaven
                    label: Tr.tr("Stills")
                    icon: "image"
                    onClicked: root.source = "wallhaven"
                }

                FilterChip {
                    on: !root.wallhaven
                    label: Tr.tr("Steam")
                    icon: "animation"
                    onClicked: root.source = "workshop"
                }
            }

            SearchBar {
                id: field

                anchors.left: parent.left
                anchors.right: switcher.left
                anchors.rightMargin: Tokens.spacing.large
                anchors.verticalCenter: parent.verticalCenter
                placeholderText: root.wallhaven ? Tr.tr("Search Wallhaven…") : Tr.tr("Search the Steam Workshop…")

                // arrows move in the grid; left / right only at the text's ends so the caret still moves
                // (open on one: left / right go to the previous / next picture, up / down do nothing)
                Keys.onUpPressed: if (!root.showingDetail)
                    grid.moveCurrentIndexUp()
                Keys.onDownPressed: if (!root.showingDetail)
                    grid.moveCurrentIndexDown()
                Keys.onLeftPressed: event => {
                    if (root.showingDetail)
                        grid.moveCurrentIndexLeft();
                    else if (cursorPosition === 0)
                        grid.moveCurrentIndexLeft();
                    else
                        event.accepted = false;
                }
                Keys.onRightPressed: event => {
                    if (root.showingDetail)
                        grid.moveCurrentIndexRight();
                    else if (cursorPosition === length)
                        grid.moveCurrentIndexRight();
                    else
                        event.accepted = false;
                }
                Keys.onEscapePressed: {
                    if (root.lowRes)
                        root.lowRes = null;
                    else if (root.detailOpen)
                        root.detailOpen = false;
                    else
                        root.closeRequested();
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                        if (!event.isAutoRepeat)
                            root.download(!(event.modifiers & Qt.ShiftModifier));
                        event.accepted = true;
                    }
                }
            }
        }

        // sort + category / kind chips
        Row {
            id: filters

            anchors.top: bar.bottom
            anchors.topMargin: Tokens.spacing.medium
            anchors.left: parent.left
            spacing: Tokens.spacing.small

            Repeater {
                model: root.wallhaven ? root.sorts : root.wsSorts

                FilterChip {
                    required property var modelData

                    on: (root.wallhaven ? Wallhaven.sorting : Workshop.sorting) === modelData.id
                    label: modelData.label
                    onClicked: {
                        if (root.wallhaven)
                            Wallhaven.sorting = modelData.id;
                        else
                            Workshop.sorting = modelData.id;
                    }
                }
            }

            Item {
                implicitWidth: Tokens.spacing.medium
                implicitHeight: 1
            }

            // Wallhaven: General / Anime / People, never all three off
            Repeater {
                model: root.wallhaven ? root.cats : []

                FilterChip {
                    required property string modelData
                    required property int index

                    on: Wallhaven.categories[index] === "1"
                    label: modelData
                    onClicked: {
                        const c = Wallhaven.categories.split("");
                        c[index] = c[index] === "1" ? "0" : "1";
                        if (c.includes("1"))
                            Wallhaven.categories = c.join("");
                    }
                }
            }

            Item {
                implicitWidth: Tokens.spacing.medium
                implicitHeight: 1
            }

            FilterChip {
                on: root.advanced
                label: Tr.tr("Advanced")
                icon: "tune"
                onClicked: root.advanced = !root.advanced
            }

            // Workshop: Scenes / Videos, one of them stays on
            FilterChip {
                visible: !root.wallhaven
                on: Workshop.scenes
                label: Tr.tr("Scenes")
                onClicked: if (Workshop.videos || !on)
                    Workshop.scenes = !on
            }

            FilterChip {
                visible: !root.wallhaven
                on: Workshop.videos
                label: Tr.tr("Videos")
                onClicked: if (Workshop.scenes || !on)
                    Workshop.videos = !on
            }
        }

        // advanced Wallhaven filters: purity (nsfw needs the API key), minimum resolution, ratio
        Row {
            id: adv

            visible: root.wallhaven && root.advanced
            anchors.top: filters.bottom
            anchors.topMargin: Tokens.spacing.medium
            anchors.left: parent.left
            spacing: Tokens.spacing.small

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Tr.tr("Show")
                font: Tokens.font.label.small
                color: Colours.palette.m3onSurfaceVariant
            }

            Repeater {
                model: root.purities

                FilterChip {
                    required property string modelData
                    required property int index

                    on: Wallhaven.purity[index] === "1"
                    label: modelData
                    onClicked: {
                        const c = Wallhaven.purity.split("");
                        c[index] = c[index] === "1" ? "0" : "1";
                        if (c.includes("1"))
                            Wallhaven.purity = c.join("");
                    }
                }
            }

            Item {
                implicitWidth: Tokens.spacing.medium
                implicitHeight: 1
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Tr.tr("At least")
                font: Tokens.font.label.small
                color: Colours.palette.m3onSurfaceVariant
            }

            Repeater {
                model: root.atleasts

                FilterChip {
                    required property var modelData

                    on: Wallhaven.atleast === modelData.v
                    label: modelData.label
                    onClicked: Wallhaven.atleast = modelData.v
                }
            }

            Item {
                implicitWidth: Tokens.spacing.medium
                implicitHeight: 1
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Tr.tr("Ratio")
                font: Tokens.font.label.small
                color: Colours.palette.m3onSurfaceVariant
            }

            Repeater {
                model: root.ratioList

                FilterChip {
                    required property var modelData

                    on: Wallhaven.ratios === modelData.v
                    label: modelData.label
                    onClicked: Wallhaven.ratios = modelData.v
                }
            }
        }

        // advanced Workshop filters: age rating, and how far back "Trending" looks
        Row {
            id: advWs

            visible: !root.wallhaven && root.advanced
            anchors.top: filters.bottom
            anchors.topMargin: Tokens.spacing.medium
            anchors.left: parent.left
            spacing: Tokens.spacing.small

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Tr.tr("Show")
                font: Tokens.font.label.small
                color: Colours.palette.m3onSurfaceVariant
            }

            Repeater {
                model: root.ratingNames

                FilterChip {
                    required property string modelData
                    required property int index

                    on: Workshop.ratings[index] === "1"
                    label: modelData
                    onClicked: {
                        const c = Workshop.ratings.split("");
                        c[index] = c[index] === "1" ? "0" : "1";
                        if (c.includes("1"))
                            Workshop.ratings = c.join("");
                    }
                }
            }

            Item {
                visible: Workshop.sorting === "trend"
                implicitWidth: Tokens.spacing.medium
                implicitHeight: 1
            }

            StyledText {
                visible: Workshop.sorting === "trend"
                anchors.verticalCenter: parent.verticalCenter
                text: Tr.tr("Trending over")
                font: Tokens.font.label.small
                color: Colours.palette.m3onSurfaceVariant
            }

            Repeater {
                model: Workshop.sorting === "trend" ? root.periods : []

                FilterChip {
                    required property var modelData

                    on: Workshop.days === modelData.d
                    label: modelData.label
                    onClicked: Workshop.days = modelData.d
                }
            }
        }
    }

    GridView {
        id: grid

        readonly property real fadeAmount: 0.12
        readonly property int columns: Math.max(2, Math.floor(width / (Tokens.sizes.launcher.wallpaperWidth * 0.75)))

        anchors.top: header.bottom
        anchors.topMargin: Tokens.spacing.medium
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large
        clip: true
        opacity: root.showingDetail ? 0 : 1
        visible: opacity > 0.01
        enabled: !root.showingDetail

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        // the bottom of the list fades out instead of ending in a hard line above the buttons
        layer.enabled: true
        layer.effect: Mask {
            maskSource: fadeMask

            Rectangle {
                id: fadeMask

                layer.enabled: true
                visible: false
                implicitWidth: grid.width
                implicitHeight: grid.height

                gradient: Gradient {
                    orientation: Gradient.Vertical

                    GradientStop {
                        color: Qt.alpha("black", 1)
                        position: 1 - grid.fadeAmount
                    }
                    GradientStop {
                        color: Qt.alpha("black", 0)
                        position: 1
                    }
                }
            }
        }

        model: ScriptModel {
            values: root.entries
        }
        cellWidth: Math.floor(width / columns)
        cellHeight: Math.round(cellWidth * 9 / 16) + Tokens.padding.large * 3
        keyNavigationEnabled: false
        boundsBehavior: Flickable.StopAtBounds

        // a new search empties the results first: back to the first one
        onCountChanged: if (count === 0)
            currentIndex = 0
        onCurrentIndexChanged: {
            positionViewAtIndex(currentIndex, GridView.Contain);
            if (currentIndex >= count - columns * 2)
                root.loadMore();
        }
        onAtYEndChanged: if (atYEnd && count > 0)
            root.loadMore()
        // a tall window can show a whole page without scrolling: keep loading until it is full (or there is no more)
        onContentHeightChanged: if (count > 0 && contentHeight <= height)
            root.loadMore()

        delegate: DownloadItem {
            required property int index

            width: grid.cellWidth
            height: grid.cellHeight
            current: GridView.isCurrentItem
            onClicked: {
                grid.currentIndex = index;
                root.detailOpen = true;
            }
        }

        StyledScrollBar.vertical: StyledScrollBar {
            flickable: grid
        }
    }

    // The picked one, big: takes the grid's place (same area, so the search + filters stay on top and the buttons below).
    // Image on top, the stats under it.
    Item {
        id: detail

        anchors.top: header.bottom
        anchors.topMargin: Tokens.spacing.medium
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        anchors.leftMargin: Tokens.padding.large
        anchors.rightMargin: Tokens.padding.large
        opacity: root.showingDetail ? 1 : 0
        visible: opacity > 0.01
        scale: root.showingDetail ? 1 : 0.94
        transformOrigin: Item.Center

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {
                type: Anim.DefaultSpatial
            }
        }

        // the picture: the thumbnail straight away, the full one on top once it has loaded.
        // The frame is exactly the picture's size (no box around it), centred in the space above the stats.
        Item {
            id: picArea

            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: detail.height - stats.implicitHeight - Tokens.spacing.large

            StyledClippingRect {
                id: bigPic

                // the picture's real shape: Wallhaven's resolution ("2306x4096"), else the thumbnail's
                // (Wallhaven's large thumbnail is always a 16:9 crop, so a portrait picture came out 16:9)
                readonly property var res: {
                    const m = /^(\d+)\s*x\s*(\d+)$/.exec(root.picked?.resolution ?? "");
                    return m ? Qt.size(+m[1], +m[2]) : Qt.size(thumbImg.implicitWidth, thumbImg.implicitHeight);
                }
                readonly property real fit: res.width > 0 && res.height > 0 ? Math.min(picArea.width / res.width, picArea.height / res.height) : 0

                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                width: res.width * fit
                height: res.height * fit
                color: "transparent"
                radius: Tokens.rounding.large

                Image {
                    id: thumbImg

                    anchors.fill: parent
                    asynchronous: true
                    fillMode: root.picked?.orig ? Image.Stretch : Image.PreserveAspectCrop
                    source: root.picked?.orig || (root.picked?.path ?? "")
                    sourceSize.width: 1000
                }

                Image {
                    id: fullPic

                    anchors.fill: parent
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    source: root.showingDetail ? (root.picked?.full ?? "") : ""
                    // every pixel the frame has on this screen, up to the picture's own size
                    sourceSize.width: Math.min(Math.ceil(bigPic.width * ((QsWindow.window as QsWindow)?.devicePixelRatio ?? 1) * 1.25), 7680)
                    opacity: status === Image.Ready ? 1 : 0

                    Behavior on opacity {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }
                }

                // back to the results
                IconButton {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: Tokens.padding.medium
                    icon: "arrow_back"
                    type: IconButton.Tonal
                    onClicked: root.detailOpen = false
                }

                // ✓ in the folder, hourglass while it comes, ! failed
                StyledRect {
                    visible: root.pickedState !== ""
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: Tokens.padding.medium
                    implicitWidth: stateRow.implicitWidth + Tokens.padding.medium * 2
                    implicitHeight: stateRow.implicitHeight + Tokens.padding.small * 2
                    radius: Tokens.rounding.full
                    color: Colours.tPalette.m3surfaceContainer

                    Row {
                        id: stateRow

                        anchors.centerIn: parent
                        spacing: Tokens.spacing.small

                        MaterialIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.pickedState === "local" ? "check_circle" : root.pickedState === "downloading" ? "hourglass_top" : "error"
                            fill: root.pickedState === "local" ? 1 : 0
                            color: root.pickedState === "error" ? Colours.palette.m3error : Colours.palette.m3primary
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.pickedState === "local" ? Tr.tr("In your wallpapers") : root.pickedState === "downloading" ? Tr.tr("Downloading… %1%").arg(Math.round(WallMeta.remoteProgress(root.picked) * 100)) : Tr.tr("Download failed")
                            font: Tokens.font.label.medium
                        }
                    }
                }

                StyledRect {
                    visible: root.pickedState === "downloading"
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    implicitHeight: 4
                    implicitWidth: parent.width * WallMeta.remoteProgress(root.picked ?? {})
                    color: Colours.palette.m3primary
                }
            }
        }

        Column {
            id: stats

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: picArea.top
            anchors.topMargin: bigPic.height + Tokens.spacing.large
            spacing: Tokens.spacing.medium

            StyledText {
                visible: text !== ""
                width: parent.width
                elide: Text.ElideRight
                text: root.picked?.title ?? ""
                font: Tokens.font.title.medium
            }

            StyledText {
                visible: text !== ""
                width: parent.width
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.WordWrap
                text: root.picked?.stats?.description ?? ""
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }

            Flow {
                width: parent.width
                spacing: Tokens.spacing.small

                Repeater {
                    model: ScriptModel {
                        values: root.detailStats
                    }

                    Column {
                        id: tile

                        required property var modelData

                        spacing: 0
                        rightPadding: Tokens.spacing.large

                        StyledText {
                            text: tile.modelData.label
                            font: Tokens.font.label.medium
                            color: Colours.palette.m3onSurfaceVariant
                        }

                        StyledText {
                            text: tile.modelData.value
                            font: Tokens.font.title.small
                            color: Colours.palette.m3onSurface
                        }
                    }
                }
            }

            // Wallhaven's palette of the picture, or the Workshop item's tags
            Flow {
                visible: (root.picked?.stats?.colours?.length ?? 0) + (root.picked?.tags?.length ?? 0) > 0
                width: parent.width
                spacing: Tokens.spacing.small

                Repeater {
                    model: ScriptModel {
                        values: root.picked?.stats?.colours ?? []
                    }

                    Rectangle {
                        required property string modelData

                        width: 18
                        height: 18
                        radius: width / 2
                        color: modelData
                    }
                }

                Repeater {
                    model: ScriptModel {
                        values: (root.picked?.tags ?? []).slice(0, 14)
                    }

                    StyledRect {
                        id: chip

                        required property string modelData

                        implicitWidth: chipText.implicitWidth + Tokens.padding.medium * 2
                        implicitHeight: chipText.implicitHeight + Tokens.padding.small
                        radius: Tokens.rounding.full
                        color: Colours.tPalette.m3surfaceContainerHigh

                        StyledText {
                            id: chipText

                            anchors.centerIn: parent
                            text: chip.modelData
                            font: Tokens.font.label.small
                            color: Colours.palette.m3onSurfaceVariant
                        }
                    }
                }
            }
        }
    }

    Item {
        id: footer

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large
        implicitHeight: buttons.implicitHeight
        height: implicitHeight

        StyledText {
            anchors.left: parent.left
            anchors.right: buttons.left
            anchors.rightMargin: Tokens.spacing.large
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: root.statusText
            font: Tokens.font.label.small
            color: (root.wallhaven ? Wallhaven.error : Workshop.error) ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
        }

        Row {
            id: buttons

            anchors.right: parent.right
            spacing: Tokens.spacing.small

            TextButton {
                text: Tr.tr("Download")
                type: TextButton.Tonal
                disabled: !root.picked || root.pickedState === "local" || root.pickedState === "downloading"
                onClicked: root.download(false)
            }

            TextButton {
                text: Tr.tr("Download & apply")
                type: TextButton.Filled
                disabled: !root.picked
                onClicked: root.download(true)
            }
        }
    }
    // the low-resolution question: dims the window, Esc or a click outside goes back
    Item {
        anchors.fill: parent
        z: 10
        opacity: root.lowRes ? 1 : 0
        visible: opacity > 0.01

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha("black", 0.5)
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.lowRes = null
            onWheel: wheel => wheel.accepted = true
        }

        StyledRect {
            anchors.centerIn: parent
            implicitWidth: Math.min(parent.width - Tokens.padding.large * 2, 440)
            implicitHeight: question.implicitHeight + Tokens.padding.large * 2
            radius: Tokens.rounding.large
            color: Colours.palette.m3surfaceContainerHigh

            MouseArea {
                anchors.fill: parent // a click on the card isn't a click outside it
            }

            Column {
                id: question

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.medium

                Row {
                    spacing: Tokens.spacing.small

                    MaterialIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "flag"
                        fill: 1
                        color: Colours.palette.m3tertiary
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Tr.tr("Lower resolution than your monitor")
                        font: Tokens.font.title.small
                    }
                }

                StyledText {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.lowRes?.text ?? ""
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.body.medium
                }

                Row {
                    anchors.right: parent.right
                    spacing: Tokens.spacing.small

                    TextButton {
                        text: Tr.tr("Go back")
                        type: TextButton.Tonal
                        onClicked: root.lowRes = null
                    }

                    TextButton {
                        text: Tr.tr("Download anyway")
                        type: TextButton.Filled
                        onClicked: {
                            const apply = root.lowRes.apply;
                            root.lowRes = null;
                            root.startDownload(apply);
                        }
                    }
                }
            }
        }
    }
}
