{
  pkgs,
  home-manager,
  self,
}:
let
  inherit (pkgs) lib;
  evalMeeting =
    {
      meeting ? false,
      desktop ? false,
      obs ? false,
      graphical ? true,
      userSystemd ? true,
      zoom ? false,
      teams ? false,
      phone ? false,
    }:
    (home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        ../modules/home/meeting.nix
        ({ lib, ... }: {
          options.dotfiles = {
            profiles.workstation.enable = lib.mkOption {
              type = lib.types.bool;
              default = desktop;
            };
            host = {
              graphical.enable = lib.mkOption {
                type = lib.types.bool;
                default = graphical;
              };
              userSystemd.enable = lib.mkOption {
                type = lib.types.bool;
                default = userSystemd;
              };
            };
          };
          config = {
            programs.obs-studio.enable = obs;
            home = {
              username = "camera-test";
              homeDirectory = "/home/camera-test";
              stateVersion = "25.05";
            };
            dotfiles.meeting = {
              enable = meeting;
              zoom.enable = zoom;
              teams.enable = teams;
              phoneCamera.enable = phone;
            };
          };
        })
      ];
    }).config;
  none = evalMeeting { };
  desktopOnly = evalMeeting { desktop = true; };
  desktopObs = evalMeeting {
    desktop = true;
    obs = true;
  };
  headlessObs = evalMeeting {
    desktop = true;
    obs = true;
    graphical = false;
  };
  noSystemdObs = evalMeeting {
    desktop = true;
    obs = true;
    userSystemd = false;
  };
  zoomOnly = evalMeeting { zoom = true; };
  phoneOnly = evalMeeting { phone = true; };
  uxOnly = evalMeeting { meeting = true; };
  all = evalMeeting {
    meeting = true;
    zoom = true;
    teams = true;
    phone = true;
  };
  workstation = self.homeConfigurations."ryjen@dubnium".config;
  laptop = self.homeConfigurations."ryjen@technetium".config;
  hasPkg = cfg: pkg: builtins.elem (toString pkg) (map toString cfg.home.packages);
  hasPhone = cfg: builtins.hasAttr ".local/bin/dubctl-phone-camera" cfg.home.file;
  hasUx = cfg: builtins.hasAttr "hypr/custom.d/meeting.conf" cfg.xdg.configFile;
  obsAssets = cfg: [
    (builtins.hasAttr ".local/bin/dub-obs-hotkey" cfg.home.file)
    (builtins.hasAttr ".local/bin/dubctl-present-camera" cfg.home.file)
    (builtins.hasAttr ".local/bin/dubctl-present-demo" cfg.home.file)
    (builtins.hasAttr ".local/bin/dubctl-present-presentation" cfg.home.file)
    (builtins.hasAttr ".local/bin/dubctl-present-off" cfg.home.file)
    (builtins.hasAttr ".local/bin/dubctl-present-status" cfg.home.file)
    (builtins.hasAttr ".local/libexec/dubnium-obs-control" cfg.home.file)
    (builtins.hasAttr "hypr/custom.d/obs-hotkeys.conf" cfg.xdg.configFile)
    (builtins.hasAttr "dubnium/meeting/obs-init.json" cfg.xdg.configFile)
    (builtins.hasAttr "dubnium/obs/v1" cfg.xdg.dataFile)
  ];
  ewwAssets = cfg: [
    (builtins.hasAttr ".local/libexec/dubnium-eww-quote-overlay" cfg.home.file)
    (builtins.hasAttr ".local/bin/dub-eww-quote-overlay" cfg.home.file)
  ];
  allPresent = builtins.all (present: present);
  nonePresent = builtins.all (present: !present);
  noPrivacy =
    cfg:
    !hasUx cfg
    && !(builtins.hasAttr "dubnium-meeting-mode" cfg.systemd.user.services)
    && !(builtins.hasAttr "dubnium-cliphist" cfg.systemd.user.services);
  check = condition: message: if condition then "" else builtins.throw message;
  evaluated = builtins.concatStringsSep "" [
    (check
      (
        workstation.programs.obs-studio.enable
        && hasPkg workstation workstation.programs.obs-studio.finalPackage
        &&
          lib.hasInfix "bluetooth.autoswitch-to-headset-profile = false"
            workstation.xdg.configFile."wireplumber/wireplumber.conf.d/51-conferencing.conf".text
        && !none.programs.obs-studio.enable
        && !uxOnly.programs.obs-studio.enable
      )
      "Dubnium must install OBS and preserve independent Bluetooth audio without making OBS mandatory for meeting UX"
    )
    (check (
      workstation.dotfiles.meeting.zoom.enable
      && workstation.dotfiles.meeting.teams.enable
      && workstation.dotfiles.meeting.phoneCamera.enable
      && hasPkg workstation pkgs.zoom-us
      && hasPhone workstation
    ) "Dubnium workstation must retain Zoom, Teams and the phone camera helper")
    (check (
      laptop.dotfiles.meeting.zoom.enable
      && laptop.dotfiles.meeting.teams.enable
      && laptop.dotfiles.meeting.phoneCamera.enable
      && hasPkg laptop pkgs.zoom-us
      && hasPhone laptop
    ) "Technetium laptop must retain Zoom, Teams and the phone camera helper")
    (check (
      !hasPkg none pkgs.zoom-us && !hasPhone none && !hasUx none
    ) "disabled meeting must install neither optional apps nor meeting UX")
    (check (
      nonePresent (obsAssets desktopOnly) && allPresent (ewwAssets desktopOnly) && noPrivacy desktopOnly
    ) "Desktop without OBS must retain Eww only, with no privacy or clipboard service")
    (check
      (allPresent (obsAssets desktopObs) && allPresent (ewwAssets desktopObs) && noPrivacy desktopObs)
      "Desktop with OBS must retain presentation tools without enabling meeting privacy or clipboard capture"
    )
    (check (builtins.all (cfg: nonePresent (obsAssets cfg ++ ewwAssets cfg) && noPrivacy cfg) [
      none
      headlessObs
      noSystemdObs
    ]) "Every desktop asset must be absent in unsupported or disabled profiles")
    (check (builtins.all (cfg: allPresent (obsAssets cfg ++ ewwAssets cfg)) [
      uxOnly
      all
      workstation
      laptop
    ]) "Existing meeting users must retain OBS and Eww assets even when OBS is supplied externally")
    (check (
      hasPkg zoomOnly pkgs.zoom-us && !hasPhone zoomOnly && !hasUx zoomOnly
    ) "Zoom must install when meeting UX is disabled")
    (check (
      !hasPkg phoneOnly pkgs.zoom-us && hasPhone phoneOnly && !hasUx phoneOnly
    ) "phone-camera helper must install when meeting UX is disabled")
    (check (
      !hasPkg uxOnly pkgs.zoom-us && !hasPhone uxOnly && hasUx uxOnly
    ) "meeting UX must not imply Zoom or camera installation")
    (check (
      hasPkg all pkgs.zoom-us && hasPhone all && hasUx all
    ) "independent app toggles must compose with meeting UX")
    (check (lib.hasInfix "meeting-teams-controls"
      all.xdg.configFile."hypr/custom.d/meeting.conf".text
    ) "Teams rules must appear only when selected")
    (check (
      !lib.hasInfix "meeting-teams-controls" uxOnly.xdg.configFile."hypr/custom.d/meeting.conf".text
    ) "Teams rules must not appear when disabled")
  ];
in
pkgs.runCommand "check-meeting-ownership" { } ''
  ${evaluated}
  touch "$out"
''
