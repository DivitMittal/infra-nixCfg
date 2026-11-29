# Personal Cachix cache

`divitmittal.cachix.org` is adopted by `network/cachix/personal.nix`. The
declaration imports the existing public cache and prevents its destruction.
The current provider can create, read, import, and delete a cache, but cannot
update one or manage auth tokens, so the token stays in
`infra-nixCfg-secrets/secrets/nix/cachix.age`.

Use `nix run .#cachix-personal -- <command>`. Nix supplies OpenTofu and Python.
Decrypt the token at runtime and keep it out of the command line:

```bash
export CACHIX_AUTH_TOKEN="$(rage --decrypt -i ~/.ssh/agenix/id_ed25519 /path/to/infra-nixCfg-secrets/secrets/nix/cachix.age)"
export TF_VAR_state_passphrase="$(rage --decrypt -i ~/.ssh/agenix/id_ed25519 /path/to/state-passphrase.age)"
nix run .#cachix-personal -- init
nix run .#cachix-personal -- validate
nix run .#cachix-personal -- plan
nix run .#cachix-personal -- show
nix run .#cachix-personal -- apply
```

The token needs Admin access to the existing cache. State and plans are
encrypted and stored under
`${XDG_STATE_HOME:-$HOME/.local/state}/infra-nixCfg/tofu/cachix/divitmittal`.
Retain the passphrase. Apply consumes only the reviewed saved plan.
