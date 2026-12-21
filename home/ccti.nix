# SPDX-License-Identifier: MIT OR Apache-2.0
# Per-user desktop entry and scalable SVG icon for ccti (ComfyUI terminal image chat).
{
  config,
  lib,
  ...
}:
let
  cfg = config.nixcreative.ccti.desktopEntry;
in
{
  options = {
    nixcreative.ccti.desktopEntry = {
      enable = lib.mkEnableOption "desktop entry and scalable icon for ccti (ComfyUI terminal image chat)";
      exec = lib.mkOption {
        type = lib.types.str;
        default = "ccti";
        description = "Command written to Exec= in ccti.desktop. Defaults to bare `ccti` so the terminal session resolves it on PATH.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    home.file.".local/share/applications/ccti.desktop" = {
      text = ''
        [Desktop Entry]
        Type=Application
        Name=ccti
        GenericName=ComfyUI image chat
        Comment=Agentic ComfyUI image chat in the terminal
        Exec=${cfg.exec}
        Terminal=true
        Icon=ccti
        Categories=Graphics;RasterGraphics;Photography;
        Keywords=comfyui;image;generate;photo;
      '';
    };

    home.file.".local/share/icons/hicolor/scalable/apps/ccti.svg" = {
      text = ''
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
          <rect x="6" y="8" width="52" height="48" rx="10" fill="#17171d" stroke="#33333f" stroke-width="2"/>
          <circle cx="14" cy="16" r="2.2" fill="#ff5f57"/>
          <circle cx="20.5" cy="16" r="2.2" fill="#febc2e"/>
          <circle cx="27" cy="16" r="2.2" fill="#28c840"/>
          <circle cx="44.5" cy="29" r="5.5" fill="#f5c86e"/>
          <path d="M12 47 L23 30 L31 40 L38 31 L52 47 Z" fill="#4a4a63"/>
          <path d="M23 30 L26 33.5 L23.5 35 L21 33.5 Z" fill="#e8e8ea" opacity="0.9"/>
          <path d="M38 31 L40.5 34 L38 35.5 L35.8 34 Z" fill="#e8e8ea" opacity="0.9"/>
          <polyline points="14,50.5 18,53.5 14,56.5" fill="none" stroke="#5b8cff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>
          <rect x="21" y="52.4" width="7" height="2.4" rx="1.2" fill="#5b8cff"/>
        </svg>
      '';
    };
  };
}
