{ self, ... }:
{
  flake.nixosModules.shell = self.nixosModules.nushell;
  flake.nixosModules.nushell =
    {
      lib,
      pkgs,
      config,
      ...
    }:
    let
      inherit (lib) hashString;
      inherit (lib.trivial) const;
      inherit (lib.attrsets)
        genAttrs
        mapAttrs
        mapAttrsToList
        zipAttrsWith
        ;
      inherit (lib.lists)
        concatLists
        concatMap
        reverseList
        singleton
        toList
        ;
      inherit (lib.strings)
        concatLines
        concatStringsSep
        replaceStrings
        splitString
        ;
    in
    {
      assertions = singleton {
        assertion =
          hashString "sha256" config.environment.extraInit
          == "0675b874540e7764b871cff0bc21d11ac48df78d46a0b6dfb397c959358c1e6f";
        message = ''
          nushell: environment.extraInit changed, update system.build.setEnvironmentNu's Nu translation.

          Unexpected body:
          ${config.environment.extraInit}
        '';
      };

      users.defaultUserShell = pkgs.nushell;

      environment.shellAliases = genAttrs [ "ls" "ll" "l" ] (const null);

      system.build.setEnvironmentNu =
        let
          absoluteVariables = config.environment.variables |> mapAttrs (const toList);

          suffixedVariables =
            config.environment.profileRelativeEnvVars
            |> mapAttrs (
              const (
                suffixes:
                config.environment.profiles |> concatMap (profile: map (suffix: "${profile}${suffix}") suffixes)
              )
            );

          allVariables = zipAttrsWith (const concatLists) [
            absoluteVariables
            suffixedVariables
          ];

          nuString =
            value:
            /* nu */ ''$"${
              value
              |>
                replaceStrings
                  [
                    "\${XDG_STATE_HOME}"
                    "\$HOME"
                    "\${HOME}"
                    "\$USER"
                    "\${USER}"
                  ]
                  [
                    "($env.XDG_STATE_HOME? | default ($env.HOME + '/.local/state'))"
                    "($env.HOME)"
                    "($env.HOME)"
                    "($env.USER)"
                    "($env.USER)"
                  ]
            }"'';

          assignments =
            allVariables
            |> mapAttrsToList (
              name: segments:
              if name == "PATH" then
                /* nu */ ''
                  $env.PATH = [
                  ${
                    segments
                    |> concatMap (splitString ":")
                    |> map (segment: "  ${nuString segment}")
                    |> concatLines
                  }
                  ]
                ''
              else
                /* nu */ ''
                  $env.${name} = ${nuString <| concatStringsSep ":" segments}
                ''
            )
            |> concatLines;

          extraInitNu = /* nu */ ''
            # Equivalent to the current NixOS environment.extraInit.
            $env.PATH = $env.PATH | prepend ${nuString config.security.wrapperDir}

            $env.NIX_USER_PROFILE_DIR = $"/nix/var/nix/profiles/per-user/($env.USER)"
            $env.NIX_PROFILES = ${
              config.environment.profiles
              |> reverseList
              |> concatStringsSep " "
              |> nuString
            }
          '';
        in
        pkgs.writeText "set-environment.nu" ''
          if ($env.__NIXOS_SET_ENVIRONMENT_DONE? | is-not-empty) { } else {
          $env.__NIXOS_SET_ENVIRONMENT_DONE = "1"
          ${assignments}
          ${extraInitNu}
          }
        '';
    };

  flake.homeModules.shell.imports = [
    self.homeModules.nushell
    self.homeModules.shell-utils
  ];

  flake.homeModules.shell-utils =
    {
      osConfig,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (lib.lists) optionals;
    in
    {
      packages = [
        pkgs.fd
        pkgs.hyperfine
        pkgs.openssl
        pkgs.p7zip
        pkgs.rclone
        pkgs.tokei
        pkgs.typos
      ]
      ++ optionals osConfig.nixpkgs.hostPlatform.isLinux [
        pkgs.strace
        pkgs.usbutils
      ];
    };

  flake.homeModules.nushell =
    {
      config,
      osConfig,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.trivial) const;
      inherit (lib.meta) getExe;
      inherit (lib.modules)
        mkDefault
        mkIf
        mkAfter
        mkMerge
        mkOrder
        ;
      inherit (lib.attrsets) mapAttrs mapAttrsToList;
      inherit (lib.strings) concatLines toJSON;

      package = pkgs.nushell;
    in
    {
      files.".hushlogin" = mkIf osConfig.nixpkgs.hostPlatform.isDarwin { text = ""; };

      packages = [
        pkgs.pstree
        pkgs.eza

        package
        pkgs.uutils-coreutils-noprefix
      ];

      xdg.config.files."zsh/.zshrc" = mkIf osConfig.nixpkgs.hostPlatform.isDarwin {
        text = mkAfter /* zsh */ ''
          SHELL=${getExe package} exec ${getExe package} --login
        '';
      };

      xdg.config.files."nushell/environment.nu".generator = environment: /* nu */ ''
        load-env (r###'${toJSON environment}'### | from json)
      '';
      xdg.config.files."nushell/environment.nu".value =
        config.environment.sessionVariables |> mapAttrs (const mkDefault);

      xdg.config.files."nushell/settings.nu".generator = settings: /* nu */ ''
        $env.config = $env.config | merge deep (r###'${toJSON settings}'### | from json)
      '';
      xdg.config.files."nushell/settings.nu".value = {
        history.file_format = "sqlite";
        history.max_size = 1 * 1000 * 1000;

        show_banner = false;

        completions.algorithm = "fuzzy";

        use_kitty_protocol = true;
        shell_integration.osc9_9 = true;

        highlight_resolved_externals = true;

        table.mode = "single";
        table.header_on_separator = true;
        table.footer_inheritance = true;

        abbreviations.la = "ls --all";
        abbreviations.ll = "ls --long";
        abbreviations.lla = "ls --long --all";

        abbreviations.cp = "cp --recursive --verbose --progress";
        abbreviations.mv = "mv --verbose";
        abbreviations.rm = "rm --recursive --verbose";

        abbreviations.e = "^$env.EDITOR";

        abbreviations.pstree = "pstree -g 3";
        abbreviations.tree = "eza --tree --git-ignore --group-directories-first";
      };

      xdg.config.files."nushell/aliases.nu".generator =
        aliases: aliases |> mapAttrsToList (name: body: "alias ${name} = ${body}") |> concatLines;

      xdg.config.files."nushell/extra.nu".text = /* nu */ ''
        ulimit --file-descriptor-count hard

        $env.config.table.missing_value_symbol = $"(ansi magenta_bold)nope(ansi reset)"

        $env.config.datetime_format.normal = $"(ansi blue_bold)%Y(ansi reset)(ansi yellow)-(ansi blue_bold)%m(ansi reset)(ansi yellow)-(ansi blue_bold)%d(ansi reset)(ansi black)T(ansi magenta_bold)%H(ansi reset)(ansi yellow):(ansi magenta_bold)%M(ansi reset)(ansi yellow):(ansi magenta_bold)%S(ansi reset)"

        $env.config.max_last_result_size = 10mb

        # Create a directory and cd into it.
        def --env mc [path: path]: nothing -> nothing {
          mkdir $path
          cd $path
        }

        # Create a directory, cd into it and initialize version control.
        def --env mcg [path: path]: nothing -> nothing {
          mkdir $path
          cd $path
          jj git init
        }

        # `which`, but with the paths of externals canonicalized.
        def realwhich [
          ...applications: string
          --all (-a) # List all executables.
        ]: nothing -> table {
          which ...$applications --all=$all
          | update path {|row| match $row.type {
            "external" => { $row.path | path expand }
            _ => $row.path
          } }
        }
      '';

      xdg.config.files."nushell/config.nu".text = mkMerge [
        (
          mkIf osConfig.nixpkgs.hostPlatform.isLinux
          <| mkOrder 100 "source ${osConfig.system.build.setEnvironmentNu}"
        )

        (mkOrder 200 "source ${config.xdg.config.files."nushell/environment.nu".source}")
        (mkOrder 300 "source ${config.xdg.config.files."nushell/settings.nu".source}")
        (mkOrder 400 "source ${config.xdg.config.files."nushell/aliases.nu".source}")
        (mkAfter "source ${config.xdg.config.files."nushell/extra.nu".source}")
      ];
    };
}
