{
  lib,
  self,
  inputs,
  ...
}:
{
  perSystem =
    { pkgs, ... }:
    let
      testCasesDir = self + "/test-cases";

      testCases =
        testCasesDir
        |> builtins.readDir
        |> lib.mapAttrs (
          dirname: _type:
          let
            flake =
              pkgs.writeText "test-case-${dirname}-flake.nix"
                # nix
                ''
                  {
                    inputs = {
                      files = {
                        url = "${self}";
                        flake = false;
                      };
                      flake-parts = {
                        url = "${inputs.flake-parts}";
                        inputs.nixpkgs-lib.follows = "nixpkgs";
                      };
                      nixpkgs.url = "${inputs.nixpkgs}";
                      systems.url = "${inputs.systems}";
                    };
                    outputs =
                      inputs:
                      inputs.flake-parts.lib.mkFlake { inherit inputs; } {
                        systems = import inputs.systems;
                        imports = [
                          (inputs.files + "/flake-module.nix")
                          ./module.nix
                        ];
                      };
                  }
                '';
          in
          pkgs.writers.writeNu dirname
            # nu
            ''
              cp ${flake} flake.nix
              ^cp --recursive --no-preserve=mode ${testCasesDir + "/${dirname}"}/. .
              git init --quiet .
              git add .
              git config user.name "test runner"
              git config user.email "test@example.com"
              git commit --quiet --message "some message"
              nix run .
            ''
        );
    in
    {
      treefmt.settings.global.excludes = [ "*.txt" ];

      packages.checks = pkgs.writeShellApplication {
        name = "checks";
        runtimeEnv = {
          testCases = pkgs.writers.writeJSON "test-cases.json" testCases;
          testPath = lib.makeBinPath [
            pkgs.coreutils
            pkgs.git
            pkgs.nix
          ];
        };
        text =
          pkgs.writers.writeNu "checks"
            # nu
            ''
              let failed = open $env.testCases | transpose name script | where {|case|
                print $"=== ($case.name)"
                let dir = mktemp --directory
                mkdir $"($dir)/home" $"($dir)/test-case"
                let passed = try {
                  do {
                    cd $"($dir)/test-case"
                    (
                      ^${lib.getExe' pkgs.coreutils "env"} --ignore-environment
                        $"HOME=($dir)/home"
                        $"PATH=($env.testPath)"
                        "NIX_CONFIG=extra-experimental-features = nix-command flakes"
                        $case.script
                    )
                  }
                  true
                } catch {
                  false
                }
                rm --recursive --force $dir
                not $passed
              } | get name

              if ($failed | is-not-empty) {
                print --stderr $"failed: ($failed | str join ', ')"
                exit 1
              }
            '';
      };
    };
}
