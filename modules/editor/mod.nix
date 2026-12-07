{ self, inputs, ... }:
{
  flake.homeModules.shell.imports = [
    self.homeModules.helix
    self.homeModules.helix-nushell
  ];

  flake.homeModules.helix =
    {
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      inherit (lib.attrsets)
        genAttrs
        mapAttrsToList
        optionalAttrs
        unionOfDisjoint
        ;
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
      inherit (lib.modules) mkIf;
      inherit (lib.trivial) const flip;

      package = pkgs.callPackage "${inputs.helix}/default.nix" {
        gitRev = inputs.helix.rev;
      };
    in
    {
      environment.sessionVariables.EDITOR = getExe package;

      xdg.mime-apps.default-applications =
        mkIf osConfig.nixpkgs.hostPlatform.isLinux
        <| flip genAttrs (const "Helix.desktop") [
          "application/x-shellscript"
          "text/english"
          "text/plain"
          "text/x-c"
          "text/x-c++"
          "text/x-c++hdr"
          "text/x-c++src"
          "text/x-chdr"
          "text/x-csrc"
          "text/x-java"
          "text/x-makefile"
          "text/x-moc"
          "text/x-pascal"
          "text/x-tcl"
          "text/x-tex"
        ];

      packages = [
        package

        # CMAKE
        pkgs.cmake-language-server

        # GO
        pkgs.gopls

        # HTML
        pkgs.vscode-langservers-extracted

        # KOTLIN
        self.dnsFor.${pkgs.stdenv.hostPlatform.system}.com.jetbrains.kotlin-lsp.PACKAGE

        # LATEX
        pkgs.texlab

        # LUA
        pkgs.lua-language-server

        # MARKDOWN
        pkgs.markdown-oxide

        # NIX
        pkgs.nixfmt
        pkgs.nil

        # PYTHON
        pkgs.ty
        pkgs.ruff

        # RUST
        pkgs.rust-analyzer
        pkgs.lldb

        # TYPESCRIPT & OTHERS
        pkgs.deno

        # YAML
        pkgs.yaml-language-server
      ];

      xdg.config.files."helix/config.toml".generator = pkgs.writers.writeTOML "helix-config.toml";
      xdg.config.files."helix/config.toml".value = {
        theme = "gruvbox_dark_hard";

        editor.shell = singleton "${pkgs.writers.writeNu "need-shelling-for-SHELL-nonrespecters" /* nu */ ''
          def main [...arguments] {
            exec $env.SHELL -c ($arguments | str join " ")
          }
        ''}";

        editor.auto-completion = false;

        editor.bufferline = "multiple";
        editor.color-modes = true;

        editor.rainbow-brackets = true;

        editor.insert-final-newline = true;
        editor.trim-final-newlines = true;
        editor.trim-trailing-whitespace = true;

        editor.jump-label-alphabet = "fdsrevcxwaqz";

        editor.file-picker = {
          hidden = false;
        };

        editor.end-of-line-diagnostics = "hint";
        editor.inline-diagnostics = {
          cursor-line = "disable";
          other-lines = "disable";
        };

        editor.cursorline = true;
        editor.cursor-shape = {
          insert = "bar";
          normal = "block";
          select = "underline";
        };

        editor.indent-guides = {
          character = "▏";
          render = true;
        };

        editor.whitespace = {
          characters.tab = "→";
          render.tab = "all";
        };

        keys.normal.D = "extend_to_line_end";
        keys.select.D = "extend_to_line_end";

        keys.insert.A-r = "reverse_selection_contents";
        keys.normal.A-r = "reverse_selection_contents";
        keys.select.A-r = "reverse_selection_contents";

        keys.normal.A-w = "move_next_sub_word_start";
        keys.normal.A-b = "move_prev_sub_word_start";
        keys.normal.A-e = "move_next_sub_word_end";

        keys.select.A-w = "extend_next_sub_word_start";
        keys.select.A-b = "extend_prev_sub_word_start";
        keys.select.A-e = "extend_next_sub_word_end";
      };

      xdg.config.files."helix/languages.toml".generator =
        value:
        value
        // optionalAttrs (value ? language) {
          language = value.language |> mapAttrsToList (name: unionOfDisjoint { inherit name; });
        }
        |> pkgs.writers.writeTOML "helix-languages.toml";
      xdg.config.files."helix/languages.toml".value =
        let
          denoFor =
            extension:
            {
              language-server ? false,
            }:
            {
              auto-format = true;
              formatter.command = "deno";
              formatter.args = [
                "fmt"
                "--unstable-component"
                "--ext"
                extension
                "-"
              ];
            }
            // optionalAttrs language-server {
              language-servers = singleton "deno";
            };
        in
        {
          language-server.deno = {
            command = "deno";
            args = singleton "lsp";

            environment.NO_COLOR = "1";

            config.javascript = {
              enable = true;
              lint = true;
              unstable = true;

              suggest.imports.hosts."https://deno.land" = true;

              inlayHints.enumMemberValues.enabled = true;
              inlayHints.functionLikeReturnTypes.enabled = true;
              inlayHints.parameterNames.enabled = "all";
              inlayHints.parameterTypes.enabled = true;
              inlayHints.propertyDeclarationTypes.enabled = true;
              inlayHints.variableTypes.enabled = true;
            };
          };

          language-server.rust-analyzer = {
            config = {
              cargo.features = "all";
              check.command = "clippy";
              completion.callable.snippets = "add_parentheses";
              completion.excludeTraits = [ "yansi::Paint" ];
              diagnostics.disabled = [
                "inactive-code"
                "unlinked-file"
              ];
            };
          };

          language.kotlin = {
            language-servers = singleton "kotlin-lsp";
            roots = [
              "MODULE.bazel"
              "WORKSPACE.bazel"
              "WORKSPACE"
              "settings.gradle"
              "settings.gradle.kts"
            ];
          };

          language.nix = {
            auto-format = true;
            formatter.command = "nixfmt";
          };

          language.python = {
            auto-format = true;
            language-servers = [
              "ty"
              "ruff"
            ];
          };

          language.rust.auto-format = true;
          language.toml.auto-format = true;

          language.astro = denoFor "astro" { };
          language.css = denoFor "css" { };
          language.html = denoFor "html" { };
          language.javascript = denoFor "js" { language-server = true; };
          language.json = denoFor "json" { };
          language.jsonc = denoFor "jsonc" { };
          language.jsx = denoFor "jsx" { language-server = true; };
          language.markdown = denoFor "md" { };
          language.scss = denoFor "scss" { };
          language.svelte = denoFor "svelte" { };
          language.tsx = denoFor "tsx" { language-server = true; };
          language.typescript = denoFor "ts" { language-server = true; };
          language.vue = denoFor "vue" { };
          language.yaml = denoFor "yaml" { };
        };
    };

  flake.homeModules.helix-nushell =
    { config, lib, ... }:
    let
      inherit (lib.attrsets)
        getAttr
        mapAttrs'
        nameValuePair
        optionalAttrs
        recursiveUpdate
        ;
      inherit (lib.trivial) importTOML;

      load =
        name:
        let
          theme = importTOML "${inputs.helix}/runtime/themes/${name}.toml";
        in
        theme |> recursiveUpdate (optionalAttrs (theme ? inherits) <| load theme.inherits);

      theme = load config.xdg.config.files."helix/config.toml".value.theme;

      color = color: theme.palette.${color} or color;
    in
    {
      xdg.config.files."nushell/settings.nu".value = {
        edit_mode = "helix";
        cursor_shape =
          config.xdg.config.files."helix/config.toml".value.editor.cursor-shape
          |> mapAttrs' (
            mode: value:
            nameValuePair "helix_${mode}"
            <| getAttr value {
              bar = "line";
              block = "block";
              underline = "underscore";
            }
          );

        color_config.selection = {
          bg = color <| theme."ui.selection.primary".bg or theme."ui.selection".bg;
          attr = "normal";
        };
        color_config.selection_cursor = {
          attr = "normal";
        };
      };

      xdg.config.files."nushell/extra.nu".text = /* nu */ ''
        $env.config.buffer_editor = [ $env.EDITOR "{file}:{line}:{col}" ]
      '';
    };
}
