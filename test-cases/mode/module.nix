{
  perSystem =
    psArgs@{ pkgs, ... }:
    {
      files.file = {
        "script.sh" = {
          text = ''
            #!/usr/bin/env bash
            echo ok
          '';
          mode = "0755";
        };
        "secret.txt" = {
          text = "secret\n";
          mode = "0600";
        };
        "plain.txt".text = "plain\n";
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
              assert equal (ls -l script.sh | get 0.mode) "rwxr-xr-x"
              assert equal (ls -l secret.txt | get 0.mode) "rw-------"
              nix flake check

              chmod 0644 script.sh
              assert error { ^nix flake check }
            '';
      };
    };
}
