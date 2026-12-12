import Quickshell

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool session
    property bool launcher
    property bool dashboard
    property bool utilities
    property bool sidebar
    property bool pages        // page switcher (modules/pages): Alt+Tab, Super+Tab
    property bool pagesSticky  // opened with Super+Tab: stays open, windows can be dragged

    // Dashboard state
    property int dashboardTab
    property date dashboardDate: new Date()

    // Page switcher state: the selected card
    property int pagesIndex
}
