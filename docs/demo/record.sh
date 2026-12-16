#!/usr/bin/env bash
# Records the README's GIFs on a hidden desktop: headless sway, private D-Bus buses, pretend
# music players and batteries, fixed weather, temperatures and font, and the notch from this
# checkout. Nothing shows on your screen, and every machine makes the same pictures.
#
#   nix run .#media                    # from the repository's top folder; GIFs land in docs/
#   nix run .#media -- hero sources    # only these scenes (see scene_* below)
#   KEEP=/tmp/media nix run .#media    # keep the work folder: clips, frames, stills, logs
#
# Run it through `nix run .#media`, which brings every tool and sets NOTCHD.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)

if [[ ${1:-} != --inside ]]; then
  : "${NOTCHD:?run this through nix run .#media}"
  out=${OUT:-$PWD/docs}
  [[ -f $PWD/flake.nix && -d $out ]] || { echo "Run it from the repository's top folder." >&2; exit 1; }
  if [[ -n ${KEEP:-} ]]; then work=$KEEP && mkdir -p "$work" && rm -f "$work"/*.mkv; else
    work=$(mktemp -d)
    trap 'rm -rf "$work"' EXIT
  fi
  python3 "$here/art.py" "$work"
  cat >"$work/sway.conf" <<EOF
output HEADLESS-1 resolution 2560x1440 scale 2 bg $work/wall.png fill
default_border none
seat seat0 hide_cursor 1
exec bash "$0" --inside "$work" ${*:-hero showcase sources}
EOF
  unset WAYLAND_DISPLAY DISPLAY SWAYSOCK
  DBUS_CONF=$(dirname "$(readlink -f "$(command -v dbus-daemon)")")/../share/dbus-1/session.conf
  export DBUS_CONF
  WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman \
    dbus-run-session --config-file="$DBUS_CONF" -- sway -c "$work/sway.conf" 2>"$work/sway.log" ||
    { tail -20 "$work/sway.log"; exit 1; }
  grep -q '^recorded:' "$work/inside.log" || { tail -30 "$work/inside.log"; exit 1; }
  for clip in "$work"/*.mkv; do
    [[ -e $clip ]] || continue
    name=$(basename "$clip" .mkv)
    rm -rf "${work:?}/$name"
    mkdir -p "$work/$name"
    ffmpeg -loglevel error -i "$clip" -vf fps=50 "$work/$name/%04d.png"
    width=$(ffprobe -v error -select_streams v -show_entries stream=width -of csv=p=0 "$clip")
    # Full motion quality: lower keeps stale pixels where a change is faint (a fading notch).
    gifski --quiet --fps 50 --quality 92 --motion-quality 100 --width "$width" -o "$out/$name.gif" "$work/$name"/*.png
    echo "$out/$name.gif"
  done
  exit
fi

# ---- inside the hidden desktop
work=$2
shift 2
exec >"$work/inside.log" 2>&1

# A bus of its own standing in for the system bus, with made-up batteries on it.
DBUS_SYSTEM_BUS_ADDRESS=$(dbus-daemon --config-file="$DBUS_CONF" --fork --print-address)
export DBUS_SYSTEM_BUS_ADDRESS
python3 "$here/upower.py" &

export XDG_STATE_HOME=$work/state NOTCH_FONT=Inter NOTCH_UNITS=fahrenheit
export NOTCH_WEATHER="sh $here/weather.sh" NOTCH_STATS="sh $here/stats.sh"
# No sound here: the bars dance to a made-up beat.
export NOTCH_BARS="python3 $here/bars.py"
# Its own config, so "System" colours are the same wherever this runs: a dark KDE scheme with a
# purple accent.
export XDG_CONFIG_HOME=$work/config
rm -rf "$XDG_STATE_HOME"
mkdir -p "$XDG_CONFIG_HOME" "$XDG_STATE_HOME/notchd"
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
echo '{"style":"graphite","colour":"system","size":"small","show":["weather","cpu"]}' >"$XDG_STATE_HOME/notchd/settings.json"
# Three players: music playing, more music paused (so the open notch has its bubbles) and a
# paused video in a browser (a second group in the Sources tab).
python3 "$here/player.py" "$work" &
python3 "$here/player.py" "$work" mpv paused &
python3 "$here/player.py" "$work" firefox.instance_1_42 paused video &
sleep 1
"$NOTCHD/bin/notchd" &
sleep 4

ipc() { "$NOTCHD/bin/notchd" ipc call notch "$@"; }
# The clock would differ on every run: the open notch shows everything but the date, and no scene
# puts the time or date on the closed notch.
ipc openItems "weather,highlow,rain,cpu,gpu,memory,battery:Wireless Headset,battery:Wireless Mouse,battery:Controller"
player() {
  dbus-send --session --type=method_call --dest=org.mpris.MediaPlayer2.spotify \
    /org/mpris/MediaPlayer2 "org.mpris.MediaPlayer2.Player.$1"
}

# record NAME WIDTH HEIGHT: films the top centre of the screen until `stop`. The screen is
# 1280x720 at twice the pixels, so the GIFs are sharp on high-density screens.
record() {
  wf-recorder -y -o HEADLESS-1 -r 50 -g "$(((1280 - $2) / 2)),0 $2x$3" -c libx264rgb -p crf=0 -p preset=ultrafast \
    -f "$work/$1.mkv" &
  rec=$!
  sleep 0.6 # wf-recorder's first frames come late
}
stop() {
  kill -INT "$rec"
  wait "$rec" || true
}
# still NAME: one picture of the whole screen into the work folder, to check a layout.
still() { grim "$work/$1.png"; }

# The notch opening on a song, the song changing, and closing again.
scene_hero() {
  ipc style graphite
  ipc colour system
  ipc view closed
  sleep 1
  record hero 640 420
  sleep 1
  ipc view open
  sleep 2.6
  player Next
  sleep 2.4
  ipc view closed
  sleep 1.6
  stop
  player Previous # back to the first song, so every scene starts the same, whichever ran before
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
  record showcase 800 72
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
  record sources 460 340
  sleep 1.8
  ipc rule spotify block
  sleep 1.8
  ipc rule spotify auto
  sleep 1.8
  stop
  ipc view closed
}

# Pictures of each view, for checking sizes and layouts (not used in the README).
scene_stills() {
  ipc view closed
  sleep 1
  still closed
  ipc view open
  sleep 1.5
  still open
  ipc view picker
  sleep 1.5
  still picker
  ipc view sources
  sleep 1.5
  still sources
  ipc view closed
}

for s in "$@"; do "scene_$s"; done
echo "recorded: $*"
kill $(jobs -p) 2>/dev/null || true
swaymsg exit
