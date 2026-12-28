{
  perSystem =
    { pkgs, ... }:
    {
      files.file."some-file.txt".source = ./source.txt;
      packages.default =
        pkgs.writers.writeNuBin "script"
          # nu
          ''
            nix flake check --print-build-logs
          '';
    };
}
