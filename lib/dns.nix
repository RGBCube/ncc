{ self }:
let
  inherit (self.attrsets)
    attrValues
    mapAttrs
    ;
  inherit (self.lists) all concatLists reverseList;
  inherit (self.strings) concatStringsSep match;
  inherit (self.trivial) const;
  inherit (self.types)
    addCheck
    listOf
    str
    ;
  inherit (self.types.dns) label;
in
{
  dns.foldTree =
    function:
    let
      walk = node: function node (node._CHILDREN |> mapAttrs (const walk));
    in
    walk;

  dns.concatMapTree =
    function: self.dns.foldTree (node: children: function node ++ concatLists (attrValues children));

  types.dns.label =
    addCheck str (
      label: match "(\\*|[A-Za-z0-9_]|[A-Za-z0-9_][A-Za-z0-9_-]{0,61}[A-Za-z0-9_])" label != null
    )
    // {
      description = "DNS label";
    };

  # Names are stored as absolute, root-first label paths. Root is [ ].
  types.dns.name =
    addCheck (listOf label)
      # Check inner items eagerly rather than lazily.
      (labels: labels |> all label.check)
    // {
      description = "DNS name as a root-first label path";
      render = labels: "${labels |> reverseList |> concatStringsSep "."}.";
    };

}
