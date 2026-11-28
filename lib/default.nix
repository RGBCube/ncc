lib:
let
  inherit (lib.attrsets) recursiveUpdate;
  inherit (lib.filesystem) baseNameOf listFilesRecursive;
  inherit (lib.lists) filter foldl' map;
  inherit (lib.strings) hasSuffix;
in
lib.extend (
  final: prev:
  listFilesRecursive ./.
  |> filter (file: file != ./default.nix)
  |> filter (file: hasSuffix ".nix" <| baseNameOf file)
  |> map (file: import file { self = final; })
  |> foldl' recursiveUpdate prev
)
