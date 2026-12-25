{ config, lib, ... }:
let
  defaultConfig = ../../files/home/.config/starship.toml;
in
{
  programs.starship = {
    enable = true;
    enableZshIntegration = true;
  };

  home.activation.ensureStarshipConfig = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    target="${config.xdg.configHome}/starship.toml"
    mkdir -p "$(dirname "$target")"
    if [ -L "$target" ] || [ ! -e "$target" ]; then
      rm -f "$target"
      install -m 0644 ${defaultConfig} "$target"
    fi
  '';
}
