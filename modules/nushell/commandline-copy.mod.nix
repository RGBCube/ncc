{ self, ... }:
{
  flake.homeModules.shell = self.homeModules.commandline-copy;
  flake.homeModules.commandline-copy =
    { pkgs, ... }:
    {
      xdg.config.files."nushell/config.nu".text = "source ${
        pkgs.writeText "commandline-copy.nu" /* nu */ ''
          use std/clip

          # `nu-highlight` with default colors
          #
          # Custom themes can produce a lot more ansi color codes and make the output
          # exceed discord's character limits
          def nu-highlight-default []: string -> string {
            let input = $in
            $env.config.color_config = {}
            $input | nu-highlight
          }

          # Copy the current commandline, add syntax highlighting, wrap it in a
          # markdown code block, copy that to the system clipboard.
          #
          # Perfect for sharing code snippets on Discord.
          def "nu-keybind commandline-copy" []: nothing -> nothing {
            commandline
            | nu-highlight-default
            | ansi opt --compat
            | [
              "```ansi"
              $in
              "```"
            ]
            | str join (char newline)
            | clip copy52 --ansi
          }

          $env.config.keybindings ++= [
            {
              name: copy_color_commandline
              modifier: control_alt
              keycode: char_c
              mode: [ helix_insert helix_normal helix_select ]
              event: {
                send: executehostcommand
                cmd: "nu-keybind commandline-copy"
              }
            }
          ]
        ''
      }";
    };
}
