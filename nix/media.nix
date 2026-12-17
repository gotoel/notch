# `nix run .#media`: records the README's GIFs into docs/, the same way on every machine, with
# demoshot on a hidden desktop. The scenes are in docs/demo/scenes.sh.
{
  writeShellApplication,
  demoshot,
  notchd,
}:
writeShellApplication {
  name = "notchd-media";
  text = ''
    [[ -f flake.nix && -d docs ]] || { echo "Run it from the repository's top folder." >&2; exit 1; }
    export NOTCHD=${notchd}
    exec ${demoshot}/bin/demoshot --out docs ${../docs/demo}/scenes.sh "$@"
  '';
  meta.description = "Records the README's GIFs into docs/";
}
