# `nix run .#media`: records the README's GIFs into docs/, the same way on every machine. A hidden
# desktop (headless sway) with made-up music, weather, temperatures and batteries, and the
# notch from this checkout. See docs/demo/record.sh.
{
  lib,
  writeShellApplication,
  makeFontsConf,
  inter,
  sway,
  wf-recorder,
  gifski,
  ffmpeg,
  dbus,
  python3,
  coreutils,
  gnused,
  grim,
  procps,
  notchd,
}:
writeShellApplication {
  name = "notchd-media";
  runtimeInputs = [
    sway
    wf-recorder
    gifski
    ffmpeg
    dbus
    (python3.withPackages (p: [
      p.dbus-next
      p.pillow
    ]))
    coreutils
    gnused
    grim
    procps
  ];
  text = ''
    # Only these fonts, so text looks the same everywhere.
    export FONTCONFIG_FILE=${makeFontsConf { fontDirectories = [ inter ]; }}
    export NOTCHD=${notchd}
    exec bash ${../docs/demo}/record.sh "$@"
  '';
  meta.description = "Records the README's GIFs into docs/";
}
