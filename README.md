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
- [Composition](#composition)
- [Two kinds of target](#two-kinds-of-target)
- [Network](#network)
- [Secrets and private facts](#secrets-and-private-facts)
- [Deployment](#deployment)
- [Verification](#verification)
- [Constraints](#constraints)
- [Satellite repositories](#satellite-repositories)
- [References](#references)

---

## Scope

One flake describes the machines and network devices of a mixed fleet, using a
shared module graph.

| Class               | Evaluator                               | Activation                              |
| ------------------- | --------------------------------------- | --------------------------------------- |
| NixOS, NixOS-WSL    | `nixosSystem`                           | local switch, or deploy-rs over SSH     |
| macOS               | nix-darwin                              | local switch                            |
| Windows             | nix-win, with PowerShell DSC v3         | `win-deploy` from a workstation         |
| Android userland    | nix-on-droid                            | deploy-rs over LAN or ADB               |
| Android device      | nix-android with nix-android-extensions | controller-side convergence over ADB    |
| User environment    | Home Manager, standalone                | local switch, or a separate deploy node |
| Routers             | UCI generated from Nix                  | pushed over SSH                         |
| Switch, SaaS        | terranix, compiled to OpenTofu JSON     | OpenTofu from a workstation             |
| Installers, netboot | `nixosSystem`                           | ISO, or PXE into RAM                    |

## Composition

`mkCfg` builds the NixOS, macOS, nix-on-droid, Home Manager and installer
configurations. It takes a class, a host name and a system, selects the
evaluator, and assembles modules from general to specific. Host files contain
only what differs.

```mermaid
flowchart LR
  shared["common/shared<br/>options for every evaluator"]
  all["common/all"]
  cls["common/hosts/&lt;class&gt;"]
  host["hosts/&lt;class&gt;/&lt;name&gt;"]
  home["common/home + home/&lt;domain&gt;"]
  sysb(["mkCfg<br/>system classes"])
  homeb(["mkCfg<br/>class = home"])
  shared --> sysb
  all --> sysb
  cls --> sysb
  host --> sysb
  shared --> homeb
  all --> homeb
  home --> homeb
  sysb --> sys["system closure"]
  homeb --> hm["Home Manager closure"]
```

- **Imports follow the directory tree.** Adding a file to a layer includes it. A leading underscore opts a path out, which keeps code shared by a few hosts away from the rest.
- **Home Manager is not nested in the system.** User and system closures build and activate independently, so a user-level change never needs a system rebuild.
- **Cross-evaluator settings are options, not copies.** `common/shared` declares values such as Git and prompt settings once. Home Manager and nix-win are separate module systems, and both read them.
- **Windows has its own constructor.** nix-win's entry point rejects unknown arguments, so `mkWinCfg` mirrors the layering instead of adding a special case to the path the other classes use.
- **One palette.** `lib/palette.nix` feeds Stylix at the system and user layers, and themed modules that Stylix does not cover.

## Two kinds of target

Most targets activate a closure and can return to an earlier generation. Others
hold their own mutable state and only expose an API: the switch, the tailnet,
Cachix and Home Assistant. Those are written as terranix modules and reconciled
by OpenTofu, with plan as a separate step from apply.

Routers sit between the two. The image is a minimal bootable base with its
packages baked in, and all later configuration is UCI rendered from Nix. The
edge router's UCI therefore applies to either an OpenWrt or an ImmortalWrt image.

## Network

Rendered by [nix-topology](https://github.com/oddlama/nix-topology) from the
configurations that build the hosts.

![Main network topology](./assets/topology/main.svg)

<details>
<summary>Network segment view</summary>

![Network topology by segment](./assets/topology/network.svg)

</details>

The edge router is a virtual machine on a NixOS host, attached to its physical
NICs. It runs directly under QEMU/KVM because microvm.nix only boots NixOS
guests. That host stays outside the k3s cluster and runs household services
under systemd, so a cluster failure cannot take down routing or home automation.

## Secrets and private facts

Two kinds of data are kept out of this repository, in a private flake input:

- **Secrets** are age-encrypted files. For hosts and users, agenix decrypts them on the target at activation, so plaintext does not enter the Nix store. The primary user identity is a hybrid ML-KEM-768 and X25519 key, with an Ed25519 key kept for files that have not been rekeyed.
- **Identifiers** that are not secret but should not be public, such as MAC addresses, hardware reports and public server addresses, are read as ordinary Nix values.

A full build therefore needs access to that input.

## Deployment

- **Rollback depends on the path to the host.** Home-lab nodes use deploy-rs magic rollback, because a change that cuts SSH would otherwise need a visit to the machine. It is disabled on the VPS nodes, where it risks false rollbacks over NAT.
- **Servers build on the target.** The workstation may be macOS, which cannot build Linux closures natively.
- **System and home profiles are separate deploy nodes** on the VPS hosts.
- **First installation is a separate tool.** It runs nixos-anywhere behind preflight checks and a flag that confirms disk destruction. Home-lab machines boot a RAM-only image over PXE, which reports their hardware through nixos-facter.

## Verification

- **Structural tests** assert that host directories, configuration outputs, Home Manager profiles and deploy nodes correspond, with deliberate exceptions listed by name. They force only names and plain strings, so no host is fully evaluated.
- **Evaluation in CI** runs each NixOS, macOS and Home Manager configuration on a runner of its own system, since Darwin configurations can import from Darwin-only derivations. A configuration that throws stays in the matrix and fails its own job.
- **Module tests** evaluate custom modules through the real module system. Shell tooling is tested with external commands stubbed.
- **Workflows are generated** from Nix, in the same flake they test.

## Constraints

- nixpkgs unstable has dropped x86_64-darwin. Those hosts take packages from the 26.05 release while the rest of the fleet tracks unstable.
- nix-on-droid configurations are not evaluated in CI, because they need an aarch64 build that no cache provides.
- Targets managed through an API can drift between applies. Nothing reconciles them continuously.
- This describes one operator's fleet. It is not a general-purpose framework.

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
