# Version Control

Never use `git`. Instead of `git add`, use `jj file track`.

# Development Rules

- Never `find /nix/store` or anything equivalent. Prefer using
  `nix flake archive --json`.
- Do not execute `nix flake archive --json` with commands that actually search
  over the result of that, as it forces the user to review every single time.
  Run `nix flake archive --json` once, then refer to its output literally in
  other, separate find commands. Not like `NIXPKGS=/nix/store/... rg $NIXPKGS`,
  not like `np=/nix/store/...; sed -n 258,275p "$np/lib/modules.nix"`,
  _literally_, without any variables.
- Never use non-new `nix` commands. Prefer `nix build` over `nix-build` and so
  on. Always prefer new (nix3) commands.
- Never use python to parse json if jq can do it fine, jq avoids permission
  prompts.
- Do not ever run `builtins.getFlake`, use flakerefs in the nix3 cli properly.
  `getFlake` copies the entire path to the nix store, which includes `target`
  dirs and is overall a waste of storage and time.

# Nix Style Rules

- Prefer `lib.lists.singleton` over a single item list.
- Always `let inherit (lib.<path>) foo;` with full paths like `lib.lists.head`,
  never `inherit (lib) foo` unless `foo` has no submodule path.
- Always use the Dendritic Pattern (flake-parts `*.mod.nix` auto-discovery).
- Always prefer `${getExe pkgs.something}` over bare command names in shell
  aliases. Use `package = getExe pkgs.something` when there are multiple usages.
- Leave an empty line between unrelated options.
- Module key order: environment variables, aliases, packages, XDG config,
  program-specific configuration.
- Never put values in `let` bindings that duplicate module system options. If a
  value is set through `config.*`, always reference it through `config.*`. `let`
  bindings for hardcoded values that could be overridden via the module system
  are forbidden. `let` is fine for computed derivations, helper functions, and
  `getExe` shortcuts.
- Prefer destructuring attrset arguments when it improves clarity. Use
  `{ home, ... }:` instead of `value: value.home` where it makes sense.
- On Linux, use KDE applications (except Plasma). Dolphin over Thunar, Ark over
  xfce archive tools, etc.
- Always put `/* lang */` before multiline code strings, e.g. `/* bash */ ''`.
- Category/section comments should be uppercase with no period, e.g. `# DOCK`,
  not `# Dock.`.
- Prefer setting individual options with `mkIf` over wrapping entire attrsets.
  Use `foo.bar = mkIf condition value;` not
  `foo = mkIf condition { bar = value; };` when possible.
- Never refer to the OS as "macOS" in file names or module names. Always use
  "darwin". E.g. `darwin-wm.mod.nix`, not `macos-wm.mod.nix`.
- For inline source code in packages, use `writeText` directly in the `src`
  attribute rather than a separate `let` binding.
- If a package is its own concern (e.g. a custom C tool), put the `perSystem`
  definition in its own `.mod.nix` file separate from the module that uses it.
- Prefer `<|` (pipe-last) over parentheses when the parenthesized expression is
  the final argument to a function. E.g. `mkIf condition <| toJSON { ... }`
  instead of `mkIf condition (toJSON { ... })`. Does not apply when the
  parenthesized expression is not the last argument (e.g.
  `callPackage (...) { }`). Does not work with `if`, `let`, or lambda
  expressions on the RHS — those still need parentheses.
- In modules that define both `darwinModules` and other module types, put
  `darwinModules` first.
- Do not use `builtins.` in modules.
- Never use `rec` ever. Worst case, define a custom `fix`.
- Do not use shortform CLI arguments if longform exists in source files. It's
  only OK for interactive use. (and never when providing scripts to the user)
- Never use `toString` for paths that need to preserve derivation contexts.
  Always `"${path}"`.

# Nushell Style Rules

- Never use bounded `..` ranges. Always use explicit `..<` (exclusive) or `..=`
  (inclusive), e.g. `0..<1` or `0..=9`, never `0..0` or `0..9`.
- Prefer range + `each` (`0..=9 | each { $"u($in)" }`) over `str expand`
  (`"u{0..9}" | str expand`) for generating sequences.
- Prefer `ansi` and `char` built-ins (`ansi escape`, `ansi string_terminator`,
  `ansi --escape ...`, `char nul`, `char tab`, `char space`) over raw escape or
  control literals (`"\e"`, `"\u{0}"`, `"\t"`).
- Keep helper `const` bindings local to the function that uses them rather than
  at module top level when they aren't shared across the module.
- Prefer `items` and `into record` over `transpose` when building or reshaping
  records.

# General Style Rules

- Avoid overly defensive or fuzzy parsing (`try`, redundant `uniq-by`, fallback
  checks for impossible states) when strict, spec-correct logic works.
- Keep helper functions focused on one concern; do consumer-specific
  sanitization at the call site, not inside a generic query/parser helper.
