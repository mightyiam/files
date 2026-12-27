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
              assert equal (stat -c '%a' script.sh | str trim) "755"
              assert equal (stat -c '%a' secret.txt | str trim) "600"
              nix flake check

              chmod 0644 script.sh
              assert error { ^nix flake check }
            '';
      };
    };
}
