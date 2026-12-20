{
  pkgs,
  lib,
  inputs,
  funcs,
  ...
}:
let
  freecad = pkgs.callPackage ./package.nix { };
  addonDir = "FreeCAD/v${lib.versions.major freecad.version}-${lib.versions.minor freecad.version}/Mod";
in
{
  hm = {
    home.packages = [ freecad ];

    home.file.".config/FreeCAD/user.cfg".source = funcs.mkMutableConfigSymlink ./user.cfg.xml;

    xdg.dataFile = {
      "${addonDir}/OpenTheme".source = inputs.freecad-open-theme;

      "${addonDir}/HistoryWorkbench".source = inputs.freecad-history-workbench;

      "${addonDir}/ToolSeek".source = inputs.freecad-tool-seek;

      # ToolSeek rehooks its Tools menu during destruction, which crashes native
      # FreeCAD on exit. Stop that callback only after quitting has been accepted.
      "${addonDir}/00-ToolSeekShutdown/Init.py".text = "";
      "${addonDir}/00-ToolSeekShutdown/InitGui.py".text = ''
        import sys
        from PySide import QtWidgets

        def _stop_toolseek_menu_rehook():
            bootstrap = sys.modules.get("freecad.ToolSeek.bootstrap")
            if bootstrap is not None:
                bootstrap._on_tools_menu_destroyed = lambda *_args: None

        QtWidgets.QApplication.instance().aboutToQuit.connect(_stop_toolseek_menu_rehook)
      '';

      # Register Tango's standard action icons for all FreeCAD commands.
      "${addonDir}/00-IconTheme/Init.py".text = "";
      "${addonDir}/00-IconTheme/InitGui.py".text = ''
        import FreeCADGui as Gui
        Gui.addIconPath("${pkgs.tango-icon-theme}/share/icons/Tango/scalable/actions")
      '';

      "${addonDir}/CurvesWB".source = inputs.freecad-curves-wb;

      "${addonDir}/FreeCADMCP".source = "${inputs.freecad-mcp}/addon/FreeCADMCP";
    };
  };
}
