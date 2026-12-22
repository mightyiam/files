{
  perSystem =
    { pkgs, ... }:
    {
      files.file."some-file.txt".text = "Some contents";
      packages.default =
        pkgs.writers.writeNuBin "script"
          #nu
          ''
            use std/assert

            let result = (^nix flake check --print-build-logs | complete)

            assert not equal $result.exit_code 0
            assert str contains $result.stderr "some-file.txt differs from its configured contents — consider running the files writer"
          '';
    };
}
