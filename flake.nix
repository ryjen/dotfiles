{
  description = "ryjen dotfiles with incremental NixOS and Home Manager migration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hermes-agent = {
      url = "github:NousResearch/hermes-agent";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    antigravity-nix = {
      url = "github:jacopone/antigravity-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    git-autocommit = {
      url = "github:ryjen/git-autocommit";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    calathea = {
      url = "github:hackelia-micrantha/calathea-community/v0.1.0-alpha.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    repora.url = "github:hackelia-micrantha/repora/6fe22ee2c7accb36e60d2df78fbe3ac59ba48616";
    tidyfs = {
      url = "github:ryjen/tidyfs/8beca6cbcd9c732a712777a59a4dd46ae703906d?dir=distribution";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    git-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      home-manager,
      hermes-agent,
      antigravity-nix,
      git-autocommit,
      calathea,
      repora,
      tidyfs,
      sops-nix,
      git-hooks,
      ...
    }:
    let
      system = "x86_64-linux";
      username = "ryjen";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      mkHomeConfig =
        profileModule:
        home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          extraSpecialArgs = {
            inherit
              self
              username
              hermes-agent
              antigravity-nix
              git-autocommit
              repora
              tidyfs
              ;
          };
          modules = [
            profileModule
            sops-nix.homeManagerModules.sops
          ];
        };
      mkNixosConfig =
        profileModule: extraModules:
        nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit
              self
              username
              hermes-agent
              antigravity-nix
              git-autocommit
              ;
          };
          modules = [
            ./hosts/nixos/configuration.nix
            home-manager.nixosModules.home-manager
            sops-nix.nixosModules.sops
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                extraSpecialArgs = {
                  inherit
                    self
                    username
                    hermes-agent
                    antigravity-nix
                    git-autocommit
                    repora
                    tidyfs
                    ;
                };
                users.${username} = {
                  imports = [
                    profileModule
                    sops-nix.homeManagerModules.sops
                  ];
                };
              };
            }
          ]
          ++ extraModules;
        };
    in
    {
      apps.${system} = {
        benchmark-dubnium = {
          type = "app";
          program = "${pkgs.writeShellScript "benchmark-dubnium" ''
            exec ${pkgs.python3}/bin/python3 ${./scripts/benchmark-nix-build.py} "$@"
          ''}";
        };

        verify-container = {
          type = "app";
          program = "${./scripts/verify-in-container.sh}";
        };

        verify-session-files = {
          type = "app";
          program = "${pkgs.writeShellScript "verify-session-files" ''
            exec ${pkgs.bash}/bin/bash ${./scripts/verify-session-files.sh} "$@"
          ''}";
        };

        verify-neovim-config = {
          type = "app";
          program = "${pkgs.writeShellScript "verify-neovim-config" ''
            exec ${pkgs.bash}/bin/bash ${./scripts/verify-neovim-config.sh} "$@"
          ''}";
        };

        verify-configctl-contracts = {
          type = "app";
          program = "${pkgs.writeShellScript "verify-configctl-contracts" ''
            exec ${pkgs.python3}/bin/python3 ${./checks/verify-configctl-contracts.py} ${self}
          ''}";
        };
      };

      checks.${system} = {
        # Exercise the exported selector through an actual NixOS consumer.
        # No host activation or Home Manager switch is performed.
        home-manager-public-profile-contract =
          let
            evaluate = enabled: profile: nixpkgs.lib.nixosSystem {
              inherit system;
              modules = [
                self.nixosModules.dubnium-home-manager
                {
                  dotfiles.homeManager.enable = enabled;
                  dotfiles.homeManager.username = "profilecheck";
                  dotfiles.homeManager.profile = profile;
                }
              ];
            };
            valid = evaluate true "verify";
            disabled = evaluate false "verify";
            invalid = builtins.tryEval (evaluate true "invalid-profile").config.dotfiles.homeManager.profile;
            validUser = valid.config.home-manager.users.profilecheck.home.username;
            checked =
              if valid.config.dotfiles.homeManager.profile != "verify" || validUser != "profilecheck" then
                builtins.throw "Public Home Manager selector does not wire the requested user/profile"
              else if builtins.hasAttr "profilecheck" disabled.config.home-manager.users then
                builtins.throw "Disabled public Home Manager integration must not add a user"
              else if invalid.success then
                builtins.throw "Public Home Manager selector accepted an invalid profile"
              else
                "";
          in
          pkgs.runCommand "home-manager-public-profile-contract" { } ''
            ${checked}
            touch "$out"
          '';
        benchmark-nix-build-tests =
          pkgs.runCommand "benchmark-nix-build-tests" { nativeBuildInputs = [ pkgs.python3 ]; }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              python3 -m unittest discover -s tests -p 'test_benchmark_nix_build.py'
              touch "$out"
            '';

        variety-activation-tests =
          pkgs.runCommand "variety-activation-tests"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.diffutils
                pkgs.gnugrep
                pkgs.python3Packages.pytest
              ];
            }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              pytest -q tests/test_variety_activation_contract.py
              touch "$out"
            '';

        opencode-clipboard-contract =
          pkgs.runCommand "opencode-clipboard-contract"
            {
              nativeBuildInputs = [ pkgs.python3Packages.pytest ];
            }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              pytest -q tests/test_opencode_clipboard_contract.py
              touch "$out"
            '';

        opencode-mcp-contract =
          pkgs.runCommand "opencode-mcp-contract"
            {
              nativeBuildInputs = [ pkgs.python3Packages.pytest ];
            }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              pytest -q tests/test_opencode_mcp_contract.py
              touch "$out"
            '';

        ai-gateway-boundary =
          pkgs.runCommand "ai-gateway-boundary"
            {
              nativeBuildInputs = [ pkgs.python3Packages.pytest ];
            }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              pytest -q tests/test_ai_gateway_boundary.py
              touch "$out"
            '';

        waybar-disk-io-tests =
          pkgs.runCommand "waybar-disk-io-tests"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.gawk
                pkgs.gnused
                pkgs.util-linux
                pkgs.python3Packages.pytest
              ];
            }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              pytest -q tests/test_waybar_disk_io.py
              touch "$out"
            '';

        waybar-github-runners-tests =
          pkgs.runCommand "waybar-github-runners-tests"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.python3Packages.pytest
              ];
            }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              pytest -q tests/test_waybar_github_runners.py
              touch "$out"
            '';

        waybar-torrents-tests =
          pkgs.runCommand "waybar-torrents-tests"
            {
              nativeBuildInputs = [ pkgs.python3Packages.pytest ];
            }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              pytest -q tests/test_waybar_torrents.py
              touch "$out"
            '';

        flake-script-executables =
          pkgs.runCommand "flake-script-executables"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.git
              ];
            }
            ''
              bash ${./scripts/verify-flake-script-executables.sh} ${self}
              touch "$out"
            '';

        configctl-contracts =
          pkgs.runCommand "configctl-contracts" { nativeBuildInputs = [ pkgs.python3 pkgs.gawk pkgs.gnugrep pkgs.coreutils ]; }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              python3 -m unittest discover -s tests -p 'test_verify_configctl_status.py'
              python3 ${./checks/verify-configctl-contracts.py} ${self}
              bash ${self}/scripts/verify-npm-global-env.sh
              bash ${self}/tests/test-npm-global-env.sh
              touch "$out"
            '';

        session-files =
          pkgs.runCommand "session-files"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.gnugrep
                pkgs.python3
                pkgs.util-linux
              ];
            }
            ''
              bash ${./scripts/verify-session-files.sh} ${self}
              bash ${./tests/test-dub-terminal.sh} ${self}
              bash ${./tests/test-waybar-single-owner.sh} ${self}
              touch "$out"
            '';

        obs-templates =
          pkgs.runCommand "obs-templates"
            {
              nativeBuildInputs = [ pkgs.python3 ];
            }
            ''
              python3 ${./scripts/verify-obs-templates.py} ${self}
              touch "$out"
            '';

        obs-hotkey-helper =
          pkgs.runCommand "obs-hotkey-helper"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.jq
              ];
            }
            ''
              bash ${./tests/test-dub-obs-hotkey.sh} ${self}
              touch "$out"
            '';

        meeting-mode-tests =
          pkgs.runCommand "meeting-mode-tests"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.coreutils
                pkgs.jq
                pkgs.python3
                pkgs.util-linux
              ];
            }
            ''
              bash ${./tests/test-meeting-mode.sh} ${self}
              touch "$out"
            '';

        codex-app-server-contract = import ./checks/codex-app-server.nix {
          inherit pkgs home-manager self;
        };

        meeting-option-ownership = import ./checks/meeting-ownership.nix {
          inherit pkgs home-manager self;
        };

        phone-camera-tests =
          pkgs.runCommand "phone-camera-tests"
            {
              nativeBuildInputs = [
                pkgs.bash
                pkgs.python3
              ];
            }
            ''
              export PYTHONDONTWRITEBYTECODE=1
              cd ${self}
              python3 tests/test-phone-camera.py
              python3 tests/test-meeting-ownership.py
              touch "$out"
            '';

        calathea-release-contract =
          pkgs.runCommand "calathea-release-contract"
            {
              nativeBuildInputs = [ self.packages.${system}.calathea ];
            }
            ''
              test "$(calathea version)" = "calathea 0.1.0-alpha.1"
              touch "$out"
            '';

        git-autocommit-package = git-autocommit.checks.${system}.default;

        pre-commit-check = git-hooks.lib.${system}.run {
          src = self;
          hooks = {
            # Nix
            nixfmt.enable = true;
            statix.enable = true;
            deadnix.enable = true;

            # Shell
            shellcheck = {
              enable = true;
              excludes = [ "^files/home/[.]z(shrc|shenv|profile|login)$" ];
            };
            shfmt = {
              enable = true;
              excludes = [ "^files/home/[.]z(shrc|shenv|profile|login)$" ];
            };

            # Git / file integrity
            check-merge-conflicts.enable = true;
            check-added-large-files.enable = true;
            check-case-conflicts.enable = true;
            check-json.enable = true;
            check-toml.enable = true;
            check-yaml.enable = true;
            end-of-file-fixer = {
              enable = true;
              excludes = [ "^files/home/[.]config/nvim/colors/solarized[.]vim$" ];
            };
            trim-trailing-whitespace = {
              enable = true;
              excludes = [ "^files/home/[.]config/nvim/colors/solarized[.]vim$" ];
            };
            mixed-line-endings.enable = true;
            detect-private-keys.enable = true;
            check-symlinks.enable = true;
            check-executables-have-shebangs.enable = true;
            forbid-new-submodules.enable = true;
            no-commit-to-branch.enable = true;

            # Spelling
            typos = {
              enable = true;
              excludes = [ "^files/home/[.]config/nvim/colors/solarized[.]vim$" ];
              settings.ignored-words = [
                "Assomption"
                "Lieve"
                "UE"
              ];
            };

            # GitHub Actions
            actionlint.enable = true;
          };
        };
      };

      devShells.${system}.default =
        let
          inherit (self.checks.${system}.pre-commit-check) shellHook enabledPackages;
          prePushHook = pkgs.writeShellScriptBin "pre-push-hook" (
            builtins.readFile ./scripts/pre-push-hook.sh
          );
          hardenHooks = pkgs.writeShellScriptBin "harden-pre-commit-hooks" (
            builtins.readFile ./scripts/harden-pre-commit-hooks.sh
          );
        in
        pkgs.mkShell {
          shellHook = shellHook + ''
            if git rev-parse --git-dir &>/dev/null; then
              git_hook_dir="$(git rev-parse --path-format=absolute --git-common-dir)/hooks"
              ${hardenHooks}/bin/harden-pre-commit-hooks "$git_hook_dir"
              mkdir -p "$git_hook_dir"
              cp -f ${prePushHook}/bin/pre-push-hook "$git_hook_dir/pre-push"
              chmod +x "$git_hook_dir/pre-push"
            fi
          '';
          buildInputs = enabledPackages;
        };

      packages.${system} = {
        hermes-agent = hermes-agent.packages.${system}.default;
        calathea = calathea.packages.${system}.default;
        git-autocommit = git-autocommit.packages.${system}.default;
        tidyfs = tidyfs.packages.${system}.default;
        openwork = pkgs.callPackage ./packages/openwork.nix { };
      };

      nixosConfigurations.nixos = mkNixosConfig ./home/ryjen/home.nix [ ];
      nixosConfigurations.verify = mkNixosConfig ./home/ryjen/verify-home.nix [
        {
          dubnium.unreal.storage = {
            enable = true;
            backingMount = "/tmp";
            imagePath = "/tmp/unreal-storage-verify.ext4";
            mountPoint = "/srv/unreal-verify";
          };
        }
      ];

      homeConfigurations = {
        "${username}@nixos" = mkHomeConfig ./home/ryjen/home.nix;
        "${username}@verify" = mkHomeConfig ./home/ryjen/verify-home.nix;
        "${username}@headless" = mkHomeConfig ./home/ryjen/headless-home.nix;
        "${username}@wsl" = mkHomeConfig ./home/ryjen/wsl-home.nix;
        "${username}@dubnium" = mkHomeConfig ./home/ryjen/dubnium-home.nix;
        "${username}@technetium" = mkHomeConfig ./home/ryjen/technetium-home.nix;
        "${username}@meeting-verify" = mkHomeConfig ./home/ryjen/meeting-verify-home.nix;
        "${username}@unreal-verify" = mkHomeConfig ./home/ryjen/unreal-verify-home.nix;
      };

      nixosModules.motd = ./modules/nixos/motd.nix;
      nixosModules.unreal-storage = ./modules/nixos/unreal-storage.nix;

      # Public NixOS/Home Manager integration surface. Consumers select a
      # profile; only this repository knows the internal profile filenames.
      nixosModules.dubnium-home-manager =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          selectedSystem = pkgs.stdenv.hostPlatform.system;
          selectedUsername = config.dotfiles.homeManager.username;
          selectedProfile = config.dotfiles.homeManager.profile;
          profileEntries = {
            dubnium = ./home/ryjen/dubnium-home.nix;
            technetium = ./home/ryjen/technetium-home.nix;
            nixos = ./home/ryjen/home.nix;
            headless = ./home/ryjen/headless-home.nix;
            wsl = ./home/ryjen/wsl-home.nix;
            verify = ./home/ryjen/verify-home.nix;
          };
        in
        {
          imports = [ home-manager.nixosModules.home-manager ];

          options.dotfiles.homeManager = {
            enable = lib.mkEnableOption "dotfiles-owned Home Manager user integration";
            username = lib.mkOption {
              type = lib.types.strMatching "^[a-z_][a-z0-9_-]*$";
              default = config.dubnium.user.name or username;
              description = "Local user receiving the dotfiles Home Manager profile.";
            };
            profile = lib.mkOption {
              type = lib.types.enum (builtins.attrNames profileEntries);
              default = config.dubnium.home.profile or "dubnium";
              description = "Public dotfiles profile name; internal paths are not consumer API.";
            };
            packageOverrides = {
              gitAutocommit = lib.mkOption {
                type = lib.types.nullOr lib.types.package;
                default = null;
                description = "Optional consumer-pinned git-autocommit package for parity with host tools.";
              };
              hermesAgent = lib.mkOption {
                type = lib.types.nullOr lib.types.package;
                default = null;
                description = "Optional consumer-pinned Hermes package for parity with the Dubnium AI service.";
              };
            };
          };

          config.home-manager = lib.mkIf config.dotfiles.homeManager.enable {
            useGlobalPkgs = true;
            useUserPackages = true;
            extraSpecialArgs = {
              inherit
                self
                antigravity-nix
                repora
                tidyfs
                ;
              username = selectedUsername;
              git-autocommit =
                if config.dotfiles.homeManager.packageOverrides.gitAutocommit == null then
                  git-autocommit
                else
                  {
                    packages.${selectedSystem}.default = config.dotfiles.homeManager.packageOverrides.gitAutocommit;
                  };
              hermes-agent =
                if config.dotfiles.homeManager.packageOverrides.hermesAgent == null then
                  hermes-agent
                else
                  {
                    packages.${selectedSystem}.default = config.dotfiles.homeManager.packageOverrides.hermesAgent;
                  };
            };
            users.${selectedUsername} = {
              imports = [
                profileEntries.${selectedProfile}
                sops-nix.homeManagerModules.sops
              ];
            };
          };
        };
    };
}
