{
  perSystem =
    psArgs@{ pkgs, ... }:
    {
      files.file."script.sh" = {
        text = ''
          #!/usr/bin/env bash
          echo ok
        '';
        executable = true;
      };
      packages = {
        writer = psArgs.config.files.writer.drv;

        default =
          pkgs.writers.writeNuBin "script"
            # nu
            ''
              use std/assert

              nix run .#writer
              git add --intent-to-add .
              nix flake check
              assert ((do { test -x script.sh } | complete).exit_code == 0)
            '';
      };
    };
}
