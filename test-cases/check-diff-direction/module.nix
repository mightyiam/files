{
  perSystem =
    { pkgs, ... }:
    {
      files.file."some-file.txt".text = "configured\n";
      packages.default =
        pkgs.writers.writeNuBin "script"
          # nu
          ''
            use std/assert

            let output = (^nix flake check --print-build-logs | complete).stderr

            # The old side of a diff is printed first
            let existing = ($output | str index-of "existing")
            let configured = ($output | str index-of "configured")

            assert not equal $existing (-1)
            assert less $existing $configured
            touch $env.out
          '';
    };
}
