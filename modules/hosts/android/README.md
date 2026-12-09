# nix-android extension modules

Exported as `androidModules.{default,all,enforcedoze,extensions,keyboard,koreader,managed-config,rexpocket,syncthing,thunderbird,vector}`,
following the repository's `homeManagerModules` and `darwinModules` conventions.
These are ordinary Nix modules imported into `nix-android.lib.mkDevice`, not
flake-parts modules. `default` imports all of them. Selective imports must also
include `androidModules.extensions`.

Python reconcilers live in `lib/` (`prefs.py` holds the shared
SharedPreferences/root push helpers; tests are `test_*.py`).

## Layout

- `modules/hosts/android`: reusable typed options, builders and shared deployment code.
- `hosts/android/{M1,B1}/extensions.nix`: device declarations and root-specific tools.
- `hosts/android/enum.nix`: injects controller `pkgs` and `flake = {self, inputs;}`
  via `_module.args`, then exports `config.extensions.packages` and
  `config.extensions.checks` to per-system flake outputs.

```nix
extensions.koreader = {
  enable = true;
  source = ./koreader; # sources.json, payload/, test_config.lua
  plugins = ["koassistant" "fastreader"];
};
extensions.keyboard = {
  enable = true;
  driver = ./keyboard; # identity-aware keyboard.py and tests
};
```

Packages retain their existing names. New `m1-koreader-deploy` and
`b1-koreader-deploy` tools supply the pinned bundle automatically:

```sh
nix run .#m1-koreader-deploy -- --serial SERIAL         # review only
nix run .#m1-koreader-deploy -- --serial SERIAL --apply # back up and deploy
nix run .#m1-keyboard -- --serial SERIAL plan
nix run .#m1-keyboard -- --serial SERIAL apply
nix run .#m1-rexpocket -- --serial SERIAL plan       # Rex hosts + prefs
nix run .#m1-rexpocket -- --serial SERIAL apply
nix run .#m1-syncthing -- --serial SERIAL plan        # keys, peers, folders, prefs
nix run .#m1-syncthing -- --serial SERIAL apply --pair-local L1
nix run .#m1-titanium -- --serial SERIAL apply        # Titanium extension declarations
nix run .#m1-titanium -- --serial SERIAL verify       # check installed state after launching
nix run .#m1-thunderbird -- SERIAL                     # interactive import
```

Deployment remains explicit and separate from `android-rebuild switch`.
Evaluating or building modules never contacts or changes a phone. Root-only
operations and interactive Thunderbird import are deliberately not automatic
post-switch hooks. Upstream's manifest and convergence engine are unchanged.
The extension layer runs on the controller, not as an on-device service.

Keyboard applies system-wide IME state for the owner profile. KOReader owns
shared-storage payloads, not the APK. Thunderbird generates an import file,
not private app data. Existing device identity and privilege gates remain in
the deployment scripts. Module placement alone does not grant root access.

The shared deploy scripts still have B1/M1-specific identity/manifest contracts.
Adding another device requires extending those contracts and tests, not just
setting an enable option. Those contracts can be generalized before upstreaming.
