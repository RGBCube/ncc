{ self, ... }:
{
  flake.homeModules.shell = self.homeModules.completions;
  flake.homeModules.completions =
    {
      config,
      osConfig,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
      inherit (lib.modules) mkAfter mkMerge mkOrder;
      inherit (lib.strings) makeBinPath;

      completionSources = pkgs.buildEnv {
        name = "nushell-completion-sources";
        paths = config.packages ++ osConfig.environment.systemPackages;
        extraOutputsToInstall = [
          "out"
          "man"
        ];
        pathsToLink = [
          "/bin"
          "/share/fish/vendor_completions.d"
          "/share/zsh/site-functions"
          "/share/man"
          "/share/nushell/vendor/autoload"
        ];
        ignoreCollisions = true;
      };

      completions = pkgs.stdenvNoCC.mkDerivation {
        name = "nushell-extern-completions.nu";

        PATH = makeBinPath [
          pkgs.carapace
          pkgs.fish
          pkgs.zsh
          pkgs.mandoc
          pkgs.coreutils
        ];

        XDG_DATA_DIRS = "${completionSources}/share";
        FPATH = "${completionSources}/share/zsh/site-functions:${pkgs.zsh}/share/zsh/${pkgs.zsh.version}/functions";
        MANPATH = "${completionSources}/share/man";

        args = [ ];
        realBuilder = pkgs.writers.writeNu "generate-completions.nu" /* nu */ ''
          use std assert

          let scratch = $env.TMPDIR? | default (pwd)
          $env.HOME = $scratch
          $env.XDG_CONFIG_HOME = $scratch
          $env.XDG_CACHE_HOME = $scratch

          let excluded = do {
            let builtins = scope commands
            | each { get name | split row " " | first }

            let native = glob "${completionSources}/share/nushell/vendor/autoload/**/*.nu"
            | each --flatten { open --raw $in | parse --regex '(?m)^(?:export\s+)?extern\s+"?(?<name>[^"\s\[]+)' | get name }

            [ ...$builtins ...$native ] | uniq
          }

          ls "${completionSources}/bin"
          | each { get name | path basename }
          | where { $in not-in $excluded }
          | sort
          | par-each --keep-order {|command|
            for source in [ carapace fish zsh man ] {
              try { generate completions $command --source $source }
              | if ($in | is-not-empty) { return $in }
            }

            let help = ^timeout --kill-after=1s 2s ("${completionSources}/bin" | path join $command) --help | complete
            if $help.exit_code == 0 and ($help.stdout | is-not-empty) {
              try { $help.stdout | generate completions $command --source help }
              | if ($in | is-not-empty) { return $in }
            }
          }
          | compact
          | str join "\n\n"
          | save $env.out

          assert (nu-check --debug $env.out)
        '';
      };
    in
    {
      environment.sessionVariables.CARAPACE_BRIDGES = "carapace";

      packages = singleton pkgs.carapace;

      xdg.config.files."nushell/config.nu".text = mkMerge [
        (mkOrder 350 "source ${completions}")

        (mkAfter "source ${
          pkgs.writeText "completions.nu" /* nu */ ''
            $env.config.menus ++= [
              {
                name: completion_menu
                only_buffer_difference: false
                marker: $env.PROMPT_INDICATOR
                type: {
                  layout: ide
                  max_completion_width: 150
                  max_completion_height: 25
                  border: false
                  correct_cursor_pos: true
                }
                style: {
                  text: white
                  selected_text: white_reverse
                  match_text: { attr: underline }
                  selected_match_text: { attr: [ underline reverse ] }
                }
              }
              {
                name: history_menu
                only_buffer_difference: true
                marker: $env.PROMPT_INDICATOR
                type: { layout: list }
                style: {
                  text: white
                  selected_text: white_reverse
                }
              }
            ]

            $env.config.completions.external.completer = {|place|
              ^${getExe pkgs.carapace} $place.command.0 nushell ...$place.command | from json
            }
          ''
        }")
      ];
    };
}
