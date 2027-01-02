{
  lib,
  pkgs,
  repora,
  self,
  ...
}:
{
  imports = [
    ./workstation.nix
  ];

  home = {
    file.".agents/skills/multi-agent-worktrees/SKILL.md".source =
      ../../../agents/skills/multi-agent-worktrees/SKILL.md;

    packages = [
      repora.packages.${pkgs.stdenv.hostPlatform.system}.repora
      self.packages.${pkgs.stdenv.hostPlatform.system}.calathea
    ];

    # Prefer Chromium on Dubnium while retaining Firefox as an installed browser.
    sessionVariables = {
      BROWSER = "chromium";
      DEFAULT_BROWSER = "chromium";
    };
  };

  # Install OBS on demand; leave camera devices and mutable scenes user-owned.
  programs.obs-studio.enable = lib.mkDefault true;

  # Keep Bluetooth headphones in their playback profile when a separate mic is used.
  xdg.configFile."wireplumber/wireplumber.conf.d/51-conferencing.conf".text = ''
    wireplumber.settings = {
      bluetooth.autoswitch-to-headset-profile = false
    }
  '';

  xdg.mimeApps.defaultApplications = {
    "text/html" = "chromium-browser.desktop";
    "application/xhtml+xml" = "chromium-browser.desktop";
    "x-scheme-handler/about" = "chromium-browser.desktop";
    "x-scheme-handler/http" = "chromium-browser.desktop";
    "x-scheme-handler/https" = "chromium-browser.desktop";
    "x-scheme-handler/unknown" = "chromium-browser.desktop";
  };

  dotfiles = {
    host.name = "dubnium";
    cloud = {
      aws.enable = lib.mkDefault true;
      gcloud.enable = lib.mkDefault true;
      oci.enable = lib.mkDefault true;
      azure.enable = lib.mkDefault true;
      digitalocean.enable = lib.mkDefault true;
    };
    profiles = {
      browser.enable = lib.mkDefault true;
      android.enable = lib.mkDefault false;
      micrantha.enable = lib.mkDefault false;
      office.enable = lib.mkDefault true;
    };
    # Install the official Linux preview (ChatGPT with Codex), without autostart.
    codexDesktop.enable = lib.mkDefault true;
    # Make headless remote control the standard managed user service.
    codexAppServer = {
      enable = lib.mkDefault true;
      remoteControl = lib.mkDefault true;
      autoStart = lib.mkDefault true;
    };
    openwork = {
      enable = lib.mkDefault true;
      sandbox.allowSshAgent = lib.mkDefault true;
    };
    tidyfs.enable = lib.mkDefault true;
    hypr.adoptedProfile = "dubnium";

    # When Unreal is explicitly enabled, use the native Linux filesystem mounted
    # from the optional isotope-backed storage image. This path selection alone
    # does not enable Unreal or the storage module.
    unreal.engineRoot = lib.mkDefault "/srv/unreal/Engine/5.8";

    bitwarden = {
      cli.enable = lib.mkDefault true;
      desktop.enable = lib.mkDefault false;
    };

    # Canonical music directory for shells and graphical-session processes.
    music = {
      enable = lib.mkDefault true;
      musicDirectory = lib.mkDefault "/mnt/isotope/Music";
      mpd.enable = lib.mkDefault true;
    };

    # Steam game client. This selects the client only; it does not enable the
    # NixOS programs.steam integration such as protontricks or a gamescope
    # session, which belong to the system layer.
    steam.enable = lib.mkDefault true;

    # Headroom proxy forwards to the Dubnium supervisor gateway published via
    # Tailscale Serve. OpenCode (and other AI clients) reach Headroom at the
    # local proxy on 127.0.0.1:8787; this is the upstream it forwards to.
    headroom.proxy.upstreamUrl = "https://supervisor.tail4d84c.ts.net/v1";
  };
}
