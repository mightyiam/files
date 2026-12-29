{
  flake-parts-lib,
  lib,
  self,
  ...
}:
{
  options.perSystem = flake-parts-lib.mkPerSystemOption (
    psArgs@{ pkgs, ... }:
    let
      cfg = psArgs.config.files;

      checkScript =
        pkgs.writers.writeNu "flake-files-check"
          # nu
          ''
            let failures = open $env.files | each {|file|
              let filePath = $env.gitToplevel | path join $file.path
              if not ($filePath | path exists) {
                return $"files: ($filePath) not found — consider running the files writer"
              }

              let type = $filePath | path type
              if ($type != 'file') {
                return $"files: ($filePath) not a regular file, but a ($type)"
              }

              let diff = do { difft --exit-code --display inline $filePath $file.source } | complete
              if $diff.exit_code != 0 {
                let msg = $"files: ($filePath) differs from its configured contents — consider running the files writer"
                let out = $diff.stdout | str trim --right
                if ($out | is-not-empty) {
                  return $"($out)\n($msg)"
                }
                return $msg
              }

              if $file.mode != null {
                let expect_exec = (($file.mode | into int --radix 8) bit-and 0o100) != 0
                let is_exec = ((ls -l $filePath | get 0.mode | split chars | get 2) in ["x" "s"])
                if $expect_exec != $is_exec {
                  return $"files: ($filePath) executable bit mismatch for mode ($file.mode) \(expected ($expect_exec), got ($is_exec)\) — consider running the files writer"
                }
              }

              null
            } | compact

            if ($failures | is-not-empty) {
              print --stderr ($failures | str join "\n\n")
              exit 1
            }
            touch $env.out
          '';

      mkCheck =
        name: files:
        pkgs.runCommandLocal name {
          nativeBuildInputs = [ pkgs.difftastic ];
          env = {
            gitToplevel = "${cfg.gitToplevel}";
            inherit files;
          };
        } checkScript;

      hasManifest = cfg.manifest.path != null;

      manifestCollision = hasManifest && lib.hasAttr cfg.manifest.path cfg.file;

      manifestSource = pkgs.writers.writeJSON "files-manifest.json" {
        version = 1;
        files = lib.naturalSort (lib.attrNames cfg.file);
      };

      effectiveFiles =
        assert lib.assertMsg (!manifestCollision)
          "files: manifest path `${cfg.manifest.path}` collides with an explicitly configured file in `files.file`";
        cfg.file
        // {
          ${cfg.manifest.path} = {
            source = manifestSource;
            mode = null;
          };
        };
    in
    {
      options = {
        files = {
          checks = {
            enable = lib.mkEnableOption "flake checks for configured files" // {
              default = true;
            };
            granularity = lib.mkOption {
              type = lib.types.enum [
                "per-file"
                "combined"
              ];
              default = "per-file";
              description = ''
                Whether to provide one flake check per file
                or a single combined `checks.files` derivation.
              '';
            };
          };

          manifest = {
            path = lib.mkOption {
              type = lib.types.nullOr lib.types.singleLineStr;
              default = null;
              example = ".files-manifest.json";
              description = ''
                For pruning of obsolete generated files. In order to tell which files were generated, a list is kept in an additional generated file "the manifest".
                A path listed in the manifest that is not declared in `files.file` and exists in the filesystem will be removed by the writer.
                To enable, provide a path (relative to Git top-level) at which the manifest (JSON) will be written.
              '';
            };
          };

          gitToplevel = lib.mkOption {
            type = lib.types.path;
            default = self;
            defaultText = lib.literalExpression "self";
            description = ''
              Each check is performed by copying the existing file into the store
              and comparing its contents with the configured contents.

              For that purpose a path to the file must be provided to Nix.
              Configured file paths are relative to the Git top-level.
              But Nix is oblivious to the Git top-level.
              So file paths are resolved relative to the value of this option.

              The default value is correct when the flake is at the Git top-level.
              Otherwise the correct Git top-level must be provided.
            '';
            example = lib.literalExpression "../.";
          };

          file = lib.mkOption {
            description = ''
              Files to be written and checked for.
              The attribute name is the file path relative to Git top-level.
              Use slashes for subdirectories (e.g. `"diagrams/overview.md"`).
            '';
            default = { };
            example = lib.literalExpression ''
              {
                "README.md".text = "# My Project";
                ".gitignore".source = ./gitignore;
                "docs/guide.md".text = "...";
              }
            '';
            type = lib.types.lazyAttrsOf (
              lib.types.submodule (
                submoduleArgs@{ name, ... }:
                {
                  options = {
                    text = lib.mkOption {
                      type = lib.types.nullOr lib.types.lines;
                      default = null;
                      description = ''
                        Text content of the file.
                        Sets `source` automatically via `pkgs.writeText`.
                      '';
                    };
                    source = lib.mkOption {
                      type = lib.types.path;
                      description = ''
                        Path or derivation to use as the file content.
                        Is set automatically when `text` is provided.
                      '';
                    };
                    mode = lib.mkOption {
                      type = lib.types.nullOr (lib.types.strMatching "0?[0-7]{3,4}");
                      default = null;
                      example = "0755";
                      description = ''
                        Optional octal permission mode to apply when writing the file (e.g. `"0755"`, `"0600"`).
                        When `null`, no explicit mode is applied (new files use the default creation mode, existing files keep their current mode).
                        During flake checks, only the owner executable bit is verified because Git only tracks `100644` vs `100755`.
                      '';
                    };
                  };
                  config.source = lib.mkIf (submoduleArgs.config.text != null) (
                    pkgs.writeText name submoduleArgs.config.text
                  );
                }
              )
            );
            apply =
              v:
              if cfg.files == null then
                v
              else
                throw ''
                  `perSystem.files.files` has been replaced with a more idiomatic API. Example:

                  ```nix
                  perSystem.files.file."docs/foo.md".text = "## contents";
                  ```
                '';
          };

          files = lib.mkOption {
            internal = true;
            type = lib.types.nullOr lib.types.unspecified;
            default = null;
          };

          writer = {
            filesJson = lib.mkOption {
              internal = true;
              type = lib.types.package;
              default = lib.pipe effectiveFiles [
                (lib.mapAttrsToList (
                  path:
                  { source, mode, ... }:
                  {
                    inherit path source mode;
                  }
                ))
                (pkgs.writers.writeJSON "files.json")
              ];
            };
            exeFilename = lib.mkOption {
              type = lib.types.singleLineStr;
              default = "write-files";
              description = ''
                The writer executable filename.
              '';
              example = lib.literalExpression ''"files-write"'';
            };
            drv = lib.mkOption {
              description = ''
                Provides an executable
                that writes each configured file's contents to its path.
                Missing parent directories are created.

                Consider including this in the project's development shell.
              '';
              type = lib.types.package;
              readOnly = true;
            };
            app = lib.mkEnableOption "setting up as a flake app";
          };
        };
      };

      config = {
        files.writer.drv = pkgs.writeShellApplication {
          name = cfg.writer.exeFilename;
          runtimeInputs = [
            pkgs.coreutils
            pkgs.gitMinimal
          ];
          runtimeEnv = {
            files = cfg.writer.filesJson;
            manifestPath = lib.defaultTo "" cfg.manifest.path;
          };

          text =
            pkgs.writers.writeNu cfg.writer.exeFilename
              # nu
              ''
                cd (git rev-parse --show-toplevel)

                let entries = open $env.files
                let current_paths = $entries | get path

                if ($env.manifestPath != "") and ($env.manifestPath | path exists) {
                  for stale in (open $env.manifestPath | get files | where {|p| $p not-in $current_paths }) {
                    if ($stale | path exists) {
                      rm $stale
                    }
                  }
                }

                for file in $entries {
                  let changed = not (
                    ($file.path | path exists) and ((open --raw $file.source) == (open --raw $file.path))
                  )

                  if $changed {
                    mkdir ($file.path | path dirname)
                    open --raw $file.source | save -f $file.path
                  }

                  if $file.mode != null {
                    chmod $file.mode $file.path
                  }
                }
              '';

          derivationArgs = {
            allowSubstitutes = false;
            preferLocalBuild = true;
          };
        };

        checks = lib.mkIf cfg.checks.enable (
          (
            if cfg.checks.granularity == "combined" then
              {
                files = mkCheck "flake-files-check" cfg.writer.filesJson;
              }
            else
              lib.flip lib.mapAttrs' effectiveFiles (
                path:
                { source, mode, ... }:
                {
                  name = "files:${path}";
                  value = mkCheck "flake-file-check" (
                    pkgs.writers.writeJSON "file.json" [ { inherit path source mode; } ]
                  );
                }
              )
          )
          // lib.optionalAttrs hasManifest {
            "files:stale" =
              pkgs.runCommandLocal "flake-files-stale-check"
                {
                  env = {
                    gitToplevel = "${cfg.gitToplevel}";
                    manifestPath = cfg.manifest.path;
                    files = cfg.writer.filesJson;
                  };
                }
                (
                  pkgs.writers.writeNu "flake-files-stale-check"
                    # nu
                    ''
                      let manifest = $env.gitToplevel | path join $env.manifestPath
                      if not ($manifest | path exists) {
                        print --stderr $"files: manifest ($manifest) not found — consider running the files writer"
                        exit 1
                      }
                      let current = open $env.files | get path
                      let stale = open $manifest | get files | where {|p| ($p not-in $current) and (($env.gitToplevel | path join $p) | path exists) }
                      if ($stale | is-not-empty) {
                        print --stderr $"files: consider running the files writer to remove stale generated files:\n($stale | str join "\n")"
                        exit 1
                      }
                      touch $env.out
                    ''
                );
          }
        );

        apps = lib.mkIf cfg.writer.app {
          ${cfg.writer.exeFilename} = {
            type = "app";
            program = lib.getExe cfg.writer.drv;
            meta.description = "Write all configured files to their paths";
          };
        };
      };
    }
  );
}
