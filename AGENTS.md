@docs/mission.md

@CONTRIBUTING.md

## Working on this repo

- Nix layer: `flake.nix`, `modules/`, `lib/`, `templates/default/`. Evaluate
  with `nix flake check`; build hosts with
  `nix build .#nixosConfigurations.<host>.config.system.build.toplevel`.
- VM harness: `harness/` (uv package, CLI `ksvm`). Enter the devenv shell
  (`direnv allow`), then `uv run --project harness ksvm install && ksvm verify`.
  Lint/type-check with `uv run ruff check src/` and `uv run ty check src/`
  from `harness/`.
- The dev fleet dogfoods `templates/default/` with `harness/vm-profile.nix`
  overlaid (committed test-only SSH key, mcast LAN addressing).
- Requirement IDs (REQ-001…) are anchors: grep them across docs, modules,
  and checks when tracing behavior.
