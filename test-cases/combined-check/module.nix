{
  perSystem =
    psArgs@{ pkgs, system, ... }:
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

              let attr = ".#checks.${system}.files"
              let res = do { ^nix build --no-link $attr } | complete
              assert ($res.exit_code != 0)
              assert ($res.stderr | str contains "a.txt")
              assert ($res.stderr | str contains "b.txt")

              nix run .#writer
              git add --intent-to-add .
              nix build --no-link $attr
            '';
      };
    };
}
