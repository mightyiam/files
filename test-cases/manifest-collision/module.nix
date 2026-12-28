{
  perSystem =
    psArgs@{ pkgs, ... }:
    {
      files = {
        manifest.path = "a.txt";
        file."a.txt".text = "a\n";
      };
      packages = {
        writer = psArgs.config.files.writer.drv;

        default =
          pkgs.writers.writeNuBin "script"
            # nu
            ''
              use std/assert

              let res = do { ^nix eval .#writer.drvPath } | complete
              assert ($res.exit_code != 0)
              assert ($res.stderr | str contains "collides with an explicitly configured file")
            '';
      };
    };
}
