pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../colors"

/**
 * astralis — shared session flags persisted to a small JSON file and watched
 * for external change (ported from Ricelin pill/Singletons/Flags.qml), so
 * every astralis daemon reads and writes the same Do-Not-Disturb and
 * Keep-Awake state live without a second notification server or idle
 * inhibitor. Toggling in one surface updates the others on the next file
 * event, and the state survives a daemon restart.
 *
 * Ricelin deltas: the manual-palette fields (manualHue/manualDark/manualSat,
 * wallcolors.py backend) are dropped — matugen owns the astralis palette.
 * Everything else is kept verbatim even where its consumer lands in a later
 * phase (record, idle, nightLight…); JsonAdapter defaults keep them inert.
 */
Singleton {
    id: root

    property alias dnd: adapter.dnd
    // Settings → Notifications (pushed into the Notifications service below).
    property alias dndSchedule: adapter.dndSchedule
    property alias dndFrom: adapter.dndFrom
    property alias dndTo: adapter.dndTo
    property alias dndUrgent: adapter.dndUrgent
    property alias notifPopup: adapter.notifPopup
    property alias notifSound: adapter.notifSound
    property alias notifApps: adapter.notifApps
    /** Launcher apps that always start on the NVIDIA dGPU ({ desktopId: true }). */
    property alias gpuApps: adapter.gpuApps
    /** Settings groups folded shut ({ "page/section": true }), see SettingsSection. */
    property alias collapsedSections: adapter.collapsedSections
    /** appnap (Settings → App nap). ~/.local/bin/appnap reads these keys from flags.json too. */
    property alias napSwap: adapter.napSwap
    property alias napNotify: adapter.napNotify
    property alias napAutoMin: adapter.napAutoMin
    property alias napSkipAudio: adapter.napSkipAudio
    property alias napNever: adapter.napNever
    property alias airplane: adapter.airplane
    property alias time12h: adapter.time12h
    property alias clockSeconds: adapter.clockSeconds
    property alias showGlyphs: adapter.showGlyphs
    property alias uiColor: adapter.uiColor
    property alias wallReseed: adapter.wallReseed
    property alias paletteMode: adapter.paletteMode
    property alias base16Shell: adapter.base16Shell
    property alias uiScale: adapter.uiScale
    /** Per-monitor shell size, {output name: factor}; missing = "Auto" (see scaleFor). */
    property alias monScale: adapter.monScale
    /** Size of the 覧 overview board, relative to the UI scale. */
    property alias dashScale: adapter.dashScale
    property alias reduceMotion: adapter.reduceMotion
    property alias uiFont: adapter.uiFont
    property alias lockFont: adapter.lockFont
    property alias recordBackend: adapter.recordBackend
    property alias recordCountdown: adapter.recordCountdown
    property alias recordSource: adapter.recordSource
    property alias recordDir: adapter.recordDir
    property alias recordFps: adapter.recordFps
    property alias recordQuality: adapter.recordQuality
    property alias recordCursor: adapter.recordCursor
    property alias recordMic: adapter.recordMic
    property alias recordDesktop: adapter.recordDesktop
    property alias recordClearedBefore: adapter.recordClearedBefore
    property alias idleDimMin: adapter.idleDimMin
    property alias idleLockMin: adapter.idleLockMin
    property alias idleScreenOffMin: adapter.idleScreenOffMin
    property alias idleSuspendMin: adapter.idleSuspendMin
    property alias lockBeforeSleep: adapter.lockBeforeSleep
    property alias screenOffKeepLid: adapter.screenOffKeepLid
    property alias screenOffLock: adapter.screenOffLock
    property alias weatherCity: adapter.weatherCity
    property alias musicViz: adapter.musicViz
    property alias vizColorCycle: adapter.vizColorCycle
    property alias vizLayout: adapter.vizLayout
    property alias kbdLights: adapter.kbdLights
    property alias kbdColors: adapter.kbdColors
    property alias kbdBrightness: adapter.kbdBrightness
    property alias vizFill: adapter.vizFill
    property alias rainLength: adapter.rainLength
    property alias rainSequence: adapter.rainSequence
    property alias rainActive: adapter.rainActive
    property alias rainOnWallpaper: adapter.rainOnWallpaper
    property alias rainOnUnlock: adapter.rainOnUnlock
    property alias rainHang: adapter.rainHang
    property alias rainSpeed: adapter.rainSpeed
    property alias rainAmount: adapter.rainAmount
    property alias rainSize: adapter.rainSize
    property alias rainOpacity: adapter.rainOpacity
    property alias rainTint: adapter.rainTint
    property alias rainSky: adapter.rainSky
    property alias rainBehind: adapter.rainBehind
    property alias nightLightMode: adapter.nightLightMode
    property alias nightLightTemp: adapter.nightLightTemp
    property alias nightLightOnMin: adapter.nightLightOnMin
    property alias nightLightOffMin: adapter.nightLightOffMin

    // Push flags into their consumers from here so neither singleton needs to
    // know Flags exists (Ricelin wires Notifs.dnd the same way, shell-side).
    // A Binding survives the consumers' own defaults and re-asserts on every
    // flags.json change.
    Binding {
        target: Motion
        property: "reduceMotion"
        value: adapter.reduceMotion
    }
    Binding {
        target: Notifications
        property: "dnd"
        value: adapter.dnd
    }
    Binding { target: Notifications; property: "scheduleOn"; value: adapter.dndSchedule }
    Binding { target: Notifications; property: "quietFrom"; value: adapter.dndFrom }
    Binding { target: Notifications; property: "quietTo"; value: adapter.dndTo }
    Binding { target: Notifications; property: "urgentThrough"; value: adapter.dndUrgent }
    Binding { target: Notifications; property: "popupLength"; value: adapter.notifPopup }
    Binding { target: Notifications; property: "sound"; value: adapter.notifSound }
    Binding { target: Notifications; property: "appRules"; value: adapter.notifApps }

    /** Per-app notification mode: "alert" (default, drops the key) | "silent" | "off". */
    function setNotifApp(app, mode, aliases) {
        var m = Object.assign({}, adapter.notifApps);
        // An app row's rule lives on its own key ("@<desktop id>"); the
        // per-sender rules it folds in are cleared so one place decides.
        for (var i = 0; aliases && i < aliases.length; i++)
            if (aliases[i] !== app) delete m[aliases[i]];
        if (mode === "silent" || mode === "off")
            m[app] = mode;
        else
            delete m[app];
        adapter.notifApps = m;
    }

    /** Keep (or stop keeping) a window class out of appnap's auto-nap. */
    function setNapNever(cls, never) {
        var m = Object.assign({}, adapter.napNever);
        if (never)
            m[cls] = true;
        else
            delete m[cls];
        adapter.napNever = m;
    }

    /** Fold (or unfold) a settings group; only folded keys are stored. */
    function setSectionCollapsed(key, on) {
        var m = Object.assign({}, adapter.collapsedSections);
        if (on)
            m[key] = true;
        else
            delete m[key];
        adapter.collapsedSections = m;
    }

    /** Pin (or unpin) a desktop entry to the NVIDIA dGPU for launcher starts. */
    /**
     * The shell's px scale `s` on one screen — every per-screen window
     * (pill, lock, overview, desktop widgets, depth clock, settings) reads
     * this, so a screen is sized in one place.
     *
     * It used to be `height / 1080 × uiScale`, which sizes by pixel COUNT:
     * docked to a 27" 1440p MSI beside the 16" 1600p panel at 1.6×, the pill
     * came out ~1.6× bigger on the monitor in physical terms. Now the base
     * is PHYSICAL — the screen's logical px per mm, anchored so the built-in
     * panel looks exactly as it always has — times a per-monitor factor
     * (Settings › Display, "Shell size") times the global UI scale.
     *
     * "Auto" (no entry in monScale) gives an external monitor 1.2× the
     * laptop's physical size, since a desk monitor sits further away than
     * the panel under your hands. A screen that reports no physical size
     * (projector, headless) falls back to the old height rule.
     */
    readonly property real mmUnit: 0.19566   // s-units per logical-px-per-mm: eDP-2 (1000 px tall, 4.73 px/mm) → 0.926
    function autoScale(scr) {
        return scr && /^(eDP|LVDS|DSI)/.test(String(scr.name)) ? 1.0 : 1.2;
    }
    function monFactor(scr) {
        if (!scr)
            return 1;
        var f = adapter.monScale ? adapter.monScale[scr.name] : undefined;
        return (typeof f === "number" && f > 0) ? f : root.autoScale(scr);
    }
    function baseScale(scr) {
        if (!scr)
            return 1;
        var d = scr.physicalPixelDensity;
        if (d > 1 && d < 40)
            return d * root.mmUnit;
        return scr.height / 1080;
    }
    function scaleFor(scr) {
        return root.baseScale(scr) * root.monFactor(scr) * adapter.uiScale;
    }
    /** factor > 0 pins one monitor; 0 returns it to Auto. */
    function setMonScale(name, factor) {
        var m = Object.assign({}, adapter.monScale);
        if (factor > 0)
            m[name] = factor;
        else
            delete m[name];
        adapter.monScale = m;
    }

    function setGpuApp(id, on) {
        var m = Object.assign({}, adapter.gpuApps);
        if (on)
            m[id] = true;
        else
            delete m[id];
        adapter.gpuApps = m;
    }
    // Colourfulness (Settings → Appearance): map the string pref onto the
    // Colors singleton's numeric vibrancy so the whole shell recolours live.
    // Colors stays dependency-free (it never imports services); Flags pushes,
    // exactly as it does for Motion/Notifications above.
    Binding {
        target: Colors
        property: "vibrancy"
        value: adapter.uiColor === "bold" ? 2 : (adapter.uiColor === "subtle" ? 0 : 1)
    }

    // Palette mode (Settings → Appearance → Palette): base16 is already a
    // final, deliberately-chosen palette (vivid from the seed color, or
    // authentic/pywal-style from the raw image), so once the SHELL itself is
    // actually showing it, the vibrancy tint layer must be bypassed entirely —
    // otherwise Colors.qml would re-tint an already-final palette on top of
    // matugen's base16 remap. Keys on "is the shell showing base16", which is
    // paletteMode !== "material" AND base16Shell — `base16Shell` alone means
    // nothing while paletteMode is "material" (shell still reads plain M3
    // Colors.json then), and paletteMode alone doesn't flip the shell unless
    // base16Shell is also on (apps-only base16 leaves the shell M3). Same
    // dependency-free push as `vibrancy` above.
    Binding {
        target: Colors
        property: "bypassTint"
        value: adapter.paletteMode !== "material" && adapter.base16Shell
    }

    // Gates the rfkill sweep below. Stays false until the initial file load
    // resolves (set in the FileView's onLoaded/onLoadFailed, which fire AFTER the
    // adapter deserialize that drives onAirplaneChanged), so the load-time edge is
    // suppressed and only genuine post-load toggles touch the radios.
    property bool airplaneReady: false

    /**
     * The persisted values have landed (or there was no file). Until then
     * every property holds its QML default — a consumer that acts on them at
     * startup (Hypridle writing hypridle.conf) must wait for this.
     */
    property bool loaded: false

    /**
     * Airplane mode: one rfkill sweep per USER flag edge — on blocks every radio
     * (wifi + bluetooth), off unblocks them all. Guarded by `command -v rfkill`
     * so a machine without the tool degrades to a silent no-op. The load-time
     * edge is skipped (see airplaneReady): daemon start reflects the radios'
     * actual state instead of unconditionally re-blocking from a persisted
     * `true`; the user re-toggles to re-apply.
     */
    onAirplaneChanged: {
        if (!root.airplaneReady)
            return;
        rfkillProc.running = false;
        rfkillProc.command = ["sh", "-c",
            "command -v rfkill >/dev/null 2>&1 && rfkill "
            + (adapter.airplane ? "block" : "unblock") + " all || true"];
        rfkillProc.running = true;
    }

    Process {
        id: rfkillProc
    }

    /**
     * May we overwrite what is currently on disk?
     *
     * JsonAdapter does NOT report a malformed file as a load failure — it
     * reports LOADED and silently falls back to every default (verified). With
     * the write wired straight to onAdapterUpdated that is a settings shredder:
     * one unreadable read, then the next toggle anywhere in the shell
     * serialises defaults over the user's real file and the lot is gone, with
     * printErrors:false keeping it silent. A read can come back unreadable
     * without the file ever being bad — writeAdapter() is a plain truncate +
     * write, not an atomic rename, so any second astralis process (a `qs -p`
     * dev harness, a second daemon) that reads mid-write sees a torn file.
     *
     * So parse the raw text ourselves and refuse to write anything we could not
     * read back. Empty counts as safe: there is nothing to lose, and treating
     * it as unreadable would wedge saving forever on a legitimately empty file.
     * `watchChanges` re-runs this on every file event, so a file that is fixed
     * (or finishes being written) re-enables saving on its own.
     */
    property bool writable: false

    function contentIsSane(txt) {
        const t = (txt === undefined || txt === null) ? "" : String(txt).trim();
        if (t.length === 0)
            return true;
        try {
            const o = JSON.parse(t);
            return o !== null && typeof o === "object" && !Array.isArray(o);
        } catch (e) {
            return false;
        }
    }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.cache/astralis/flags.json"
        blockLoading: true
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onAdapterUpdated: {
            if (!root.writable)
                return;
            writeAdapter();
        }
        onLoaded: {
            const ok = root.contentIsSane(text());
            if (!ok && root.writable)
                console.warn("astralis Flags: ~/.cache/astralis/flags.json did not parse — "
                    + "holding all writes so the file on disk is preserved. "
                    + "Fix or delete it to resume saving settings.");
            root.writable = ok;
            root.airplaneReady = true;
            root.loaded = true;
        }
        onLoadFailed: function (error) {
            // Defer the first-run default write until mkdir has created the cache
            // dir (dirReady); mkdirProc.onExited re-runs reload() so a missing file
            // still materialises, just after the dir exists. A genuinely absent
            // file is the one case where defaults ARE the truth, so this is also
            // where writing first becomes safe.
            if (error === FileViewError.FileNotFound) {
                root.writable = root.dirReady;
                if (root.dirReady)
                    writeAdapter();
            }
            root.airplaneReady = true;
            root.loaded = true;
        }

        JsonAdapter {
            id: adapter
            property bool dnd: false
            // Quiet hours (minutes since midnight; from > to wraps past midnight).
            property bool dndSchedule: false
            property int dndFrom: 1380
            property int dndTo: 420
            property bool dndUrgent: true
            property string notifPopup: "normal"
            property bool notifSound: false
            property var notifApps: ({})
            property var gpuApps: ({})
            property var collapsedSections: ({})
            // appnap: the script reads these by name, keep them stable.
            property bool napSwap: true       // push a napped app's RAM to swap (off: freeze only)
            property bool napNotify: true
            property int napAutoMin: 0        // nap apps left minimized this long; 0 = off
            property bool napSkipAudio: true  // auto-nap leaves apps playing/recording audio alone
            property var napNever: ({})       // { window class: true } never auto-napped
            property bool airplane: false
            property bool time12h: false
            property bool clockSeconds: false
            property bool showGlyphs: true
            property string uiColor: "balanced"
            property string wallReseed: "balanced"
            property string paletteMode: "material"
            property bool base16Shell: false
            property real uiScale: 1.0
            property var monScale: ({})
            property real dashScale: 0.8
            property bool reduceMotion: false
            property string uiFont: ""
            // The lock screen's DISPLAY face — the clock, the date, and the
            // 鎖 mark. Separate from `uiFont` because the lock is the one
            // surface in the shell that is nothing but type at display size,
            // where a face chosen for 11px settings rows has no say. "" keeps
            // it on the UI family, which is what it was before.
            property string lockFont: ""
            // "" = whichever installed recorder ScreenRec prefers; otherwise a
            // pinned binary name (gpu-screen-recorder / wl-screenrec / wf-recorder).
            property string recordBackend: ""
            property int recordCountdown: 5
            property string recordSource: "screen"
            property string recordDir: ""
            property int recordFps: 60
            property string recordQuality: "high"
            property bool recordCursor: true
            property bool recordMic: true
            property bool recordDesktop: true
            property real recordClearedBefore: 0
            property int idleDimMin: 0
            property int idleLockMin: 5
            property int idleScreenOffMin: 6
            property int idleSuspendMin: 0
            property bool lockBeforeSleep: true
            // Power-menu "Screen off": also hold the lid-switch inhibitor (shut
            // lid keeps tasks running), and lock the session as it blanks.
            property bool screenOffKeepLid: true
            property bool screenOffLock: false
            property string weatherCity: ""
            // Rest-pill spectrum. Deliberately NOT read by the full-screen
            // visualizer (modules/visualizer), which is its own runtime toggle.
            property bool musicViz: true
            // Full-screen visualizer: walk the whole wallpaper palette instead
            // of holding one primary→tertiary→secondary gradient.
            property bool vizColorCycle: false
            // Full-screen visualizer edges: top | bottom | topBottom | sides |
            // topHalf (top, bleeding ~40% down the sides) | topSides (one wave up, across and down, round the top corners) |
            // all (one loop round the whole screen).
            property string vizLayout: "topBottom"
            // Crush80 keyboard lights, read by the separate crush80 daemon (it owns the
            // board; the shell only stores the choice, and works the same without it): "still" (a resting look) |
            // "music" (plays the sound, still look when quiet) | "off" (stock effect).
            property string kbdLights: "music"
            // Keyboard colours, still and music alike: "wall" (wallpaper palette) | "rgb" (rainbow).
            property string kbdColors: "wall"
            // Keyboard master brightness, percent: the daemon scales its colours by it
            // (the board's own level is held at full while it runs).
            property int kbdBrightness: 100
            // Full-screen visualizer body: "transparent" (glass that fades
            // toward the screen edge) | "opaque" (one solid fill, the old look).
            property string vizFill: "transparent"
            // Retroact Rain (modules/rain, services/RetroactRain.qml): how long
            // it rises before fading — "short" (~20 s event) | "long" (~1 min) |
            // "endless" (until stopped) — and what plays it besides the key.
            property string rainLength: "short"
            // "full" = fall → hang → rise | "rise" = only the rising part
            property string rainSequence: "full"
            // An Indefinite rain is ON: set while one plays, cleared only when
            // the user stops it — so it comes back after a lock or a restart.
            property bool rainActive: false
            property bool rainOnWallpaper: true
            property bool rainOnUnlock: false
            // Its look; defaults = the approved look. hang = s the drops hang
            // still; speed/amount/size/opacity in %; tint "water" (cool white)
            // or a Colors role; sky = the faint ripples overhead while it
            // rises; behind = back drops pass behind the wallpaper's subject.
            property real rainHang: 2.4
            property int rainSpeed: 100
            property int rainAmount: 55
            property int rainSize: 100
            property int rainOpacity: 100
            property string rainTint: "water"
            property bool rainSky: true
            property bool rainBehind: true
            property string nightLightMode: "off"
            property int nightLightTemp: 4000
            property int nightLightOnMin: 1260
            property int nightLightOffMin: 450
        }
    }

    // writeAdapter() can't create directories; create the cache dir first, then
    // reload so a first-run missing file is written only after the dir exists.
    property bool dirReady: false
    Component.onCompleted: mkdirProc.running = true
    Process {
        id: mkdirProc
        command: ["mkdir", "-p", Quickshell.env("HOME") + "/.cache/astralis"]
        onExited: {
            root.dirReady = true;
            file.reload();
        }
    }
}
