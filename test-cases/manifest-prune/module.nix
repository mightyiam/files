{
  perSystem =
    psArgs@{ pkgs, ... }:
    {
      files = {
        manifest.path = ".files-manifest.json";
        file."kept.txt".text = "keep\n";
      };
      packages = {
        writer = psArgs.config.files.writer.drv;

        default =
          pkgs.writers.writeNuBin "script"
            # nu
            ''
              use std/assert

              # Missing manifest must fail the check
              assert error { ^nix flake check }

              # Stale file present on disk must fail the check (even alongside an already-deleted entry)
              { version: 1, files: ["stale.txt", "already-gone.txt"] } | to json | save -f .files-manifest.json
              "old\n" | save -f stale.txt
              "mine\n" | save -f unmanaged.txt
              git add --intent-to-add .
              assert error { ^nix flake check }

              # Writer prunes stale.txt, leaves unmanaged.txt alone, writes kept.txt and JSON manifest
              nix run .#writer
              assert (not ("stale.txt" | path exists))
              assert ("kept.txt" | path exists)
              assert ("unmanaged.txt" | path exists)

              let manifest = open .files-manifest.json
              assert equal $manifest.version 1
              assert equal $manifest.files ["kept.txt"]

              git add --intent-to-add .
              nix flake check

              # Re-running writer is a no-op
              nix run .#writer
              assert equal (open .files-manifest.json) $manifest
              nix flake check
            '';
      };
    };
}
