{
  lib,
  appimageTools,
  fetchurl,
  writeShellScript,
}:
let
  pname = "freecad";
  version = "26.3";
  src = fetchurl {
    url = "https://github.com/FreeCAD/FreeCAD/releases/download/${version}/FreeCAD_${version}-Linux-x86_64.AppImage";
    hash = "sha256-4gKAkbHkFoznX2L0nppmlJMveGWRGnEu/tE2julsObI=";
  };
  contents = appimageTools.extract { inherit pname version src; };
  commandLineLauncher = writeShellScript "freecadcmd" ''
    exec @out@/bin/freecad freecadcmd "$@"
  '';
in
appimageTools.wrapType2 {
  inherit pname version src;

  extraInstallCommands = ''
    ln -s freecad "$out/bin/FreeCAD"
    substitute ${commandLineLauncher} "$out/bin/freecadcmd" \
      --replace-fail @out@ "$out"
    chmod +x "$out/bin/freecadcmd"
    ln -s freecadcmd "$out/bin/FreeCADCmd"

    install -Dm644 ${contents}/org.freecad.FreeCAD.desktop \
      "$out/share/applications/org.freecad.FreeCAD.desktop"
    substituteInPlace "$out/share/applications/org.freecad.FreeCAD.desktop" \
      --replace-fail 'Exec=AppRun -' "Exec=$out/bin/freecad"
    install -Dm644 ${contents}/org.freecad.FreeCAD.svg \
      "$out/share/icons/hicolor/scalable/apps/org.freecad.FreeCAD.svg"
  '';

  meta = {
    description = "Parametric 3D CAD modeler (official AppImage)";
    homepage = "https://www.freecad.org/";
    license = lib.licenses.lgpl2Plus;
    platforms = [ "x86_64-linux" ];
    mainProgram = "freecad";
  };
}
