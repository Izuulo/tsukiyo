// The sort list opens above its chip, outside the dock: a click on a row must choose that
// sort, not fall through to the wallpapers under it.
import QtQuick
import QtTest
import "../../qml/minimal"
Item {
  id: root; width: 600; height: 500
  property int behind: 0
  property string chosen: ""
  // the wallpapers under the dock
  MouseArea { anchors.fill: parent; z: 1; onPressed: root.behind++ }
  // the dock, which catches its own clicks; the list sticks out above it
  Item {
    id: dock; z: 7; width: 300; height: 60; anchors.horizontalCenter: parent.horizontalCenter; y: 420
    MouseArea { anchors.fill: parent }
    SortMenu {
      id: menu; anchors.centerIn: parent
      service: QtObject { property string sortMode: "color"; function setSort(v) { root.chosen = v; sortMode = v } }
    }
  }
  TestCase {
    name: "SortMenu"; when: windowShown
    function init() { root.behind = 0; root.chosen = ""; menu.open = true; wait(200) }
    function test_row_click_chooses() {
      var p = menu.mapToItem(root, menu.width / 2, -8 - 6 - 15)   // the bottom row ("Custom")
      mouseClick(root, p.x, p.y)
      compare(root.chosen, "custom", "the row chose its sort")
      compare(root.behind, 0, "nothing under the list got the click")
    }
    function test_gap_does_not_fall_through() {
      var p = menu.mapToItem(root, menu.width / 2, -8 - 2)          // the list's bottom padding
      mouseClick(root, p.x, p.y)
      compare(root.behind, 0, "a click on the list's padding stays on it")
    }
  }
}
