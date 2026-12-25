{
  perSystem =
    psArgs@{ pkgs, ... }:
    {
      files = {
        checks.granularity = "combined";
        file = {
          "a.txt".text = "a\n";
          "b.txt".text = "b\n";
        };
      };
      packages = {
        writer = psArgs.config.files.writer.drv;

        default =
          pkgs.writers.writeNuBin "script"
            # nu
            ''
              use std/assert

              assert error { ^nix flake check }
              nix run .#writer
              git add --intent-to-add .
              nix flake check
            '';
      };
    };
}
