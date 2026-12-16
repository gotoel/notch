// Everything the notch shows: the song, weather, load, batteries, and the saved choices.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower

Singleton {
    id: info

    // ---- choices: each notch has its own (Choices.qml), kept in ~/.local/state/notchd/settings.json as
    // { "notches": [ { style, colour, custom, show, hide, size, pinned, onTop, position, output }, ... ] }.
    // The first notch's are also written at the top level, where they were before there could be
    // several notches, so an older notch started again still finds its look. The players' rules
    // ("sources", below) are kept beside them, once for all notches. The presets have a file of
    // their own (below), which a notch from before them, saving its settings, leaves alone.
    property var notches: []
    onNotchesChanged: saveSoon() // one more or one fewer
    readonly property var styles: ["graphite", "outline", "transparent", "bare", "progress", "island"]
    property bool ready: false // read: from now on changes are saved
    // No settings file yet: the notch has never run here, so it opens once by itself to be seen.
    property bool firstRun: false
    // What the open notch can show below the song, in its order; each notch shows those it doesn't
    // hide (Choices.hide). As one string, so it only changes when an item or a device comes or goes.
    readonly property string openKeys: ["players", "weather", "highlow", "rain", "cpu", "gpu", "memory"]
        .concat(batteries.map(b => b.key), ["date"]).join("\n")
    FileView {
        id: settingsFile
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/notchd/settings.json"
        blockLoading: true
        printErrors: false
        onLoaded: info.read(text())
        onLoadFailed: { info.firstRun = !info.ready; info.read(""); } // no file yet: one notch with the defaults
    }
    Component { id: maker; Choices {} }
    // Read once, after the file has been (not on start: it may not be read yet). A file from
    // before there could be several notches is the first notch's choices.
    function read(text) {
        if (ready) return;
        let data = {};
        try { data = JSON.parse(text) ?? {}; } catch (e) {}
        const list = Array.isArray(data.notches) && data.notches.length ? data.notches : [data];
        notches = list.map(n => maker.createObject(info, upgraded(n)));
        sources = sourcesFrom(data.sources);
        oldPresets = data.presets; // where presets were kept at first: moved to their own file
        forgetOld();
        ready = true;
        movePresets();
        saveSoon(); // in the new shape straight away
    }
    // Saved a moment later, so changes made together are written once: a second write
    // while one is under way is dropped, losing what it had.
    function saveSoon() { if (ready) saving.restart(); }
    Timer {
        id: saving
        interval: 50
        onTriggered: {
            const all = info.notches.map(n => n.saved);
            settingsFile.setText(JSON.stringify(Object.assign({}, all[0], { notches: all, sources: info.sources }), null, 4) + "\n");
        }
    }
    // Old or hand-written choices, made right: only known names, of the right kind.
    function upgraded(n) {
        n = n && typeof n === "object" ? n : {};
        const text = (v, fallback) => typeof v === "string" && v ? v : fallback;
        let style = text(n.style, ""), colour = text(n.colour, "system");
        // One theme used to be both: "album" and "island" took the cover's colour.
        if (!styles.includes(style)) {
            const old = text(n.theme, "");
            colour = old === "album" || old === "island" ? "album" : "system";
            style = styles.includes(old) ? old : "graphite";
        }
        let show = Array.isArray(n.show) ? n.show.filter(x => typeof x === "string") : ["weather"];
        // "headset" and "mouse" were the choices before every battery was shown.
        if (show.some(x => x === "headset" || x === "mouse"))
            show = [...show.filter(x => x !== "headset" && x !== "mouse"), "batteries"];
        // "temps" was the CPU and the GPU together.
        if (show.includes("temps"))
            show = [...show.filter(x => x !== "temps"), "cpu", "gpu"];
        return { style: style, colour: colour, custom: /^#[0-9a-fA-F]{6}$/.test(n.custom) ? n.custom : "#b763cb", show: show,
                 size: ["small", "medium", "large"].includes(n.size) ? n.size : "small", pinned: n.pinned === true,
                 onTop: n.onTop === true, position: text(n.position, ""), output: text(n.output, ""),
                 hide: Array.isArray(n.hide) ? n.hide.filter(x => typeof x === "string") : [] };
    }
    // A new notch with these choices, after the others. `arriving`: unseen until shell.qml shows it.
    function add(choices, arriving) {
        const c = maker.createObject(info, Object.assign(upgraded(choices), { arriving: !!arriving }));
        notches = [...notches, c];
        return c;
    }
    // Never the last one: it is what another would be cloned from.
    function remove(c) {
        if (notches.length < 2 || !notches.includes(c)) return false;
        notches = notches.filter(n => n !== c);
        c.destroy(1000); // once its window, which still looks at it, has gone
        return true;
    }
    // ---- presets: looks saved under a name, to switch a notch to in one go (the open notch's
    // bookmarks icon, or `preset NAME` for scripts). Kept in ~/.local/state/notchd/presets.json as
    // { "presets": [ { name, style, colour, custom, size, show, hide }, ... ] }, in the order saved.
    // Only the look and what is shown: not where a notch is, nor its lock or stay-on-top.
    property var presets: []
    onPresetsChanged: if (presetsRead) presetsSaving.restart()
    property bool presetsRead: false // read: from now on changes are saved
    property bool presetsMissing: false // no presets.json yet
    property var oldPresets // what settings.json held, before presets had their own file
    FileView {
        id: presetsFile
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/notchd/presets.json"
        blockLoading: true
        printErrors: false
        onLoaded: {
            if (info.presetsRead) return;
            let data = {};
            try { data = JSON.parse(text()) ?? {}; } catch (e) {}
            info.presets = info.presetsFrom(data.presets);
            info.presetsRead = true;
        }
        onLoadFailed: { info.presetsMissing = true; info.movePresets(); }
    }
    // No presets.json: once settings.json has been read too, any presets it holds move over.
    function movePresets() {
        if (presetsRead || !presetsMissing || !ready) return;
        presets = presetsFrom(oldPresets);
        presetsRead = true;
        if (presets.length) presetsSaving.restart();
    }
    Timer {
        id: presetsSaving
        interval: 50
        onTriggered: presetsFile.setText(JSON.stringify({ presets: info.presets }, null, 4) + "\n")
    }
    readonly property var presetKeys: ["style", "colour", "custom", "size", "show", "hide"]
    function presetsFrom(v) {
        if (!Array.isArray(v)) return [];
        const out = [];
        for (const p of v) {
            const name = typeof p?.name === "string" ? p.name.trim() : "";
            if (!name || out.some(o => o.name.toLowerCase() === name.toLowerCase())) continue;
            const c = upgraded(p);
            out.push({ name: name, style: c.style, colour: c.colour, custom: c.custom, size: c.size, show: c.show, hide: c.hide });
        }
        return out;
    }
    function presetNamed(name) {
        name = String(name).trim().toLowerCase();
        return presets.find(p => p.name.toLowerCase() === name) ?? null;
    }
    // Saves this notch's look as `name`; a preset of that name already (in any case) is updated in its place.
    function savePreset(name, c) {
        name = String(name).trim().slice(0, 24);
        if (!name || !c) return false;
        const p = { name: name, style: c.style, colour: c.colour, custom: c.custom, size: c.size, show: [...c.show], hide: [...c.hide] };
        const old = presetNamed(name);
        presets = old ? presets.map(o => o === old ? p : o) : [...presets, p];
        return true;
    }
    function removePreset(name) {
        const old = presetNamed(name);
        if (old) presets = presets.filter(o => o !== old);
        return !!old;
    }
    // The preset this notch looks like now, by name; empty when it matches none.
    function presetOf(c) {
        const same = (a, b) => a.length === b.length && a.every(x => b.includes(x));
        const p = presets.find(p => p.style === c.style && p.colour === c.colour && p.size === c.size
            && (p.colour !== "custom" || p.custom === c.custom) && same(p.show, c.show) && same(p.hide, c.hide));
        return p ? p.name : "";
    }

    // Whether any notch shows this, for what is only worth reading while shown.
    function wants(id) { return notches.some(n => n.show.includes(id)); }

    // ---- song
    // NOTCH_PLAYER: follow only this player, by part of its MPRIS name, such as spotify or mpv; it
    // overrules the sources' rules below. Unset: whichever music is playing among the sources that
    // count, staying with the last player while all are paused.
    readonly property string wanted: (Quickshell.env("NOTCH_PLAYER") || "").toLowerCase()
    // Chosen by a timer, not a binding: reading players' states inside one makes it loop.
    property var player: null
    property string last: "" // the player followed last, by its D-Bus name
    // Browsers play videos too. A tab counts as music only on a music site, when the browser says
    // which page it is (Plasma's browser integration does); else only with a real album and artist,
    // which sites playing a song give and a video doesn't.
    readonly property var browsers: ["chrom", "firefox", "brave", "vivaldi", "edge", "opera", "librewolf",
        "zen", "floorp", "waterfox", "epiphany", "falkon", "qutebrowser", "browser-integration"]
    readonly property var musicSites: ["music.youtube.com", "open.spotify.com", "soundcloud.com", "bandcamp.com",
        "deezer.com", "tidal.com", "music.apple.com", "music.amazon.", "pandora.com", "mixcloud.com", "qobuz.com",
        "last.fm", "tunein.com", "iheart.com", "radio.garden", "nts.live", "plex.tv", "jellyfin", "navidrome"]
    // Image viewers announce their slideshows as players: a picture or clip is never a song.
    readonly property var viewers: ["gwenview", "eog", "loupe", "shotwell", "nomacs", "qimgv"]
    function isBrowser(p) {
        if (!p) return false; // a player that has just closed
        const name = (p.dbusName + " " + p.identity).toLowerCase();
        return browsers.some(b => name.includes(b));
    }
    function isMusic(p) {
        const name = (p.dbusName + " " + p.identity).toLowerCase();
        if (viewers.some(v => name.includes(v))) return false;
        if (!isBrowser(p)) return true;
        const url = String(p.metadata?.["xesam:url"] ?? "");
        const host = (url.match(/^[a-z]+:\/\/([^/?#]+)/i)?.[1] ?? "").toLowerCase();
        if (host) return musicSites.some(m => host.includes(m));
        const web = /^[a-z]+:\/\//i; // Plasma gives the site's address as a video's album
        return !!p.trackAlbum && !web.test(p.trackAlbum) && !!p.trackArtist;
    }
    // Playing, then paused, then stopped with a track, then nothing to show; a music app before a
    // browser tab in the same state.
    function rank(p) {
        return (p.isPlaying ? 6 : p.playbackState === MprisPlaybackState.Paused ? 4 : p.trackTitle ? 2 : 0) + (isBrowser(p) ? 0 : 1);
    }
    // ---- sources: which players the notch may follow, chosen in the picker's Sources tab
    // A source is an app, known by its desktop entry, which stays the same across restarts (the
    // D-Bus name doesn't: chromium.instance3143). A browser's sites are sources too, when the
    // browser says which page is playing, so YouTube Music can count while YouTube doesn't.
    // Each has a rule: "allow" (always followed), "block" (never) or "auto" (the guesses above).
    // Kept in settings.json as
    // "sources": { key: { name, rule, seen, last, sites: { "youtube.com": { rule, seen, last } } } },
    // `seen` in ms. `last` is the last song it played, { title, artist, url, at }, so the open notch
    // can offer to play it again once the app is closed (see `shelf`). Sources left on Auto that haven't played for `forgetDays` are forgotten; ones
    // given a rule are kept.
    property var sources: ({})
    onSourcesChanged: saveSoon()
    readonly property int forgetDays: 60
    readonly property string sourcesIcon: "settings_input_component" // the Sources tab's, audio coming in
    readonly property var rules: ["auto", "allow", "block"]
    // Hand-written or older files: only the known shape.
    function sourcesFrom(v) {
        const out = {};
        if (!v || typeof v !== "object" || Array.isArray(v)) return out;
        const rule = r => rules.includes(r) ? r : "auto";
        const time = t => typeof t === "number" && isFinite(t) ? t : Date.now();
        const str = x => typeof x === "string" ? x : "";
        const song = x => x && typeof x === "object" && str(x.title)
            ? { title: x.title, artist: str(x.artist), url: str(x.url), at: time(x.at) } : undefined;
        for (const key of Object.keys(v)) {
            const s = v[key];
            if (!s || typeof s !== "object") continue;
            const sites = {};
            for (const host of Object.keys(s.sites && typeof s.sites === "object" ? s.sites : {})) {
                const x = s.sites[host];
                sites[host] = typeof x === "string" ? { rule: rule(x), seen: Date.now() } : { rule: rule(x?.rule), seen: time(x?.seen), last: song(x?.last) };
            }
            out[key] = { name: typeof s.name === "string" && s.name ? s.name : key, rule: rule(s.rule), seen: time(s.seen), last: song(s.last), sites: sites };
        }
        return out;
    }
    function forgetOld() {
        const before = Date.now() - forgetDays * 86400000;
        const open = new Set(live.map(l => l.key));
        let all = null;
        for (const key of Object.keys(sources)) {
            const s = sources[key];
            const sites = Object.keys(s.sites).filter(h => s.sites[h].rule !== "auto" || s.sites[h].seen >= before);
            const kept = s.rule !== "auto" || sites.length > 0 || s.seen >= before || open.has(key);
            if (kept && sites.length === Object.keys(s.sites).length) continue;
            all = all ?? Object.assign({}, sources);
            if (!kept) delete all[key];
            else all[key] = Object.assign({}, s, { sites: Object.fromEntries(sites.map(h => [h, s.sites[h]])) });
        }
        if (all) sources = all;
    }
    Timer { interval: 3600000; running: true; repeat: true; onTriggered: info.forgetOld() }

    function keyOf(p) {
        return (p.desktopEntry || p.dbusName.replace(/^org\.mpris\.MediaPlayer2\./, "").replace(/\.instance[_\d]+$/, "")).toLowerCase();
    }
    function siteOf(p) {
        if (!isBrowser(p)) return "";
        const url = String(p.metadata?.["xesam:url"] ?? "");
        return (url.match(/^[a-z]+:\/\/([^/?#]+)/i)?.[1] ?? "").toLowerCase().replace(/^www\./, "");
    }
    // A site's own rule wins over its browser's.
    function ruleOf(key, site) {
        const s = sources[key];
        const own = site ? s?.sites?.[site]?.rule : "";
        return own && own !== "auto" ? own : s?.rule ?? "auto";
    }
    function setRule(key, rule, site) {
        if (!key || !rules.includes(rule)) return false;
        const all = Object.assign({}, sources);
        const s = Object.assign({ name: key, rule: "auto", seen: Date.now(), sites: {} }, all[key] ?? {});
        if (site) s.sites = Object.assign({}, s.sites, { [site]: Object.assign({ seen: Date.now() }, s.sites[site], { rule: rule }) });
        else s.rule = rule;
        all[key] = s;
        sources = all;
        if (rule === "block" && follow === key) follow = "";
        choose();
        return true;
    }
    // Off the list until it plays again, when it comes back on Auto.
    function forget(key, site) {
        const all = Object.assign({}, sources);
        if (!all[key]) return;
        if (site) {
            const sites = Object.assign({}, all[key].sites);
            delete sites[site];
            all[key] = Object.assign({}, all[key], { sites: sites });
        } else delete all[key];
        sources = all;
    }
    // Why Auto decided as it did, for the Sources tab.
    function reason(p) {
        const name = (p.dbusName + " " + p.identity).toLowerCase();
        if (viewers.some(v => name.includes(v))) return "pictures, not music";
        if (!isBrowser(p)) return "music app";
        const site = siteOf(p);
        if (site) return musicSites.some(m => site.includes(m)) ? "music site" : "not a music site";
        return isMusic(p) ? "has an album" : "a video, no album";
    }
    // What kind of app, for the groups in the Sources tab: from its desktop entry's categories,
    // else a guess from its name. Video before audio: mpv says it is both.
    function sourceKind(key, name) {
        const cats = DesktopEntries.heuristicLookup(key)?.categories ?? [];
        const n = (key + " " + name).toLowerCase();
        if (cats.includes("WebBrowser") || browsers.some(b => n.includes(b))) return "browser";
        // VLC and the like say AudioVideo without Audio.
        if (cats.some(c => c === "Video" || c === "Graphics" || c === "Viewer") || (cats.includes("AudioVideo") && !cats.includes("Audio"))
            || viewers.some(v => n.includes(v))) return "video";
        if (cats.some(c => c === "Audio" || c === "AudioVideo" || c === "Player" || c === "Music")) return "music";
        if (cats.length) return "other";
        return /mpv|vlc|video|movie|tube|haruna|celluloid|kodi/.test(n) ? "video" : /discord|steam|zoom|teams|slack|connect/.test(n) ? "other" : "music";
    }

    // Every running player as a source (`live`) and the ones followed, with a song (`active`), by
    // name. Reassigned only when something about them changed, not on every look.
    property var live: []
    property var active: []
    property string liveSig: ""
    property string follow: "" // picked on the open notch (by key); followed while it plays or is paused
    function pickSource(key) { follow = key; choose(); }
    function counts(p, key, site) {
        const rule = ruleOf(key, site);
        return rule === "allow" || (rule !== "block" && isMusic(p));
    }
    function choose() {
        const players = Mpris.players.values.filter(p => !p.dbusName.includes("playerctld")); // playerctld: a copy of another
        const list = players.map(p => {
            const key = keyOf(p), site = siteOf(p);
            return { key: key, site: site, name: p.identity || key, player: p, rule: ruleOf(key, site),
                     counted: wanted ? p.dbusName.toLowerCase().includes(wanted) : counts(p, key, site),
                     reason: reason(p), playing: p.isPlaying };
        }).sort((a, b) => a.name.localeCompare(b.name) || a.player.dbusName.localeCompare(b.player.dbusName));
        const all = list.filter(s => s.counted).map(s => s.player);
        let next = null;
        // The one picked on the open notch, while it still counts and has a song; NOTCH_PLAYER wins.
        const picked = follow && !wanted ? all.find(p => keyOf(p) === follow && p.trackTitle) : null;
        if (follow && !picked) follow = "";
        if (picked) next = picked;
        // Else the best ranked; on a tie, the one followed last, so pausing doesn't switch players.
        else for (const p of all)
            if (!next || rank(p) > rank(next) || (rank(p) === rank(next) && p.dbusName === last)) next = p;
        if (next !== player) player = next;
        if (next) last = next.dbusName;
        const sig = list.map(s => [s.key, s.site, s.rule, s.counted, s.playing, s.player.trackTitle, s.player.trackArtUrl].join("|")).join("\n");
        if (sig !== liveSig) {
            liveSig = sig;
            live = list;
            active = list.filter(s => s.counted && s.player.trackTitle);
        }
        if (ready) remember(list);
        nudge(players);
    }
    // New sources (and a browser's new sites) are written down, so they can be given a rule while
    // closed; ones already known get their `seen` renewed, once an hour at most.
    // A followed source playing a song also notes that song as its `last`, when the song changes
    // (or once an hour, to renew when it played).
    function remember(list) {
        const now = Date.now(), stale = t => !t || now - t > 3600000;
        let all = null;
        for (const l of list) {
            const s = (all ?? sources)[l.key];
            const p = l.player;
            const song = l.counted && l.playing && p.trackTitle
                ? { title: p.trackTitle, artist: p.trackArtist || "", url: String(p.metadata?.["xesam:url"] ?? ""), at: now } : null;
            const had = l.site ? s?.sites?.[l.site]?.last : s?.last;
            const newSong = !!song && (!had || had.title !== song.title || had.artist !== song.artist || stale(had.at));
            if (!newSong && s && !stale(s.seen) && (!l.site || (s.sites[l.site] && !stale(s.sites[l.site].seen)))) continue;
            all = all ?? Object.assign({}, sources);
            const e = Object.assign({ name: l.name, rule: "auto", sites: {} }, all[l.key] ?? {});
            e.seen = now;
            if (l.site) {
                const x = Object.assign({ rule: "auto" }, e.sites[l.site], { seen: now });
                if (newSong) x.last = song;
                e.sites = Object.assign({}, e.sites, { [l.site]: x });
            } else if (newSong) e.last = song;
            all[l.key] = e;
        }
        if (all) sources = all;
    }
    // For the Sources tab: every source, running or remembered, with its sites (running ones, and
    // remembered ones), and whether it is followed and why.
    readonly property var sourceRows: {
        const rows = [];
        for (const l of live) {
            let r = rows.find(x => x.key === l.key);
            if (!r) {
                r = { key: l.key, kind: sourceKind(l.key, l.name), name: l.name, running: true, playing: false, title: "", reason: l.reason,
                      rule: sources[l.key]?.rule ?? "auto", counted: false, browser: isBrowser(l.player), sites: [], seen: Date.now() };
                rows.push(r);
            }
            r.playing = r.playing || l.playing;
            r.counted = r.counted || l.counted;
            if (!r.title && l.player.trackTitle) r.title = l.player.trackTitle + (l.player.trackArtist ? " · " + l.player.trackArtist : "");
            if (l.site && !r.sites.some(x => x.site === l.site))
                r.sites.push({ site: l.site, rule: sources[l.key]?.sites?.[l.site]?.rule ?? "auto", running: true, playing: l.playing,
                               counted: l.counted, reason: l.reason, title: "", seen: Date.now() });
        }
        for (const key of Object.keys(sources)) {
            const s = sources[key];
            const sites = Object.keys(s.sites).sort().map(h => ({ site: h, rule: s.sites[h].rule, running: false, playing: false,
                counted: false, reason: "", title: "", seen: s.sites[h].seen }));
            const r = rows.find(x => x.key === key);
            if (r) {
                for (const x of sites) if (!r.sites.some(y => y.site === x.site)) r.sites.push(x);
                continue;
            }
            rows.push({ key: key, kind: sourceKind(key, s.name), name: s.name, running: false, playing: false, title: "", reason: "",
                        rule: s.rule, counted: false, browser: sites.length > 0 || browsers.some(b => key.includes(b)), sites: sites, seen: s.seen });
        }
        // Open ones first, by name; then the rest, most recently played first.
        return rows.sort((a, b) => (b.running - a.running) || (a.running ? a.name.localeCompare(b.name) : b.seen - a.seen));
    }
    // The line under a source: the rule's own word first, so "Auto, but skipped" reads as a guess
    // that can be overruled, not as something broken.
    function why(r) {
        if (!r.running) return ago(r.seen);
        if (r.rule === "block") return "Blocked" + (r.playing ? ", playing" : "");
        if (r.rule === "allow") return r.title || "Allowed, always followed";
        return r.counted ? r.title || "Auto: " + r.reason : "Auto, but skipped: " + r.reason;
    }
    function ago(t) {
        const m = Math.max(0, Math.round((Date.now() - t) / 60000));
        return m < 60 ? "Played just now" : m < 1440 ? "Played " + Math.round(m / 60) + " h ago"
            : Math.round(m / 1440) === 1 ? "Played yesterday" : "Played " + Math.round(m / 1440) + " days ago";
    }
    // ---- the shelf: players to start while nothing plays, shown on the open notch ("players"). Every source not blocked that has played a song the
    // notch followed, plus music apps and allowed sources that haven't yet; a browser only by its
    // sites, as a browser by itself plays nothing. Most recently played first, four at most.
    readonly property var shelf: {
        DesktopEntries.applications.values; // again once the desktop entries are read
        const out = [];
        for (const key of Object.keys(sources)) {
            const s = sources[key];
            for (const h of Object.keys(s.sites)) {
                const x = s.sites[h], rule = ruleOf(key, h);
                if (rule === "block" || !(x.last || x.rule === "allow")) continue;
                out.push({ key: key, site: h, name: siteName(h), browser: true, last: x.last ?? null,
                           url: x.last?.url || "https://" + h, at: x.last?.at ?? 0, seen: x.seen });
            }
            const kind = sourceKind(key, s.name);
            if (s.rule === "block" || kind === "browser") continue;
            if (!s.last && kind !== "music" && s.rule !== "allow") continue;
            out.push({ key: key, site: "", name: s.name, browser: false, last: s.last ?? null, url: "", at: s.last?.at ?? 0, seen: s.seen });
        }
        return out.sort((a, b) => b.at - a.at || b.seen - a.seen).slice(0, 4);
    }
    readonly property var siteNames: ({ "music.youtube.com": "YouTube Music", "youtube.com": "YouTube", "twitch.tv": "Twitch",
        "open.spotify.com": "Spotify Web", "soundcloud.com": "SoundCloud", "bandcamp.com": "Bandcamp", "tidal.com": "Tidal",
        "deezer.com": "Deezer", "music.apple.com": "Apple Music", "mixcloud.com": "Mixcloud", "radio.garden": "Radio Garden" })
    function siteName(h) {
        if (siteNames[h]) return siteNames[h];
        const word = h.replace(/^(www|m)\./, "").split(".")[0];
        return word ? word[0].toUpperCase() + word.slice(1) : h;
    }
    // A shelf item's player, if it is open: its app, and for a site the tab on that site.
    function playerFor(item) {
        return Mpris.players.values.find(p => !p.dbusName.includes("playerctld") && keyOf(p) === item.key
            && (!item.site || siteOf(p) === item.site)) ?? null;
    }
    // Play a shelf item: an open player is told to play; a closed one is started (a site opens its
    // last page in its browser) and told to play once it shows up, until it does or 25 seconds
    // pass. Started with systemd-run, so restarting the notch does not close it.
    property var starting: null // { key, site, name, until }
    property real poked: 0
    function start(item) {
        if (!item) return;
        const p = playerFor(item);
        if (p) {
            follow = item.key;
            p.play();
            choose();
            return;
        }
        const entry = DesktopEntries.heuristicLookup(item.key);
        const cmd = entry?.command?.length ? entry.command.filter(a => !/^%[a-zA-Z]$/.test(a)) : [item.key];
        if (item.site) cmd.push(item.url);
        Quickshell.execDetached(["systemd-run", "--user", "--collect", "--quiet", "--"].concat(cmd));
        starting = { key: item.key, site: item.site, name: item.name, until: Date.now() + 25000 };
        poked = Date.now(); // give it a moment before the first nudge
    }
    function nudge(players) {
        if (!starting) return;
        const now = Date.now();
        // A site's tab may not say its page at first: any tab of that browser not on another site.
        const p = players.find(p => keyOf(p) === starting.key && (!starting.site || [starting.site, ""].includes(siteOf(p))));
        if (p && p.isPlaying) {
            follow = starting.key;
            starting = null;
        } else if (now > starting.until) starting = null;
        else if (p && p.canPlay && now - poked > 1200) {
            poked = now;
            p.play();
        }
    }

    Timer { interval: 400; running: true; repeat: true; triggeredOnStart: true; onTriggered: info.choose() }
    // For "Open …" while it is closed: only a player that was asked for by name can be started.
    readonly property string playerName: !wanted ? "" : wanted === "spotify" ? "Spotify" : wanted[0].toUpperCase() + wanted.slice(1)
    // Not the playback state: Spotify never announces it when it opens paused, so it would stay "stopped".
    readonly property bool hasSong: !!player && !!player.trackTitle
    readonly property bool playing: hasSong && player.isPlaying
    readonly property string title: hasSong ? player.trackTitle : ""
    readonly property string artist: hasSong ? player.trackArtist : ""
    readonly property real length: hasSong && player.lengthSupported ? player.length : 0
    readonly property real progress: length > 0 ? Math.min(1, player.position / length) : 0
    Timer {
        running: info.playing
        interval: 1000
        repeat: true
        onTriggered: info.player.positionChanged()
    }
    function clock(s) {
        s = Math.max(0, Math.floor(s));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    // ---- the player's own volume, 0 to 1
    readonly property bool hasVolume: hasSong && player.canControl && player.volumeSupported
    property real asked: -1 // what was just chosen, shown until the player has caught up
    property real unmuted: 0.5 // what to go back to
    readonly property real volume: asked >= 0 ? asked : hasVolume ? Math.max(0, Math.min(1, player.volume)) : 0
    readonly property bool muted: volume < 0.005
    function setVolume(v) {
        if (!hasVolume) return;
        asked = Math.max(0, Math.min(1, v));
        player.volume = asked;
        caughtUp.restart();
        volumeShown.restart();
    }
    function toggleMute() {
        if (muted) return setVolume(unmuted);
        unmuted = volume;
        setVolume(0);
    }
    Timer { id: caughtUp; interval: 500; onTriggered: info.asked = -1 }
    // A moment after each change the closed notch shows the volume, so scrolling over it can be seen.
    Timer { id: volumeShown; interval: 1200 }
    readonly property bool volumeChanging: volumeShown.running
    readonly property string volumeIcon: muted ? "volume_off" : volume < 0.5 ? "volume_down" : "volume_up"

    // ---- the player's window, for a click on the cover: in front and centred on the main screen
    // (KDE only, by notch-show); elsewhere the player is asked to raise itself, if it can.
    function showPlayer() {
        const p = player;
        if (!p) return;
        shower.player = p;
        shower.running = false;
        shower.command = ["notch-show", keyOf(p), p.trackTitle || ""];
        shower.running = true;
    }
    Process {
        id: shower
        property var player: null
        onExited: code => { if (code !== 0 && player?.canRaise) player.raise(); }
    }

    // ---- cover and its colour
    property string cover: ""
    readonly property string coverUrl: hasSong ? player.trackArtUrl : ""
    onCoverUrlChanged: {
        art.running = false;
        if (coverUrl) {
            art.command = ["notch-art", coverUrl];
            art.running = true;
        } else cover = "";
    }
    Process {
        id: art
        stdout: StdioCollector { onStreamFinished: info.cover = text.trim() ? "file://" + text.trim() : "" }
    }
    ColorQuantizer {
        id: colours
        source: info.cover
        depth: 3
        rescaleSize: 64
    }
    // The most colourful one; hslSaturation alone would favour near-black and near-white.
    readonly property color tint: {
        let best = Qt.color("#5a5a5a"), score = 0.12;
        for (const c of info.cover ? colours.colors : []) {
            const chroma = Math.max(c.r, c.g, c.b) - Math.min(c.r, c.g, c.b);
            if (chroma > score) {
                score = chroma;
                best = c;
            }
        }
        return best;
    }
    function shade(lightness, most) {
        return Qt.hsla(Math.max(0, tint.hslHue), Math.min(most, tint.hslSaturation), lightness, 1);
    }

    // ---- the desktop's own colours, for the "system" colour
    // KDE keeps its colour scheme in kdeglobals, watched so a change shows straight away.
    // Without it, GNOME's accent (47 and later) is asked for by name. Null: nothing found.
    property var desk: null
    FileView {
        id: kdeglobals
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/kdeglobals"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: info.desk = info.readKde(text())
        onLoadFailed: gnome.running = true
    }
    function readKde(text) {
        const ini = {};
        let section = "";
        for (const raw of text.split("\n")) {
            const line = raw.trim();
            if (line.startsWith("[")) section = line.slice(1, line.indexOf("]"));
            else if (line.includes("=")) {
                const at = line.indexOf("=");
                if (!ini[section]) ini[section] = {};
                ini[section][line.slice(0, at).trim()] = line.slice(at + 1).trim();
            }
        }
        const rgb = (sec, key) => {
            const v = (ini[sec]?.[key] ?? "").split(",").map(Number);
            return v.length >= 3 && v.slice(0, 3).every(n => n >= 0 && n <= 255) ? Qt.rgba(v[0] / 255, v[1] / 255, v[2] / 255, 1) : null;
        };
        // DecorationFocus is the accent as KDE draws it on dark views: lighter, easier to read.
        const deep = rgb("General", "AccentColor") ?? rgb("Colors:Selection", "BackgroundNormal");
        const accent = rgb("Colors:View", "DecorationFocus") ?? deep;
        if (!accent) return null;
        return { accent: accent, deep: deep ?? accent, back: rgb("Colors:Window", "BackgroundNormal"), text: rgb("Colors:Window", "ForegroundNormal"),
                 soft: rgb("Colors:Window", "ForegroundInactive") };
    }
    // libadwaita's accents, by the names GNOME stores.
    readonly property var gnomeAccents: ({ blue: "#3584e4", teal: "#2190a4", green: "#3a944a", yellow: "#c88800",
        orange: "#ed5b00", red: "#e62d42", pink: "#d56199", purple: "#9141ac", slate: "#6f8396" })
    Process {
        id: gnome
        command: ["gsettings", "get", "org.gnome.desktop.interface", "accent-color"]
        stdout: StdioCollector {
            onStreamFinished: {
                const c = info.gnomeAccents[text.trim().replace(/'/g, "")];
                if (c) info.desk = { accent: Qt.lighter(c, 1.25), deep: Qt.color(c), back: null, text: null, soft: null };
            }
        }
    }
    // GNOME has nothing to watch, so it is asked again now and then while that colour is in use.
    Timer {
        running: info.notches.some(n => n.colour === "system") && !kdeglobals.loaded
        interval: 30000
        repeat: true
        onTriggered: gnome.running = true
    }

    // Bars: the sound playing, seven bands from low notes to high, from notch-bars (cava).
    // Each band is measured between its own usual level and its loudest of the last few seconds,
    // so a steady bass line doesn't pin its bar, the treble moves as much as the bass, and quiet
    // songs as much as loud ones. Without cava they move at random.
    property var bars: [0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2]
    property bool hearing: true // false once notch-bars could not start: no cava
    property bool heard: false // a frame came since notch-bars last started
    property var peaks: [0.2, 0.2, 0.2, 0.2, 0.2, 0.2, 0.2]
    property var floors: [0, 0, 0, 0, 0, 0, 0]
    function hear(line) {
        const v = line.split(";").filter(x => x !== "").map(Number);
        if (v.length < 7) return;
        heard = true;
        const out = [];
        for (let i = 0; i < 7; i++) {
            const x = v[i] / 100;
            // the usual level drops at once and rises slowly; a loud moment fades in a few seconds
            floors[i] = x < floors[i] ? x : floors[i] + (x - floors[i]) * 0.015;
            peaks[i] = Math.max(x, floors[i] + (peaks[i] - floors[i]) * 0.985);
            const n = (x - floors[i]) / Math.max(peaks[i] - floors[i], 0.1); // 0.1: near-silence stays calm
            out.push(0.12 + 0.88 * Math.pow(Math.max(0, Math.min(1, n)), 0.9));
        }
        bars = out;
    }
    Process {
        // NOTCH_BARS: another command giving the same lines; the GIFs' recorder makes up a beat with it.
        command: (Quickshell.env("NOTCH_BARS") || "notch-bars").split(" ")
        running: info.playing && info.hearing
        onRunningChanged: if (running) info.heard = false
        stdout: SplitParser { onRead: line => info.hear(line) }
        // Ended by itself before a single frame: cava is missing or cannot listen.
        onExited: if (!info.heard && info.playing) info.hearing = false
    }
    Timer {
        running: info.playing && !info.hearing
        interval: 110
        repeat: true
        onTriggered: info.bars = info.bars.map(v => v * 0.45 + (0.2 + Math.random() * 0.8) * 0.55)
    }
    onPlayingChanged: if (!playing) bars = bars.map(() => 0.2)

    // ---- weather
    property var weather: null
    property real weatherAt: 0 // when it was fetched, in ms
    property real weatherDue: 0 // when to fetch it next
    // Every 15 minutes, as often as Open-Meteo renews it; a minute after a failure or an answer
    // that isn't weather. With no place set (exit 3) it looks again every 5 minutes, so a place
    // set later on the Stream Deck's weather key is found without a restart.
    function weatherAgain(minutes) { weatherDue = Date.now() + minutes * 60000; }
    Process {
        id: weatherRun
        // NOTCH_WEATHER: another command for it, such as the demo's fixed weather (docs/demo).
        command: (Quickshell.env("NOTCH_WEATHER") || "notch-weather").split(" ")
        environment: ({ NOTCH_UNITS: info.units })
        running: true
        // The answer sets the next time when there is one, the exit code when it failed.
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim()) return;
                let w = null;
                try { w = JSON.parse(text); } catch (e) {}
                if (w && typeof w.temp === "number" && typeof w.code === "number") {
                    info.weather = w;
                    info.weatherAt = Date.now();
                    info.weatherAgain(15);
                } else info.weatherAgain(1);
            }
        }
        onExited: code => { if (code !== 0) info.weatherAgain(code === 3 ? 5 : 1); }
    }
    // Checked against the clock, not counted down: timers stop while the computer sleeps, so a
    // 15-minute timer could leave hours-old weather after waking. This way it is fetched within
    // 20 seconds of waking. Weather that couldn't be renewed for two hours is no longer shown.
    Timer {
        interval: 20000
        running: true
        repeat: true
        onTriggered: {
            const t = Date.now();
            if (!weatherRun.running && t >= info.weatherDue) weatherRun.running = true;
            if (info.weather && t - info.weatherAt > 7200000) info.weather = null;
        }
    }
    readonly property string weatherIcon: {
        if (!weather) return "cloud_off";
        const c = weather.code;
        if (c <= 1) return weather.day ? "sunny" : "clear_night";
        if (c === 2) return weather.day ? "partly_cloudy_day" : "partly_cloudy_night";
        if (c === 45 || c === 48) return "foggy";
        if ([71, 73, 75, 77, 85, 86].includes(c)) return "weather_snowy";
        if (c >= 95) return "thunderstorm";
        return c >= 51 ? "rainy" : "cloud";
    }
    readonly property string weatherWord: ({ sunny: "Clear", clear_night: "Clear", partly_cloudy_day: "Partly cloudy",
        partly_cloudy_night: "Partly cloudy", foggy: "Fog", weather_snowy: "Snow", thunderstorm: "Thunderstorm",
        rainy: "Rain", cloud: "Cloudy", cloud_off: "No weather" })[weatherIcon]
    // A weather temperature in the weather's unit; it may have been fetched in the other one.
    function degrees(v) {
        if (v === undefined || v === null) return "–";
        const from = weather?.unit ?? units;
        if (from !== units) v = units === "fahrenheit" ? v * 9 / 5 + 32 : (v - 32) * 5 / 9;
        return Math.round(v) + "°";
    }

    // ---- load: only read while something shows it
    property bool open: false // any notch is open; set by shell.qml
    property var load: ["-", "-", "-", "-", "-"] // CPU %, CPU °C, memory %, GPU %, GPU °C
    Process {
        // NOTCH_STATS: another command for it, such as the demo's made-up numbers (docs/demo).
        command: (Quickshell.env("NOTCH_STATS") || "notch-stats").split(" ")
        running: info.open || info.wants("cpu") || info.wants("gpu") || info.load[0] === "-" // once at the start, so opening has numbers
        stdout: SplitParser { onRead: line => info.load = line.trim().split(/\s+/) }
    }
    function unit(i, u) { return load[i] === undefined || load[i] === "-" ? "–" : load[i] + u; }
    // The CPU's or GPU's temperature (load[1] or load[4]), always in °C, as hardware is.
    // `long` adds the C, for where it stands alone.
    function heat(i, long) {
        const v = Number(load[i]);
        if (load[i] === undefined || load[i] === "-" || isNaN(v)) return "–";
        return Math.round(v) + (long ? "°C" : "°");
    }

    // ---- batteries
    // Every battery UPower knows: mice, keyboards, controllers, headsets, phones, the laptop's own.
    // Many devices report a wrong or no type, so the driver's name is a second hint, and
    // NOTCH_HEADSET / NOTCH_MOUSE name one (part of its model, as `upower -d` shows it).
    readonly property var kinds: ({
        headset: { icon: "headphones", name: "Headset" }, mouse: { icon: "mouse", name: "Mouse" },
        keyboard: { icon: "keyboard", name: "Keyboard" }, controller: { icon: "sports_esports", name: "Controller" },
        speaker: { icon: "speaker", name: "Speaker" }, phone: { icon: "smartphone", name: "Phone" },
        tablet: { icon: "tablet", name: "Tablet" }, pen: { icon: "stylus", name: "Pen" },
        touchpad: { icon: "touchpad_mouse", name: "Touchpad" }, watch: { icon: "watch", name: "Watch" },
        remote: { icon: "settings_remote", name: "Remote" }, camera: { icon: "photo_camera", name: "Camera" },
        laptop: { icon: "battery_full", name: "Battery" }, other: { icon: "battery_full", name: "" }
    })
    function kindOf(d) {
        const named = n => n && d.model?.includes(n);
        if (named(Quickshell.env("NOTCH_HEADSET"))) return "headset";
        if (named(Quickshell.env("NOTCH_MOUSE"))) return "mouse";
        if (d.isLaptopBattery) return "laptop";
        const T = UPowerDeviceType;
        const byType = new Map([[T.Headset, "headset"], [T.Headphones, "headset"], [T.OtherAudio, "headset"],
            [T.Mouse, "mouse"], [T.Keyboard, "keyboard"], [T.GamingInput, "controller"], [T.Speakers, "speaker"],
            [T.Phone, "phone"], [T.Tablet, "tablet"], [T.Pen, "pen"], [T.Touchpad, "touchpad"],
            [T.Wearable, "watch"], [T.RemoteControl, "remote"], [T.Camera, "camera"]]);
        if (byType.has(d.type)) return byType.get(d.type);
        const path = (d.nativePath ?? "").toLowerCase();
        for (const [word, kind] of [["headset", "headset"], ["headphone", "headset"], ["mouse", "mouse"],
                ["keyboard", "keyboard"], ["controller", "controller"], ["gamepad", "controller"], ["joy", "controller"]])
            if (path.includes(word)) return kind;
        return "other";
    }
    readonly property var batteries: {
        const T = UPowerDeviceType;
        const list = UPower.devices.values
            .filter(d => d.ready && d.isPresent && d.percentage > 0 && d.nativePath
                && ![T.LinePower, T.Computer, T.Monitor, T.Ups].includes(d.type))
            .map(d => {
                const kind = kindOf(d);
                return { kind: kind, icon: kinds[kind].icon, name: kinds[kind].name || d.model || "Battery", model: d.model,
                         key: "battery:" + (d.model || kinds[kind].name || d.nativePath),
                         percent: Math.round(d.percentage * 100), charging: d.state === UPowerDeviceState.Charging };
            });
        // Two of a kind are told apart by their model.
        for (const b of list) if (b.model && list.filter(o => o.name === b.name).length > 1) b.name = b.model;
        const order = Object.keys(kinds);
        return list.sort((a, b) => order.indexOf(a.kind) - order.indexOf(b.kind) || a.name.localeCompare(b.name));
    }
    function low(b) { return !!b && !b.charging && b.percent <= 15; }

    // NOTCH_FONT: the font of all text. Unset, the desktop's own.
    readonly property string font: Quickshell.env("NOTCH_FONT") || Qt.application.font.family

    SystemClock { id: time; precision: SystemClock.Minutes }
    readonly property date now: time.date

    // ---- time, date and units as the system's locale writes them (LANG, LC_TIME, LC_MEASUREMENT)
    readonly property var locale: Qt.locale()
    // The locale's long date without its year: "Tuesday, December 15", "Dienstag, 15. Dezember",
    // "martes, 15 de diciembre". Then with short names, then without the weekday.
    function trimmed(f) { return f.replace(/^[\s,.\/-]+|[\s,.\/-]+$/g, ""); }
    readonly property string longDateFormat: trimmed(locale.dateFormat(Locale.LongFormat)
        .replace(/(\s*'[^']*')?[\s,.\/-]*y+[年년]?(\s*'[^']*'\.?)?/, ""))
    readonly property string shortDateFormat: longDateFormat.replace("dddd", "ddd").replace("MMMM", "MMM")
    readonly property string dayMonthFormat: trimmed(shortDateFormat.replace(/ddd[\s,]*/, ""))
    readonly property string timeText: now.toLocaleTimeString(locale, Locale.ShortFormat) // 3:40 PM, 15:40
    readonly property string longDate: locale.toString(now, longDateFormat) // Tuesday, December 15
    readonly property string shortDate: locale.toString(now, shortDateFormat) // Tue, Dec 15
    readonly property string dayMonth: locale.toString(now, dayMonthFormat) // Dec 15
    readonly property string weekday: locale.toString(now, "dddd") // Tuesday
    // The weather's unit: NOTCH_UNITS (the NixOS units option) if set, else the locale's
    // (LC_MEASUREMENT): Fahrenheit in the US, Celsius elsewhere. CPU and GPU stay in °C.
    readonly property string units: {
        const u = (Quickshell.env("NOTCH_UNITS") || "").toLowerCase();
        if (u) return /^(f|imperial)/.test(u) ? "fahrenheit" : "celsius";
        return locale.measurementSystem === Locale.ImperialUSSystem ? "fahrenheit" : "celsius";
    }
    readonly property bool fahrenheit: units === "fahrenheit"
    // A new unit: fetch the weather again at the next check (shown converted until then).
    onUnitsChanged: weatherDue = 0

    // ---- the open notch's items below the song, by key (see `openKeys`): an icon, a value and
    // what it is
    function fact(key) {
        const b = key.startsWith("battery:") ? batteries.find(x => x.key === key) ?? null : null;
        if (b) return { icon: b.icon, head: b.percent + "%", note: b.charging ? b.name + ", charging" : b.name, warn: low(b) };
        switch (key) {
        case "weather": return { icon: weatherIcon, head: degrees(weather?.temp), note: weatherWord };
        case "highlow": return { icon: "device_thermostat", head: degrees(weather?.high) + " / " + degrees(weather?.low), note: "High / low" };
        case "rain": return { icon: "water_drop", head: weather ? (weather.rain ?? 0) + "%" : "–", note: "Rain today" };
        case "cpu": return { icon: "memory", head: heat(1, true), note: "CPU " + unit(0, "%") };
        case "gpu": return { icon: "developer_board", head: heat(4, true), note: "GPU " + unit(3, "%") };
        case "memory": return { icon: "storage", head: unit(2, "%"), note: "Memory" };
        case "date": return { icon: "calendar_today", head: dayMonth, note: weekday };
        case "players": return { icon: "play_circle", head: "Players", note: "When nothing plays" };
        }
        return { icon: "help", head: "–", note: "" };
    }

    // ---- small items beside the song, for what a notch shows. A nearly empty battery always shows.
    function chipsFor(show) {
        const shows = id => show.includes(id) || (id.startsWith("battery:") && show.includes("batteries"));
        const out = [];
        if (volumeChanging && hasVolume) return [{ icon: volumeIcon, text: Math.round(volume * 100) + "%" }];
        const date = { icon: "calendar_today", text: shortDate };
        if (show.includes("time")) out.push({ icon: "schedule", text: timeText });
        if (show.includes("date")) out.push(date);
        if (show.includes("weather") && weather) out.push({ icon: weatherIcon, text: degrees(weather.temp) });
        if (show.includes("cpu")) out.push({ icon: "memory", text: heat(1, false) });
        if (show.includes("gpu")) out.push({ icon: "developer_board", text: heat(4, false) });
        for (const b of batteries)
            if (shows(b.key) || low(b)) out.push({ icon: b.icon, text: b.percent + "%", warn: low(b) });
        if (!out.length && !hasSong) out.push(date);
        return out;
    }
}
