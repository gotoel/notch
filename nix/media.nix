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
    # demoshot's own commands: `nix run .#media -- compare BEFORE AFTER`, `-- guide`.
    case ''${1:-} in compare | guide) exec ${demoshot}/bin/demoshot "$@" ;; esac
    [[ -f flake.nix && -d docs ]] || { echo "Run it from the repository's top folder." >&2; exit 1; }
    # NOTCHD=/nix/store/...-notchd records another build, such as main's, for a before/after.
    export NOTCHD=''${NOTCHD:-${notchd}}
    exec ${demoshot}/bin/demoshot --out docs ${../docs/demo}/scenes.sh "$@"
  '';
  meta.description = "Records the README's GIFs into docs/";
}
