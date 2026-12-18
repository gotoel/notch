<div align="center">

# notchd

**Your music, the weather and your PC, in a notch at the top of your screen.**

<img src="docs/hero.gif" width="640" alt="The notch opening to show the song, controls, weather, temperatures and batteries">

</div>

Hidden behind your windows until you hover. Opens to show:

- the song playing, from any music app or music site, with controls
- weather, CPU and GPU temperatures, memory
- batteries of your wireless devices

## Customize

<div align="center"><img src="docs/showcase.gif" width="560" alt="The closed notch changing style, colour, size and what it shows"></div>

Six styles, any colour or the album's, three sizes, and your pick of what the closed and open notch show. Want another? Hold the clone button on the open notch: the new one has its own look, and you can drag it to another monitor.

## Install

**Arch / CachyOS**

```sh
git clone https://github.com/gotoel/notchd
cd notchd/packaging/arch && makepkg -si
```

**NixOS**

```nix
inputs.notchd.url = "github:gotoel/notchd";
imports = [ inputs.notchd.nixosModules.default ];   # or homeManagerModules.default
programs.notchd.enable = true;
```

**Try it:** `nix run github:gotoel/notchd`

It starts with your desktop from your next login (`systemctl --user start notchd` for right away). Then move your mouse to the top of the screen.

> Wayland only (KDE, COSMIC, Hyprland, Sway, niri…). Not GNOME or X11. On Hyprland or Sway without uwsm, start it from their config: `exec-once = notchd` or `exec notchd`.

## Sources

- Follows whatever music is playing; skips videos.
- Wrong guess? **Customize → Sources**: Block, Auto or Allow per app, or per site in a browser.
- Several playing? Click a bubble beside the song to pick one.
- Want to change songs in the app? Click the cover: the player comes to the front, in the middle of your main screen. (On KDE; elsewhere only players that can bring themselves forward do.)
- Nothing playing? The open notch lists the players you used last; click one to start it playing, even when it is closed.

<div align="center"><img src="docs/sources.gif" width="460" alt="The Sources tab: Spotify blocked, then set back to Auto"></div>

## Weather

```sh
# ~/.config/notchd/env, then: systemctl --user restart notchd
NOTCH_LAT=40.71
NOTCH_LON=-74.01
```

NixOS: `programs.notchd.latitude` / `longitude`.

<details><summary>All settings</summary>


| Variable | NixOS option | What it does |
|---|---|---|
| `NOTCH_LAT`, `NOTCH_LON` | `latitude`, `longitude` | Where the weather is for. Unset, there is no weather. |
| `NOTCH_UNITS` | `units` | The weather's unit, `celsius` or `fahrenheit`. Default: from your locale, Fahrenheit in the US. CPU and GPU temperatures are always °C. |
| `NOTCH_PLAYER` | `player` | Follow only this player, by part of its MPRIS name, such as `spotify`, whatever the Sources tab says. Default: whichever music is playing, as the Sources tab allows; browser videos are skipped. |
| `NOTCH_FONT` | `font` | Font of all text. Default: your desktop's font. |
| `NOTCH_AT` | `monitor` | The monitor the first notch starts on, by its top left corner: `x,y`. Default: the first one. |
| `NOTCH_HEADSET`, `NOTCH_MOUSE` | `headset`, `mouse` | Every battery shows by itself. For a device that says it is something else (some Logitech mice claim to be keyboards; `upower -d` shows what each says): part of its name, to show it as a headset or mouse. |

- The weather is from [Open-Meteo](https://open-meteo.com), which needs no account.
- GPU numbers work on Nvidia and AMD cards.
- The bars move with the sound through [cava](https://github.com/karlstav/cava), which comes along on NixOS (on Arch: `pacman -S cava`). Without it they move at random. Each bar adjusts to the song, so quiet songs move them as much as loud ones.
- Choices made on the notches are kept in `~/.local/state/notchd/settings.json`, and saved presets in `presets.json` beside it.

</details>
<details><summary>Other distributions</summary>

Install Quickshell, the Material Symbols Rounded font, `curl`, `jq` and `gawk` (and `cava`, for bars that follow the music), then:

```sh
sudo make install PREFIX=/usr
systemctl --user enable --now notchd
```

If your desktop doesn't start `graphical-session.target` (Hyprland without uwsm, for example), start `notchd` from its autostart instead, such as `exec-once = notchd`.

</details>
<details><summary>Scripting</summary>

```sh
notchd ipc call notch view open      # or picker, sources (its Sources tab), or closed
notchd ipc call notch style island   # graphite, outline, transparent, glass (or bare), progress (the fill), island
notchd ipc call notch colour album   # system, album, or a colour such as '#4fb3ff'
notchd ipc call notch top true       # stay on top of everything; false to stay behind windows
notchd ipc call notch lock true      # open on a click only
notchd ipc call notch items time,weather                 # what the closed notch shows
notchd ipc call notch openItems weather,cpu,gpu,memory   # what the open notch shows below the song
notchd ipc call notch preset Gaming    # a preset saved from Customize → Look; `presets` lists them
```

These change every notch, and `view` the first. For one notch, by its number in `list`:

```sh
notchd ipc call notch list           # every notch, numbered from 1, with where it is and how it looks
notchd ipc call notch at 2 style bare
notchd ipc call notch clone 1        # beside it, on the same monitor
notchd ipc call notch close 2        # the last one closes the notch until it's started again
```

Players, for every notch:

```sh
notchd ipc call notch sources                  # every source with its rule, and which are open
notchd ipc call notch rule vlc block           # allow, block or auto
notchd ipc call notch rule firefox/youtube.com block   # one site of a browser
notchd ipc call notch follow mpv               # follow this one now; follow "" to let it choose again
notchd ipc call notch play spotify             # start it playing, opening it if closed; play "" for the one played last
```

</details>

<details><summary>Making the GIFs</summary>

```sh
nix run .#media                   # every GIF in docs/, from this checkout
nix run .#media -- hero sources   # only some
```

They are recorded on a hidden desktop with made-up songs, weather, temperatures and batteries, so they come out the same on any machine and show nothing of yours. The demoscript is [docs/demo/scenes.sh](docs/demo/scenes.sh).

</details>
<details><summary>Renamed from notch</summary>

This project was called **notch** until 2026-12-15. Setups from before then keep working as they are: `github:gotoel/notch` leads here, `programs.notch` is the same as `programs.notchd`, and the `notch` command and `notch.service` are other names for `notchd`. Your choices move from `~/.local/state/notch` to `~/.local/state/notchd` the first time it starts, and `~/.config/notch/env` is still read. On Arch, the next `makepkg -si` replaces `notch-git` with `notchd-git` (say yes when pacman asks to remove `notch-git`).

</details>

## Credits

[Quickshell](https://quickshell.org) · [Material Symbols](https://fonts.google.com/icons) · [MIT License](LICENSE)
