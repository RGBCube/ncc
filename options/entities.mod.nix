{ lib, ... }:
let
  inherit (lib.options) mkOption;
  inherit (lib.types)
    lazyAttrsOf
    bool
    listOf
    str
    submodule
    ;
in
{
  options.flake.people = mkOption {
    type =
      lazyAttrsOf
      <| submodule (
        { name, ... }:
        {
          options = {
            name = mkOption {
              type = str;
              default = name;
              description = "Display name.";
            };

            email = mkOption {
              type = str;
              description = "Primary email address.";
            };

            admin = mkOption {
              type = bool;
              default = false;
              description = "Whether this person is an administrator.";
            };

            ssh.key = mkOption {
              type = str;
              description = "SSH public key.";
            };

            fido2-credentials = mkOption {
              type = listOf str;
              default = [ ];
              description = "PAM U2F credentials.";
            };
          };
        }
      );
    default = { };
    description = "People?";
  };
}
