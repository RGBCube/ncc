{ self }:
let
  inherit (self.attrsets) unionOfDisjoint;
  inherit (self.options) mkOption;
  inherit (self.types) submodule;
in
{
  options.getChildOptions = { type, loc, ... }: type.getSubOptions loc;

  options.mkSubmoduleOption =
    attrs: module:
    mkOption
    <| unionOfDisjoint attrs {
      type = submodule module;
    };
}
