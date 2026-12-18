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

            let result = (^nix flake check --print-build-logs | complete)
            assert not equal $result.exit_code 0

            # The old side of a diff is printed first
            let existing = ($result.stderr | str index-of "existing")
            let configured = ($result.stderr | str index-of "configured")

            assert not equal $existing (-1)
            assert not equal $configured (-1)
            assert less $existing $configured
          '';
    };
}
