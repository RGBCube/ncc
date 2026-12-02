{
  inputs,
  lib,
  self,
  ...
}:
let
  inherit (lib.attrsets)
    attrNames
    genAttrs
    getAttr
    optionalAttrs
    recursiveUpdate
    ;
  inherit (lib.filesystem) dirOf;
  inherit (lib.fixedPoints) fix;
  inherit (lib.generators) toBazelrc;
  inherit (lib.lists) optionals;
  inherit (lib.meta) getExe getExe';
  inherit (lib.modules) mkIf;
  inherit (lib.options) mkOption mkSubmoduleOption;
  inherit (lib.trivial) const flip;
  inherit (lib.types)
    anything
    attrsOf
    bool
    listOf
    nullOr
    package
    path
    submodule
    ;
  inherit (lib.types.dns) name;
in
{
  options.flake.dns = mkSubmoduleOption { } (
    { config, options, ... }:
    {
      options.BAZEL = mkOption {
        type =
          nullOr
          <| submodule {
            options.buildFile = mkOption {
              type = path;
              description = "Path to the package's BUILD.bazel file.";
            };

            options.android = mkOption {
              type = bool;
              default = false;
              description = "Whether to include the Android SDK, JDK, and Android worker flags.";
            };

            options.extraBazelrc = mkOption {
              type = attrsOf anything;
              default = { };
              description = "Additional structured Bazel rc flags merged into the generated bazelrc.";
            };

            options.extraPackages = mkOption {
              type = listOf package;
              default = [ ];
              description = "Additional packages included in the devShell.";
            };

            options.extraEnv = mkOption {
              type = attrsOf anything;
              default = { };
              description = "Additional environment variables set in the devShell.";
            };
          };
        default = null;
        description = "Bazel package configuration for this node.";
      };

      config = mkIf (options.BAZEL.value != null) {
        SHELL =
          { pkgs, system, ... }:
          let
            androidSdk =
              {
                inherit system;
                config = {
                  allowUnfree = true;
                  android_sdk.accept_license = true;
                };
              }
              |> import inputs.nixpkgs
              |> getAttr "androidenv"
              |> (
                { composeAndroidPackages, ... }:
                composeAndroidPackages {
                  includeCmake = false;
                  includeEmulator = false;
                  includeNDK = false;
                  includeSources = false;
                  includeSystemImages = false;
                }
              )
              |> getAttr "androidsdk";

            androidEnv = optionalAttrs config.BAZEL.android {
              ANDROID_HOME = "${androidSdk}/libexec/android-sdk";
              ANDROID_SDK_ROOT = androidEnv.ANDROID_HOME;
              JAVA_HOME = "${pkgs.jdk.home}";
            };

            bazelRc =
              # Curated Bazel 9 defaults based on bazel-contrib/bazelrc-preset.bzl.
              {
                common.build_runfile_links = false;
                common.enable_platform_specific_config = true;
                common.experimental_check_external_repository_files = false;
                common.experimental_fetch_all_coverage_outputs = true;
                common.heap_dump_on_oom = true;
                common.incompatible_default_to_explicit_init_py = true;
                common.incompatible_enforce_starlark_utf8 = "error";
                common.incompatible_modify_execution_info_additive = true;
                common.module_mirrors = "https://bcr.cloudflaremirrors.com";
                common.remote_upload_local_results = false;
                common.reuse_sandbox_directories = true;
                common.sandbox_default_allow_network = false;
                common.show_result = 20;
                common.test_output = "errors";

                common.repo_env.DO_NOT_TRACK = 1;
                common.repo_env.JAVA_HOME = "../bazel_tools/jdk";

                "common:ci".announce_rc = true;
                "common:ci".color = "yes";
                "common:ci".curses = "yes";
                "common:ci".grpc_keepalive_time = "30s";
                "common:ci".lockfile_mode = "error";
                "common:ci".remote_download_outputs = "minimal";
                "common:ci".remote_local_fallback = true;
                "common:ci".remote_timeout = 3600;
                "common:ci".remote_upload_local_results = true;
                "common:ci".show_progress_rate_limit = 60;
                "common:ci".show_timestamps = true;
                "common:ci".terminal_columns = 143;

                "test:ci".flaky_test_attempts = 2;
                "test:ci".test_summary = "terse";

                "common:debug".cache_test_results = false;
                "common:debug".test_output = "streamed";
                "common:debug".test_strategy = "exclusive";
                "common:debug".test_timeout = 9999;

                "common:ruleset".check_direct_dependencies = "off";
              }
              |> flip recursiveUpdate {
                common.per_file_copt = "external/.*@-w";
                common.host_per_file_copt = "external/.*@-w";

                common.repo_env.BAZEL_DO_NOT_DETECT_CPP_TOOLCHAIN = 1;
                common.repository_cache = "~/.cache/bazel/repo";
                common.repo_contents_cache = "~/.cache/bazel/contents";

                build.disk_cache = "~/.cache/bazel/disk";
                build.experimental_disk_cache_gc_max_size = "20G";
                build.experimental_disk_cache_gc_max_age = "30d";
              }
              |> flip recursiveUpdate (
                optionalAttrs config.BAZEL.android
                <| fix (androidRc: {
                  common.repo_env = androidEnv;

                  build.java_language_version = 21;
                  build.tool_java_language_version = 21;
                  build.java_runtime_version = "local_jdk";
                  build.tool_java_runtime_version = "local_jdk";

                  build.internal_persistent_busybox_tools = true;
                  build.internal_persistent_multiplex_busybox_tools = true;
                  build.internal_persistent_android_dex_desugar = true;
                  build.internal_persistent_multiplex_android_dex_desugar = true;

                  build.modify_execution_info = genAttrs [
                    "AARGenerator"
                    "Aapt2Optimize"
                    "AaptPackage"
                    "AndroidAapt2"
                    "AndroidAssetMerger"
                    "AndroidCompiledResourceMerger"
                    "AndroidManifestMerger"
                    "AndroidResourceCompiler"
                    "AndroidResourceLink"
                    "AndroidResourceMerger"
                    "AndroidResourceParser"
                    "AndroidResourceValidator"
                    "ManifestMerger"
                    "RClassGenerator"
                  ] (const "+supports-multiplex-workers");

                  build.strategy = genAttrs (
                    attrNames androidRc.build.modify_execution_info
                    ++ [
                      "Desugar"
                      "DexBuilder"
                      "GenerateDataBindingBaseClasses"
                      "ProcessDatabinding"
                    ]
                  ) (const "worker");
                })
              )
              |> flip recursiveUpdate config.BAZEL.extraBazelrc
              |> toBazelrc
              |> pkgs.writeText "${name.render config.FQDN}bazelrc";
          in
          pkgs.mkShellNoCC {
            packages = [
              (pkgs.writeShellScriptBin "bazel" /* bash */ ''
                exec ${getExe pkgs.bazel_9} --bazelrc=${bazelRc} "$@"
              '')
              pkgs.bazel-buildtools
            ]
            ++ optionals config.BAZEL.android [
              pkgs.jdk
              androidSdk
            ]
            ++ config.BAZEL.extraPackages;

            env = androidEnv // config.BAZEL.extraEnv;
          };

        check.bazel-fmt.CHECK =
          { pkgs, ... }:
          pkgs.runCommand (config.check.bazel-fmt.FQDN |> name.render) { } /* bash */ ''
            ${getExe' pkgs.bazel-buildtools "buildifier"} --mode=check -r ${dirOf config.BAZEL.buildFile} ${self}/BUILD.bazel ${self}/MODULE.bazel ${self}/REPO.bazel
            touch "$out"
          '';
      };
    }
  );
}
