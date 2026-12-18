# For AI coding agents

notchd is a notch at the top of the screen (music, weather, temperatures, batteries), written in
QML for Quickshell, with small shell helper scripts.

## Layout

- `qml/`: the notch itself. `shell.qml` starts it; `Info.qml` gathers what it shows (players,
  weather, stats, batteries); `Theme.qml` is how a notch looks (style, colour, size, what it
  shows).
- `scripts/`: helpers the notch runs (`notch-weather`, `notch-stats`, `notch-art`, ...). They
  live off the PATH, in `lib/notchd`.
- `notchd.in`, `notchd.service.in`, `Makefile`: the launcher and user service, for `make install`
  and Arch (`packaging/arch/`).
- `nix/`: the package, NixOS and Home Manager modules, and `checks.nix`.
- `docs/`: README GIFs; `docs/demo/`: how they are recorded.

## Check a change

```
nix flake check
```

It builds the package (with shellcheck on the scripts), checks the Nix files' format, and starts
the notch in a sway without a screen, going through every style, the picker, Sources and a clone;
any QML error fails it. CI runs the same. Format Nix files with `nix fmt`.

## README GIFs

They are recorded with demoshot. Read `docs/demo/README.md`, and run
`nix run github:gotoel/demoshot/v0.1.1 -- guide` once for how demoshot works. It needs Nix; on
Arch or CachyOS without it, the setup is in `docs/demo/README.md` ("On Arch or CachyOS"): it
uses sudo, so ask the person you work for to run it rather than running it yourself.

- First build this checkout: `export NOTCHD=$(nix build --no-link --print-out-paths .)`.
- While working, add `--check` and name only the scenes you need (`hero`, `sources`, ...).
- Look at `~/.cache/demoshot/last/NAME.sheet.jpg` (8 frames in one image), not the GIF.
- Record into `docs/` and commit new GIFs only when the notch looks different: every GIF
  committed stays in the history.
- For a pull request, make before/after GIFs with the recipe in `docs/demo/README.md` and give
  the file paths to the person you work for: they go into the PR description by hand.

## Style

- Commit messages say what changes for the user, in plain words: "Clicking the cover brings the
  player to the front", not "fix click handler".
- Comments and docs: short, plain words, no emojis.
- Older names keep working (the project was called notch until 2026-12-15): leave the `notch`
  command, `notch.service` and `programs.notch` alone.
