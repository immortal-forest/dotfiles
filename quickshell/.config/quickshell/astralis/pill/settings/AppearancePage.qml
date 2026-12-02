pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "../../colors"
import "../../services"
import "../../config"

/**
 * astralis — 相 APPEARANCE settings page (ported from Ricelin
 * pill/Appearance.qml), in four collapsible sections: Clock (format,
 * seconds), Colour (accent strength, wallpaper boost, palette), Visualizer,
 * and Interface (the Japanese-glyph toggle that gates every surface header,
 * UI scale, overview size, reduce motion, then a nav row into the font
 * picker). All of it
 * backs onto the Flags singleton (persisted flags.json), so every choice
 * lands live shell-wide and survives a daemon restart.
 *
 * Ricelin delta: the palette rows (static/dynamic/manual + the manual hue
 * strip, wallcolors.py backend) are dropped — matugen owns the astralis
 * palette end-to-end (wallpaper → Colors.json). TODO(follow-up): a matugen
 * SCHEME seg (scheme-vibrant / tonal-spot / content re-run on the current
 * wallpaper) can take that row's place.
 */
SettingsPage {
    id: root

    contentY: flick.contentY

    /**
     * The Crush80 keyboard section belongs to a separate project (the crush80
     * lights daemon, ~/dev/crush80-re/host). astralis doesn't depend on it:
     * the section shows only while that daemon is running AND reports the
     * keyboard connected (its pid + status files in $XDG_RUNTIME_DIR), and
     * is re-checked each time the page opens. No daemon, or no keyboard: hidden.
     */
    property bool kbdPresent: false
    Process {
        id: kbdProbe
        command: ["sh", "-c", "d=${XDG_RUNTIME_DIR:-/tmp}; kill -0 \"$(cat \"$d/crush80.pid\" 2>/dev/null)\" 2>/dev/null"
            + " && s=$(cat \"$d/crush80.status\" 2>/dev/null) && case \"$s\" in ''|waiting*|'keyboard found'*) exit 1;; esac"]
        onExited: (code) => root.kbdPresent = (code === 0)
    }
    Component.onCompleted: kbdProbe.running = true
    onActiveChanged: if (active) kbdProbe.running = true

    /**
     * The rows are a remote for crush80's own settings file (plain `key = value`,
     * owned by the daemon): read here, changed with `crush80 set`, so they show
     * what the file says even when it's edited by hand or the Super+Shift+K bind.
     */
    readonly property string kbdBin: Quickshell.env("HOME") + "/.local/bin/crush80"
    property var kbd: ({})
    FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/crush80/config"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.kbd = root.parseKbd(text())
    }
    function parseKbd(t) {
        const o = {};
        for (const line of t.split("\n")) {
            const s = line.trim();
            if (!s || s[0] === "#")
                continue;
            const c = s.indexOf(" # ");
            const body = c >= 0 ? s.slice(0, c) : s;
            const eq = body.indexOf("=");
            if (eq > 0)
                o[body.slice(0, eq).trim()] = body.slice(eq + 1).trim();
        }
        return o;
    }
    function kbdGet(k, d) { return root.kbd[k] !== undefined ? root.kbd[k] : d; }
    function kbdSet(k, v) {
        const o = Object.assign({}, root.kbd);
        o[k] = String(v);
        root.kbd = o; // show it now; the file change confirms it
        Quickshell.execDetached([root.kbdBin, "set", k, String(v)]);
    }

    readonly property var vizLayouts: [
        { label: "Top", value: "top" }, { label: "Bottom", value: "bottom" },
        { label: "Top + bottom", value: "topBottom" }, { label: "Sides", value: "sides" },
        { label: "Top + half sides", value: "topHalf" }, { label: "Top + sides", value: "topSides" },
        { label: "Full frame", value: "all" }
    ]

    rows: {
        var r = [
            { item: timeRow, kind: "seg", vals: [false, true], get: function () { return Flags.time12h; }, set: function (v) { Flags.time12h = v; } },
            { item: secRow, kind: "toggle", get: function () { return Flags.clockSeconds; }, set: function (v) { Flags.clockSeconds = v; } },
            { item: colorRow, kind: "seg", vals: ["subtle", "balanced", "bold"], get: function () { return Flags.uiColor; }, set: function (v) { Flags.uiColor = v; } },
            { item: wallRow, kind: "seg", vals: ["faithful", "balanced", "vivid"], get: function () { return Flags.wallReseed; }, set: function (v) { Flags.wallReseed = v; } },
            { item: paletteRow, kind: "seg", vals: ["material", "vivid", "authentic"], get: function () { return Flags.paletteMode; }, set: function (v) { Flags.paletteMode = v; } }
        ];
        // Shell-scope toggle only makes sense once a base16 mode is picked —
        // dropped from the keyboard-nav registry entirely while Material is
        // active, mirroring LookPage's conditional blur-detail rows.
        if (Flags.paletteMode !== "material")
            r.push({ item: base16Row, kind: "toggle", get: function () { return Flags.base16Shell; }, set: function (v) { Flags.base16Shell = v; } });
        r.push(
            { item: vizRow, kind: "toggle", get: function () { return Flags.musicViz; }, set: function (v) { Flags.musicViz = v; } },
            { item: vizLayoutRow, kind: "seg", vals: root.vizLayouts.map(function (o) { return o.value; }), get: function () { return Flags.vizLayout; }, set: function (v) { Flags.vizLayout = v; } },
            { item: vizCycleRow, kind: "toggle", get: function () { return Flags.vizColorCycle; }, set: function (v) { Flags.vizColorCycle = v; } },
            { item: vizFillRow, kind: "seg", vals: ["transparent", "opaque"], get: function () { return Flags.vizFill; }, set: function (v) { Flags.vizFill = v; } },
        );
        // Keyboard rows only exist while the crush80 daemon is running with the keyboard there.
        if (root.kbdPresent)
            r.push(
                { item: kbdRow, kind: "seg", vals: ["still", "music", "off"], get: function () { return root.kbdGet("lights", "music"); }, set: function (v) { root.kbdSet("lights", v); } },
                { item: kbdColorRow, kind: "seg", vals: ["theme", "rainbow", "custom"], get: function () { return root.kbdGet("colors", "theme"); }, set: function (v) { root.kbdSet("colors", v); } },
                { item: kbdStillRow, kind: "seg", vals: ["gradient", "wave", "breathe", "solid"], get: function () { return root.kbdGet("still", "gradient"); }, set: function (v) { root.kbdSet("still", v); } },
                { item: kbdStyleRow, kind: "seg", vals: ["bars", "columns", "pulse"], get: function () { return root.kbdGet("music.style", "bars"); }, set: function (v) { root.kbdSet("music.style", v); } },
                { item: kbdTypingRow, kind: "seg", vals: ["off", "glow", "ripple"], get: function () { return root.kbdGet("typing", "off"); }, set: function (v) { root.kbdSet("typing", v); } },
                { item: kbdBrightRow, kind: "seg", vals: [25, 50, 75, 100], get: function () { return Number(root.kbdGet("brightness", "100")); }, set: function (v) { root.kbdSet("brightness", v); } }
            );
        r.push(
            { item: glyphRow, kind: "toggle", get: function () { return Flags.showGlyphs; }, set: function (v) { Flags.showGlyphs = v; } },
            { item: scaleRow, kind: "seg", vals: [0.9, 1.0, 1.1, 1.25], get: function () { return Flags.uiScale; }, set: function (v) { Flags.uiScale = v; } },
            { item: dashScaleRow, kind: "seg", vals: [0.7, 0.8, 0.9, 1.0], get: function () { return Flags.dashScale; }, set: function (v) { Flags.dashScale = v; } },
            { item: motionRow, kind: "toggle", get: function () { return Flags.reduceMotion; }, set: function (v) { Flags.reduceMotion = v; } },
            { item: fontRow, kind: "nav", surface: "fontpicker" }
        );
        return r;
    }

    SettingsHeader {
        id: header
        anchors.top: parent.top
        s: root.s
        glyph: "相"
        title: "APPEARANCE"
        onBack: root.back()
    }

    Flickable {
        id: flick
        anchors.top: header.bottom
        anchors.topMargin: 4 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        onContentHeightChanged: returnToBounds()

        Column {
            id: content
            width: flick.width
            spacing: 0

            SettingsSection {
                s: root.s
                surface: root
                title: "Clock"
                key: "appearance/clock"

                SettingsRow {
                    id: timeRow
                    surface: root
                    name: "Time format"
                    icon: "clock"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "24H", value: false }, { label: "12H", value: true }]
                        value: Flags.time12h
                        onPicked: (v) => Flags.time12h = v
                    }
                }

                SettingsRow {
                    id: secRow
                    last: true
                    surface: root
                    name: "Clock seconds"
                    icon: "stopwatch"

                    LinkToggle {
                        s: root.s
                        accessibleName: secRow.name
                        on: Flags.clockSeconds
                        onToggled: Flags.clockSeconds = !Flags.clockSeconds
                    }
                }
            }

            SettingsSection {
                s: root.s
                surface: root
                title: "Colour"
                key: "appearance/colour"

                SettingsRow {
                    id: colorRow
                    surface: root
                    name: "Colorfulness"
                    sub: "How boldly the wallpaper accent colors the shell"
                    captionOnFocus: true
                    icon: "droplet"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "Subtle", value: "subtle" }, { label: "Balanced", value: "balanced" }, { label: "Bold", value: "bold" }]
                        value: Flags.uiColor
                        onPicked: (v) => Flags.uiColor = v
                    }
                }

                SettingsRow {
                    id: wallRow
                    surface: root
                    name: "Wallpaper boost"
                    sub: "Lift color from muted or grayscale wallpapers"
                    captionOnFocus: true
                    icon: "palette"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "Faithful", value: "faithful" }, { label: "Balanced", value: "balanced" }, { label: "Vivid", value: "vivid" }]
                        value: Flags.wallReseed
                        onPicked: (v) => Flags.wallReseed = v
                    }
                }

                SettingsRow {
                    id: paletteRow
                    last: Flags.paletteMode === "material"
                    surface: root
                    name: "Palette"
                    sub: "Base16 recolors terminal, browser and Spotify to match"
                    captionOnFocus: true
                    icon: "sparkles"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "Material", value: "material" }, { label: "Vivid", value: "vivid" }, { label: "Pywal", value: "authentic" }]
                        value: Flags.paletteMode
                        onPicked: (v) => Flags.paletteMode = v
                    }
                }

                SettingsRow {
                    id: base16Row
                    last: true
                    surface: root
                    name: "Flip the pill to base16 too"
                    sub: "Recolor the shell itself, not just apps"
                    captionOnFocus: true
                    icon: "monitor"
                    shown: Flags.paletteMode !== "material"

                    LinkToggle {
                        s: root.s
                        accessibleName: base16Row.name
                        on: Flags.base16Shell
                        onToggled: Flags.base16Shell = !Flags.base16Shell
                    }
                }
            }

            SettingsSection {
                s: root.s
                surface: root
                title: "Visualizer"
                key: "appearance/visualizer"
                // The edges menu opens past this section's last row; lift the
                // section so the one after it does not paint over the menu.
                z: vizDrop.showing ? 20 : 0

                // Names the PILL spectrum specifically: the full-screen visualizer
                // is a separate, runtime-only toggle (Super+B) that this setting
                // must not appear to own.
                SettingsRow {
                    id: vizRow
                    surface: root
                    name: "Pill spectrum"
                    sub: "Live audio bars in the resting pill — the full-screen visualizer is Super+B"
                    captionOnFocus: true
                    icon: "music"

                    LinkToggle {
                        s: root.s
                        accessibleName: vizRow.name
                        on: Flags.musicViz
                        onToggled: Flags.musicViz = !Flags.musicViz
                    }
                }

                SettingsRow {
                    id: vizLayoutRow
                    surface: root
                    name: "Visualizer edges"
                    sub: "Where the full-screen wave runs"
                    captionOnFocus: true
                    icon: "waves"
                    // Lift above the rows below so the open menu paints over them.
                    z: vizDrop.showing ? 20 : 0

                    SettingsDrop {
                        id: vizDrop
                        s: root.s
                        accessibleName: vizLayoutRow.name
                        options: root.vizLayouts
                        value: Flags.vizLayout
                        onPicked: (v) => Flags.vizLayout = v
                        // Close when the page goes away.
                        Connections {
                            target: root
                            function onActiveChanged() { if (!root.active) vizDrop.open = false; }
                        }
                    }
                }

                SettingsRow {
                    id: vizCycleRow
                    surface: root
                    name: "Visualizer colour cycle"
                    sub: "Full-screen wave drifts through every colour in the wallpaper palette"
                    captionOnFocus: true
                    icon: "palette"

                    LinkToggle {
                        s: root.s
                        accessibleName: vizCycleRow.name
                        on: Flags.vizColorCycle
                        onToggled: Flags.vizColorCycle = !Flags.vizColorCycle
                    }
                }

                SettingsRow {
                    id: vizFillRow
                    last: true
                    surface: root
                    name: "Visualizer fill"
                    sub: "Glass the wallpaper shows through, or one solid wave"
                    captionOnFocus: true
                    icon: "eye"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "Transparent", value: "transparent" }, { label: "Opaque", value: "opaque" }]
                        value: Flags.vizFill
                        onPicked: (v) => Flags.vizFill = v
                    }
                }
            }

            // Crush80 RGB keyboard: a remote for the crush80 daemon's own settings
            // (everything else: ~/.config/crush80/config); the shell never talks to the board.
            SettingsSection {
                visible: root.kbdPresent
                s: root.s
                surface: root
                title: "Keyboard"
                key: "appearance/keyboard"

                SettingsRow {
                    id: kbdRow
                    surface: root
                    name: "Keyboard lights"
                    sub: "Still, or the keys play the music and settle back when it stops"
                    captionOnFocus: true
                    icon: "keyboard"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "Still", value: "still" }, { label: "Music", value: "music" }, { label: "Off", value: "off" }]
                        value: root.kbdGet("lights", "music")
                        onPicked: (v) => root.kbdSet("lights", v)
                    }
                }

                SettingsRow {
                    id: kbdColorRow
                    surface: root
                    name: "Keyboard colours"
                    sub: "The wallpaper palette, a rainbow, or your own colours (crush80 config)"
                    captionOnFocus: true
                    icon: "sparkles"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "Wallpaper", value: "theme" }, { label: "Rainbow", value: "rainbow" }, { label: "Custom", value: "custom" }]
                        value: root.kbdGet("colors", "theme")
                        onPicked: (v) => root.kbdSet("colors", v)
                    }
                }

                SettingsRow {
                    id: kbdStillRow
                    surface: root
                    name: "Keyboard look"
                    sub: "At rest: a still gradient, a drifting wave, a slow breath, or one colour"
                    captionOnFocus: true
                    icon: "palette"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "Gradient", value: "gradient" }, { label: "Wave", value: "wave" }, { label: "Breathe", value: "breathe" }, { label: "Solid", value: "solid" }]
                        value: root.kbdGet("still", "gradient")
                        onPicked: (v) => root.kbdSet("still", v)
                    }
                }

                SettingsRow {
                    id: kbdStyleRow
                    surface: root
                    name: "Keyboard music"
                    sub: "Bars rising from the space bar, glowing columns, or the whole board on the beat"
                    captionOnFocus: true
                    icon: "music"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "Bars", value: "bars" }, { label: "Columns", value: "columns" }, { label: "Pulse", value: "pulse" }]
                        value: root.kbdGet("music.style", "bars")
                        onPicked: (v) => root.kbdSet("music.style", v)
                    }
                }

                SettingsRow {
                    id: kbdTypingRow
                    surface: root
                    name: "Keyboard typing"
                    sub: "A key you press lights up, or sends a ring across the board"
                    captionOnFocus: true
                    icon: "type"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "Off", value: "off" }, { label: "Glow", value: "glow" }, { label: "Ripple", value: "ripple" }]
                        value: root.kbdGet("typing", "off")
                        onPicked: (v) => root.kbdSet("typing", v)
                    }
                }

                SettingsRow {
                    id: kbdBrightRow
                    last: true
                    surface: root
                    name: "Keyboard brightness"
                    sub: "How bright the keys glow, still and music alike"
                    captionOnFocus: true
                    icon: "sun"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "25%", value: 25 }, { label: "50%", value: 50 }, { label: "75%", value: 75 }, { label: "100%", value: 100 }]
                        value: Number(root.kbdGet("brightness", "100"))
                        onPicked: (v) => root.kbdSet("brightness", v)
                    }
                }
            }

            SettingsSection {
                s: root.s
                surface: root
                title: "Interface"
                key: "appearance/interface"

                SettingsRow {
                    id: glyphRow
                    surface: root
                    name: "Japanese glyphs"
                    icon: "language"

                    LinkToggle {
                        s: root.s
                        accessibleName: glyphRow.name
                        on: Flags.showGlyphs
                        onToggled: Flags.showGlyphs = !Flags.showGlyphs
                    }
                }

                SettingsRow {
                    id: scaleRow
                    surface: root
                    name: "UI scale"
                    sub: "All screens. Each screen's own size is under Display"
                    captionOnFocus: true
                    icon: "scaling"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "90%", value: 0.9 }, { label: "100%", value: 1.0 }, { label: "110%", value: 1.1 }, { label: "125%", value: 1.25 }]
                        value: Flags.uiScale
                        onPicked: (v) => Flags.uiScale = v
                    }
                }

                SettingsRow {
                    id: dashScaleRow
                    surface: root
                    name: "Overview size"
                    sub: "How much of the screen the 覧 overview (Super+O) covers"
                    captionOnFocus: true
                    icon: "app-window"

                    SettingsSeg {
                        s: root.s
                        options: [{ label: "70%", value: 0.7 }, { label: "80%", value: 0.8 }, { label: "90%", value: 0.9 }, { label: "100%", value: 1.0 }]
                        value: Flags.dashScale
                        onPicked: (v) => Flags.dashScale = v
                    }
                }

                SettingsRow {
                    id: motionRow
                    surface: root
                    name: "Reduce motion"
                    icon: "waves"

                    LinkToggle {
                        s: root.s
                        accessibleName: motionRow.name
                        on: Flags.reduceMotion
                        onToggled: Flags.reduceMotion = !Flags.reduceMotion
                    }
                }

                SettingsRow {
                    id: fontRow
                    surface: root
                    name: "Font"
                    icon: "type"
                    sub: Flags.uiFont.length > 0 ? Flags.uiFont : Appearance.font.family
                    last: true

                    // Nav affordance, identical to the sidebar's NavChevron
                    // (16dp, stroke 2.2, on_surface when the row is current) so a
                    // drill-in reads the same on both sides of the surface.
                    GlyphIcon {
                        width: 16 * root.s
                        height: 16 * root.s
                        name: "chevron-right"
                        color: root.focusRowItem === fontRow ? Colors.on_surface : Colors.on_surface_variant
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        stroke: 2.2
                    }
                }
            }

            Item { width: 1; height: 10 * root.s }
        }
    }
}
