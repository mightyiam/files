{
  perSystem =
    psArgs@{ pkgs, ... }:
    {
      files = {
        manifest.enable = true;
        file."kept.txt".text = "keep\n";
      };
      packages = {
        writer = psArgs.config.files.writer.drv;

        default =
          pkgs.writers.writeNuBin "script"
            # nu
            ''
              use std/assert

              "stale.txt\n" | save -f .files-manifest
              "old\n" | save -f stale.txt
              nix run .#writer
              assert (not ("stale.txt" | path exists))
              assert ("kept.txt" | path exists)
              git add --intent-to-add .
              nix flake check
            '';
      };
    };
}
