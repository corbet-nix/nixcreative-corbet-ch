# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates the ccti Home Manager desktop entry and icon module against the smallest honest
# host-option surface. This checks rendered behavior without importing Home Manager as a flake
# dependency.
{
  pkgs,
  lib ? pkgs.lib,
}:
let
  fakeHomeManager =
    { lib, ... }:
    {
      options.home.file = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = { };
      };
    };

  evalCcti =
    extraModules:
    (lib.evalModules {
      modules = [
        fakeHomeManager
        ../home/ccti.nix
      ]
      ++ extraModules;
    }).config;

  disabledCfg = evalCcti [ ];
  enabledCfg = evalCcti [
    {
      nixcreative.ccti.desktopEntry.enable = true;
    }
  ];
  customExecCfg = evalCcti [
    {
      nixcreative.ccti.desktopEntry = {
        enable = true;
        exec = "/usr/bin/ccti";
      };
    }
  ];

  desktopPath = ".local/share/applications/ccti.desktop";
  svgPath = ".local/share/icons/hicolor/scalable/apps/ccti.svg";
  has = needle: haystack: lib.hasInfix needle haystack;

  results = {
    "disabled module is inert" = disabledCfg.home.file == { };

    "enabled module writes desktop entry" = builtins.hasAttr desktopPath enabledCfg.home.file;

    "enabled module writes scalable icon" = builtins.hasAttr svgPath enabledCfg.home.file;

    "desktop entry uses default Exec=ccti" = has "Exec=ccti\n" enabledCfg.home.file.${desktopPath}.text;

    "desktop entry sets Terminal=true" = has "Terminal=true\n" enabledCfg.home.file.${desktopPath}.text;

    "desktop entry sets Icon=ccti" = has "Icon=ccti\n" enabledCfg.home.file.${desktopPath}.text;

    "desktop entry sets expected Categories" =
      has "Categories=Graphics;RasterGraphics;Photography;\n"
        enabledCfg.home.file.${desktopPath}.text;

    "icon declares 64x64 viewBox" = has ''viewBox="0 0 64 64"'' enabledCfg.home.file.${svgPath}.text;

    "custom exec overrides Exec= line" =
      has "Exec=/usr/bin/ccti\n"
        customExecCfg.home.file.${desktopPath}.text;
  };

  failed = lib.attrNames (lib.filterAttrs (_: passed: !passed) results);
in
if failed == [ ] then
  pkgs.runCommand "nixcreative-ccti-home-eval"
    {
      desktopFile = pkgs.writeText "ccti.desktop" enabledCfg.home.file.${desktopPath}.text;
      svgFile = pkgs.writeText "ccti.svg" enabledCfg.home.file.${svgPath}.text;
      nativeBuildInputs = [ pkgs.python3 ];
    }
    ''
      python3 - <<'PY'
      import configparser
      import os
      import xml.etree.ElementTree as ET

      parser = configparser.ConfigParser(interpolation=None)
      parser.optionxform = str
      read_files = parser.read(os.environ["desktopFile"], encoding="utf-8")
      assert read_files == [os.environ["desktopFile"]]
      assert parser.sections() == ["Desktop Entry"]
      assert dict(parser["Desktop Entry"]) == {
          "Type": "Application",
          "Name": "ccti",
          "GenericName": "ComfyUI image chat",
          "Comment": "Agentic ComfyUI image chat in the terminal",
          "Exec": "ccti",
          "Terminal": "true",
          "Icon": "ccti",
          "Categories": "Graphics;RasterGraphics;Photography;",
          "Keywords": "comfyui;image;generate;photo;",
      }

      tree = ET.parse(os.environ["svgFile"])
      root = tree.getroot()
      assert root.tag.endswith("svg")
      assert root.attrib.get("viewBox") == "0 0 64 64"
      assert len(list(root)) > 0
      PY

      touch "$out"
    ''
else
  throw ''
    nixcreative: ccti-home-eval check failed:
    ${lib.concatMapStringsSep "\n" (f: "  - ${f}") failed}
  ''
