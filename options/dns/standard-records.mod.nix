{ lib, ... }:
let
  inherit (lib.fixedPoints) fix;
  inherit (lib.attrsets)
    attrByPath
    filterAttrs
    mapAttrsToList
    unionOfDisjoint
    ;
  inherit (lib.lists)
    concatLists
    concatMap
    drop
    filter
    length
    map
    optionals
    singleton
    take
    toList
    ;
  inherit (lib.options) mkOption mkSubmoduleOption;
  inherit (lib.strings)
    concatLines
    concatStringsSep
    escape
    stringLength
    substring
    ;
  inherit (lib.trivial)
    id
    isFunction
    throwIf
    warnIf
    ;
  inherit (lib.types)
    attrsOf
    addCheck
    enum
    bool
    coercedTo
    either
    functionTo
    int
    ints
    listOf
    oneOf
    raw
    str
    submodule
    ;
  inherit (lib.types.dns) name;

  forSystem = arguments: value: if isFunction value then value arguments else value;

  quote = value: ''"${escape [ ''"'' "\\" ] value}"'';

  weight =
    flag: bit:
    if !flag then
      0
    else if bit == 0 then
      1
    else
      2 * weight flag (bit - 1);

  types.rrset =
    rdataAttrs:
    coercedTo raw (
      value: if value._type or "" == "rrset" then removeAttrs value [ "_type" ] else { rdata = value; }
    )
    <| submodule {
      options.ttl = mkOption {
        type = str;
        default = "1h";
        description = "The time to live.";
      };
      options.class = mkOption {
        type = enum [
          "IN"
          "CH"
          "HS"
        ];
        default = "IN";
        description = "The DNS class.";
      };
      options.rdata = mkOption <| unionOfDisjoint rdataAttrs { description = "The data."; };
    };

  mkOption' =
    rest: type: description:
    mkOption (rest // { inherit type description; });

  mkRecord =
    {
      description,
      elementType,
      plural,
      rdata,
    }:
    let
      type = types.rrset {
        type =
          coercedTo (
            # An empty list means no records, not a single root name.
            addCheck raw (value: value != [ ] && elementType.check value)
            // {
              inherit (elementType) description;
            }
          ) singleton
          <| listOf elementType;

        apply = items: throwIf (!plural && length items > 1) "Expected at most one RDATA item." items;
      };
    in
    mkOption {
      inherit description;
      type = either (functionTo type) type;
      default = [ ];
    }
    // {
      _rdata = rdata;
    };

  mkStringRecord =
    {
      plural ? true,
      rdata ? id,
    }:
    description:
    mkRecord {
      inherit description plural rdata;
      elementType = str;
    };

  mkNameRecord =
    {
      plural ? true,
      rdata ? name.render,
    }:
    description:
    mkRecord {
      inherit description plural rdata;
      elementType = name;
    };

  mkAttrRecord =
    {
      plural ? true,
    }:
    description: options: rdata:
    mkRecord {
      inherit description plural rdata;
      elementType = submodule { inherit options; };
    };

