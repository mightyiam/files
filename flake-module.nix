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
    in
    {
      options = {
        files = {
          checks.enable = lib.mkEnableOption "flake checks for configured files" // {
            default = true;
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
              default = lib.pipe cfg.file [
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
          runtimeEnv.files = cfg.writer.filesJson;

          text =
            pkgs.writers.writeNu cfg.writer.exeFilename
              # nu
              ''
                def mode-to-int [sym: string] {
                  let c = $sym | split chars
                  let pairs = [
                    [0 0o400 "r"] [1 0o200 "w"] [2 0o100 "x"] [2 0o100 "s"] [2 0o4000 "s"] [2 0o4000 "S"]
                    [3 0o040 "r"] [4 0o020 "w"] [5 0o010 "x"] [5 0o010 "s"] [5 0o2000 "s"] [5 0o2000 "S"]
                    [6 0o004 "r"] [7 0o002 "w"] [8 0o001 "x"] [8 0o001 "t"] [8 0o1000 "t"] [8 0o1000 "T"]
                  ]
                  $pairs | reduce --fold 0 {|p, acc|
                    if ($c | get $p.0) == $p.2 { $acc bit-or $p.1 } else { $acc }
                  }
                }

                cd (git rev-parse --show-toplevel)

                for file in (open $env.files) {
                  let changed = not (
                    ($file.path | path exists) and ((open --raw $file.source) == (open --raw $file.path))
                  )

                  if $changed {
                    mkdir ($file.path | path dirname)
                    open --raw $file.source | save -f $file.path
                  }

                  if $file.mode != null {
                    let current_mode = mode-to-int (ls -l $file.path | get 0.mode)
                    let desired_mode = $file.mode | into int --radix 8
                    if $current_mode != $desired_mode {
                      chmod $file.mode $file.path
                    }
                  }
                }
              '';

          derivationArgs = {
            allowSubstitutes = false;
            preferLocalBuild = true;
          };
        };

        checks = lib.mkIf cfg.checks.enable (
          lib.flip lib.mapAttrs' cfg.file (
            path:
            { source, mode, ... }:
            {
              name = "files:${path}";
              value =
                pkgs.runCommandLocal "flake-file-check"
                  {
                    nativeBuildInputs = [ pkgs.difftastic ];
                    env = {
                      filePath = "${cfg.gitToplevel + "/${path}"}";
                      mode = if mode == null then "" else mode;
                      source = lib.toString source;
                    };
                  }
                  (
                    pkgs.writers.writeNu "flake-file-check"
                      # nu
                      ''
                        if not ($env.filePath | path exists) {
                          panic $"files: ($env.filePath) not found — consider running the files writer"
                        }

                        let type = $env.filePath | path type

                        if ($type != 'file') {
                          panic $"files: ($env.filePath) not a regular file, but a ($type)"
                        }

                        try {
                          difft --exit-code --display inline $env.filePath $env.source
                        } catch {
                          print --stderr $"files: ($env.filePath) differs from its configured contents — consider running the files writer"
                          exit 1
                        }

                        if $env.mode != "" {
                          let expect_exec = (($env.mode | into int --radix 8) bit-and 0o100) != 0
                          let is_exec = ((ls -l $env.filePath | get 0.mode | split chars | get 2) in ["x" "s"])
                          if $expect_exec != $is_exec {
                            print --stderr $"files: ($env.filePath) executable bit mismatch for mode ($env.mode) \(expected ($expect_exec), got ($is_exec)\) — consider running the files writer"
                            exit 1
                          }
                        }
                        touch $env.out
                      ''
                  );
            }
          )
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
