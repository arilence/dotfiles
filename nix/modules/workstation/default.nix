{
  config,
  pkgs,
  inputs,
  lib,
  ...
}:

let
  # Only used for home-manager. The global nixos `config` gets shadowed by home-manager's `config`.
  # This is available to access the global value while nested inside of home-manager.
  nixosConfig = config;

  # Interactive staging with Delta requires Lazygit >= 0.66.0 and Delta >= 0.20.0.
  delta = pkgs.nixosUnstable.delta;

  prismLauncherWithExtraJdks =
    extraJdks:
    pkgs.prismlauncher.overrideAttrs (oldAttrs: {
      # Preserve Prism Launcher's default JDKs and add the requested ones to its search path.
      qtWrapperArgs =
        oldAttrs.qtWrapperArgs
        ++ lib.optionals (extraJdks != [ ]) [
          "--prefix PRISMLAUNCHER_JAVA_PATHS : ${lib.makeSearchPath "bin/java" extraJdks}"
        ];
    });
in
{
  imports = [
    ../storage/encrypted-btrfs.nix
    ./account-avatar.nix

    # ./gnome.nix
    ./niri.nix
    ./noctalia-greeter.nix
    ./noctalia.nix
    ./keybindings.nix
    ./printing.nix

    ./apps/ai.nix
    ./apps/appimage.nix
    ./apps/direnv.nix
    ./apps/docker.nix
    ./apps/easyeffects.nix
    ./apps/gnome-text-editor.nix
    ./apps/handy.nix
    ./apps/kitty.nix
    ./apps/kopia.nix
    ./apps/loupe.nix
    ./apps/ludusavi.nix
    ./apps/mission-center.nix
    ./apps/nautilus.nix
    ./apps/neovim
    ./apps/onepassword.nix
    ./apps/pia.nix
    ./apps/vicinae.nix
    # ./apps/wsf.nix # Re-enable this once it has support for Niri
    ./apps/zen-browser.nix
    ./apps/zmx.nix
    ./scripts.nix
  ];

  # The token is decrypted at activation, keeping it out of the Nix store.
  nix.extraOptions = ''
    !include ${config.sops.templates.github-access-tokens.path}
  '';

  nix.settings = {
    nix-path = "nixpkgs=flake:nixpkgs";

    # Let's us rebuild remotely using additional users
    # Potentially dangerous
    trusted-users = [
      "root"
      "anthony"
    ];

    experimental-features = [
      "nix-command"
      "flakes"
    ];

    # Larger buffer just makes download large packages easier
    # And removes the warning "download buffer is full; consider increasing the 'download-buffer-size' setting"
    download-buffer-size = 536870912; # 512 MiB

    # Prefer cache.nixos.org (priority 40) when both caches have the same store path.
    extra-substituters = [
      "https://cache.numtide.com?priority=50"
      "https://nix-community.cachix.org?priority=50"
      "https://noctalia.cachix.org?priority=50"
      "https://vicinae.cachix.org?priority=50"
    ];
    extra-trusted-public-keys = [
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
      "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="
    ];
  };

  boot = {
    consoleLogLevel = 3;
    tmp.cleanOnBoot = true;

    initrd = {
      systemd.enable = true;
      verbose = false;

      # Better SSD performance. The name must match the shared single-disk
      # layout used by each workstation host.
      luks.devices."crypted".bypassWorkqueues = true;
    };

    kernelParams = [
      "quiet"
      "splash"
      # Reduces text spam during boot. Remove this if need to debug boot issues.
      "loglevel=3"
      # As per: https://discourse.nixos.org/t/how-to-configure-a-graphical-boot-screen-with-luks-unlock/63357/5
      # Possibly fixes BIOS crash
      "intremap=on"
      # Misc
      "boot.shell_on_fail"
      "udev.log_priority=3"
      "rd.systemd.show_status=auto"
      # Keep swapped pages compressed in RAM where possible to reduce disk I/O.
      "zswap.enabled=1"
      "zswap.compressor=zstd"
      "zswap.max_pool_percent=20" # maximum percentage of RAM that zswap is allowed to use
      # Do not proactively evict cold zswap pages to the disk-backed swapfile.
      "zswap.shrinker_enabled=0"
    ];

    kernel.sysctl = {
      # Prefer reclaiming filesystem cache before swapping anonymous memory.
      "vm.swappiness" = 10;
    };

    loader = {
      timeout = 2;
      systemd-boot = {
        enable = true;
        configurationLimit = 5;
      };
      efi.canTouchEfiVariables = true;
    };

    # LUKS password graphical interface
    plymouth = {
      enable = true;
    };
  };

  # Periodically optimises the nix store (cleans up disk usage)
  nix.optimise.automatic = true;
  #nix.optimise.dates = [ "03:45" ];

  # Use the locked flake inputs instead of managing legacy channels.
  nix.channel.enable = false;
  nix.registry.nixpkgs.flake = inputs.nixpkgs;

  # Keep builds at idle CPU and I/O priority so interactive work stays responsive.
  nix.daemonCPUSchedPolicy = "idle";
  nix.daemonIOSchedClass = "idle";

  # Allows this machine (x86-64) to build aarch64 packages
  # I primarily have this set so I can build NixOS for my Raspberry Pi
  boot.binfmt.emulatedSystems = [
    "aarch64-linux"
  ];
  nix.settings.extra-platforms = config.boot.binfmt.emulatedSystems;

  # Sops for secrets
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  sops.age.generateKey = false;
  sops.secrets.user-password.neededForUsers = true;
  sops.secrets.ssh-config = {
    sopsFile = ../../secrets/ssh-config.sops.yaml;
    owner = "anthony";
    mode = "0600";
  };
  sops.secrets.git-options = {
    sopsFile = ../../secrets/git-options.sops.yaml;
    mode = "0444";
  };
  sops.secrets.syncthing-gui-password = {
    mode = "0444";
  };
  sops.secrets.syncthing-key = {
    mode = "0444";
  };
  sops.secrets.syncthing-cert = {
    mode = "0444";
  };
  sops.secrets.syncthing-untrusted-device-password = {
    mode = "0444";
  };
  sops.secrets.github-token = {
    sopsFile = ../../secrets/github.sops.yaml;
  };
  sops.templates.github-access-tokens = {
    content = ''
      access-tokens = github.com=${config.sops.placeholder.github-token}
    '';
    owner = "anthony";
    mode = "0400";
    restartUnits = [ "nix-daemon.service" ];
  };

  networking = {
    networkmanager.enable = true;
    # NetworkManager owns DHCP across all interfaces, including those detected by Facter.
    dhcpcd.enable = false;
  };

  # Set your time zone.
  time.timeZone = "America/Vancouver";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_CA.UTF-8";

  # Configure keymap in X11
  services.xserver.xkb = {
    layout = "us";
    variant = "";
    options = "ctrl:nocaps";
  };

  # Explicitly enable this for environments that don't enable it by default
  security.polkit.enable = true;

  # Provide a Secret Service backend for desktop applications under Niri.
  services.gnome.gnome-keyring.enable = true;

  # Support file browsing, removable media, and network locations.
  services.gvfs.enable = true;

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  users.users.anthony = {
    isNormalUser = true;
    description = "Anthony Smith";
    # Preserve zmx sessions across desktop logouts.
    linger = true;
    hashedPasswordFile = config.sops.secrets.user-password.path;
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
    openssh.authorizedKeys.keys = [
      # personal key
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICji8slXLeYN6Zody5rqrVilgmt8RiGfVkr777WYNm1A"
    ];
    shell = pkgs.zsh;
  };

  # Remote builds log in as nix-ssh, and sshd reads authorized keys as that user.
  # Keep /etc/ssh traversable so nix-ssh can read its authorized-key file.
  systemd.tmpfiles.rules = [ "d /etc/ssh 0755 root root -" ];

  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      challengeResponseAuthentication = false;
    };
    extraConfig = ''
      AllowTcpForwarding yes
      X11Forwarding no
      AllowAgentForwarding no
      AllowStreamLocalForwarding no
      AuthenticationMethods publickey
    '';
  };

  # Open ports in the firewall.
  networking.firewall = {
    enable = true;
    allowedTCPPorts = [
      22 # SSH
      53317 # LocalSend
      57621 # Spotify
    ];
    allowedUDPPorts = [
      53317 # LocalSend
      5353 # Spotify
    ];
  };

  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/" ];
  };

  services.fstrim = {
    enable = true;
    interval = "weekly";
  };

  services.smartd = {
    enable = true;
    autodetect = true;
    notifications = {
      systembus-notify.enable = true;
      wall.enable = true;
    };
  };

  services.flatpak.enable = true;

  services.syncthing = {
    enable = true;
    dataDir = "/home/anthony";
    configDir = "/home/anthony/.local/state/syncthing";
    user = "anthony";
    guiPasswordFile = config.sops.secrets.syncthing-gui-password.path;
    key = config.sops.secrets.syncthing-key.path;
    cert = config.sops.secrets.syncthing-cert.path;
    openDefaultPorts = true;
    overrideFolders = true;
    overrideDevices = true;
    settings = {
      gui = {
        user = "anthony";
        useTLS = true;
      };
      devices = {
        "anthony-desktop" = {
          id = "U42NJPT-BY5JH45-FVJCMC4-CMBKFT6-JEDZFRS-EEGHK5P-JL4L2JU-WGLDPAF";
        };
        "anthony-macbook" = {
          id = "PALIULZ-KG5PMCV-2JBB7EY-AONGCPR-7ECDILT-KFDSWSQ-JOMKDQT-4UKERA4";
        };
        "anthony-phone" = {
          id = "7OR6DQX-QLG6LKG-MGWC3CF-6HOC2RC-CN42TRC-QWW2OVM-ML7CSTN-I2F6DA5";
        };
        "apps-ovh" = {
          id = "GRZAOW2-SUEULUK-CE7IZ6S-Z7KVQG5-JU2ITIF-YP2ICKR-M46DM5F-7FVACAY";
        };
      };
      folders = {
        "Digital Garden" = {
          id = "xxs3w-cfqrj";
          path = "/home/anthony/Digital Garden";
          devices = [
            "anthony-desktop"
            "anthony-macbook"
            "anthony-phone"
            # apps-ovh should only have an encrypted copy of this data
            {
              name = "apps-ovh";
              encryptionPasswordFile = config.sops.secrets.syncthing-untrusted-device-password.path;
            }
          ];
        };
      };
    };
  };

  fonts.packages = with pkgs; [
    nerd-fonts.geist-mono
    nerd-fonts.monaspace
  ];

  ## Start Programs Section ##

  # Allow unfree packages
  # If you change this, you'll probably want to also change `xdg.configFile."nixpkgs/config.nix"`
  # found inside the home-manager section.
  nixpkgs.config.allowUnfree = true;

  environment.systemPackages = with pkgs; [
    # CLI Tools
    nixfmt
    inotify-tools
    eza
    fd
    starship
    wl-clipboard
    glib # Provides gio for Electron's system trash support.
    fzf
    ripgrep
    dig # nslookup successor
    devcontainer
    age
    yq-go
    unzip

    # Gui Apps
    kopia-ui # requires ludusavi
    awscli2 # for managing s3 server
    versitygw # also for s3 server
    nwg-displays # dynamic monitor management
    cryptomator
    spotify
    feishin
    vlc
    lazygit
    meld
    tableplus
    google-chrome
    localsend # android airdrop
    bruno # rest api client
    itch # itch.io desktop client
    # pureref # reference image organizer (broken on nixos 26.05)
    (obsidian.override {
      # Fixes rendering/performance issues by forcing Wayland
      commandLineArgs = lib.concatStringsSep " " [
        "--ozone-platform=wayland"
        "--enable-wayland-ime=true"
        "--wayland-text-input-version=3"
        "--enable-features=WaylandWindowDecorations"
        "--enable-gpu-rasterization"
        "--ignore-gpu-blocklist"
      ];
    })
    # Return to stable once its bundled ICU tzdata is 2026b or newer for Vancouver's permanent UTC−7.
    (
      let
        discord = nixosUnstable.discord-ptb.override {
          # Fixes rendering/performance issues by forcing Wayland
          commandLineArgs = lib.concatStringsSep " " [
            "--ozone-platform=wayland"
            "--enable-wayland-ime=true"
            "--enable-features=WaylandWindowDecorations"
            "--enable-gpu-rasterization"
            "--enable-zero-copy"
            "--ignore-gpu-blocklist"
          ];
        };
      in
      discord.override {
        # Remove once Nixpkgs fixes https://github.com/NixOS/nixpkgs/issues/587050.
        unwrappedDiscord = discord.unwrappedDiscord.overrideAttrs (oldAttrs: {
          postInstall = (oldAttrs.postInstall or "") + ''
            substituteInPlace "$out/opt/DiscordPTB/resources/build_info.json" \
              --replace-fail '"releaseChannel":' \
              "\"disableUpdater\": true, \"localModulesRoot\": \"$out/opt/DiscordPTB/modules\", \"releaseChannel\":"
          '';
        });
      }
    )
    (prismLauncherWithExtraJdks [
      # Add JDK packages not already included by Prism Launcher here.
      # pkgs.jdk11
    ])
  ];

  # This also needs to be set as the user's default shell in the user section
  programs.zsh.enable = true;

  programs.firefox.enable = true;

  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "anthony" ];
  };

  # For Cryptomator
  programs.fuse = {
    enable = true;
    userAllowOther = true;
  };

  ## End Programs Section ##

  ## Start Home Manager ##
  # This should eventually be moved to a separate file
  # A nice tool to search all options: https://home-manager-options.extranix.com/

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    users.anthony =
      {
        pkgs,
        lib,
        ...
      }:
      {
        # This should probably be set to the same version as the NixOS release
        home.stateVersion = "25.11";

        # Commands such as `nix-shell -p` don't follow the system configuration.
        # If you change this, you'll probably want to also change `nixpkgs.config.allowUnfree` for
        # system-wide configuration.
        xdg.configFile."nixpkgs/config.nix".text = ''
          { allowUnfree = true; }
        '';

        # Trust GitHub's published SSH host keys without requiring an interactive first-connection
        # prompt (for example, while Neovim installs plugins).
        home.file.".ssh/known_hosts.d/github".text = ''
          github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl
          github.com ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBEmKSENjQEezOmxkZMy7opKgwFB9nkt5YRrYMjNuG5N87uRgg6CLrbo5wAdT/y6v0mKV0U2w0WZ2YB/++Tpockg=
          github.com ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABgQCj7ndNxQowgcQnjshcLrqPEiiphnt+VTTvDP6mHBL9j1aNUkY4Ue1gvwnGLVlOhGeYrnZaMgRK6+PKCUXaDbC7qtbW8gIkhL7aGCsOr/C56SJMy/BCZfxd1nWzAOxSDPgVsmerOBYfNqltV9/hWCqBywINIR+5dIg6JTJ72pcEpEjcYgXkE2YEFXV1JHnsKgbLWNlhScqb2UmyRkQyytRLtL+38TGxkxCflmO+5Z8CSSNY7GidjMIZ7Q4zMjA2n1nGrlTDkzwDCsw+wqFPGQA179cnfGWOWRVruj16z6XyvxvjJwbz0wQZ75XK5tKSb7FNyeIEs4TT4jk+S4dhPeAUC5y+bDYirYgM4GC7uEnztnZyaVWQ7B381AK4Qdrwt51ZqExKbQpTUNn+EjqoTwvqNj4kqx5QUCI0ThS/YkOxJCXmPUWZbhjpCg56i+2aB6CmK2JGhn57K5mj0MNdBXA4/WnwH6XoPWJzK5Nyu2zB3nAZp+S5hpQs+p1vN1/wsjk=
        '';

        systemd.user.tmpfiles.rules = [
          "d %h/code 0755 - - -"
          "d %h/code/forks 0755 - - -"
          "d %h/code/learning 0755 - - -"
          "d %h/code/personal 0755 - - -"
          "d %h/code/upstream 0755 - - -"
        ];

        # Creates home directories like Desktop, Document, Downloads, Pictures, etc.
        xdg.userDirs = {
          enable = true;
          createDirectories = true;
          setSessionVariables = false;
        };

        editorconfig = {
          enable = true;
          settings = {
            "*" = {
              charset = "utf-8";
              end_of_line = "lf";
              indent_size = 2;
              indent_style = "space";
              insert_final_newline = true;
              trim_trailing_whitespace = true;
            };

            "Makefile" = {
              indent_style = "tab";
            };

            "*.rs" = {
              charset = "utf-8";
              end_of_line = "lf";
              indent_size = 4;
              indent_style = "space";
              insert_final_newline = true;
              max_line_length = 100;
              trim_trailing_whitespace = true;
            };

            "*.{ex,exs,heex,eex,leex}" = {
              indent_size = 2;
              indent_style = "space";
            };

            "*.yml" = {
              indent_size = 2;
              indent_style = "space";
            };

            "*.{md,markdown,txt}" = {
              indent_style = "space";
              trim_trailing_whitespace = false;
            };
          };
        };

        programs.ssh = {
          enable = true;
          # Lets us use 1Password with SSH
          extraConfig = ''
            Host *
              IdentityAgent ~/.1password/agent.sock
          '';
          includes = [
            nixosConfig.sops.secrets.ssh-config.path
            # 1Password automatically manages host *.pub files to avoid the [Six-Key
            # Limit](https://www.1password.dev/ssh/agent/advanced#ssh-server-six-key-limit)
            "~/.ssh/1Password/config"
          ];
          # default values is being deprecated
          enableDefaultConfig = false;
          # this is the current value of what enableDefaultConfig does
          settings."*" = {
            forwardAgent = false;
            addKeysToAgent = "no";
            compression = false;
            serverAliveInterval = 0;
            serverAliveCountMax = 3;
            hashKnownHosts = false;
            UserKnownHostsFile = [
              "~/.ssh/known_hosts"
              "~/.ssh/known_hosts.d/github"
            ];
            controlMaster = "no";
            controlPath = "~/.ssh/master-%r@%n:%p";
            controlPersist = "no";
          };
        };

        programs.zoxide = {
          enable = true;
          enableZshIntegration = true;
          options = [ "--cmd j" ];
        };

        programs.starship = {
          enable = true;
          enableZshIntegration = true;
          settings = {
            add_newline = false;
            # Strip away a lot of the default information that gets shown
            format = lib.concatStrings [
              "$username$hostname$directory$git_branch$git_commit$git_state$git_status$nix_shell$jobs"
              "$custom$cmd_duration"
              "$line_break$character"
            ];
            git_branch.format = "[$symbol$branch(:$remote_branch)]($style) ";
            custom.zmx = {
              command = "zmx-session display";
              when = ''test -n "$ZMX_SESSION"'';
              format = "[zmx:$output]($style) ";
              style = "bold yellow";
            };
          };
        };

        programs.atuin = {
          enable = true;
          enableZshIntegration = true;
          flags = [ "--disable-up-arrow" ];
          settings = {
            auto_sync = true;
            enter_accept = true;
            sync_frequency = "1h";
            sync_address = "https://atuin.home.arilence.com";
            sync.records = true;
          };
        };
        xdg.configFile."atuin/config.toml".force = lib.mkForce true;

        programs.lazygit = {
          enable = true;
          enableZshIntegration = true;
          settings = {
            promptToReturnFromSubprocess = false;
            git.diffRenderers = [
              {
                command = ''${delta}/bin/delta --{{colorScheme}} --paging=never --hyperlinks-file-link-format="lazygit-edit://{path}:{line}"'';
              }
            ];
            gui = {
              mainPanelSplitMode = "horizontal";
              sidePanelWidth = 0.3;
            };
          };
        };

        programs.fzf = {
          enable = true;
          enableZshIntegration = true;
          defaultCommand = "FZF_CTRL_T_COMMAND='' fd --type f";
        };

        programs.zsh = {
          enable = true;
          enableCompletion = true;
          autocd = true;

          shellAliases = {
            # Tells shell to expand any aliases when using sudo. To be honest I don't get why this works.
            # But without this, I can't use `sudo vim` because root doesn't have the same aliases.
            sudo = "sudo "; # trailing space is intentional

            ls = "eza --group-directories-first";
            diff = "${delta}/bin/delta";
            vim = "nvim";
            lg = "lazygit";
            gs = "git status";
            gc = "git commit";
            ga = "git add";
            gd = "git diff";
            gl = "git log --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit";
            start = "xdg-open";
            c = "code";
          };

          initContent = lib.mkOrder 1200 ''
            # auto-complete ".." into "../"
            zstyle ':completion:*' special-dirs true

            ## case insensitive path-completion
            zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
            zstyle ':completion:*' menu select
          '';

          envExtra = ''
            export EDITOR='nvim'
            export VISUAL='nvim'
            export LANG='en_US.UTF-8'
            export SOPS_AGE_KEY_CMD='op read "op://Personal/3sspl4mcj6marm3iugininsub4/AGE Secret Key"'
          '';

          siteFunctions = {
            # Launch desktop applications without tying them to the terminal.
            open = ''
              command xdg-open "$@" </dev/null >/dev/null 2>&1 &!
            '';

            # "nix develop" uses bash by default, this changes it to use $SHELL
            # NOTE: this may cause issues in the future if a nix develop setup expects Bash
            nix = ''
              if [[ "$1" == "develop" ]]; then
                shift

                # When commands are explicitly supplied to `nix develop`, don't start zsh.
                local arg
                for arg in "$@"; do
                  if [[ "$arg" == "-c" || "$arg" == "--command" ]]; then
                    command nix develop "$@"
                    return
                  fi
                done

                local zsh_path=$(which zsh)
                # We have to set $SHELL before starting zsh or else nix develop starts in zsh but
                # with the $SHELL set to bash.
                command nix develop "$@" -c env SHELL="$zsh_path" zsh
              else
                command nix "$@"
              fi
            '';

            # "nix-shell" uses bash by default, this changes it to use $SHELL
            # NOTE: this may cause issues in the future if a nix-shell setup expects Bash
            nix-shell = ''
              local zsh_path=$(which zsh)
              # We tell nix-shell to export the variable AND then exec zsh
              # Otherwise nix-shell starts in zsh but with $SHELL set to bash
              command nix-shell "$@" --command "export SHELL=$zsh_path; exec zsh"
            '';

            # Fixes "'xterm-kitty': unknown terminal type" on remote SSH sessions.
            # See: https://sw.kovidgoyal.net/kitty/faq/#i-get-errors-about-the-terminal-being-unknown-or-opening-the-terminal-failing-or-functional-keys-like-arrow-keys-don-t-work
            ssh = ''
              if [[ "$TERM" == "xterm-kitty" ]]; then
                if command -v kitten >/dev/null 2>&1; then
                  command kitten ssh "$@"
                else
                  TERM=xterm-256color command ssh "$@"
                fi
              else
                command ssh "$@"
              fi
            '';
          };
        };

        programs.git = {
          enable = true;
          includes = [
            # I may want to setup sops-nix within home-manager to symlink this locally
            # Instead of it being in /run/secrets
            { path = nixosConfig.sops.secrets.git-options.path; }
          ];
          settings = {
            user.signingkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICji8slXLeYN6Zody5rqrVilgmt8RiGfVkr777WYNm1A";
            init.defaultBranch = "main";
            pull.ff = "only";
            commit.gpgsign = true;
            commit.verbose = true;
            gpg.format = "ssh";
            column.ui = "auto";
            branch.sort = "-committerdate";
            tag.sort = "version:refname";
            diff.algorithm = "histogram";
            diff.colorMoved = "plain";
            diff.mnemonicprefix = true;
            diff.renames = true;
            diff.tool = "delta";
            difftool.prompt = false;
            # Prevent delta's inner git diff from invoking this difftool recursively.
            difftool.delta.cmd = ''${delta}/bin/delta --diff-args="--no-ext-diff --no-prefix" --paging=always "$LOCAL" "$REMOTE"'';
            push.default = "simple";
            push.autoSetupRemote = true;
            push.followTags = true;
            fetch.prune = true;
            fetch.pruneTags = true;
            fetch.all = true;
            help.autocorrect = "prompt";
            merge.conflictStyle = "zdiff3";
            rebase.autoSquash = true;
            rebase.autoStash = true;
            rebase.updateRefs = true;
            # Lets you typo `git git git status`, it'll recursively fix itself to `git status`
            # From: https://caiustheory.com/git-git-git-git-git/
            alias."git" = "!exec git";
            gpg."ssh".program = "${pkgs._1password-gui}/bin/op-ssh-sign";
          };
        };

        programs.jujutsu = {
          enable = true;
          settings = {
            # Lets you typo `jj jj jj status`, it'll recursively fix itself to `jj status`
            # From: https://caiustheory.com/jj-jj-jj-jj-jj/
            aliases.jj = [
              "util"
              "exec"
              "--"
              "jj"
            ];
          };
        };

        # "Better" Git diff viewer
        programs.delta = {
          enable = true;
          package = delta;
          enableGitIntegration = true;
          enableJujutsuIntegration = true;
          options = {
            line-numbers = true;
            hyperlinks = true;
            hyperlinks-file-link-format = "file://{path}#{line}";
          };
        };

      };
  };
  ## End Home Manager ##
}
