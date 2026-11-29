{
  perSystem =
    { pkgs, ... }:
    {
      packages.kotlin-lsp = pkgs.callPackage (
        {
          lib,
          stdenv,
          stdenvNoCC,
          fetchurl,
          makeWrapper,
          unzip,
          autoPatchelfHook,
          zlib,
        }:
        let
          inherit (lib.attrsets) attrNames;
          inherit (lib.lists) optional optionals singleton;
          inherit (lib.strings) optionalString;

          hashes = {
            aarch64-darwin = "db72f02b4a70936133d66ffbe7540bbed1da3740ab4822dc6684edd04e51b296";
            aarch64-linux = "a31835754904fb6286a974bb415edbde971a19fb81646fd431601f57cf33ff52";
            x86_64-linux = "0232cf959ff59e138c7ce2e8665018ca4622cad1088d63aa727e5b4f6ce73717";
          };
        in
        stdenvNoCC.mkDerivation (finalAttrs: {
          pname = "kotlin-lsp";
          version = "271.3588.0";

          src = fetchurl {
            url = "https://download.jetbrains.com/language-server/kotlin-server/${finalAttrs.version}/${finalAttrs.sourceRoot}${optionalString stdenv.hostPlatform.isAarch64 "-aarch64"}.${
              if stdenv.hostPlatform.isDarwin then "sit" else "tar.gz"
            }";
            sha256 = hashes.${stdenv.hostPlatform.system};
          };

          strictDeps = true;
          dontBuild = true;
          dontStrip = true;

          nativeBuildInputs =
            singleton makeWrapper
            ++ optional stdenv.hostPlatform.isDarwin unzip
            ++ optional stdenv.hostPlatform.isLinux autoPatchelfHook;

          buildInputs = optionals stdenv.hostPlatform.isLinux [
            stdenv.cc.cc.lib
            zlib
          ];

          # Upstream sets java.awt.headless=true. Skip the bundled JBR's desktop and audio dependencies.
          autoPatchelfIgnoreMissingDeps = optionals stdenv.hostPlatform.isLinux [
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
          unpackPhase = optionalString stdenv.hostPlatform.isDarwin /* bash */ ''
            runHook preUnpack

            unzip -q "$src"

            runHook postUnpack
          '';

          installPhase = /* bash */ ''
            runHook preInstall

            mkdir --parents "$out/libexec/kotlin-lsp" "$out/bin"
            cp --archive . "$out/libexec/kotlin-lsp/"
            chmod +x "$out/libexec/kotlin-lsp/bin/"{intellij-server,lsp-router,restarter}

            makeWrapper "$out/libexec/kotlin-lsp/bin/intellij-server" "$out/bin/kotlin-lsp"

            runHook postInstall
          '';

          meta = {
            description = "Official Kotlin language server from JetBrains";
            homepage = "https://github.com/Kotlin/kotlin-lsp";
            license = lib.licenses.asl20;
            platforms = attrNames hashes;
            mainProgram = "kotlin-lsp";
            sourceProvenance = singleton lib.sourceTypes.binaryNativeCode;
          };
        })
      ) { };
    };
}
