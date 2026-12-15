{
  description = "EpochShell: a Quickshell-based shell with a nix flake + HM module";

  inputs = {
    nixpkgs.url = "nixpkgs/nixos-unstable";

    quickshell = {
      url = "github:quickshell-mirror/quickshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    epochoxide = {
      url = "github:bjsemrad/epochoxide";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    epochctl = {
      url = "github:bjsemrad/epochctl";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      quickshell,
      home-manager,
      epochoxide,
      epochctl,
      ...
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f {
            inherit system;
            pkgs = import nixpkgs { inherit system; };
          }
        );
    in
    {
      # -----------------------
      # Packages
      # -----------------------
      packages = forAllSystems (
        { system, pkgs }:
        let
          qs = quickshell.packages.${system}.default;

          # Same Qt environment the home-manager runner sets, for the same reason: these are read
          # at QGuiApplication construction, so they cannot be set from inside the shell.
          epochshell = pkgs.writeShellScriptBin "epochshell" ''
            export QT_SCALE_FACTOR_ROUNDING_POLICY=PassThrough
            export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
            exec ${qs}/bin/quickshell "$@"
          '';
        in
        {
          quickshell = qs;
          epochshell = epochshell;
          epochoxide = epochoxide.packages.${system}.default;
          epochctl = epochctl.packages.${system}.default;
          default = epochshell;
        }
      );

      # -----------------------
      # Apps: things to run straight from the flake, without installing anything
      # -----------------------
      apps = forAllSystems (
        { system, pkgs }:
        let
          ctl = "${epochctl.packages.${system}.default}/bin/epochctl";
          qs = quickshell.packages.${system}.default;

          # Quickshell against this repo's config rather than whatever is installed. The point of
          # this one is trying EpochShell without touching a running session, so it says what it
          # is about to do about the shell that is probably already running.
          preview = pkgs.writeShellScript "epochshell-preview" ''
            set -eu
            config=''${1:-${self}/quickshell}
            echo "EpochShell preview: $config"
            if ${pkgs.systemd}/bin/systemctl --user is-active --quiet epochshell.service 2>/dev/null; then
              echo "note: epochshell.service is running; this preview will draw a second bar."
              echo "      stop it first with: systemctl --user stop epochshell.service"
            fi
            export QT_SCALE_FACTOR_ROUNDING_POLICY=PassThrough
            export QT_WAYLAND_DISABLE_WINDOWDECORATION=1
            exec ${qs}/bin/quickshell -c "$config"
          '';

          # Every file a typo can silently disable. TOML that fails to parse is skipped at load
          # time and the shell falls back to defaults, which looks like the setting not working
          # rather than the file being wrong -- so this says so out loud.
          checkConfig = pkgs.writeShellScript "epochshell-check-config" ''
            set -u
            status=0
            check() {
              if [ ! -e "$1" ]; then
                echo "  --    $1 (not present)"
                return 0
              fi
              if ${pkgs.python3}/bin/python3 -c "import sys,tomllib;tomllib.load(open(sys.argv[1],'rb'))" "$1" 2>/tmp/epochshell-toml-err; then
                echo "  ok    $1"
              else
                echo "  FAIL  $1"
                sed 's/^/        /' /tmp/epochshell-toml-err
                status=1
              fi
            }
            config_home=''${XDG_CONFIG_HOME:-$HOME/.config}
            echo "Shell theme overrides:"
            check "$config_home/epochshell/config.toml"
            echo "EpochOxide:"
            check "$config_home/epochoxide/config.toml"
            echo "Launcher menus:"
            found=0
            for menu in "$config_home"/epochoxide/menus/*.toml; do
              [ -e "$menu" ] || continue
              found=1
              check "$menu"
            done
            [ "$found" = 1 ] || echo "  --    no menus installed"
            data_home=''${XDG_DATA_HOME:-$HOME/.local/share}
            echo "Themes:"
            found=0
            for theme in ${self}/quickshell/theme/themes/*.toml "$data_home"/epochshell/themes/*.toml; do
              [ -e "$theme" ] || continue
              found=1
              check "$theme"
            done
            [ "$found" = 1 ] || echo "  --    no themes found"
            rm -f /tmp/epochshell-toml-err
            exit $status
          '';
        in
        {
          default = {
            type = "app";
            program = "${self.packages.${system}.epochshell}/bin/epochshell";
          };

          # Diagnose a session: the shell, the backend, and the tools they need.
          doctor = {
            type = "app";
            program = "${pkgs.writeShellScript "epochshell-doctor" ''exec ${ctl} doctor "$@"''}";
          };

          # Try this checkout without installing it.
          preview = {
            type = "app";
            program = "${preview}";
          };

          # Parse every config file before a rebuild turns a typo into silent defaults.
          check-config = {
            type = "app";
            program = "${checkConfig}";
          };

          reload = {
            type = "app";
            program = "${pkgs.writeShellScript "epochshell-reload" ''exec ${ctl} reload "$@"''}";
          };
        }
      );

      # -----------------------
      # Home Manager module
      # -----------------------
      homeManagerModules.default =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        let
          cfg = config.programs.epochshell;

          # From your flake packages
          epochPkg = self.packages.${pkgs.stdenv.hostPlatform.system}.epochshell;
          qsPkg = self.packages.${pkgs.stdenv.hostPlatform.system}.quickshell;
          epochoxidePkg = epochoxide.packages.${pkgs.stdenv.hostPlatform.system}.default;
          epochctlPkg = epochctl.packages.${pkgs.stdenv.hostPlatform.system}.default;

          # Tools the launcher's file-preview pane shells out to for formats Qt can't decode
          # natively here (no HEIF plugin in nixpkgs' qtimageformats; qtimageformats itself isn't
          # on quickshell's wrapped plugin path, so even webp/tiff/avif need a fallback).
          defaultRuntimePackages = pkgs: with pkgs; [
            poppler-utils # pdftoppm — PDF preview thumbnails
            imagemagick # convert — general raster preview thumbnails (HEIC/HEIF included)
          ];
          runtimePath = lib.makeBinPath cfg.runtimePackages;

          # HM-generated wrapper that ALWAYS sets -c <user config dir>
          epochRun = pkgs.writeShellScriptBin "epochshell" ''
            set -euo pipefail

            export PATH="${runtimePath}:$PATH"

            # Qt reads these when QGuiApplication is constructed, which is before any QML runs --
            # so they have to be in the environment of the process, not set from inside the shell.
            # A `//@ pragma Env` in shell.qml lands too late to affect scaling.
            #
            # PassThrough stops Qt rounding a fractional output scale up to the next integer. On a
            # display at 1.33 the rounded behaviour is to render the surface at buffer scale 2 and
            # let the compositor downsample, which costs thin borders about half their weight
            # around a rounded corner while leaving straight edges crisp.
            export QT_SCALE_FACTOR_ROUNDING_POLICY=PassThrough
            export QT_WAYLAND_DISABLE_WINDOWDECORATION=1

            CONFIG_HOME="''${XDG_CONFIG_HOME:-''${HOME}/.config}"
            CONFIG_DIR="$CONFIG_HOME/${cfg.configDir}"

            exec ${qsPkg}/bin/quickshell -c "$CONFIG_DIR" "$@"
          '';
        in
        {
          imports = [
            epochoxide.homeManagerModules.default
            epochctl.homeManagerModules.default
          ];

          options.programs.epochshell = {
            enable = lib.mkEnableOption "EpochShell (runs Quickshell)";

            configDir = lib.mkOption {
              type = lib.types.str;
              default = "epochshell";
              description = "Directory under XDG config home containing the EpochShell config.";
            };

            autostart = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Start EpochShell (quickshell) via systemd --user.";
            };

            # Flat on purpose: the shell reads config.toml one `key = value` line at a time and has
            # no notion of tables, so a nested value here would be written and then silently
            # ignored. The type refuses it at evaluation instead.
            settings = lib.mkOption {
              type = lib.types.attrsOf (
                lib.types.oneOf [
                  lib.types.str
                  lib.types.int
                  lib.types.float
                  lib.types.bool
                ]
              );
              default = { };
              example = {
                barStyle = "floating";
                panelOutline = "panel";
                barHeight = 40;
              };
              description = ''
                EpochShell config.toml settings: any style key the shell reads (see
                quickshell/theme/Config.qml), such as `barStyle`, `panelOutline` or `barHeight`.
                These win over the selected theme; settings changed from inside the shell
                (~/.local/state/epochshell/settings.toml) still win over these.
              '';
            };

            runtimePackages = lib.mkOption {
              type = lib.types.listOf lib.types.package;
              default = defaultRuntimePackages pkgs;
              description = "Runtime tools made available to the shell process (e.g. launcher file-preview thumbnailers).";
            };

            nixUpdates = lib.mkOption {
              type = lib.types.submodule {
                options = {
                  enable = lib.mkEnableOption "flake update awareness in the shell";

                  flake = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                    example = "~/nixconfig";
                    description = ''
                      Flake to watch for input updates. Checking never writes to it: the inputs are
                      resolved into a throwaway lock file and compared, so flake.lock is left alone.
                    '';
                  };

                  checkIntervalMinutes = lib.mkOption {
                    type = lib.types.int;
                    default = 60;
                    description = "Minutes between automatic checks. Zero leaves only manual ones.";
                  };

                  updateCommand = lib.mkOption {
                    type = lib.types.str;
                    default = "nix flake update";
                    description = ''
                      Command the update action runs in a terminal, from the flake's directory.
                      It runs through your login shell interactively, so an alias works here.
                    '';
                  };

                  rebuildCommand = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                    example = "sudo nixos-rebuild switch --flake .#%HOST%";
                    description = ''
                      Fallback rebuild command for hosts read out of the flake, with %HOST%
                      replaced by the host name. Empty means those hosts are offered no rebuild
                      action at all, which is the default: guessing a rebuild command means running
                      the wrong one on someone's machine.
                    '';
                  };

                  hosts = lib.mkOption {
                    type = lib.types.listOf (
                      lib.types.submodule {
                        options = {
                          name = lib.mkOption {
                            type = lib.types.str;
                            description = "Host name, as nixosConfigurations calls it.";
                          };
                          rebuild = lib.mkOption {
                            type = lib.types.str;
                            default = "";
                            description = "What rebuilds this host. Empty falls back to rebuildCommand.";
                          };
                        };
                      }
                    );
                    default = [ ];
                    example = [
                      {
                        name = "thor";
                        rebuild = "nixswitch";
                      }
                    ];
                    description = ''
                      Hosts to offer a rebuild for, each with its own command. Per host rather than
                      one template because a rebuild is usually an alias or a script that already
                      knows its target. Empty reads the names from the flake.
                    '';
                  };

                  notify = lib.mkOption {
                    type = lib.types.bool;
                    default = true;
                    description = "Notify when an input gains an update it did not have last check.";
                  };
                };
              };
              default = { };
              description = "Nix flake update awareness, shown in the shell's Nix panel.";
            };

            homeAssistant = lib.mkOption {
              type = lib.types.submodule {
                options = {
                  enable = lib.mkEnableOption "Home Assistant panel";

                  baseUrl = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                    description = "Base URL for Home Assistant, for example http://homeassistant.local:8123.";
                  };

                  tokenFile = lib.mkOption {
                    type = lib.types.nullOr lib.types.str;
                    default = null;
                    description = "Runtime path to a file containing a Home Assistant long-lived access token.";
                  };

                  favorites = lib.mkOption {
                    type = lib.types.listOf lib.types.str;
                    default = [ ];
                    description = "Home Assistant entity IDs to show in the EpochShell panel.";
                  };
                };
              };
              default = { };
              description = "Home Assistant panel configuration.";
            };

            idle = lib.mkOption {
              type = lib.types.submodule {
                options = {
                  enable = lib.mkEnableOption ''
                    idle handling in the shell: lock, screen off and suspend after inactivity, locking
                    for `loginctl lock-session`, and locking before sleep. Replaces hypridle; turn
                    that off when enabling this, or both will act
                  '';

                  lockAfter = lib.mkOption {
                    type = lib.types.ints.unsigned;
                    default = 300;
                    description = "Seconds idle before the screen locks. 0 never locks on idle.";
                  };

                  screenOffAfter = lib.mkOption {
                    type = lib.types.ints.unsigned;
                    default = 0;
                    description = "Seconds idle before the screens are powered off. 0 leaves them on.";
                  };

                  suspendAfter = lib.mkOption {
                    type = lib.types.ints.unsigned;
                    default = 0;
                    description = "Seconds idle before the machine suspends. 0 never suspends on idle.";
                  };

                  idleHintAfter = lib.mkOption {
                    type = lib.types.ints.unsigned;
                    default = 0;
                    example = 1800;
                    description = ''
                      Seconds idle before the shell sets logind's IdleHint on the session, and clears
                      it again on activity. For a sleep decided outside the shell, such as
                      autosuspend's LogindSessionsIdle check or logind's IdleAction; pair it with
                      suspendAfter = 0. Idle inhibitors (Stay Awake included) hold it back. 0 never
                      sets it.
                    '';
                  };

                  lockBeforeSleep = lib.mkOption {
                    type = lib.types.bool;
                    default = true;
                    description = ''
                      Lock whenever the machine is about to sleep, however it was put to sleep (lid,
                      power key, systemctl suspend), and hold the sleep until the lock is confirmed.
                    '';
                  };

                  afterSleepCommand = lib.mkOption {
                    type = lib.types.str;
                    default = "";
                    example = "openrgb -p Blue";
                    description = "Shell command run after waking from sleep.";
                  };
                };
              };
              default = { };
              description = "Idle handling: hypridle's job, done by the shell that owns the lock screen.";
            };

            wallpaper = lib.mkOption {
              type = lib.types.submodule {
                options = {
                  backend = lib.mkOption {
                    type = lib.types.enum [
                      "auto"
                      "shell"
                      "hyprpaper"
                    ];
                    default = "auto";
                    description = ''
                      What draws the wallpaper. "shell" draws it in EpochShell on a background
                      layer surface, which switches instantly under any compositor and needs no
                      hyprpaper at all. "hyprpaper" keeps hyprpaper drawing. "auto" uses hyprpaper
                      when it is running and the shell otherwise. With "shell", disable
                      services.hyprpaper, or both will draw.
                    '';
                  };

                  fitMode = lib.mkOption {
                    type = lib.types.enum [
                      "cover"
                      "contain"
                      "tile"
                      "stretch"
                    ];
                    default = "cover";
                    description = ''
                      How an image is fitted to the screen. All four work when the shell draws;
                      hyprpaper 0.8.4 renders "stretch" as "cover".
                    '';
                  };

                  directories = lib.mkOption {
                    type = lib.types.nullOr (lib.types.listOf lib.types.str);
                    default = null;
                    example = [ "~/Pictures/Wallpapers" ];
                    description = "Where the picker looks for images. null keeps EpochOxide's defaults.";
                  };
                };
              };
              default = { };
              description = "The desktop wallpaper and the picker over it.";
            };

            epochoxide = lib.mkOption {
              type = lib.types.submodule {
                options = {
                  enable = lib.mkOption {
                    type = lib.types.bool;
                    default = true;
                    description = "Install and start the EpochOxide launcher backend (systemd user service).";
                  };

                  enableService = lib.mkOption {
                    type = lib.types.bool;
                    default = true;
                    description = "Create a systemd user service for EpochOxide.";
                  };

                  package = lib.mkOption {
                    type = lib.types.package;
                    default = epochoxidePkg;
                    description = "EpochOxide package to install and run.";
                  };

                  socket = lib.mkOption {
                    type = lib.types.str;
                    default = "%t/epochoxide.sock";
                    description = "EpochOxide socket path for the user service. %t expands to XDG_RUNTIME_DIR.";
                  };

                  runtimePackages = lib.mkOption {
                    type = lib.types.listOf lib.types.package;
                    default = with pkgs; [
                      wl-clipboard
                      xclip
                      xdg-utils
                      wmctrl
                      tesseract
                      libqalculate
                      imagemagick
                      librsvg
                      fd
                      # Capture. grim, slurp and wf-recorder are wlroots screencopy tools rather
                      # than compositor-specific ones, so the same set serves Hyprland, niri, and
                      # sway. libnotify supplies notify-send, which is how a finished capture
                      # reaches this shell's own notification server. tesseract, listed above for
                      # clipboard OCR, also backs the capture panel's OCR row.
                      grim
                      slurp
                      wf-recorder
                      libnotify
                      # Annotating a screenshot before it is copied or saved (capture's annotate).
                      satty
                      # Night mode. hyprsunset under Hyprland, whose own protocol it speaks;
                      # gammastep everywhere else -- niri, sway -- through wlr-gamma-control.
                      hyprsunset
                      gammastep
                    ];
                    description = "Runtime tools made available to EpochOxide providers and capture.";
                  };

                  settings = lib.mkOption {
                    type = (pkgs.formats.toml { }).type;
                    default = { };
                    description = "EpochOxide config.toml settings.";
                  };
                };
              };
              default = { };
              description = "EpochOxide launcher backend shipped with EpochShell.";
            };

            epochctl = lib.mkOption {
              type = lib.types.submodule {
                options = {
                  enable = lib.mkOption {
                    type = lib.types.bool;
                    default = true;
                    description = "Install epochctl, the control CLI for this shell.";
                  };

                  package = lib.mkOption {
                    type = lib.types.package;
                    default = epochctlPkg;
                    description = "epochctl package to install.";
                  };
                };
              };
              default = { };
              description = ''
                epochctl, the command keybindings and scripts should call instead of raw
                `qs ipc`. It is pointed at this module's own config directory and EpochOxide
                socket, so the two cannot drift apart.
              '';
            };
          };

          config = lib.mkIf cfg.enable {
            # Two wallpapers drawn at once is never what anyone meant, and nothing on screen says
            # which one is on top.
            warnings =
              lib.optional (
                cfg.wallpaper.backend == "shell" && (config.services.hyprpaper.enable or false)
              ) "programs.epochshell.wallpaper.backend is \"shell\" but services.hyprpaper is enabled; both will draw a wallpaper."
              ++ lib.optional (cfg.idle.enable && (config.services.hypridle.enable or false))
                "programs.epochshell.idle is enabled but so is services.hypridle; both will lock, blank and suspend.";

            # Read by modules/idle/Idle.qml, which watches it, so a rebuild applies without restarting
            # the shell. Outside the shell's config directory, which is a read-only store path here.
            # Absent when disabled, which is what keeps the shell's idle handling off.
            xdg.configFile."epochshell-idle.json" = lib.mkIf cfg.idle.enable {
              text = builtins.toJSON {
                inherit (cfg.idle)
                  lockAfter
                  screenOffAfter
                  suspendAfter
                  idleHintAfter
                  lockBeforeSleep
                  afterSleepCommand
                  ;
              };
            };

            # Install quickshell runtime and your flake package (optional but nice to have)
            home.packages = [
              qsPkg
              epochRun
              # notify-send. EpochShell is the notification *server*; this is the client that
              # talks to it, and it is what EpochOxide's capture and any user keybinding or
              # script reach for. Installing it in the profile rather than only on the daemon's
              # PATH means `notify-send` works from a terminal too.
              pkgs.libnotify
            ];

            # Install repo config into ~/.config/${cfg.configDir}, with `settings` as its
            # config.toml. A copy rather than a link only when there are settings to add: the
            # directory is read-only either way, so config.toml has to be in it from the start.
            xdg.configFile."${cfg.configDir}".source =
              if cfg.settings == { } then
                "${self}/quickshell"
              else
                pkgs.runCommand "epochshell-config" { } ''
                  cp -r ${self}/quickshell $out
                  chmod u+w $out
                  cp ${(pkgs.formats.toml { }).generate "epochshell-config.toml" cfg.settings} $out/config.toml
                '';

            # Disabled: take back the file an earlier enabled generation wrote, or the shell keeps
            # finding a token and the panel stays. Only a file this module wrote, recognised by its
            # `managedBy`; a hand-written one is left alone.
            home.activation.epochshellHomeAssistantConfigRemove = lib.mkIf (!cfg.homeAssistant.enable) (
              lib.hm.dag.entryAfter [ "writeBoundary" ] ''
                config_file="''${XDG_CONFIG_HOME:-''${HOME}/.config}/epochshell-hass.json"
                if [ -f "$config_file" ] && ${pkgs.gnugrep}/bin/grep -q '"managedBy": "programs.epochshell.homeAssistant"' "$config_file"; then
                  run rm -f "$config_file"
                fi
              ''
            );

            home.activation.epochshellHomeAssistantConfig = lib.mkIf cfg.homeAssistant.enable (
              lib.hm.dag.entryAfter [ "writeBoundary" ] ''
                config_home="''${XDG_CONFIG_HOME:-''${HOME}/.config}"
                config_file="$config_home/epochshell-hass.json"
                token_file=${lib.escapeShellArg (if cfg.homeAssistant.tokenFile == null then "" else cfg.homeAssistant.tokenFile)}
                base_url=${lib.escapeShellArg cfg.homeAssistant.baseUrl}

                if [ -z "$token_file" ]; then
                  echo "epochshell: programs.epochshell.homeAssistant.tokenFile is required when enabled" >&2
                  exit 1
                fi

                if [ -z "$base_url" ]; then
                  echo "epochshell: programs.epochshell.homeAssistant.baseUrl is required when enabled" >&2
                  exit 1
                fi

                if [ ! -r "$token_file" ]; then
                  echo "epochshell: Home Assistant token file is not readable: $token_file" >&2
                  exit 1
                fi

                mkdir -p "$config_home"
                export EPOCHSHELL_HASS_BASE_URL="$base_url"
                export EPOCHSHELL_HASS_FAVORITES=${lib.escapeShellArg (builtins.toJSON cfg.homeAssistant.favorites)}
                export EPOCHSHELL_HASS_TOKEN="$(tr -d '\n' < "$token_file")"

                ${pkgs.python3}/bin/python3 -c '
import json
import os
import sys

path = sys.argv[1]
data = {
    "managedBy": "programs.epochshell.homeAssistant",
    "baseUrl": os.environ.get("EPOCHSHELL_HASS_BASE_URL", ""),
    "token": os.environ.get("EPOCHSHELL_HASS_TOKEN", ""),
    "favorites": json.loads(os.environ.get("EPOCHSHELL_HASS_FAVORITES", "[]")),
}
tmp = path + ".tmp"
with open(tmp, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
os.chmod(tmp, 0o600)
os.replace(tmp, path)
' "$config_file"
              ''
            );

            # epochctl control CLI. Both paths are derived from this module rather than left to
            # epochctl's own defaults: configDir follows cfg.configDir, and the socket is the one
            # EpochOxide was told to use, with systemd's %t specifier resolved because a session
            # environment variable is not a unit file.
            programs.epochctl.enable = lib.mkDefault cfg.epochctl.enable;
            programs.epochctl.package = lib.mkDefault cfg.epochctl.package;
            programs.epochctl.configDir = lib.mkDefault "${config.xdg.configHome}/${cfg.configDir}";
            programs.epochctl.socket = lib.mkDefault (
              lib.replaceStrings [ "%t" ] [ "$XDG_RUNTIME_DIR" ] cfg.epochoxide.socket
            );

            # EpochOxide backend (launcher data providers) + its systemd user service
            programs.epochoxide.enable = lib.mkDefault cfg.epochoxide.enable;
            programs.epochoxide.enableService = lib.mkDefault cfg.epochoxide.enableService;
            programs.epochoxide.package = lib.mkDefault cfg.epochoxide.package;
            programs.epochoxide.socket = lib.mkDefault cfg.epochoxide.socket;
            programs.epochoxide.runtimePackages = lib.mkDefault cfg.epochoxide.runtimePackages;
            # Nix awareness is EpochOxide's job -- it owns the timer, the cache and the commands --
            # so these options are folded into its settings rather than being a second config file.
            # Anything set directly in epochoxide.settings still wins.
            programs.epochoxide.settings =
              let
                nixSettings = lib.optionalAttrs cfg.nixUpdates.enable {
                  nix_flake = cfg.nixUpdates.flake;
                  nix_check_interval_minutes = cfg.nixUpdates.checkIntervalMinutes;
                  nix_update_command = cfg.nixUpdates.updateCommand;
                  nix_rebuild_command = cfg.nixUpdates.rebuildCommand;
                  nix_hosts = cfg.nixUpdates.hosts;
                  nix_notify = cfg.nixUpdates.notify;
                };
                # The wallpaper is EpochOxide's state too. Only what differs from its defaults is
                # written, so a config that never mentions the wallpaper stays empty.
                wallpaperSettings =
                  lib.optionalAttrs (cfg.wallpaper.backend != "auto") {
                    wallpaper_backend = cfg.wallpaper.backend;
                  }
                  // lib.optionalAttrs (cfg.wallpaper.fitMode != "cover") {
                    wallpaper_fit_mode = cfg.wallpaper.fitMode;
                  }
                  // lib.optionalAttrs (cfg.wallpaper.directories != null) {
                    wallpaper_dirs = cfg.wallpaper.directories;
                  };
                merged = nixSettings // wallpaperSettings // cfg.epochoxide.settings;
              in
              lib.mkIf (merged != { }) merged;
            systemd.user.services.epochoxide.Unit = lib.mkIf cfg.epochoxide.enableService {
              X-Restart-Triggers = [ cfg.epochoxide.package ];
            };

            # Autostart uses the HM wrapper so -c is guaranteed
            systemd.user.services.epochshell = lib.mkIf cfg.autostart {
              Unit = {
                Description = "EpochShell (Quickshell)";
                After = [ "graphical-session.target" ];
                X-Restart-Triggers = [ "${self}/quickshell" ];
              };
              Service = {
                ExecStart = "${epochRun}/bin/epochshell";
                Restart = "always"; # "on-failure";
              };
              Install = {
                WantedBy = [ "graphical-session.target" ];
              };
            };
          };
        };

      # Dev shell: the whole stack, since the QML is only half of it. The bar talks to
      # EpochOxide over its socket and epochctl drives the running shell over IPC, so a shell
      # with Quickshell alone can draw this config but not exercise it.
      devShells = forAllSystems (
        { pkgs, system }:
        let
          # Every import in this config, from QtQuick down to Quickshell's own modules, lives
          # under some store path's lib/qt-6/qml. A tool that cannot see these reports the whole
          # file as unresolvable imports, which reads as "the linter is broken" rather than
          # "the linter can't see Qt".
          qmlImportDirs = map (p: "${p}/lib/qt-6/qml") [
            pkgs.qt6.qtbase
            pkgs.qt6.qtdeclarative
            pkgs.qt6.qt5compat
            self.packages.${system}.quickshell
          ];
          qmlImportPath = pkgs.lib.concatStringsSep ":" qmlImportDirs;

          # qmllint takes its import paths as -I arguments and ignores QML_IMPORT_PATH, and it
          # needs one more path than the environment can express: `import qs.services` resolves
          # against a directory literally named `qs`, which is the module name Quickshell gives
          # the config root at runtime. A symlink in a temp dir supplies that without renaming
          # the checkout's quickshell/ directory to suit a linter.
          qsLint = pkgs.writeShellScriptBin "qs-lint" ''
            set -euo pipefail
            # The checkout, deliberately, not $EPOCHSHELL_CONFIG_DIR: that one points at the
            # installed config, which is the copy a dev shell is least interested in.
            root=$PWD/quickshell
            if [ ! -d "$root" ]; then
              echo "qs-lint: no quickshell/ directory here; run this from the repo root" >&2
              exit 1
            fi
            shim=$(mktemp -d)
            trap 'rm -rf "$shim"' EXIT
            # Real directories holding symlinks to the real files, so the generated qmldir
            # files below land in the shim and never in the checkout.
            cp -rs "$root" "$shim/qs"

            # Quickshell registers the types in a config directory itself; qmllint only knows
            # the qmldir convention, and without one it treats every `qs.theme`/`qs.commonwidgets`
            # import as unresolvable, which turns each T.Config or widget reference into a
            # spurious "unqualified access". Generating the missing ones is the difference
            # between ~1900 warnings and the handful that mean something.
            find "$shim/qs" -type d -print0 | while IFS= read -r -d "" dir; do
              if [ -e "$dir/qmldir" ]; then
                continue
              fi
              for file in "$dir"/*.qml; do
                [ -e "$file" ] || continue
                base=$(basename "$file" .qml)
                # A type is a file whose name starts uppercase; anything else is not importable.
                case "$base" in
                  [A-Z]*) ;;
                  *) continue ;;
                esac
                if grep -q "^pragma Singleton" "$file"; then
                  echo "singleton $base 1.0 $(basename "$file")"
                else
                  echo "$base 1.0 $(basename "$file")"
                fi
              done > "$dir/qmldir"
            done

            args=()
            for dir in ${pkgs.lib.escapeShellArgs qmlImportDirs} "$shim"; do
              args+=(-I "$dir")
            done
            if [ "$#" -eq 0 ]; then
              while IFS= read -r file; do
                args+=("$file")
              done < <(find -L "$root" -name '*.qml' | sort)
            else
              args+=("$@")
            fi
            exec ${pkgs.qt6.qtdeclarative}/bin/qmllint "''${args[@]}"
          '';
        in
        {
          default = pkgs.mkShell {
            # qmlls and Quickshell itself read this; qmllint does not, which is why qs-lint
            # passes the same directories as -I arguments.
            QML_IMPORT_PATH = qmlImportPath;

            packages = [
              self.packages.${system}.epochshell
              self.packages.${system}.quickshell
              epochoxide.packages.${system}.default
              epochctl.packages.${system}.default
              # qmllint, qmlformat and qmlls: the only static checking QML gets, and the
              # language server an editor needs to say anything useful about it.
              pkgs.qt6.qtdeclarative
              qsLint
              pkgs.git
            ];

            shellHook = ''
              echo "EpochShell dev shell."
              echo "  nix run .#preview            run this checkout (a second bar; stop"
              echo "                               epochshell.service first)"
              echo "    EPOCHSHELL_BAR_STYLE=full        ...with the classic full-width bar instead"
              echo "  qs-lint                      qmllint the config, imports resolved"
              echo "  epochctl doctor              check the running session"
            '';
          };
        }
      );
    };
}