in
{
  options.flake.dns = mkSubmoduleOption { } (
    { config, options, ... }:
    fix (self: {
      options.A = mkStringRecord { } "IPv4 Address record.";

      options.AAAA = mkStringRecord { } "IPv6 Address record.";

      options.ANAME = mkNameRecord { plural = false; } "Address-specific DNS aliases.";

      options.CAA =
        mkAttrRecord { } "Certification Authority Authorization."
          {
            issuerCritical =
              mkOption' { } bool
                "Indicates that the corresponding property tag MUST be understood if the semantics of the CAA record are to be correctly interpreted by an issuer.";
            reservedFlags =
              mkOption' { } (ints.between 0 127)
                "The flags of the record minus the issuer critical flag.";
            tag = mkOption' { } str "The property tag.";
            value = mkOption' { } str "The raw value of the CAA record.";
          }
          (
            self:
            "${toString <| weight self.issuerCritical 7 + self.reservedFlags} ${self.tag} ${quote self.value}"
          );

      options.CERT =
        mkAttrRecord { } "Storing Certificates in the Domain Name System (DNS)."
          {
            type = mkOption' { } ints.u16 "The CERT type.";
            keyTag = mkOption' { } ints.u16 "The CERT key tag.";
            algorithm = mkOption' { } ints.u8 "The CERT algorithm.";
            certificate = mkOption' { } str "The CERT record data.";
          }
          (
            self: "${toString self.type} ${toString self.keyTag} ${toString self.algorithm} ${self.certificate}"
          );

      options.CNAME = mkNameRecord { plural = false; } "Canonical name record.";

      options.CSYNC =
        mkAttrRecord { } "Child-to-parent synchronization record."
          {
            serial = mkOption' { } ints.u32 "A copy of the 32-bit SOA serial number from the child zone.";
            immediate = mkOption' { } bool "The immediate flag.";
            soaMinimum = mkOption' { } bool "The soaminimum flag.";
            types =
              mkOption' { } (listOf str)
                "Indicates the record types to be processed by the parental agent.";
          }
          (
            self:
            concatStringsSep " "
            <|
              [
                (toString self.serial)
                (toString <| weight self.immediate 0 + weight self.soaMinimum 1)
              ]
              ++ self.types
          );

      options.DS =
        mkAttrRecord { } "Delegation signer."
          {
            keyTag = mkOption' { } ints.u16 "Lists the key tag of the DNSKEY RR referred to by the DS record.";
            algorithm =
              mkOption' { } ints.u8
                "Lists the algorithm number of the DNSKEY RR referred to by the DS record.";
            digestType = mkOption' { } ints.u8 "Identifies the algorithm used to construct the digest.";
            digest = mkOption' { } str "A digest of the DNSKEY RR referred to by the DS record.";
          }
          (
            self:
            "${toString self.keyTag} ${toString self.algorithm} ${toString self.digestType} ${self.digest}"
          );

      options.HINFO = mkAttrRecord { } "Host information." {
        cpu = mkOption' { } str "A character-string which specifies the CPU type.";
        os = mkOption' { } str "A character-string which specifies the operating system type.";
      } (self: "${quote self.cpu} ${quote self.os}");

      options.HTTPS = self.options.SVCB;

      options.MX = mkAttrRecord { } "Mail exchange record." {
        preference =
          mkOption' { } ints.u16
            "A 16 bit integer which specifies the preference given to this RR among others at the same owner. Lower values are preferred.";
        exchange =
          mkOption' { } name
            "A domain-name which specifies a host willing to act as a mail exchange for the owner name.";
      } (self: "${toString self.preference} ${name.render self.exchange}");

      options.NAPTR =
        mkAttrRecord { } "Naming Authority Pointer."
          {
            order =
              mkOption' { } ints.u16
                "A 16-bit unsigned integer specifying the order in which the NAPTR records MUST be processed. The ordering is from lowest to highest.";
            preference =
              mkOption' { } ints.u16
                "A 16-bit unsigned integer that specifies the order in which NAPTR records with equal Order values SHOULD be processed, low numbers being processed before high numbers.";
            flags =
              mkOption' { } str
                "A character-string containing flags to control aspects of the rewriting and interpretation of the fields in the record.";
            services =
              mkOption' { } str
                "A character-string that specifies the Service Parameters applicable to this delegation path.";
            regexp =
              mkOption' { } str
                "A character-string containing a substitution expression that is applied to the original string held by the client in order to construct the next domain name to lookup.";
            replacement =
              mkOption' { } name
                "A domain-name which is the next domain-name to query for depending on the potential values found in the flags field.";
          }
          (
            self:
            "${toString self.order} ${toString self.preference} ${quote self.flags} ${quote self.services} ${quote self.regexp} ${name.render self.replacement}"
          );

      options.NS = mkNameRecord { } "Name server record.";

      options.OPENPGPKEY = mkStringRecord { } "OpenPGP public key.";

      options.PTR = mkNameRecord { } "Pointer record.";

      options.SMIMEA = self.options.TLSA;

      options.SOA =
        mkAttrRecord { plural = false; } "Start of [a zone of] authority record."
          {
            mname =
              mkOption' { } name
                "The domain-name of the name server that was the original or primary source of data for this zone.";
            rname =
              mkOption' { } name
                "A domain-name which specifies the mailbox of the person responsible for this zone.";
            serial =
              mkOption' { } ints.u32
                "The unsigned 32 bit version number of the original copy of the zone.";
            refresh = mkOption' { } str "A 32 bit time interval before the zone should be refreshed.";
            retry =
              mkOption' { } str
                "A 32 bit time interval that should elapse before a failed refresh should be retried.";
            expire =
              mkOption' { } str
                "A 32 bit time value that specifies the upper limit on the time interval that can elapse before the zone is no longer authoritative.";
            minimum =
              mkOption' { } str
                "The unsigned 32 bit minimum TTL field that should be exported with any RR from this zone.";
          }
          (
            self:
            "${name.render self.mname} ${name.render self.rname} ${toString self.serial} ${self.refresh} ${self.retry} ${self.expire} ${self.minimum}"
          );

      options.SRV =
        mkAttrRecord { } "Service locator."
          {
            priority = mkOption' { } ints.u16 "The priority of this target host.";
            weight =
              mkOption' { } ints.u16
                "A server selection mechanism. The weight field specifies a relative weight for entries with the same priority.";
            port = mkOption' { } ints.u16 "The port on this target host of this service.";
            target = mkOption' { } name "The domain name of the target host.";
          }
          (
            self:
            "${toString self.priority} ${toString self.weight} ${toString self.port} ${name.render self.target}"
          );

      options.SSHFP = mkAttrRecord { } "SSH Public Key Fingerprint." {
        algorithm = mkOption' { } ints.u8 "The SSH public key algorithm.";
        fingerprintType = mkOption' { } ints.u8 "The fingerprint type to use.";
        fingerprint = mkOption' { } str "The fingerprint of the public key.";
      } (self: "${toString self.algorithm} ${toString self.fingerprintType} ${self.fingerprint}");

      options.SVCB =
        mkAttrRecord { } "DNS SVCB and HTTPS RRs."
          {
            priority =
              mkOption' { } ints.u16
                "When SvcPriority is 0 the SVCB record is in AliasMode. Otherwise, it is in ServiceMode.";
            target =
              mkOption' { } name
                "The domain name of either the alias target (for AliasMode) or the alternative endpoint (for ServiceMode).";
            parameters = mkOption' { default = { }; } (
              attrsOf
              <| oneOf [
                int
                str
                (listOf str)
              ]
            ) "A set of key=value pairs describing the alternative endpoint at TargetName.";
          }
          (
            self:
            [
              (toString self.priority)
              (name.render self.target)
            ]
            ++ (
              self.parameters
              |> mapAttrsToList (
                key: value:
                "${key}=${
                  toList value
                  |> map toString
                  |> concatStringsSep ","
                  |> quote
                }"
              )
            )
            |> concatStringsSep " "
          );

      options.TLSA = mkAttrRecord { } "Certificate association." {
        usage =
          mkOption' { } ints.u8
            "Specifies the provided association that will be used to match the certificate presented in the TLS handshake.";
        selector =
          mkOption' { } ints.u8
            "Specifies which part of the TLS certificate presented by the server will be matched against the association data.";
        matching = mkOption' { } ints.u8 "Specifies how the certificate association is presented.";
        data = mkOption' { } str "Binary data for validating the cert.";
      } (self: "${toString self.usage} ${toString self.selector} ${toString self.matching} ${self.data}");

      options.TXT = mkStringRecord {
        rdata =
          value:
          value
          # A character-string holds at most 255 bytes, longer values are carried as
          # multiple character-strings in one record. Readers join them back together.
          |> fix (
            chunk: rest:
            if stringLength rest <= 255 then
              singleton rest
            else
              singleton (substring 0 255 rest) ++ chunk (substring 255 (stringLength rest - 255) rest)
          )
          |> map quote
          |> concatStringsSep " ";
      } "Text record.";

      options.RECORDS = mkOption {
        readOnly = true;
        type =
          functionTo
          <| listOf
          <| submodule {
            imports = (types.rrset { type = str; }).getSubModules;

            options.owner = mkOption' { } name "The absolute owner name as a root-first label path.";
            options.type = mkOption' { } str "The DNS record type.";
          };
        description = "Every record owned by this node.";
        default =
          arguments:
          let
            s = forSystem arguments;
          in
          config
          |> filterAttrs (optionName: _: options ? ${optionName}._rdata)
          |> mapAttrsToList (
            type: value:
            let
              rrset = s value;
            in
            rrset.rdata
            |> map (rdata: {
              owner = config.FQDN;
              inherit type;

              inherit (rrset) class ttl;
              rdata = options.${type}._rdata rdata;
            })
          )
          |> concatLists
          |> (
            records:
            # A CNAME forbids any other data at its name.
            if (s config.CNAME).rdata != [ ] && length records > 1 then
              throw "The name ${name.render config.FQDN} declares a CNAME record next to other records."
            else
              records
          );
      };

      options.ZONE_RECORDS = mkOption {
        readOnly = true;
        type = self.options.RECORDS.type;
        description = "Every record in this zone.";
        default =
          arguments:
          let
            s = forSystem arguments;

            walk =
              currentNode:
              (s currentNode.RECORDS |> filter (entry: entry.type != "DS"))
              ++ (
                currentNode._CHILDREN
                |> mapAttrsToList (
                  _: childNode:
                  if (s childNode.SOA).rdata == [ ] then
                    walk childNode
                    ++ optionals ((s childNode.NS).rdata != [ ]) (
                      s childNode.RECORDS |> filter (entry: entry.type == "DS")
                    )
                  else
                    # childNode is a new zone. This expression is for records to the parent,
                    # so only take the parts required for delegation. Which are NS records
                    # and A/AAAA of the targets of those NS records.

                    # All NS and DS records
                    (s childNode.RECORDS |> filter (entry: entry.type == "NS" || entry.type == "DS"))

                    # All NS records' A and AAAA contents.
                    ++ (
                      (s childNode.NS).rdata
                      |> concatMap (
                        nsName:
                        # Only if ns contents are in-bailiwick.
                        optionals (take (length childNode.FQDN) nsName == childNode.FQDN) (
                          (childNode |> attrByPath (nsName |> drop (length childNode.FQDN)) { }).RECORDS or [ ]
                          |> s
                          |> filter ({ type, ... }: type == "A" || type == "AAAA")
                          |> (
                            glue:
                            # Without glue this delegation can never resolve, its
                            # addresses are only reachable through the delegation itself.
                            if glue == [ ] then
                              throw "The in-bailiwick name server ${name.render nsName} of the delegated zone ${name.render childNode.FQDN} has no A or AAAA records to use as glue."
                            else
                              glue
                          )
                        )
                      )
                    )
                )
                |> concatLists
              );
          in
          walk config
          |> warnIf (
            (s config.SOA).rdata == [ ]
          ) "records of zone '${name.render config.FQDN}' which does not declare an authority were evaluated"
          |> throwIf (
            (s config.SOA).rdata != [ ] && (s config.NS).rdata == [ ]
          ) "zone '${name.render config.FQDN}' declares a SOA but no NS records.";
      };

      options.ZONE_RECORDS_RENDERED = mkOption {
        readOnly = true;
        type = functionTo str;
        description = "The BIND zone file body for this zone.";
        default =
          arguments:
          config.ZONE_RECORDS
          |> forSystem arguments
          |> map (
            entry: "${name.render entry.owner} ${entry.ttl} ${entry.class} ${entry.type} ${entry.rdata}"
          )
          |> concatLines;
      };
    })
  );
}
