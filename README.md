<div id="top">
    <div align="center">
        <img alt='An abstract image of a donut-like object' title='Qezta' height=250 width=250 src='./assets/qezta.gif' style="position: relative; top: 0; right: 0;" /><sup>™</sup>
        <h1 align='center'>infra-nixCfg</h1>
        <p>The Qezta torus logo, including its animated version, is a trademark of Qezta (OPC) Pvt. Ltd.</p>
        <strong>Declarative, reproducible infrastructure-as-code platform for a multi-OS fleet spanning macOS, Windows, Android, and Linux (NixOS/WSL).</strong>
    </div>

</div>

---

<div align='center'>
    <a href="https://github.com/DivitMittal/infra-nixCfg/stargazers">
        <img src="https://img.shields.io/github/stars/DivitMittal/infra-nixCfg?&style=for-the-badge&logo=starship&logoColor=white&color=purple" alt="stars"/>
    </a>
    <a href="https://github.com/DivitMittal/infra-nixCfg/">
        <img src="https://img.shields.io/github/repo-size/DivitMittal/infra-nixCfg?&style=for-the-badge&logo=github&logoColor=white&color=purple" alt="size" />
    </a>
    <a href="https://github.com/DivitMittal/infra-nixCfg/blob/master/LICENSE">
        <img src="https://img.shields.io/badge/license-HONCL--1.0-purple?&style=for-the-badge&logo=unlicense&logoColor=white&color=purple" alt="license"/>
    </a>
    <a href="https://github.com/nixos/nixpkgs">
        <img src="https://img.shields.io/badge/Nixpkgs-unstable-blue.svg?style=for-the-badge&logo=NixOS&logoColor=white&color=purple" alt="nixpkgs"/>
    </a>
    <img src="https://img.shields.io/github/languages/top/DivitMittal/infra-nixCfg?style=for-the-badge&color=purple" alt="repo-top-language"/>
</div>

---

<div align='center'>
    <a href="https://github.com/DivitMittal/infra-nixCfg/actions/workflows/flake-check.yml">
        <img src="https://github.com/DivitMittal/infra-nixCfg/actions/workflows/flake-check.yml/badge.svg?branch=master" alt="nix-flake-check"/>
    </a>
    <a href="https://github.com/DivitMittal/infra-nixCfg/actions/workflows/eval.yml">
        <img src="https://github.com/DivitMittal/infra-nixCfg/actions/workflows/eval.yml/badge.svg?branch=master" alt="eval"/>
    </a>
    <a href="https://github.com/DivitMittal/infra-nixCfg/actions/workflows/topology-build.yml">
        <img src="https://github.com/DivitMittal/infra-nixCfg/actions/workflows/topology-build.yml/badge.svg?branch=master" alt="topology-build"/>
    </a>
    <a href="https://github.com/DivitMittal/infra-nixCfg/actions/workflows/netboot-build.yml">
        <img src="https://github.com/DivitMittal/infra-nixCfg/actions/workflows/netboot-build.yml/badge.svg?branch=master" alt="netboot-build"/>
    </a>
</div>

---

## Contents

