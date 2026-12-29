{
  perSystem =
    { pkgs, system, ... }:
    {
      files = {
        manifest.path = ".files-manifest.json";
        file."a.txt".text = "a\n";
      };
      packages.default =
        pkgs.writers.writeNuBin "script"
          # nu
          ''
            use std/assert

            "a\n" | save a.txt
            git add --intent-to-add .

            let stale = do { ^nix build --no-link '.#checks.${system}."files:stale"' } | complete
            assert ($stale.exit_code != 0)
            assert ($stale.stderr | str contains "files: manifest")
            assert ($stale.stderr | str contains ".files-manifest.json not found")

            let file = do { ^nix build --no-link '.#checks.${system}."files:.files-manifest.json"' } | complete
            assert ($file.exit_code != 0)
            assert ($file.stderr | str contains "not found")
          '';
    };
}
