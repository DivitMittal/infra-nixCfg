<div id="top">
    <div align="center">
        <img alt='An abstract image of a donut-like object' title='Qezta' height=250 width=250 src='./assets/qezta.gif' style="position: relative; top: 0; right: 0;" /><sup>™</sup>
        <h1 align='center'>infra-nixCfg</h1>
        <p>The Qezta torus logo, including its animated version, is a trademark of Qezta (OPC) Pvt. Ltd.</p>
        <strong>Multi-evaluator Nix monorepo. Typed lowering and heterogeneous convergence across firmware, L2 to L7, orchestration, userland and external control planes.</strong>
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

- [Cardinality](#cardinality)
- [Planes](#planes)
- [Evaluation](#evaluation)
- [Convergence semantics](#convergence-semantics)
- [Network](#network)
- [Compute and orchestration](#compute-and-orchestration)
- [Mobile and embedded](#mobile-and-embedded)
- [Endpoints](#endpoints)
- [Trust](#trust)
- [Supply chain](#supply-chain)
- [Assurance](#assurance)
- [Constraints](#constraints)
- [Federated flakes](#federated-flakes)
- [License](#license)

---

## Cardinality

| Dimension            | December 2026                                                                                     |
| -------------------- | ------------------------------------------------------------------------------------------------- |
| System closures      | 18 NixOS (3 ISO, 1 netboot), 2 nix-darwin, 1 nix-on-droid                                         |
| User closures        | 16 standalone Home Manager generations                                                            |
| Non-closure targets  | 2 nix-win, 3 nix-android, 2 OpenWrt, 1 vendor ONT, 1 managed switch, 3 SaaS or API control planes |
| Activation           | 12 deploy-rs nodes with system, user and ADB-tunnelled profiles                                   |
| Nix platforms        | `x86_64-linux`, `aarch64-linux`, `x86_64-darwin`, `aarch64-darwin`                                |
| Input graph          | 70 direct flake inputs, 244 locked nodes, 3 concurrent nixpkgs channels                           |
| Source               | 513 Nix files, about 35k lines, excluding generated sources                                       |
| Out-of-tree packages | 54 derivations                                                                                    |
| CI                   | 11 workflows, all emitted from Nix                                                                |

## Planes

| Plane            | Substrate                                                                     | Intermediate representation                       | Actuator                                |
| ---------------- | ----------------------------------------------------------------------------- | ------------------------------------------------- | --------------------------------------- |
| Firmware         | UEFI NVRAM, SMBIOS and BIOS inventory, Apple SMC                              | Module options, boot-entry predicates             | Drift units, activation scripts         |
| Provisioning     | PXE, proxy-DHCP, ISO, T2 and Apple Silicon media                              | RAM-only netboot image, iPXE chain, disko layouts | nixos-anywhere, pixiecore, dnsmasq      |
| Linux            | x86 bare metal, T2, Asahi, ARM and x86 KVM VPS, WSL2, Lima                    | NixOS toplevel                                    | deploy-rs, `switch-to-configuration`    |
| Darwin           | Intel, Apple Silicon                                                          | nix-darwin system, launchd domains                | `darwin-rebuild`                        |
| Windows          | Two NT installs, one co-resident with NixOS-WSL                               | DSC v3 documents, Scoop and WinGet sets, PS7      | nix-win over OpenSSH                    |
| Android platform | Rooted handset, e-ink reader, 32-bit smart display                            | nix-android manifest, typed extension state       | ADB reconcilers                         |
| Android userland | nix-on-droid                                                                  | Activation package                                | deploy-rs over LAN or ADB-forwarded SSH |
| Edge routing     | OpenWrt or ImmortalWrt guest on QEMU/KVM                                      | ImageBuilder rootfs, UCI, nftables, apk world     | nuci                                    |
| Access routing   | GPON ONT: unlocked EcoNet vendor firmware, OpenWrt port on the alternate bank | `tcapi` node tree, UCI                            | Purpose-built reconciler, nuci          |
| Switching        | Managed L2 switch                                                             | terranix to OpenTofu JSON                         | Forked provider                         |
| Orchestration    | k3s                                                                           | nixidy-typed resources, OCI archives              | In-closure AddOn controller             |
| Control planes   | Tailnet policy, Home Assistant registries, Cachix                             | terranix to OpenTofu JSON                         | OpenTofu, client-side encrypted state   |
| Publication      | Onion services, IPFS, IPNS                                                    | Store paths                                       | Tor, nginx, Kubo                        |
| User environment | Home Manager, decoupled from every system closure                             | Activation package                                | `home-manager`, deploy-rs               |

## Evaluation

```mermaid
flowchart LR
  opt["cross-evaluator<br/>option layer"] --> sys & nt
  mod["universal → class → host<br/>path-derived imports"] --> sys & nt
  dom["user domains"] --> sys
  prv[("private input")] --> sys & droid & net & cp
  sys["NixOS · nix-darwin · nix-on-droid<br/>Home Manager · ISO · netboot"] --> gen(["generation"])
  nt["nix-win"] --> dsc(["DSC v3"])
  droid["nix-android"] --> adb(["ADB"])
  net["UCI · tcapi"] --> app(["appliance"])
  cp["terranix"] --> tf(["OpenTofu"])
  k8s["nixidy"] --> sys
  sys --> topo["nix-topology"]
```

- **Class-dispatched constructor** over disjoint module systems, with separate constructors where foreign `specialArgs` contracts or layering preclude unification.
- **Cross-evaluator options**: a single declaration surface rendered by module systems that share no fixpoint.
- **Path-derived import graph** through `import-tree` on flake-parts, with channel-pinned package sets exposed as `pkgs` attributes.
- **Kubernetes, topology and CI as evaluation products**, not as parallel sources of truth.
- **Palette as data**: one base16 scheme propagated through Stylix at three module layers, and through terminal targets outside its reach.

### Home Manager closure

`x86_64-darwin` user generation, rendered by
[nix-visualize](https://github.com/craigmbooth/nix-visualize). March 2026 snapshot.

![Home Manager closure dependency graph](./assets/home_graph.png)

## Convergence semantics

| Class                | Ownership model                            | Domain                                        |
| -------------------- | ------------------------------------------ | --------------------------------------------- |
| Atomic generation    | Total, with rollback                       | NixOS, nix-darwin, nix-on-droid, Home Manager |
| Stateful plan        | Import-first adoption, guarded destruction | Tailnet, Cachix, Home Assistant, switch       |
| Owned-resource prune | Controller-scoped, explicit retirement     | k3s AddOns                                    |
| Partial-key merge    | Declared keys only, read-back verified     | Vendor ONT, Android private stores            |
| Exact set            | Closed world, undeclared members revoked   | Root grants, LSPosed scopes, apk world        |
| Observe only         | Predicate failure surfaces as unit failure | UEFI `BootOrder`                              |

## Network

Derived by [nix-topology](https://github.com/oddlama/nix-topology).

![Main network topology](./assets/topology/main.svg)

<details>
<summary>Segment view</summary>

![Network topology by segment](./assets/topology/network.svg)

</details>

- **R1, virtual edge.** macvtap passthrough with host-side macvlan isolation bypass, distribution-agnostic UCI, double-NAT DMZ or multi-session PPPoE over per-line MAC-VLANs, `mwan3` policy routing with Ethernet and USB tether failover, on-demand WireGuard egress, and per-destination MSS clamping for PMTUD black holes.
- **R0, access ONT.** Dual-bank and dual-definition. The vendor firmware has no configuration API and is still converged declaratively, with drift detection, secret redaction, transport self-preservation and WAN identity supervision. An OpenWrt definition targets the other bank.
- **S1, L2 fabric.** 802.1Q mode, IGMP snooping and per-port storm control through a provider fork.
- **Overlay.** Tailscale subnet routing from the hypervisor, not the guest. ACLs, tag ownership, route auto-approval, split DNS and policy tests are managed as code.
- **Egress.** Provider-polymorphic WireGuard (WARP, Mullvad, Proton) with policy-routed exemptions for the overlay and LAN.
- **Radio and IoT.** Dedicated 2.4 GHz segment on the hypervisor, routed without a second NAT.

## Compute and orchestration

- **k3s inside the system closure.** Typed resources rendered at evaluation, with Helm and raw YAML as escape hatches, registry-less image preload, content-addressed rollout. No GitOps controller.
- **Partitioned failure domains.** Routing and automation under systemd, application workloads under Kubernetes, telemetry on separate hardware.
- **Virtualisation.** Raw QEMU/KVM, Lima, WSL2, and a gated VFIO and NixVirt module that no host currently enables.
- **Telemetry.** Prometheus, node and blackbox exporters, Grafana, and an opt-in SNMP path.
- **Automation.** Home Assistant and go2rtc pinned by digest, Mosquitto with per-client topic ACLs, WLED, and registry metadata under OpenTofu.
- **Shared services.** Attic, an LLM API gateway, RSSHub, a containerised SSH application, and Tor and IPNS mirrors of clearnet sites.
- **Agent hosts.** Lingering user sessions with raised inotify and descriptor ceilings, zram and `systemd-oomd`.
- **Recovery.** Wake-on-LAN peers, magic rollback, boot-entry verification by ESP PARTUUID, and PCI rebind on failed link training.

## Mobile and embedded

- **Handset.** Signer-pinned APK lock, KernelSU modules and grants, LSPosed scopes and module preferences, systemless application overlays, per-package egress through a sing-box TUN, recovery theming, and a nix-on-droid userland.
- **E-ink reader.** Hardware-identity gating, a type-narrowed debloat catalogue, Magisk modules and deterministic boot media.
- **Smart display.** Legacy 32-bit Android converged from its attached Linux host, including state held by TWRP.
- **Sequencing.** Plan-first composition with distinct exit states for pending, converged and failed.

Typed extensions are factored out into
[nix-android-extensions](https://github.com/DivitMittal/nix-android-extensions).

## Endpoints

- **Tri-boot T2 hardware**, with separate Darwin, NT and NixOS definitions and dedicated install media.
- **NT.** Owned firewall rule groups, ACL-strict OpenSSH, supervised logon daemons, a WebAuthn provider, and loopback-only WinRM on demand. WSL and NT ownership do not overlap.
- **Darwin.** launchd domain suppression, SMC charge policy, yabai, and Homebrew under Nix.
- **Linux.** Sway on Wayland, with T2 and Asahi hardware enablement.
- **Cross-OS peripherals.** Fingerprint-pinned input sharing generated from one adjacency map, and a clipboard mesh.
- **Deferred realisation.** Pinned store paths behind first-launch stubs, outside the profile closure.

## Trust

- **Secrets.** agenix at system and user scope. Appliance credentials bypass the store and the declarative payload.
- **Post-quantum.** Hybrid ML-KEM-768 and X25519 recipients, with hybrid-only SSH key exchange on NixOS, macOS and Android.
- **State.** Enforced PBKDF2 and AES-GCM over OpenTofu state and plans for tailnet, Home Assistant and Cachix.
- **Identifiers.** Link-layer addresses, disk identities, hardware reports and public endpoints are injected from a private input.
- **CI reachability.** Ephemeral tagged tailnet identity, scoped to one service port and covered by deny assertions.

## Supply chain

- **Caches.** Self-hosted Attic with separate public and authenticated Darwin stores, plus Cachix.
- **Darwin offload.** Hosted native builders, signature-verified cache transport, and a recipient-encrypted artifact fallback.
- **Updates.** nvfetcher, generated release manifests, and automated lock, image and topology refreshes.
- **Activation policy.** Magic rollback and remote builds are set per node according to link characteristics.

## Assurance

- **Bijection checks** across host directories, flake outputs, user profiles and deploy nodes, with named exemptions and no host forced.
- **nix-unit** against the real NixOS, nix-darwin and Home Manager module systems.
- **Actuator tests** for Python reconcilers and OpenTofu wrappers, and Bats suites with stubbed externals.
- **Per-platform evaluation** on native runners, which accommodates import-from-derivation.
- **Static analysis** with alejandra, deadnix, statix and shfmt, plus private-key detection.

## Constraints

- `x86_64-darwin` is held on nixpkgs 26.05 while the rest of the fleet tracks unstable.
- Non-generational targets converge forward only, and nothing reconciles them continuously apart from k3s and the ONT supervisor.
- k3s is deliberately single-server on SQLite.
- nix-on-droid is excluded from CI evaluation.
- Most host closures need the private input. This is an operated fleet, not a framework or template.

## Federated flakes

| Repository                                                                      | Concern                                                                    |
| ------------------------------------------------------------------------------- | -------------------------------------------------------------------------- |
| `infra-nixCfg-secrets` (private)                                                | age ciphertext, identifiers, hardware reports                              |
| [nix-android-extensions](https://github.com/DivitMittal/nix-android-extensions) | Root, hook-framework and shared-storage state for nix-android              |
| [forge-tofu](https://github.com/DivitMittal/forge-tofu)                         | Multi-forge repository and environment governance, OpenTofu and Terragrunt |
| [ai-nixCfg](https://github.com/DivitMittal/ai-nixCfg)                           | Agent CLIs, MCP servers, model gateways                                    |
| `quant-nixCfg` (private) | Quantitative and algorithmic-trading environments                          |
| [firefox-nixCfg](https://github.com/DivitMittal/firefox-nixCfg)                 | Browser policy across Home Manager and nix-win                             |
| [term-nixCfg](https://github.com/DivitMittal/term-nixCfg)                       | Terminal emulators                                                         |
| [Vim-Cfg](https://github.com/DivitMittal/Vim-Cfg)                               | Neovim, through nix4nvchad                                                 |
| [Emacs-Cfg](https://github.com/DivitMittal/Emacs-Cfg)                           | Doom Emacs, through nix-doom-emacs-unstraightened                          |
| [hammerspoon-nix](https://github.com/DivitMittal/hammerspoon-nix)               | macOS automation module                                                    |
| [TLTR](https://github.com/DivitMittal/TLTR)                                     | Cross-platform multi-layer keyboard layout                                 |
| [tidalcycles-nix](https://github.com/DivitMittal/tidalcycles-nix)               | Live-coding toolchain                                                      |
| [PKMS](https://github.com/DivitMittal/PKMS) | Notes, agenda, task and time-tracking tooling |

## License

Source-available under [HONCL-1.0](./LICENSE): humans only, non-commercial, copyleft.

<div align="right">

[![][back-to-top]](#top)

</div>

[back-to-top]: https://img.shields.io/badge/-BACK_TO_TOP-151515?style=flat-square&color=purple
