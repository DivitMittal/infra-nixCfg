# tests

Test suites wired up by `flake/checks/tests.nix`. The Nix suites run under
[nix-unit](https://github.com/nix-community/nix-unit) from
`tests.systems.<system>`; the shell suites are `nix flake check` builds.

| Group / check     | Suite                 | Covers                                                          |
| ----------------- | --------------------- | --------------------------------------------------------------- |
| `lib`             | `lib.nix`             | `lib/custom.nix` helpers, `lib/palette.nix` shape               |
| `hosts`           | `hosts.nix`           | `hosts/*` ↔ configuration outputs ↔ home configs ↔ deploy nodes |
| `packages`        | `packages.nix`        | `pkgs/*` exposure via the overlay, package metadata             |
| `modules-home`    | `modules-home.nix`    | `modules/home/*` evaluated through home-manager                 |
| `modules-darwin`  | `modules-darwin.nix`  | `modules/hosts/darwin/*` evaluated through nix-darwin           |
| `homelab-storage` | `homelab-storage.nix` | `modules/hosts/nixos/homelab-storage.nix` via `lib.evalModules` |
| `mon1-monitoring` | `mon1-monitoring.nix` | `hosts/nixos/MON1/monitoring.nix` via `lib.evalModules`         |
| `systemd-lint`    | `systemd-lint.nix`    | `common/hosts/nixos/systemd-lint.nix` via `lib.evalModules`     |
| `shellcheck`      | —                     | `utils/*.sh`, `tests/shell/*.bash`                              |
| `shell-tests`     | `shell/*.bats`        | `utils/*.sh` with every external command stubbed                |

nix-unit evaluates each test on its own, so a failing or throwing test is
reported by name and the rest still run. CI's flake-check job runs
`nix flake check` and then nix-unit on x86_64-linux (the darwin suite is
evaluated against aarch64-darwin pkgs there). Locally, in the devshell:

```bash
unit-tests                      # nix-unit for this system
nix build .#checks.$(nix eval --impure --raw --expr builtins.currentSystem).shell-tests
```

Adding a test: add a `testFoo = { expr = ...; expected = ...; };` entry to the
matching suite, or a `@test` to the matching `.bats` file. A new Nix suite is
one more group in `suitesFor` in `flake/checks/tests.nix`. Top-level attrs of a
suite must be tests (`test*`): nix-unit recurses into any other attrset.
