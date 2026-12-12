.pragma library

// Izuulo/caelestia: how opaque the shell's glass (Colours.transparency.base) is.
// Light glass is a fixed 0.2 more opaque: dark text on a busy blurred picture needs it.
// Dark glass follows what's behind the panels (PANEL_LUMINANCE, 0-1: the brightest of the areas they open over, from
// shell/assets/panel-luminance.py). Over a dark wallpaper it stays as configured; over white clouds a 0.5 panel mixed
// to mid-grey and its light text dropped to a contrast of 1.9, so it gets up to 0.275 more opaque (0.775 from 0.5).
function base(configured, light, panelLuminance) {
    const behind = Number.isFinite(panelLuminance) ? panelLuminance : 0;
    const boost = light ? 0.2 : 0.5 * Math.max(0, behind - 0.45);
    return Math.max(0, Math.min(1, configured + boost));
}
