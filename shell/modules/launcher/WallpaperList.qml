pragma ComponentBehavior: Bound

import "items"
import QtQuick
import Quickshell
import Caelestia.Config
import qs.components.controls
import qs.services

PathView {
    id: root

    required property SearchBar search
    required property var screenState
    required property var panels
    required property var content

    readonly property int itemWidth: Tokens.sizes.launcher.wallpaperWidth * 0.8 + Tokens.padding.medium * 2

    readonly property int numItems: {
        const screen = (QsWindow.window as QsWindow)?.screen;
        if (!screen)
            return 0;

        // Screen width - 4x outer rounding - 2x max side thickness (cause centered)
        const barMargins = Math.max(Config.border.thickness, panels.bar.implicitWidth);
        let outerMargins = 0;
        if (panels.popouts.hasCurrent && panels.popouts.currentCenter + panels.popouts.nonAnimHeight / 2 > screen.height - content.implicitHeight - Config.border.thickness * 2)
            outerMargins = panels.popouts.nonAnimWidth;
        if ((screenState.utilities || screenState.sidebar) && panels.utilities.implicitWidth > outerMargins)
            outerMargins = panels.utilities.implicitWidth;
        const maxWidth = screen.width - Config.border.rounding * 4 - (barMargins + outerMargins) * 2;

        if (maxWidth <= 0)
            return 0;

        const maxItemsOnScreen = Math.floor(maxWidth / itemWidth);
        const visible = Math.min(maxItemsOnScreen, Config.launcher.maxWallpapers, scriptModel.values.length);

        if (visible === 2)
            return 1;
        if (visible > 1 && visible % 2 === 0)
            return visible - 1;
        return visible;
    }

    model: ScriptModel {
        id: scriptModel

        readonly property string search: root.search.text.split(" ").slice(1).join(" ")

        values: WallMeta.available ? WallMeta.query(search) : Wallpapers.query(search)
        // Izuulo/caelestia: only a new search / tab (or the first fill) recentres on the applied wallpaper. A deletion,
        // a favourite toggle or the daemon's list arriving keeps the view where it is (PathView already shifts the
        // index so the same wallpaper stays centred, or the next one slides in when the centred one is deleted).
        property string lastKey: ""
        property int lastCount: 0

        onValuesChanged: {
            const key = `${search}\u0000${WallMeta.tab}\u0000${WallMeta.available}`;
            const keep = key === lastKey && lastCount > 0 && values.length > 0;
            lastKey = key;
            lastCount = values.length;
            if (keep) {
                if (root.currentIndex < 0 || root.currentIndex >= values.length)
                    root.currentIndex = Math.max(0, Math.min(root.currentIndex, values.length - 1));
                return;
            }
            // a search starts on its best match, everything else (the Recent tab too) on the applied wallpaper
            root.currentIndex = search ? 0 : root.indexOfApplied(values);
        }
    }

    // Izuulo/caelestia: where the applied wallpaper sits in VALUES (0 when it isn't there). A video / scene is matched by
    // what skwd plays (Wallpapers.videoWhat): Caelestia's own path for it is the still frame wallfx cached, not the entry.
    function indexOfApplied(values: var): int {
        const what = Wallpapers.video ? Wallpapers.videoWhat : null;
        const i = values.findIndex(w => what?.type === "we" ? w.type === "we" && w.weId === what.we_id
            : what?.type === "video" ? w.type === "video" && w.file === what.path
            : w.path === Wallpapers.actualCurrent);
        return Math.max(0, i);
    }

    Component.onCompleted: {
        currentIndex = indexOfApplied(scriptModel.values);
        WallMeta.refresh(); // Izuulo/caelestia: pick up what skwd-daemon has learnt since (new videos, tags, favourites)
    }
    Component.onDestruction: Wallpapers.stopPreview()

    onCurrentItemChanged: {
        if (currentItem)
            Wallpapers.preview((currentItem as WallpaperItem).modelData.path);
    }

    implicitWidth: Math.min(numItems, count) * itemWidth
    pathItemCount: numItems
    cacheItemCount: 4

    snapMode: PathView.SnapToItem
    preferredHighlightBegin: 0.5
    preferredHighlightEnd: 0.5
    highlightRangeMode: PathView.StrictlyEnforceRange

    delegate: WallpaperItem {
        screenState: root.screenState
    }

    path: Path {
        startY: root.height / 2

        PathAttribute {
            name: "z"
            value: 0
        }
        PathLine {
            x: root.width / 2
            relativeY: 0
        }
        PathAttribute {
            name: "z"
            value: 1
        }
        PathLine {
            x: root.width
            relativeY: 0
        }
    }

    CustomMouseArea {
        function onWheel(event: WheelEvent): void {
            if (event.angleDelta.y > 0)
                root.decrementCurrentIndex();
            else if (event.angleDelta.y < 0)
                root.incrementCurrentIndex();
        }

        anchors.fill: parent
    }
}
