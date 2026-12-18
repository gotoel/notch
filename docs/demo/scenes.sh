# The README's GIFs, as a demoscript for demoshot (github.com/gotoel/demoshot): recorded on a
# hidden desktop with made-up music, weather, temperatures and batteries. From the repository's
# top folder, with NOTCHD set to a notchd build (see README.md here):
#
#   nix run github:gotoel/demoshot/v0.1.1 -- --out docs docs/demo/scenes.sh                # all
#   nix run github:gotoel/demoshot/v0.1.1 -- --out docs docs/demo/scenes.sh hero sources   # some
#   nix run github:gotoel/demoshot/v0.1.1 -- --check docs/demo/scenes.sh                   # sheets only
: "${NOTCHD:?set NOTCHD to a notchd build first: export NOTCHD=\$(nix build --no-link --print-out-paths .)}"
fps=50
quality=92

ipc() { "$NOTCHD/bin/notchd" ipc call notch "$@"; }
player_do() { player spotify "$1"; }

setup() {
  fake_upower
  # Three players: music playing, more music paused (so the open notch has its bubbles) and a
  # paused video in a browser (a second group in the Sources tab).
  fake_player spotify
  fake_player mpv paused
  fake_player firefox.instance_1_42 paused video

  export NOTCH_FONT=Inter NOTCH_UNITS=fahrenheit
  export NOTCH_WEATHER="sh $PWD/weather.sh" NOTCH_STATS="sh $PWD/stats.sh"
  # No sound here: the bars dance to a made-up beat.
  export NOTCH_BARS="python3 $PWD/bars.py"
  # "System" colours the same wherever this runs: a dark KDE scheme with a purple accent.
  cat >"$XDG_CONFIG_HOME/kdeglobals" <<'KDE'
[General]
AccentColor=142,58,167

[Colors:View]
DecorationFocus=183,99,203

[Colors:Window]
BackgroundNormal=30,30,30
ForegroundNormal=232,232,232
ForegroundInactive=150,150,150
KDE
  mkdir -p "$XDG_STATE_HOME/notchd"
  echo '{"style":"graphite","colour":"system","size":"small","show":["weather","cpu"]}' >"$XDG_STATE_HOME/notchd/settings.json"

  launch notchd "$NOTCHD/bin/notchd"
  wait_for "the notch" ipc view closed
  # The clock would differ on every run: the open notch shows everything but the date, and no
  # scene puts the time or date on the closed notch.
  ipc openItems "weather,highlow,rain,cpu,gpu,memory,battery:Wireless Headset,battery:Wireless Mouse,battery:Controller"
  sleep 2 # weather, stats and covers arrive
}

# The notch opening on a song, the song changing, and closing again.
scene_hero() {
  ipc style graphite
  ipc colour system
  ipc view closed
  sleep 1
  record hero --top 640 420
  sleep 1
  ipc view open
  sleep 2.6
  player_do Next
  sleep 2.4
  ipc view closed
  sleep 1.6
  stop
  player_do Previous # back to the first song, so every scene starts the same
  sleep 1
}

# One loop of the closed notch changing style, colour, size and what it shows.
scene_showcase() {
  ipc view closed
  ipc style graphite
  ipc colour system
  ipc size small
  ipc items weather,cpu
  sleep 1
  record showcase --top 800 72
  step() { sleep 1.5; for a in "$@"; do ipc ${a/=/ }; done; }
  step colour=album
  step style=outline colour=#4fb3ff
  step size=medium items=weather,cpu,gpu,memory
  step style=transparent
  step style=progress colour=#ff9f5a
  step style=island size=small items=weather
  step style=glass colour=#5fd38d items=weather,gpu
  step size=large
  step style=graphite colour=system size=small items=weather,cpu
  sleep 2.5 # the large notch has faded away: the loop starts again cleanly
  stop
}

# The Sources tab: every player with its rule; the music app blocked, which the notch then
# leaves for the next, and allowed again.
scene_sources() {
  ipc style graphite
  ipc colour system
  ipc view sources
  sleep 1.5
  record sources --top 460 340
  sleep 1.8
  ipc rule spotify block
  sleep 1.8
  ipc rule spotify auto
  sleep 1.8
  stop
  ipc view closed
}
