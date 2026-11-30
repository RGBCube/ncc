{ lib, ... }:
let
  inherit (lib.attrsets)
    attrValues
    intersectAttrs
    unionOfDisjoint
    ;
  inherit (lib.dns) foldTree;
  inherit (lib.lists) singleton;
  inherit (lib.options) mkOption mkSubmoduleOption;
  inherit (lib.types) functionTo package;
  inherit (lib.types.dns) name;
in
{
  options.flake.dns = mkSubmoduleOption { } {
    options.PACKAGE = mkOption {
      type = functionTo package;
      default = { pkgs, ... }: pkgs.emptyDirectory;
      description = "Package built for this node.";
    };

    options.SHELL = mkOption {
      type = functionTo package;
      default = { pkgs, ... }: pkgs.emptyDirectory;
      description = "Development shell for this node.";
    };

    options.CHECK = mkOption {
      type = functionTo package;
      default = { pkgs, ... }: pkgs.emptyDirectory;
      description = "Check for this node.";
    };
  };

  config.perSystem =
    { config, pkgs, ... }:
    let
      mkNode =
        children: derivation:
        derivation
        |> intersectAttrs {
          drvPath = { };
          meta = { };
          name = { };
          outPath = { };
          outputName = { };
          type = { };
        }
        |> unionOfDisjoint (
          unionOfDisjoint children {
            _CHILDREN = children;
          }
        );
    in
    {
      packages.dns = config.dnsFor |> foldTree (node: children: node.PACKAGE |> mkNode children);

      devShells.dns = config.dnsFor |> foldTree (node: children: node.SHELL |> mkNode children);

      checks.dns =
        config.dnsFor
        |> foldTree (
          node: children:
          singleton node.CHECK ++ attrValues children
          |> pkgs.linkFarmFromDrvs (node.FQDN ++ singleton "check" |> name.render)
          |> mkNode children
        );
    };
}
