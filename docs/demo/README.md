# README media

The GIFs in docs/ are recorded by [demoshot](https://github.com/gotoel/demoshot) from
[scenes.sh](scenes.sh), on a hidden desktop with made-up music, weather and batteries.
`nix run .#media -- guide` explains demoshot in one page.

```
nix run .#media                  # all GIFs, into docs/
nix run .#media -- hero          # only this scene
nix run .#media -- --check hero  # contact sheets only, in ~/.cache/demoshot/last
```

Check a result by looking at `~/.cache/demoshot/last/hero.sheet.jpg` (8 frames in one image).

## Before/after for a pull request

Run from the top folder of your branch. This records the same scenes with main's notchd and
with yours, then puts each pair together:

```
base=$(nix build --no-link --print-out-paths "git+file://$PWD?ref=main")
NOTCHD=$base nix run .#media -- --out /tmp/notchd-pr/before hero sources
nix run .#media -- --out /tmp/notchd-pr/after hero sources
nix run .#media -- compare /tmp/notchd-pr/before /tmp/notchd-pr/after -o /tmp/notchd-pr/compare
```

Name the scenes your change touches. Check `~/.cache/demoshot/compare/*.sheet.jpg`, then drag the
GIFs from /tmp/notchd-pr/compare into the PR description. If the change alters what the README
shows, also run `nix run .#media` and commit the new docs/*.gif.
