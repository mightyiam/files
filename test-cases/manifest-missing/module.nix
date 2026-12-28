{
  perSystem =
    { pkgs, ... }:
    {
      files = {
        manifest.path = ".files-manifest.json";
        file."a.txt".text = "a\n";
      };
      packages.default =
        pkgs.writers.writeNuBin "script"
          # nu
          ''
            use std/assert

            "a\n" | save a.txt
            git add --intent-to-add .
            assert error { ^nix flake check }
          '';
    };
}