- [Scope](#scope)
- [Evaluation and composition](#evaluation-and-composition)
- [Reconciliation classes](#reconciliation-classes)
- [Routing and switching](#routing-and-switching)
- [Home lab](#home-lab)
- [Android](#android)
- [Windows](#windows)
- [Workstations](#workstations)
- [Secrets and trust](#secrets-and-trust)
- [Provisioning and delivery](#provisioning-and-delivery)
- [Verification](#verification)
- [Boundaries](#boundaries)
- [Satellite repositories](#satellite-repositories)
- [References](#references)

---

## Scope

A single flake is the source of truth for a heterogeneous fleet across every
layer it exposes: UEFI boot order, hypervisor, kernel, routing, switching,
orchestration, userland, vendor firmware and third-party control planes.

| Plane            | Targets                                                         | Lowered to                                           | Actuator                                        |
| ---------------- | --------------------------------------------------------------- | ---------------------------------------------------- | ----------------------------------------------- |
| Linux            | Bare metal, Apple T2, Apple Silicon, ARM and x86 VPS, WSL, Lima | NixOS toplevel                                       | `switch-to-configuration`, deploy-rs            |
| macOS            | Intel and Apple Silicon                                         | nix-darwin system, launchd, SMC keys                 | `darwin-rebuild`                                |
| Windows          | Two native installs, one paired with NixOS-WSL                  | DSC v3 documents, Scoop and WinGet sets, PowerShell  | nix-win over OpenSSH                            |
| Android userland | Phone                                                           | nix-on-droid activation package                      | deploy-rs over LAN, or SSH tunnelled in ADB     |
| Android platform | Phone, e-ink reader, smart display                              | nix-android manifest and typed extension reconcilers | ADB from a designated controller                |
| Edge router      | OpenWrt or ImmortalWrt guest                                    | ImageBuilder image, UCI JSON, nftables, apk world    | nuci over SSH                                   |
| Access router    | Fibre ONT on unlocked vendor firmware                           | `tcapi` node tree                                    | Custom reconciler over an SMB root channel      |
| Switching        | Managed L2 switch                                               | OpenTofu JSON via terranix                           | Forked provider against the switch's web UI     |
| Orchestration    | Two-node k3s                                                    | Typed Kubernetes resources via nixidy                | k3s deploy controller, inside the NixOS closure |
| Control planes   | Tailnet policy, Home Assistant registry, Cachix                 | OpenTofu JSON via terranix                           | OpenTofu with encrypted state                   |
| Publication      | Tor onion services, IPFS and IPNS roots                         | Store paths                                          | systemd units                                   |
| User environment | Nearly every host                                               | Standalone Home Manager generation                   | `home-manager`, or its own deploy-rs profile    |
| Install media    | ISO, T2 and Apple Silicon ISO, PXE ramdisk                      | `isoImage`, kernel and initrd with an iPXE chain     | nixos-anywhere, pixiecore, dnsmasq              |

## Evaluation and composition

```mermaid
flowchart LR
  subgraph src["Module graph"]
    shared["common/shared<br/>cross-evaluator options"]
    layers["common → class → host"]
    home["home domains"]
    priv[("private input<br/>age files, identifiers")]
  end
  subgraph ev["Evaluators"]
    mk["mkCfg<br/>NixOS · darwin · droid · HM · ISO · netboot"]
    win["mkWinCfg<br/>nix-win"]
    andr["mkDevice<br/>nix-android"]
    uci["UCI compiler<br/>ImageBuilder"]
    tcapi["tcapi tree"]
    tnix["terranix"]
  end
  subgraph act["Actuators"]
    gen["generation switch"]
    dsc["DSC v3 · Scoop · WinGet"]
    adb["ADB reconcilers"]
    ssh["nuci over SSH"]
    smb["SMB root channel"]
    tofu["OpenTofu plan / apply"]
  end
  shared --> mk & win
  layers --> mk & win
  home --> mk
  priv --> mk & andr & uci & tcapi & tnix
  mk --> gen
  win --> dsc
  andr --> adb
  uci --> ssh
  tcapi --> smb
  tnix --> tofu
```

- **`mkCfg` is class-dispatched.** It takes a class, host name and system, picks the evaluator, extends `pkgs` with the `master` and `stable` channels, and composes modules from universal to host-specific. `import-tree` makes the directory layout the import graph, and a leading underscore opts a path out.
- **Foreign module systems keep their own constructors.** nix-win rejects unknown arguments and nix-android has no class layering, so neither is forced through `mkCfg`.
- **`common/shared` is an option layer, not a config layer.** Git, prompt, launcher, fetch and pointer-sharing settings are declared once and rendered by both Home Manager and nix-win, which share no evaluator.
- **Home Manager is never nested.** System and user closures have separate generations, rollbacks and deploy profiles.
- **Theming is a data dependency.** One base16 palette drives Stylix at the NixOS, nix-darwin and Home Manager layers, and the Termux and terminal themes outside its reach.

### Home Manager closure

The dependency graph of the Intel MacBook's Home Manager generation, drawn by
[nix-visualize](https://github.com/craigmbooth/nix-visualize) from the built
closure. Snapshot from March 2026.

![Home Manager closure dependency graph](./assets/home_graph.png)

## Reconciliation classes

Targets differ in what they allow, so each gets the strongest semantics
available to it:

| Class                 | Semantics                                                                  | Used for                                      |
| --------------------- | -------------------------------------------------------------------------- | --------------------------------------------- |
| Atomic generation     | Closure swap with rollback                                                 | NixOS, nix-darwin, nix-on-droid, Home Manager |
| Stateful plan / apply | Adopt by import, `prevent_destroy` where loss matters                      | Tailnet, Cachix, Home Assistant, switch       |
| Owned-resource prune  | Controller owns what it created; removing an app is an explicit retirement | k3s workloads                                 |
| Partial-key merge     | Only declared keys are owned; drift is printed, applied, then read back    | Vendor router, Android private stores         |
| Exact set             | Undeclared members are removed or disabled                                 | Root grants, LSPosed scopes, apk world        |
| Observe only          | Drift fails a unit, and nothing is written                                 | UEFI `BootOrder` on the thin clients          |

## Routing and switching

Rendered by [nix-topology](https://github.com/oddlama/nix-topology) from the
host configurations.

![Main network topology](./assets/topology/main.svg)

<details>
<summary>Network segment view</summary>

![Network topology by segment](./assets/topology/network.svg)

</details>

**R1, the edge router,** is an OpenWrt or ImmortalWrt guest under raw QEMU/KVM
on a NixOS host. microvm.nix was ruled out because it only boots NixOS guests.

- Physical NICs are pinned by MAC and handed over as macvtap file descriptors resolved at unit start. The host keeps a static macvlan foothold on the same parent, so it stays reachable when the guest is down.
- ImageBuilder bakes a minimal image that is usable offline. Everything after that is UCI compiled from Nix, so the two distributions are interchangeable.
- Two WAN topologies are built from one module: DMZ behind the access router, or multi-line PPPoE over per-line MAC-VLANs balanced by `mwan3`. Phones tethered over Ethernet or USB are declared as further `mwan3` uplinks in either topology.
- Post-deploy hooks reconcile state UCI cannot express: the installed package world and, in the DMZ topology, an on-demand WireGuard egress for the whole LAN and per-destination TCP MSS clamps in nftables for paths where PMTUD fails silently.

**R0, the access router,** is a fibre ONT with two independent definitions.

- _Vendor firmware, in service._ The unlocked EcoNet image has no configuration API. Its settings are `tcapi` nodes persisted in a flash partition, so a purpose-built reconciler declares them as a Nix attribute tree. It obtains root execution through Samba's `magic script`, restores `smb.conf` immediately, diffs live values, commits, saves, and reads them back. It refuses a configuration that would disable its own transport. A watchdog in RAM reasserts WAN link-layer addressing and DHCP reservations that the firmware rewrites.
- _OpenWrt port, held in reserve._ A separate UCI definition for the slave flash bank covers a bridged access point and switch, with no WAN. The bank layout and recovery path are kept as evaluable data next to the runbook.

**S1, the managed switch,** is driven through a forked OpenTofu provider that adds
the 802.1Q mode resource the upstream one lacks. IGMP snooping and per-port storm
control are declared, and the existing singletons are imported, not recreated.

**Overlay.** The host of R1, not the guest, is the tailnet subnet router, so remote
access survives a router rebuild. The tailnet ACL is adopted from its existing
policy and extended with tag ownership, route auto-approval, split DNS and policy
tests. WireGuard egress is a per-host option with interchangeable providers, and
policy rules keep tailnet and LAN prefixes off the tunnel.

## Home lab

- **Failure domains are deliberate.** Routing and home automation run under systemd outside Kubernetes. Monitoring runs on separate hardware, so it stays up when the router host does not.
- **k3s is part of the system closure.** Workloads are typed Kubernetes resources rendered at evaluation, so deploy-rs is the only apply path and no GitOps controller is needed. Images are built by Nix, preloaded without a registry, and tagged by content hash so that a real change is what triggers a rollout.
- **Attic binary cache.** Builders and CI push to an anonymously readable cache, with a separate authenticated cache for Darwin closures.
- **Observability.** Prometheus scrapes the hosts, and blackbox probes cover devices that expose no metrics. Grafana sits on the same node.
- **Home automation.** Home Assistant and go2rtc run from digest-pinned images beside Mosquitto with per-client topic ACLs, on a dedicated IoT access point. Areas, labels and entity metadata are managed through OpenTofu.
- **Dual-stack publication.** Sites are built as store paths and served as Tor onion services and IPNS-published IPFS roots, separately from their clearnet hosting.
- **Recovery is encoded.** Boot-order drift is detected by partition UUID, Wake-on-LAN senders are declared on peers, and a link watchdog rebinds the PCI device of a NIC that fails to retrain.

## Android

Three devices are converged from designated controllers, beyond what an
unprivileged ADB shell can reach. Typed extensions come from
[nix-android-extensions](https://github.com/DivitMittal/nix-android-extensions).

- **Phone.** APK lockfile with signer identity, KernelSU modules pinned by hash, exact root-grant policy, LSPosed scopes and module preferences, patched applications mounted over stock, per-application egress through a sing-box TUN, accessibility services, and recovery theming.
- **E-ink reader.** Pinned hardware identity, a debloat catalogue that narrows the upstream option type so an unreviewed package cannot be disabled, Magisk modules, and a reproducible boot-media module.
- **Smart display.** 32-bit Android 7 managed from the Linux host it is attached to, including settings persisted inside TWRP.
- **Userland.** The phone also runs a nix-on-droid closure with its own post-quantum SSH daemon, built off-device and deployed over the LAN or through ADB.

Per-device sequencers plan by default, distinguish pending changes from failure,
and leave out steps that need a secret, a recovery boot or a launcher restart.

## Windows

- Configuration evaluates in Nix and activates natively through DSC v3, Scoop, WinGet and PowerShell. WinRM starts on loopback only, and only if a declared resource needs it.
- Custom modules cover an owned firewall rule group, a hardened OpenSSH server with strict key ACLs, supervised login daemons, a WebAuthn provider and a shared clipboard.
- On the paired machine, NixOS-WSL owns the Linux toolchain and nix-win owns whatever has to touch Windows, so nothing is declared on both sides.

## Workstations

- **One T2 MacBook, three operating systems.** macOS, Windows and NixOS each have their own definition, and NixOS has a dedicated T2 installer image.
- **Sway session** assembled from small declarative components, and yabai on macOS.
- **Shared desk.** Pointer and keyboard sharing across machines is derived from one topology with pinned TLS fingerprints, and rendered for each participating OS.
- **Deferred closures.** Large applications can be installed as stubs that realise a pinned store path on first launch, keeping them out of the profile's closure.
- **Hardware policy.** Battery charge limits are written to the SMC during activation, and Apple background services are disabled by launchd domain.
- **GPU passthrough** is available as a gated NixVirt module for a Windows guest. No host enables it.

## Secrets and trust

- **Plaintext stays out of the store.** agenix decrypts host and user secrets on the target at activation. Appliance credentials are decrypted on the workstation at deploy time and injected separately from the declarative payload.
- **Post-quantum by default.** The primary user identity is hybrid ML-KEM-768 and X25519. SSH servers across NixOS, macOS and Android offer only hybrid key exchange.
- **Encrypted state.** The tailnet, Home Assistant and Cachix stacks enforce AES-GCM on OpenTofu state and saved plans, and refuse plaintext.
- **Identifiers are private too.** MAC addresses, drive ids, hardware reports and public server addresses come from the private input as ordinary Nix values.
- **CI has one route in.** Its tailnet tag is granted the cache port, and policy tests assert that management ports are denied.

## Provisioning and delivery

- **Bare metal.** Thin clients PXE-boot a RAM-only image that reports hardware through nixos-facter and serves as the nixos-anywhere source, with disko for layout. A Mac can serve it by proxy-DHCP or over a direct cable. Destructive steps need a preflight and an explicit flag.
- **Activation.** Home-lab nodes use magic rollback, so a change that cuts SSH reverts by itself. VPS nodes disable it because of false rollbacks over NAT. Servers build on the target.
- **CI.** Workflows are generated from Nix. Every NixOS, macOS and Home Manager configuration evaluates on a native runner, and image, topology and lockfile updates are automated.
- **Darwin offload.** macOS closures build on hosted runners, move through the private signed cache, and fall back to artifacts encrypted to the importer's key.
- **Packaging.** Custom derivations and upstream binaries are tracked by nvfetcher or generated release manifests, for Linux and macOS.

## Verification

- **Structural invariants.** Host directories, configuration outputs, Home Manager profiles and deploy nodes must correspond, with exceptions listed by name. Tests force only names and strings, so no host is fully evaluated.
- **Module suites** run under nix-unit against the real NixOS, nix-darwin and Home Manager module systems.
- **Actuators are tested too.** The Android reconcilers and OpenTofu wrappers have unit tests, and shell tooling runs with external commands stubbed.

## Boundaries

- nixpkgs unstable has dropped x86_64-darwin. Those hosts take packages from the 26.05 release while the rest of the fleet tracks unstable.
- nix-on-droid is not evaluated in CI, because it needs an aarch64 build that no cache provides.
- The vendor router's watchdog lives in RAM and has to be restarted after a reboot.
- Only generations roll back. Appliances, Android devices and external control planes converge forward, and nothing reconciles them continuously.
- k3s runs a single server on SQLite and is not highly available.
- This describes one operator's fleet. It is not a general-purpose framework, and most host closures do not build without the private input.

## Satellite repositories

Parts that stand on their own are separate repositories, consumed here as flake
inputs or operated alongside:

- [DivitMittal/ai-nixCfg](https://github.com/DivitMittal/ai-nixCfg): AI/LLM tool configurations extracted for modularity (CLI tools, cloud services, MCP servers, REPL configurations).
- [DivitMittal/quant-nixCfg](https://github.com/DivitMittal/quant-nixCfg): Sandbox environment plus Nix home-manager modules/packages for open-source algorithmic-trading and quant workflows.
- [DivitMittal/nix-android-extensions](https://github.com/DivitMittal/nix-android-extensions): Typed Nix modules and Python reconcilers extending `nix-android` with KernelSU/Magisk root state, Vector/LSPosed scopes, app preferences, and shared-storage payloads, each exposing plan/apply tools.
- `DivitMittal/infra-nixCfg-secrets`: (Private) Contains encrypted secrets managed by `agenix` & `ragenix`.
- [DivitMittal/Vim-Cfg](https://github.com/DivitMittal/Vim-Cfg): Pure-Lua standalone Neovim configuration, deployed via `nix4nvchad`.
- [DivitMittal/Emacs-Cfg](https://github.com/DivitMittal/Emacs-Cfg): An Elisp Doom Emacs configuration, consumed as a flake input via `nix-doom-emacs-unstraightened`.
- [DivitMittal/TLTR](https://github.com/DivitMittal/TLTR): Cross-platform, multi-layer keyboard layout engineered for programmers.
- [DivitMittal/hammerspoon-nix](https://github.com/DivitMittal/hammerspoon-nix): Home-manager module for Hammerspoon, bundling a companion Lua automation configuration.
- [DivitMittal/firefox-nixCfg](https://github.com/DivitMittal/firefox-nixCfg): Shared Firefox configuration for Home Manager and Windows (nix-win).
- [DivitMittal/tidalcycles-nix](https://github.com/DivitMittal/tidalcycles-nix): A Nix flake for the TidalCycles live-coding environment.
- [DivitMittal/term-nixCfg](https://github.com/DivitMittal/term-nixCfg): Terminal emulator configuration module.
- [DivitMittal/forge-tofu](https://github.com/DivitMittal/forge-tofu): OpenTofu and Terragrunt units that manage repositories and Actions environments across Git forges.

## References

- [Builders and flake outputs](./flake/README.md)
- [Layering and override order](./common/README.md)
- [Host inventory](./hosts/README.md)
- [Test suites](./tests/README.md)
- [License: HONCL-1.0](./LICENSE)

<div align="right">

[![][back-to-top]](#top)

</div>

[back-to-top]: https://img.shields.io/badge/-BACK_TO_TOP-151515?style=flat-square&color=purple
