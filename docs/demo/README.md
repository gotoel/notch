# README media

The GIFs in docs/ are recorded by [demoshot](https://github.com/gotoel/demoshot) from the
demoscript [scenes.sh](scenes.sh), on a hidden desktop with made-up music, weather and batteries,
so they come out the same on any machine. You need Nix (on NixOS or any other Linux; see
[On Arch or CachyOS](#on-arch-or-cachyos) below); nothing else is installed.

From the repository's top folder:

```
export NOTCHD=$(nix build --no-link --print-out-paths .)    # this checkout's notchd
D=github:gotoel/demoshot/v0.1.1

nix run $D -- --out docs docs/demo/scenes.sh                  # all GIFs, into docs/
nix run $D -- --out docs docs/demo/scenes.sh hero             # only this scene
nix run $D -- --check docs/demo/scenes.sh hero                # contact sheets only
```

Check a result by looking at `~/.cache/demoshot/last/hero.sheet.jpg` (8 frames in one image).
`nix run $D -- guide` explains demoshot in one page. Record again only when the notch looks
different, and only the scenes that changed: every GIF committed stays in the history.

## Before/after for a pull request

From the top folder of your branch, this records the same scenes with main's notchd and with
yours, then puts each pair together:

```
D=github:gotoel/demoshot/v0.1.1
NOTCHD=$(nix build --no-link --print-out-paths "git+file://$PWD?ref=main") \
  nix run $D -- --out /tmp/notchd-pr/before docs/demo/scenes.sh hero sources
NOTCHD=$(nix build --no-link --print-out-paths .) \
  nix run $D -- --out /tmp/notchd-pr/after docs/demo/scenes.sh hero sources
nix run $D -- compare /tmp/notchd-pr/before /tmp/notchd-pr/after -o /tmp/notchd-pr/compare
```

Name the scenes your change touches. Check `~/.cache/demoshot/compare/*.sheet.jpg`, then drag the
GIFs from /tmp/notchd-pr/compare into the PR description. If the change alters what the README
shows, also record those scenes into docs/ and commit the new GIFs.

## On Arch or CachyOS

Nix is a package in Arch's repositories and runs beside pacman without changing the rest of the
system. Set it up once, then log out and back in:

```
sudo pacman -S nix
sudo systemctl enable --now nix-daemon.socket
sudo usermod -aG nix-users $USER
echo "experimental-features = nix-command flakes" | sudo tee -a /etc/nix/nix.conf
```

After that the commands above work as written, with the same pinned demoshot, fonts and tools,
so the GIFs match everyone else's. (The Arch wiki's "Nix" page has more if a step differs.)

demoshot also runs without Nix, from a clone of its repository: see its
[reference](https://github.com/gotoel/demoshot/blob/v0.1.1/docs/reference.md#without-nix). Build
notchd with `make install PREFIX=$PWD/.build` and set `NOTCHD=$PWD/.build`. Fonts and tool
versions then come from your system, so the GIFs look slightly different: fine for before/after
GIFs in a pull request, but record the README's GIFs with Nix.
