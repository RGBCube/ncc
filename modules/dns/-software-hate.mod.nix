{
  config,
  self,
  lib,
  ...
}:
let
  inherit (lib.lists) singleton;
in
{
  flake.dns.software.hate =
    { config, ... }:
    {
      SOA = {
        mname = config.ns."0".FQDN;
        rname = config.FQDN ++ singleton "hostmaster";
        serial = 2026111500; # Bump on EVERY edit (YYYYMMDDnn).
        refresh = "2h"; # Consulted only by secondaries.
        retry = "15m"; # Consulted only by secondaries.
        expire = "2w"; # Secondary stops serving after this long unreachable.
        minimum = "1h"; # Negative-cache TTL.
      };

      # Friendly alias for the primary.
      ns.CNAME = config.ns."0".FQDN;
    };

  commonModules.resolver = config.commonModules.resolver-software-hate;
  commonModules.resolver-software-hate =
    { lib, pkgs, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      system.services.resolver.hickory-dns.zones =
        singleton self.legacyPackages.${pkgs.stdenv.hostPlatform.system}.dns.software.hate;
    };
}
