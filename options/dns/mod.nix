{
  flake-parts-lib,
  lib,
  self,
  ...
}@toplevelInputs:
let
  inherit (flake-parts-lib) mkTransposedPerSystemModule;
  inherit (lib.attrsets)
    attrNames
    mapAttrs
    removeAttrs
    unionOfDisjoint
    ;
  inherit (lib.dns) foldTree;
  inherit (lib.lists) all removePrefix singleton;
  inherit (lib.options) getChildOptions mkOption mkSubmoduleOption;
  inherit (lib.strings) match;
  inherit (lib.trivial) const isFunction;
  inherit (lib.types)
    addCheck
    attrsOf
    lazyAttrsOf
    raw
    ;
  inherit (lib.types.dns) name;
in
{
  options.flake.dns =
    mkSubmoduleOption
      {
        default = { };
        # TODO: description.
      }
      (
        {
          _prefix,
          config,
          options,
          ...
        }:
        {
          # Child labels are lowercase, so an uppercase label here is a typo'd record type (like AAA) rather than a subdomain.
          freeformType =
            addCheck (attrsOf (getChildOptions toplevelInputs.options.flake).dns.type) (
              children: children |> attrNames |> all (label: match ".*[A-Z].*" label == null)
            )
            // {
              description = "DNS name trie with lowercase labels";
            };

          options.FQDN = mkOption {
            readOnly = true;
            type = name;
            description = "The absolute name of this node as a root-first label path.";
            default = _prefix |> removePrefix (getChildOptions toplevelInputs.options.flake).dns.loc;
          };

          options._CHILDREN = mkOption {
            internal = true;
            readOnly = true;
            type = lazyAttrsOf raw;
            description = "This node stripped of all its records, keeping only children.";
            default = removeAttrs config (attrNames options);
          };
        }
      );

  imports =
    singleton
    <| mkTransposedPerSystemModule {
      name = "dnsFor";
      file = ./mod.nix;
      option = mkOption {
        type = raw;
        description = "The DNS name trie with per-system functions evaluated.";
      };
    };

  config.perSystem =
    { config, ... }:
    let
      forSystem = value: if isFunction value then value config.allModuleArgs else value;
    in
    {
      dnsFor =
        self.dns
        |> foldTree (
          node: children:
          (node |> mapAttrs (const forSystem))
          // unionOfDisjoint children {
            _CHILDREN = children;
          }
        );
    };
}
