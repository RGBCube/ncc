{ self, ... }:
{
  flake.homeModules.shell = self.homeModules.prompt;
  flake.homeModules.prompt =
    { lib, pkgs, ... }:
    let
      inherit (lib.meta) getExe';
    in
    {
      xdg.config.files."nushell/config.nu".text = "source ${
        pkgs.writeText "prompt.nu" /* nu */ ''
          do --env {
            use std null_device

            $env.config.hooks.pre_prompt ++= [{||
              let cwd = pwd
              let jj_workspace_root =  generate {|directory|
                $directory
                | path dirname
                | if $in != $directory { { out: $directory, next: $in } } else { { out: $directory } }
              } $cwd
              | where { path join ".jj" | path exists }
              | get 0?

              let segments = [
                # EXIT CODE
                (do {
                  let code = $ans.exit_code? | default 0

                  if $code == 0 { return }

                  let signal = if $code < 0 or ($code > 128 and $code < 256) { try {
                    ^${getExe' pkgs.uutils-coreutils-noprefix "kill"} --list (if $code < 0 { 0 - $code } else { $code }) err> $null_device | str trim
                  } }

                  $"(ansi light_red_bold)(if ($signal | is-not-empty) { $"SIG($signal):" })($code)"
                })

                # COMMAND DURATION
                ($ans.duration?
                | default 0sec
                | if $in > 2sec { $"(ansi light_magenta_bold)($in)" })

                # BACKGROUND JOBS
                (job list | length | if $in > 0 { $"(ansi light_cyan_bold)jobs:($in)" })

                # NIX PACKAGES
                ($env.PATH
                | parse --regex "^/nix/store/[0-9a-z]{32}-(?<name>[^/]+?)(?:-(?<version>[0-9][^/-]*)(?:-[^/]+)?)?/bin/?$"
                | each {|package|
                  let name = $package.name | str replace --regex "-(un)?wrapped$" ""
                  $"($name)(if ($package.version | is-not-empty) { $":($package.version)" })"
                }
                | uniq
                | reverse
                | str join " "
                | if ($in | is-not-empty) { $"(ansi light_blue_bold)($in)" })
              ]
              | compact
              | each {|segment| $"┫(ansi reset)($segment)(ansi reset)(ansi light_yellow_bold)┣" }
              | str join "━"

              let body = [
                # HOSTNAME
                (if ($env.SSH_CONNECTION? | is-not-empty) { $"(ansi light_green_bold)@(sys host | get hostname)" })

                # DIRECTORY
                (do {
                  def relatify [path: path]: nothing -> string {
                    try {
                      "~" | path join ($path | path relative-to $nu.home-dir)
                    } catch {
                      $path
                    }
                  }

                  if ($jj_workspace_root | is-empty) { return $"(ansi cyan)(relatify $cwd)" }

                  $"(ansi cyan)(relatify $jj_workspace_root | str trim --right --char "/")(ansi cyan_bold)(ansi attr_underline)/($cwd | path relative-to $jj_workspace_root)"
                })

                # DIRECTORY ACCESS
                (^${getExe' pkgs.uutils-coreutils-noprefix "test"} -w $cwd
                | complete
                | if $in.exit_code != 0 { $"(ansi reset)(ansi light_red_bold)[readonly]" })
              ]
              | compact
              | str join $"(ansi reset) "
              | $" ($in)(ansi reset)"

              let right = if ($jj_workspace_root | is-not-empty) { try {
                ^jj --ignore-working-copy --no-integrate-operation --quiet --color always log --no-graph --revisions @ --template '${/* jjtemplate */ ''
                  separate(
                    " ",
                    if(empty, label("empty", "(empty)")),
                    if(!empty, separate(
                      " ",
                      label("diff modified", "Δ" ++ self.diff().files().len()),
                      label("diff added", "+" ++ self.diff().stat().total_added()),
                      label("diff removed", "−" ++ self.diff().stat().total_removed()),
                    )),
                    coalesce(
                      surround(
                        "\"",
                        "\"",
                        if(
                          description.first_line().substr(0, 24).starts_with(description.first_line()),
                          description.first_line().substr(0, 24),
                          description.first_line().substr(0, 23) ++ "…"
                        )
                      ),
                      label(if(empty, "empty"), description_placeholder)
                    ),
                    bookmarks.join(", "),
                    change_id.shortest(),
                    commit_id.shortest(),
                    if(conflict, label("conflict", "(conflict:" ++ self.conflicted_files().len() ++ ")")),
                    if(divergent, label("divergent prefix", "(divergent)")),
                    if(hidden, label("hidden prefix", "(hidden)")),
                  )
                ''}' err> $null_device
              } } | default ""

              $env.__prompt = {
                normal: $"(ansi light_yellow_bold)┏($segments)━(ansi reset)($body)(char newline)"
                transient: $"(ansi light_yellow_bold)━($segments)━(ansi reset)($body)(char newline)"
                right: $right
              }
            }]

            $env.PROMPT_INDICATOR = $"(ansi light_yellow_bold)┃(ansi reset) "
            $env.PROMPT_INDICATOR_VI_NORMAL = $env.PROMPT_INDICATOR
            $env.PROMPT_INDICATOR_VI_INSERT = $env.PROMPT_INDICATOR
            $env.PROMPT_MULTILINE_INDICATOR = $env.PROMPT_INDICATOR
            $env.PROMPT_COMMAND = {|| $env.__prompt?.normal? | default "" }
            $env.PROMPT_COMMAND_RIGHT = {|| $env.__prompt?.right? | default "" }

            $env.TRANSIENT_PROMPT_INDICATOR = "  "
            $env.TRANSIENT_PROMPT_INDICATOR_VI_INSERT = $env.TRANSIENT_PROMPT_INDICATOR
            $env.TRANSIENT_PROMPT_INDICATOR_VI_NORMAL = $env.TRANSIENT_PROMPT_INDICATOR
            $env.TRANSIENT_PROMPT_MULTILINE_INDICATOR = $env.TRANSIENT_PROMPT_INDICATOR
            $env.TRANSIENT_PROMPT_COMMAND = {|| $env.__prompt?.transient? | default "" }
            $env.TRANSIENT_PROMPT_COMMAND_RIGHT = {|| $env.__prompt?.right? | default "" }
          }
        ''
      }";
    };
}
