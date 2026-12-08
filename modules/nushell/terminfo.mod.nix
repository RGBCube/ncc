{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
in
{
  flake.nixosModules.shell = self.nixosModules.terminfo;
  flake.nixosModules.terminfo = {
    disabledModules = singleton "config/terminfo.nix";
  };

  flake.homeModules.shell = self.homeModules.terminfo;
  flake.homeModules.terminfo =
    { pkgs, lib, ... }:
    let
      inherit (lib.meta) getExe';

      terminfo = pkgs.writeTextDir "terminfo.nu" /* nu */ ''
        def capabilities []: nothing -> record {
          {
            standard: {
              bool: [
                # DISPLAY & TERMINAL
                am      bce     bw      ccc     da      db      eo      eslok
                gn      hls     hs      hz      in      km      mc5i    mir
                msgr    ndscr   npc     nrrmc   nxon    os      sam     ul
                xenl    xhp     xhpa    xon     xsb     xt      xvpa

                # PRINTER & HARDCOPY
                chts    cpix    crxm    daisy   hc      lpix
              ]

              num: [
                # DISPLAY & MOUSE
                btns    colors  cols    it      lh      lines   lm      lw
                ma      ncv     nlab    pairs   pb      vt      wnum    wsl
                xmc

                # PRINTER & BIT-IMAGE
                bitwin  bitype  bufsz   cps     maddr   mcs     mjump   mls
                npins   orc     orhi    orl     orvi    spinh   spinv   widcs
              ]

              str: [
                # CURSOR & MOTION
                cbt     civis   cnorm   cr      cub     cub1    cud     cud1
                cuf     cuf1    cup     cuu     cuu1    cvvis   ff      hd
                home    hpa     ht      hts     hu      ind     indn    ll
                mrcup   nel     rc      ri      rin     sc      tbc     vpa

                # SCREEN & EDITING
                bel     clear   dch     dch1    dl      dl1     ech     ed
                el      el1     flash   ich     ich1    il      il1     rep
                rmdc    rmir    smdc    smir

                # ATTRIBUTES & COLOR
                blink   bold    colornm dim     ehhlm   elhlm   elohlm  erhlm
                ethlm   evhlm   initc   initp   invis   oc      op      prot
                rev     ritm    rmso    rmul    scp     setab   setaf   setb
                setf    sgr     sgr0    sgr1    sitm    smso    smul    uc

                # MARGINS, WINDOWS, CLOCK & STATUS LINE
                csr     cwin    dclk    dsl     fsl     mgc     rmclk   sclk
                smgb    smgbp   smgl    smglp   smglr   smgr    smgrp   smgt
                smgtb   smgtp   tsl     wind    wingo

                # INIT, RESET, CHARSETS & MODES
                acsc    cmdch   csin    csnm    devt    dispc   enacs   if
                ip      iprog   is1     is2     is3     pad     pctrm   rf
                rfi     rmacs   rmam    rmcup   rmkx    rmm     rmp     rmpch
                rmsc    rmxon   rs1     rs2     rs3     scesa   scesc   scs
                smacs   smam    smcup   smkx    smm     smpch   smsc    smxon
                xoffc   xonc
                ...(0..=3 | each { $"s($in)ds" })

                # MOUSE & USER STRINGS
                getm    minfo   reqmp
                ...(0..=9 | each { $"u($in)" })

                # KEYS
                ka1     ka3     kb2     kbeg    kbs     kc1     kc3     kcan
                kcbt    kclo    kclr    kcmd    kcpy    kcrt    kctab   kcub1
                kcud1   kcuf1   kcuu1   kdch1   kdl1    ked     kel     kend
                kent    kext    kfnd    khlp    khome   khts    kich1   kil1
                kind    kll     kmous   kmov    kmrk    kmsg    knp     knxt
                kopn    kopt    kpp     kprt    kprv    krdo    kref    kres
                krfr    kri     krmir   krpl    krst    ksav    kslt    kspd
                ktbc    kund

                # SHIFTED KEYS
                kBEG    kCAN    kCMD    kCPY    kCRT    kDC     kDL     kEND
                kEOL    kEXT    kFND    kHLP    kHOM    kIC     kLFT    kMOV
                kMSG    kNXT    kOPT    kPRT    kPRV    kRDO    kRES    kRIT
                kRPL    kSAV    kSPD    kUND

                # FUNCTION KEYS
                ...(0..=63 | each { $"kf($in)" })

                # SOFT LABELS & PROGRAMMABLE KEYS
                fln     pfkey   pfloc   pfx     pfxl    pln     rmln    smln
                ...(0..=10 | each { $"lf($in)" })

                # PRINTER, HARDCOPY & BIT-IMAGE
                bicr    binel   birep   chr     cpi     cvr     defbi   defc
                docr    endbi   lpi     mc0     mc4     mc5     mc5p    mcub
                mcub1   mcud    mcud1   mcuf    mcuf1   mcuu    mcuu1   mhpa
                mvpa    porder  rbim    rcsd    rlm     rmicm   rshm    rsubm
                rsupm   rum     rwidm   sbim    scsd    sdrfq   setcolor slength
                slines  slm     smicm   snlq    snrmq   sshm    ssubm   ssupm
                subcs   sum     supcs   swidm   zerom

                # TELEPHONY
                dial    hook    hup     pause   pulse   qdial   tone    wait
              ]
            }

            ncurses: {
              bool: [ NQ ]
              num:  [ CO      U8 ]
              any:  [ RGB ]
              str:  [
                E3      TS      XM      grbom   gsbom   meml    memu    rmxx
                setrgbb setrgbf smxx    xm
              ]
            }

            xterm: {
              bool: [ XT ]
              str:  [
                kDN     kUP
                ...([ DC DN END HOM IC LFT NXT PRV RIT UP ] | each --flatten {|key| 3..=7 | each { $"k($key)($in)" } })
                kp5     kpADD   kpCMA   kpDIV   kpDOT   kpMUL   kpSUB   kpZRO
              ]
            }

            tmux: {
              bool: [ Su      Tc ]
              str:  [
                Cr      Cs      Hls     Ms      Se      Setulc  Smulx   Ss
                Sync
              ]
            }

            screen: {
              bool: [ AN      AX      C8      G0 ]
              str:  [ C0      CE      CS      E0      S0 ]
            }

            mintty: {
              str: [ Rmol    Smol    blink2  norm    opaq    setal   smul2 ]
            }

            kitty: {
              bool: [ fullkbd ]
            }

            vim: {
              str: [
                BD      BE      Clmg    Cmg     Dsmg    Enmg    PE      PS
                RV      XR      fd      fe      kxIN    kxOUT   rv      xr
              ]
            }

            termcap: {
              bool: [ OTbs    OTpt ]
            }
          }
          | values
          | each --flatten { items {|type, names| $names | each { [$in $type] } } }
          | flatten
          | into record
        }

        def "query term" []: oneof<string, list<string>> -> list<string> {
          const DCS = $"(ansi escape)P"
          const DSR_QUERY = ansi --escape "5n"
          const DSR_REPLY = ansi --escape "0n"

          [$in]
          | flatten
          | chunks 16 # In batches to not fill the PTY input buffer.
          | each --flatten {
            term query $"($in | str join)($DSR_QUERY)" --terminator $DSR_REPLY
            | decode utf-8
            | split row (ansi string_terminator)
            | drop 1
            | each --flatten { split row $DCS | skip 1 | last 1 }
          }
        }

        def "xtversion query" []: nothing -> string {
          ansi --escape ">0q"
        }

        def "xtversion parse" []: list<string> -> string {
          where { str starts-with ">|" }
          | get 0?
          | default ""
          | str substring 2..
        }

        def "xtgettcap query" []: string -> string {
          $"(ansi escape)P+q($in | encode utf-8 | encode hex --lower)(ansi string_terminator)"
        }

        def "xtgettcap parse" []: list<string> -> record {
          where { str starts-with "1+r" }
          | each --flatten { str substring 3.. | split row ";" }
          | each { match ($in | split row "=" --number 2) {
            [$key $value] => [ ($key | decode hex | decode utf-8) ($value | decode hex | decode utf-8) ]
            [$key       ] => [ ($key | decode hex | decode utf-8) true                                 ]
          } }
          | into record
        }

        def escape []: string -> string {
          const DEL = char --integer 0x7f

          # XTGETTCAP returns printable terminfo escapes (\E, \r, \n, \,, \:, \\)
          # already escaped for parameterized capabilities, so only escape raw
          # control bytes here.
          $in
          | split chars
          | each { match $in {
            $char if $char == (char nul)    => '\200'
            $char if $char == (ansi escape) => '\E'
            $char if $char == $DEL          => '^?'
            $char if $char <  (char space)  => $"^($char | encode utf-8 | into int | $in + 64 | char --integer $in)"
            $char => $char
          } }
          | str join
        }

        def build [--header: string]: record -> string {
          let capabilities = $in
          let CAPABILITIES = capabilities

          let body = $capabilities
          | record where --keys { $in in $CAPABILITIES }
          | items {|capability, value| match ($CAPABILITIES | get $capability) {
            bool => $capability
            num => $"($capability)#($value)"
            str => $"($capability)=($value | escape)"
            any => {
              match $value {
                true | "" => $capability
                $value if ($value =~ '^(?:0x[0-9a-fA-F]+|[0-9]+)$') => $"($capability)#($value)"
                $value => $"($capability)=($value | escape)"
              }
            }
          } }
          | each { $"(char tab)($in)," }

          [ $"($header)," ...$body "" ] | str join (char newline)
        }

        # Compile a terminfo file from the current terminal's XTGETTCAP responses and load them into the environment.
        export def --env load []: nothing -> nothing {
          if not ($nu.is-interactive and (is-terminal --stdin) and (is-terminal --stdout)) { return }

          let terminal = [ ("TN" | xtgettcap query) (xtversion query) ]
          | query term
          | {
            name: ($in | xtgettcap parse | get --optional TN | default "unknown")
            version: ($in | xtversion parse)
          }
          | insert header {|terminal|
            $terminal.version
            | str replace --all --regex '[\p{C}|,]' ' '
            | str trim
            | if ($in | is-not-empty) { $" for ($in)" }
            | $"($terminal.name)|auto generated($in)"
          }

          let directory = $env.XDG_CACHE_HOME?
          | default ($nu.home-dir | path join ".cache")
          | path join "terminfo"
          | path join ($terminal.header | hash sha256)

          if not ($directory | path exists) {
            let staging_directory = mktemp --directory --tmpdir-path ($directory | path dirname | tee { mkdir $in })

            try {
              capabilities
              | columns
              | each { xtgettcap query }
              | query term
              | xtgettcap parse
              | build --header $terminal.header
              | ^${getExe' pkgs.ncurses "tic"} -xo $staging_directory -

              # TODO: Replace with mv --exact when https://github.com/nushell/nushell/pull/19779 is released.
              ^${getExe' pkgs.uutils-coreutils-noprefix "mv"} --no-target-directory $staging_directory $directory | complete | ignore
            } finally {
              rm --recursive --force $staging_directory
            }
          }

          hide-env --ignore-errors TERMINFO_DIRS TERMINFO TERMCAP TERMPATH
          load-env {
            TERMINFO: $directory
            TERM: $terminal.name
          }
        }
      '';
    in
    {
      xdg.config.files."nushell/config.nu".text = "source ${
        pkgs.writeText "terminfo.nu" /* nu */ ''
          use ${terminfo}/terminfo.nu

          $env.config.hooks.pre_prompt ++= [{
            __terminfo: true
            code: {||
              $env.config.hooks.pre_prompt = $env.config.hooks.pre_prompt
              | where { try { $in.__terminfo? } | default false | not $in }

              let watchdog = job spawn --auto-kill {
                sleep 2sec
                print --stderr --no-newline $"(char cr)(ansi yellow_bold)terminfo:(ansi reset) waiting for terminal response, (ansi magenta)C-c(ansi reset) to cancel terminfo generation(char crlf)"
              }

              try { terminfo load } finally { try { job kill $watchdog } }
            }
          }]
        ''
      }";
    };
}
