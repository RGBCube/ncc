{ lib, ... }:
let
  inherit (lib.attrsets) attrNames;
  inherit (lib.lists)
    last
    optional
    optionals
    singleton
    ;
  inherit (lib.strings) optionalString;

  hashes = {
    aarch64-darwin = "db72f02b4a70936133d66ffbe7540bbed1da3740ab4822dc6684edd04e51b296";
    aarch64-linux = "a31835754904fb6286a974bb415edbde971a19fb81646fd431601f57cf33ff52";
    x86_64-linux = "0232cf959ff59e138c7ce2e8665018ca4622cad1088d63aa727e5b4f6ce73717";
  };
in
{
  flake.dns.com.jetbrains.kotlin-lsp =
    { config, ... }:
    {
      PACKAGE =
        { pkgs, ... }:
        pkgs.stdenvNoCC.mkDerivation (finalAttrs: {
          pname = last config.FQDN;
          version = "271.3588.0";

          src = pkgs.fetchurl {
            url = "https://download.jetbrains.com/language-server/kotlin-server/${finalAttrs.version}/${finalAttrs.sourceRoot}${optionalString pkgs.stdenv.hostPlatform.isAarch64 "-aarch64"}.${
              if pkgs.stdenv.hostPlatform.isDarwin then "sit" else "tar.gz"
            }";
            sha256 = hashes.${pkgs.stdenv.hostPlatform.system};
          };

          strictDeps = true;
          dontBuild = true;
          dontStrip = true;

          nativeBuildInputs =
            singleton pkgs.makeWrapper
            ++ optional pkgs.stdenv.hostPlatform.isDarwin pkgs.unzip
            ++ optional pkgs.stdenv.hostPlatform.isLinux pkgs.autoPatchelfHook;

          buildInputs = optionals pkgs.stdenv.hostPlatform.isLinux [
            pkgs.stdenv.cc.cc.lib
            pkgs.zlib
          ];

          # Upstream sets java.awt.headless=true. Skip the bundled JBR's desktop and audio dependencies.
          autoPatchelfIgnoreMissingDeps = optionals pkgs.stdenv.hostPlatform.isLinux [
            "libasound.so.2"
            "libfreetype.so.6"
            "libwayland-client.so.0"
            "libwayland-cursor.so.0"
            "libX11.so.6"
            "libXext.so.6"
            "libXi.so.6"
            "libxkbcommon.so.0"
            "libXrender.so.1"
            "libXtst.so.6"
          ];

          sourceRoot = "kotlin-server-${finalAttrs.version}";
          unpackPhase = optionalString pkgs.stdenv.hostPlatform.isDarwin /* bash */ ''
            runHook preUnpack

            unzip -q "$src"

            runHook postUnpack
          '';

          installPhase = /* bash */ ''
            runHook preInstall

            mkdir --parents "$out/libexec/$pname" "$out/bin"
            cp --archive . "$out/libexec/$pname/"
            chmod +x "$out/libexec/$pname/bin/"{intellij-server,lsp-router,restarter}

            makeWrapper "$out/libexec/$pname/bin/intellij-server" "$out/bin/$pname"

            runHook postInstall
          '';

          meta = {
            description = "Official Kotlin language server from JetBrains";
            homepage = "https://github.com/Kotlin/kotlin-lsp";
            license = lib.licenses.asl20;
            platforms = attrNames hashes;
            mainProgram = finalAttrs.pname;
            sourceProvenance = singleton lib.sourceTypes.binaryNativeCode;
          };
        });
    };
}
