{
  perSystem =
    psArgs@{ pkgs, ... }:
    {
      files = {
        manifest.path = ".files-manifest.json";
        file."a.txt".text = "a\n";
      };
      packages = {
        writer = psArgs.config.files.writer.drv;

        default =
          pkgs.writers.writeNuBin "script"
            # nu
            ''
              use std/assert

              nix run .#writer
              assert ("a.txt" | path exists)

              let manifest = open .files-manifest.json
              assert equal $manifest.version 1
              assert equal $manifest.files ["a.txt"]

              git add --intent-to-add .
              nix flake check

              nix run .#writer
              assert equal (open .files-manifest.json) $manifest
              nix flake check
            '';
      };
    };
}
