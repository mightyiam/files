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

              { version: 1, files: ["b.txt", "d.txt"] } | to json | save .files-manifest.json
              "b\n" | save b.txt
              "c\n" | save c.txt
              git add --intent-to-add .
              assert error { ^nix flake check }

              nix run .#writer
              assert ("a.txt" | path exists)
              assert (not ("b.txt" | path exists))
              assert ("c.txt" | path exists)

              let manifest = open .files-manifest.json
              assert equal $manifest.version 1
              assert equal $manifest.files ["a.txt"]

              git add --intent-to-add .
              nix flake check
            '';
      };
    };
}
