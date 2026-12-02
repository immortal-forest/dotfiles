pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * astralis — wallpaper theming bridge.
 *
 * Wallpaper SELECTION + DISPLAY is owned by skwd-wall (skwd-wall-v2 picker →
 * skwd-walld draws via its own skwd-paper engine with a GPU shader transition).
 * astralis owns only the THEMING: skwd's externalMatugenCommand hook calls
 * scripts/setwall per pick, which resolves the full-res image, then runs matugen +
 * chroma-rescue + base16/pywal and writes Colors.json + the app configs.
 *
 * This singleton exposes two things the shell still needs:
 *   - `current`  — the wallpaper on screen, mirrored live from
 *     ~/.cache/astralis/current-wallpaper (written by setwall, whoever ran it),
 *     consumed by the lock screen background.
 *   - `retheme()` — recolour from the current wallpaper WITHOUT re-displaying it,
 *     fired when an Appearance setting (paletteMode / wallReseed / base16Shell)
 *     changes so the palette repaints live.
 */
Singleton {
    id: root

    readonly property string setwall: Quickshell.env("HOME") + "/.config/quickshell/astralis/scripts/setwall"

    // The wallpaper on screen; "" until one has ever been set.
    property string current: ""

    /**
     * `current` as an image Qt can decode at full size — there is no webp
     * plugin here, and a skwd LIVE wallpaper records its 640×360
     * video-thumbs/*.webp. A jpg/png is itself; anything else becomes one
     * full-res frame of the source video (found like setwall finds a thumb's
     * full image), or the file converted, cached in ~/.cache/astralis/stills/.
     * "" while that runs (~0.5 s). Read by Retroact Rain and the depth cut-out.
     */
    property string still: ""
    onCurrentChanged: refreshStill()
    function refreshStill() {
        if (!root.current.length) {
            root.still = "";
            return;
        }
        if (/\.(jpe?g|png|bmp)$/i.test(root.current)) {
            root.still = root.current;
            return;
        }
        root.still = "";
        if (stillProc.running)
            return;     // onExited re-runs for the newest wallpaper
        stillProc.src = root.current;
        stillProc.command = ["sh", "-c", root.stillScript, "_", root.current];
        stillProc.running = true;
    }
    readonly property string stillScript: '
        src="$1"; out="$HOME/.cache/astralis/stills"; mkdir -p "$out"
        case "$src" in
          */video-thumbs/*)
            b="${src##*/}"; b="${b%.*}"; name="${b##*--}"; cand=""
            lw="$HOME/.cache/skwd-wall-v2/last-wallpaper.json"
            [ -f "$lw" ] && command -v jq >/dev/null && cand="$(jq -r ".path // empty" "$lw" 2>/dev/null)"
            c="${cand##*/}"
            if [ -n "$cand" ] && [ -f "$cand" ] && [ "${c%.*}" = "$name" ]; then src="$cand"
            else f="$(find -H "$HOME/wallpapers" -type f -name "$name.*" 2>/dev/null | head -n1)"; [ -n "$f" ] && src="$f"; fi ;;
        esac
        dst="$out/$(stat -c "%n %Y" "$src" | md5sum | cut -c1-16).jpg"
        [ -s "$dst" ] || ffmpeg -loglevel error -y -i "$src" -frames:v 1 -vf "scale=min(3840\\,iw):-2" -q:v 2 "$dst" </dev/null || exit 1
        printf "%s\\n" "$dst"'
    Process {
        id: stillProc
        property string src: ""
        stdout: StdioCollector { id: stillOut }
        stderr: StdioCollector { id: stillErr }
        onExited: function (code) {
            if (stillProc.src !== root.current) {
                root.refreshStill();
                return;
            }
            var p = stillOut.text.trim().split("\n").pop();
            if (code !== 0 || !p.length)
                console.warn("astralis Wallpaper: no still for", root.current, stillErr.text.trim());
            root.still = code === 0 && p.length ? p : "";
        }
    }

    FileView {
        path: Quickshell.env("HOME") + "/.cache/astralis/current-wallpaper"
        watchChanges: true      // stays live across external setwall runs
        printErrors: false      // silent before the first apply
        onFileChanged: reload()
        onLoaded: root.current = text().trim()
    }

    /**
     * Live palette refresh when an Appearance setting changes: recolour from the
     * CURRENT wallpaper without re-displaying it — RETHEME_ONLY skips recording a
     * new current-wallpaper, so only matugen + chroma-rescue + base16 re-run.
     * Debounced so dragging across a segmented control fires one retheme, not
     * three. Fire-and-forget: setwall rewrites Colors.json, which the Colors
     * singleton already watches.
     */
    function retheme() {
        if (!root.current.length)
            return;
        Quickshell.execDetached(["sh", "-c", 'RETHEME_ONLY=1 exec "$1" "$2"', "_", root.setwall, root.current]);
    }
    Timer {
        id: rethemeDebounce
        interval: 400
        onTriggered: root.retheme()
    }
    Connections {
        target: Flags
        function onWallReseedChanged() { rethemeDebounce.restart(); }
        function onPaletteModeChanged() { rethemeDebounce.restart(); }
        function onBase16ShellChanged() { rethemeDebounce.restart(); }
    }

    /**
     * Bring the wallpaper back when skwd-walld (beta.26) loses it. It reaps the
     * still renderer every output shares when ANY output departs and respawns
     * it only when it sees an output added. Two ways that leaves screens bare:
     *   - unplugging the MSI: nothing is added, so the laptop stays bare;
     *   - a fast wake bounce: the NVIDIA flip timeout drops DP-1's wl_output
     *     and it returns ~0.4 s later, skwd folds remove+add into one
     *     reconcile, reaps, and never restores (a 3 s bounce restores fine).
     * So 4 s after any monitor event, and once at shell start (a reload fixes
     * it), re-apply skwd's current wallpaper on every connected output that
     * has no background layer. Nothing else uses that layer; if the
     * wallpaper is up this does nothing, so no transition or re-theme.
     */
    readonly property string redrawScript: '
        command -v skwd-helm >/dev/null && command -v jq >/dev/null || exit 0
        drawn="$(hyprctl layers -j | jq -r "to_entries[] | select((.value.levels[\\"0\\"] // []) | length > 0) | .key")"
        skwd-helm current --json | jq -r ".outputs[] | select(.connected) | [.name, (.current // .path // empty)] | @tsv" |
        while IFS="$(printf "\\t")" read -r o p; do
            [ -n "$p" ] || continue
            printf "%s\\n" "$drawn" | grep -qxF "$o" && continue
            echo "astralis: no wallpaper on $o, re-applying $p" >&2
            skwd-helm apply "$p" --output "$o"
        done'
    Timer {
        id: redraw
        interval: 4000
        onTriggered: Quickshell.execDetached(["sh", "-c", root.redrawScript])
    }
    Timer {
        interval: 10000     // past skwd-walld's own login restore
        running: true
        onTriggered: redraw.restart()
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name.startsWith("monitorremoved") || event.name.startsWith("monitoradded"))
                redraw.restart();
        }
    }
}
