{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
in
{
  flake.nixosModules.shell = self.nixosModules.terminfo-autogen;
  flake.nixosModules.terminfo-autogen = {
    disabledModules = singleton "config/terminfo.nix";
  };

  flake.homeModules.shell = self.homeModules.terminfo-autogen;
  flake.homeModules.terminfo-autogen =
    { pkgs, lib, ... }:
    let
      inherit (lib.meta) getExe';

      terminfo-autogen = pkgs.writeTextDir "terminfo-autogen.nu" /* nu */ ''
        const CAPABILITIES = {
          am: bool, bce: bool, ccc: bool, eo: bool, hs: bool, km: bool, mc5i: bool, mir: bool,
          msgr: bool, npc: bool, xenl: bool, AX: bool, Tc: bool, Su: bool, XT: bool, fullkbd: bool,

          colors: num, cols: num, it: num, lines: num, pairs: num,

          acsc: str, bel: str, blink: str, bold: str, cbt: str, civis: str, clear: str, cnorm: str,
          cr: str, csr: str, cub: str, cub1: str, cud: str, cud1: str, cuf: str, cuf1: str, cup: str,
          cuu: str, cuu1: str, cvvis: str, dch: str, dch1: str, dim: str, dl: str, dl1: str, dsl: str,
          ech: str, ed: str, el: str, el1: str, flash: str, fsl: str, home: str, hpa: str, ht: str,
          hts: str, ich: str, ich1: str, il: str, il1: str, ind: str, indn: str, initc: str, invis: str,
          is2: str, kb2: str, mc0: str, mc4: str, mc5: str, meml: str, memu: str, nel: str, oc: str,
          op: str, rc: str, rep: str, rev: str, ri: str, rin: str, ritm: str, rmacs: str, rmam: str,
          rmcup: str, rmir: str, rmkx: str, rmm: str, rmso: str, rmul: str, rmxx: str, rs1: str,
          rs2: str, sc: str, setab: str, setaf: str, setrgbb: str, setrgbf: str, sgr: str, sgr0: str,
          sitm: str, smacs: str, smam: str, smcup: str, smir: str, smkx: str, smm: str, smso: str,
          smul: str, smxx: str, tbc: str, tsl: str, u6: str, u7: str, u8: str, u9: str, vpa: str,
          Ss: str, Se: str, Ms: str, Cs: str, Cr: str, Smulx: str, Setulc: str, Sync: str, BD: str,
          BE: str, PS: str, PE: str, XM: str, xm: str, RV: str, rv: str, XR: str, xr: str, Enmg: str,
          Dsmg: str, Clmg: str, Cmg: str, E3: str, fe: str, fd: str, kxIN: str, kxOUT: str, kbs: str,
          kcbt: str, kcub1: str, kcud1: str, kcuf1: str, kcuu1: str, kdch1: str, kend: str, kent: str,
          kind: str, kri: str,

          kf1:  str, kf2:  str, kf3:  str, kf4:  str, kf5:  str, kf6:  str, kf7:  str, kf8:  str,
          kf9:  str, kf10: str, kf11: str, kf12: str, kf13: str, kf14: str, kf15: str, kf16: str,
          kf17: str, kf18: str, kf19: str, kf20: str, kf21: str, kf22: str, kf23: str, kf24: str,
          kf25: str, kf26: str, kf27: str, kf28: str, kf29: str, kf30: str, kf31: str, kf32: str,
          kf33: str, kf34: str, kf35: str, kf36: str, kf37: str, kf38: str, kf39: str, kf40: str,
          kf41: str, kf42: str, kf43: str, kf44: str, kf45: str, kf46: str, kf47: str, kf48: str,
          kf49: str, kf50: str, kf51: str, kf52: str, kf53: str, kf54: str, kf55: str, kf56: str,
          kf57: str, kf58: str, kf59: str, kf60: str, kf61: str, kf62: str, kf63: str,

          khome: str, kich1: str, kmous: str, knp: str, kpp: str,

          kDC: str, kDC3: str, kDC4: str, kDC5: str, kDC6: str, kDC7: str, kDN: str, kDN3: str,
          kDN4: str, kDN5: str, kDN6: str, kDN7: str, kEND: str, kEND3: str, kEND4: str, kEND5: str,
          kEND6: str, kEND7: str, kHOM: str, kHOM3: str, kHOM4: str, kHOM5: str, kHOM6: str, kHOM7: str,

          kIC: str, kIC3: str, kIC4: str, kIC5: str, kIC6: str, kIC7: str,

          kLFT: str, kLFT3: str, kLFT4: str, kLFT5: str, kLFT6: str, kLFT7: str,

          kNXT: str, kNXT3: str, kNXT4: str, kNXT5: str, kNXT6: str, kNXT7: str,

          kPRV: str, kPRV3: str, kPRV4: str, kPRV5: str, kPRV6: str, kPRV7: str,

          kRIT: str, kRIT3: str, kRIT4: str, kRIT5: str, kRIT6: str, kRIT7: str,

          kUP: str, kUP3: str, kUP4: str, kUP5: str, kUP6: str, kUP7: str,
        }

        def xtgettcap [capabilities: list<string>]: nothing -> record {
          # Query in small batches so responses never overflow the PTY input buffer,
          # using a DSR (\e[5n) sentinel per batch whose fixed response (\e[0n)
          # cannot appear in DCS hex payloads.
          $capabilities
          | chunks 16
          | each --flatten {|batch|
            let query = $batch
            | each { $"\eP+q($in | encode utf-8 | encode hex --lower)\e\\" }
            | append "\e[5n"
            | str join

            term query $query --terminator "\e[0n"
            | decode utf-8
            | split row "\e\\"
            | each --flatten {
              parse --regex '\x1bP1\+r(?<entries>.+)'
              | get entries
              | each --flatten { split row ";" }
            }
          }
          | each {|entry| try { match ($entry | split row "=" --number 2) {
            [$key, $value] => {
              name: ($key | decode hex | decode utf-8)
              value: ($value | decode hex | decode utf-8)
            }
            [$key] => {
              name: ($key | decode hex | decode utf-8)
              value: true
            }
          } } }
          | compact
          | uniq-by name
          | if ($in | is-empty) { {} } else { transpose --header-row --as-record }
        }

        def xtversion []: nothing -> string {
          term query "\e[>0q\e[5n" --terminator "\e[0n"
          | decode utf-8
          | parse --regex '\x1bP>\|(?<version>[^\x1b]+)'
          | get 0?.version?
          | default ""
          | str replace --all --regex '[|,]' ' '
          | str trim
        }

        def terminfo-escape []: string -> string {
          # XTGETTCAP returns printable terminfo escapes (\E, \r, \n, \,, \:, \\)
          # already escaped for parameterized capabilities, so only escape raw
          # control bytes here.
          split chars
          | each {|character|
            match $character {
              "\u{0}" => '\200'
              "\e" => '\E'
              "\u{7f}" => '^?'
              $c if $c < ' ' => $"^(char --integer (($c | encode utf-8 | into int) + 64))"
              _ => $character
            }
          }
          | str join
        }

        def build-terminfo-source [header: string, capabilities: record]: nothing -> string {
          let body = $capabilities
          | record where --keys { $in in $CAPABILITIES }
          | items {|capability, value| match ($CAPABILITIES | get $capability) {
            bool => $capability
            num => $"($capability)#($value)"
            str => $"($capability)=($value | terminfo-escape)"
          } }
          | each { $"\t($in)," }

          [ $"($header)," ...$body "" ] | str join (char newline)
        }

        export def --env main [
          --force # Regenerate even if the cached terminfo is fresh.
        ] {
          if not ($nu.is-interactive and (is-terminal --stdin) and (is-terminal --stdout)) { return }

          let directory = $env.XDG_DATA_HOME?
          | default ($nu.home-dir | path join ".local" "share")
          | path join "terminfo"

          let name = xtgettcap [ "TN" ] | get --optional TN
          if ($name | is-empty) { return }

          let version = xtversion
          let header = $"($name)|auto-generated(if ($version | is-not-empty) { $" for ($version)" })"

          let cached = glob ($directory | path join "*" $name) | get 0?
          let stale = $force or ($cached | is-empty) or (open --raw $cached | bytes index-of ($"($header)\u{0}" | encode utf-8) | $in == -1)

          if $stale {
            let capabilities = xtgettcap ($CAPABILITIES | columns)
            if ($capabilities | is-empty) { return }

            mkdir $directory
            build-terminfo-source $header $capabilities | ^${getExe' pkgs.ncurses "tic"} -x -o $directory -
          }

          hide-env --ignore-errors TERMINFO_DIRS TERMINFO
          $env.TERMINFO = $directory
          $env.TERM = $name
        }
      '';
    in
    {
      xdg.config.files."nushell/config.nu".text = "source ${
        pkgs.writeText "terminfo-autogen.nu" /* nu */ ''
          use ${terminfo-autogen}/terminfo-autogen.nu

          $env.config.hooks.pre_prompt ++= [{
            __terminfo_autogen: true
            code: {||
              $env.config.hooks.pre_prompt = $env.config.hooks.pre_prompt
              | where { try { $in.__terminfo_autogen? } | default false | not $in }

              terminfo-autogen
            }
          }]
        ''
      }";
    };
}
