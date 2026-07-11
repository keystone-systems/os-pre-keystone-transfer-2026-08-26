# Contributing

This file explains how work moves safely from an idea to `main`.

## Local development

Requirements: Nix with flakes, direnv, `/dev/kvm` for the VM harness.

```sh
direnv allow            # devenv shell: qemu, swtpm, uv, ruff, nixos-anywhere
nix flake check         # eval + template/host-type/lint checks
```

VM harness (the REQ-001 verification path):

```sh
uv run --project harness ksvm install   # full automated install of all three VMs
uv run --project harness ksvm verify    # secure boot + TPM + tailnet mesh assertions
uv run --project harness ksvm status
```

Python changes in `harness/` must pass `uv run ruff check src/`,
`uv run ruff format src/`, and `uv run ty check src/` (run from `harness/`).

## Branches and commits

- Branches: `<type>/<short-description>`.
- Commits: Conventional Commits, one logical change each.

## Landing work

- Every change keeps `nix flake check` green; changes touching modules,
  templates, or the harness should re-run `ksvm install && ksvm verify`.
- Requirement-traceable work references its REQ ID in commits and code.
- Work lands on `main` via pull request; issues and PRs are the canonical
  public record.
