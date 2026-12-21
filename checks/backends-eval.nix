# SPDX-License-Identifier: MIT OR Apache-2.0
# Evaluates the NixOS, Home Manager, and Arch backends against minimal host-option surfaces, and
# verifies that every non-null nixpkgs attribute in the catalogue resolves in the locked nixpkgs.
{
  pkgs,
  lib ? pkgs.lib,
}:
let
  fakeNixos =
    { lib, ... }:
    {
      options.environment.systemPackages = lib.mkOption {
        type = lib.types.listOf lib.types.anything;
        default = [ ];
      };
      options.warnings = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
      };
    };

  fakeHome =
    { lib, ... }:
    {
      options.home.packages = lib.mkOption {
        type = lib.types.listOf lib.types.anything;
        default = [ ];
      };
      options.warnings = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
      };
    };

  fakePkgs = {
    qtractor = {
      name = "qtractor-test";
    };
    inkscape = {
      name = "inkscape-test";
    };
    krita = {
      name = "krita-test";
    };
    blender = {
      name = "blender-test";
    };
  };

  evalNixos =
    pkgs': selection:
    (lib.evalModules {
      modules = [
        fakeNixos
        ../modules/nixos.nix
        { nixcreative = selection; }
      ];
      specialArgs = {
        pkgs = pkgs';
      };
    }).config;

  evalHome =
    pkgs': selection:
    (lib.evalModules {
      modules = [
        fakeHome
        ../home/nixcreative.nix
        { nixcreative = selection; }
      ];
      specialArgs = {
        pkgs = pkgs';
      };
    }).config;

  evalArch =
    selection:
    (lib.evalModules {
      modules = [
        ../modules/arch.nix
        { nixcreative = selection; }
      ];
    }).config.nixcreative;

  allFour = {
    daw = [ "qtractor" ];
    vector = [ "inkscape" ];
    raster = [ "krita" ];
    "3d" = [ "blender" ];
  };

  nixosEmpty = evalNixos fakePkgs { };
  nixosAll = evalNixos fakePkgs allFour;
  nixosCcti = evalNixos fakePkgs {
    raster = [
      "krita"
      "ccti"
    ];
  };
  nixosThrowing = evalNixos (fakePkgs // { qtractor = throw "qtractor was renamed"; }) {
    daw = [ "qtractor" ];
    vector = [ "inkscape" ];
  };

  homeEmpty = evalHome fakePkgs { };
  homeAll = evalHome fakePkgs allFour;
  homeCcti = evalHome fakePkgs {
    raster = [
      "krita"
      "ccti"
    ];
  };
  homeThrowing = evalHome (fakePkgs // { blender = throw "blender was renamed"; }) {
    "3d" = [ "blender" ];
    vector = [ "inkscape" ];
  };

  archCfg = evalArch {
    daw = [ "qtractor" ];
    raster = [
      "krita"
      "ccti"
    ];
    "3d" = [ "blender" ];
    blender.mcp.enable = true;
  };

  catalogue = import ../lib/creative.nix { };
  catalogueEntries = lib.flatten (lib.mapAttrsToList (_: group: lib.attrValues group) catalogue);
  lockedEntries = lib.filter (t: t.nixpkgs != null) catalogueEntries;
  lockedResolve = lib.all (
    t:
    (builtins.tryEval (
      builtins.seq (lib.getAttrFromPath (lib.splitString "." t.nixpkgs) pkgs).name true
    )).success
  ) lockedEntries;

  hasWarning = needle: warnings: lib.any (lib.hasInfix needle) warnings;

  fakeTools = [
    fakePkgs.qtractor
    fakePkgs.inkscape
    fakePkgs.krita
    fakePkgs.blender
  ];

  results = {
    "nixos: empty selection installs nothing and warns about nothing" =
      nixosEmpty.environment.systemPackages == [ ] && nixosEmpty.warnings == [ ];

    "nixos: all four nixpkgs tools install with no warnings" =
      lib.length nixosAll.environment.systemPackages == 4
      && lib.all (tool: lib.elem tool nixosAll.environment.systemPackages) fakeTools
      && nixosAll.warnings == [ ];

    "nixos: AUR-only tool warns and is not installed" =
      nixosCcti.environment.systemPackages == [ fakePkgs.krita ]
      && hasWarning "nixcreative: no nixpkgs equivalent for: ccti" nixosCcti.warnings;

    "nixos: throwing alias warns as stale and other tools still install" =
      nixosThrowing.environment.systemPackages == [ fakePkgs.inkscape ]
      && hasWarning "no longer resolves -- lib/creative.nix is stale" nixosThrowing.warnings;

    "home: empty selection installs nothing and warns about nothing" =
      homeEmpty.home.packages == [ ] && homeEmpty.warnings == [ ];

    "home: all four nixpkgs tools install with no warnings" =
      lib.length homeAll.home.packages == 4
      && lib.all (tool: lib.elem tool homeAll.home.packages) fakeTools
      && homeAll.warnings == [ ];

    "home: AUR-only tool warns and is not installed" =
      homeCcti.home.packages == [ fakePkgs.krita ]
      && hasWarning "nixcreative: no nixpkgs equivalent for: ccti" homeCcti.warnings;

    "home: throwing alias warns as stale and other tools still install" =
      homeThrowing.home.packages == [ fakePkgs.inkscape ]
      && hasWarning "no longer resolves -- lib/creative.nix is stale" homeThrowing.warnings;

    "arch: packages publish to pacman and AUR lists" =
      lib.sort (a: b: a < b) archCfg.archPackages == [
        "blender"
        "krita"
        "python-cattrs"
        "qtractor"
      ]
      && archCfg.aurPackages == [ "ccti" ];

    "locked nixpkgs: every catalogue nixpkgs attribute resolves" = lockedResolve;
  };

  failed = lib.attrNames (lib.filterAttrs (_: passed: !passed) results);
in
if failed == [ ] then
  pkgs.emptyFile
else
  throw ''
    nixcreative: backends-eval check failed:
    ${lib.concatMapStringsSep "\n" (f: "  - ${f}") failed}
  ''
