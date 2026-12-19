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

<div align='center'>

### One flake. Every device I own.

**28** machine configs · **9** platform classes · **2,177** commits · **453** Nix modules · **68** flake inputs · **42** custom packages · **11** CI pipelines · **13** satellite repos

_From a router and a network switch to Android phones, VPSes, a k3s homelab, and a triple-boot laptop, everything builds from this repo._

</div>

| Domain             | What is declared here                                                                        |
| ------------------ | -------------------------------------------------------------------------------------------- |
| **Workstations**   | macOS (`nix-darwin`), NixOS, WSL, Windows (`nix-win` + PowerShell DSC v3)                    |
| **Mobile**         | Android device builds (B1, E1, M1) with recovery tooling, `nix-on-droid`                     |
| **Network**        | OpenWrt router (R1), managed switch (S1), Tailscale mesh, auto-generated topology            |
| **Servers**        | VPS fleet (VPS0-2), T1-T3 homelab with k3s, Attic binary cache, BIOS boot order, Wake-on-LAN |
| **Boot & install** | Custom installer ISOs, PXE netboot images                                                    |
| **CI/CD**          | Per-platform build matrix, darwin build offload, ISO releases, lockfile bumps                |

---

## Contents

- [Overview](#overview)
- [Network Topology](#network-topology)
- [Quick Start](#quick-start)
- [Nix Operator Tools](#nix-operator-tools)
- [Architecture](#architecture)
- [Project Structure](#project-structure)
- [Theme Pipeline](#theme-pipeline)
- [Home Manager Profile Graph](#home-manager-profile-graph)
- [USB DAC Profiles](#usb-dac-profiles)
- [Secrets Management](#secrets-management)
- [Satellite Repositories](#satellite-repositories)

---

## Overview

This repository is a configuration-management platform built on [Nix](https://github.com/nixos/nix), using [Nix Flakes](https://nixos.wiki/wiki/Flakes), [Home Manager](https://github.com/nix-community/home-manager), and system-specific modules ([NixOS](https://nixos.org/), [nix-darwin](https://github.com/LnL7/nix-darwin), [nix-on-droid](https://github.com/nix-community/nix-on-droid)) to deliver a declarative, reproducible, and auditable environment across a heterogeneous fleet of hosts, operating systems, and user profiles:

- **macOS** (via `nix-darwin`)
- **Android** (via `nix-on-droid`)
- **\*nix (NixOS)** (including WSL via `NixOS-WSL`)
- **Windows** (via [`nix-win`](https://github.com/jacobbrugh/nix-win), applying machine-scope state through PowerShell **DSC v3**)
- **USB DACs** (declarative hardware PEQ profiles applied manually over USB HID from macOS)

A single universal builder composes shared infrastructure, platform defaults, and per-host overrides into reproducible system closures, so every node in the fleet is built from the same codified module graph rather than bespoke, hand-maintained setup.

## Network Topology

Generated by [nix-topology](https://github.com/oddlama/nix-topology) from the same configs that build the hosts, and re-rendered by GitHub Actions whenever they change.

![Main Network Topology](./assets/topology/main.svg)

<details>
<summary><b>Network segment view</b></summary>

![Network Topology View](./assets/topology/network.svg)

</details>

## Quick Start

Drop into a pre-built shell environment without cloning or installing anything:

| Command                                           | Environment                                                            | Platform   |
| ------------------------------------------------- | ---------------------------------------------------------------------- | ---------- |
| `nix run github:DivitMittal/infra-nixCfg#tty`     | Full TTY toolchain (shells, editors, multiplexers, VCS, file tools, …) | all        |
| `nix run github:DivitMittal/infra-nixCfg#desktop` | TTY + Wayland compositor stack (sway, swaybar, mako, …)                | Linux only |

Each command drops you into `$SHELL` with the environment's packages prepended to `PATH`. No activation, no home-manager switch — ephemeral by design.

> The TTY environment already includes the AI toolchain via [ai-nixCfg](https://github.com/DivitMittal/ai-nixCfg).
> For an AI-only shell use `nix run github:DivitMittal/ai-nixCfg#ai`.

## Nix Operator Tools

<details>
<summary>Optional shell with <code>nh</code>, <code>dix</code>, <code>nixploit</code>, <code>nixtopsy</code>, and <code>rom</code></summary>

From the checkout, run `nix develop .#nix-tools` to put the following tools on your `PATH`:

- [`nh`](https://github.com/nix-community/nh): Build a NixOS, nix-darwin, or Home Manager configuration with a more readable progress display.
- [`dix`](https://github.com/manic-systems/dix): Compare two Nix store paths to see what changed before switching.
- [`nixploit`](https://github.com/manic-systems/nixploit): Check your own closures for known vulnerabilities and review the findings manually.
- [`nixtopsy`](https://github.com/manic-systems/nixtopsy): Explore a closure interactively to understand why a dependency is present or taking up space.
- [`rom`](https://github.com/manic-systems/rom): Watch Nix build progress without changing the rebuild workflow.

The shell is available on Linux and macOS, with all five tools on every platform. Intel Macs stay on the repo's nixpkgs 26.05 pin. The Rust tools are built there with a current Rust from [rust-overlay](https://github.com/oxalica/rust-overlay), because the Rust in that pin is too old.

For a one-off command, try `nix develop .#nix-tools -c dix --help`. Entering the shell does not activate a configuration, schedule vulnerability scans, or run garbage collection. The default devshell and `hms`, `hts`, and deploy workflows are unchanged.

</details>

---

## Architecture

Every host — NixOS, nix-darwin, nix-on-droid, ISO, or standalone home-manager — is built by a single universal function `mkCfg` (`flake/builders/mkCfg.nix`). It dispatches by `class` to the right configuration builder, then composes a layered module bundle: universal defaults from `common/all/`, platform defaults from `common/hosts/<class>/`, host-specific overrides from `hosts/<class>/<name>/`, and (for home-manager configs) user-domain modules from `home/<domain>/`.

```mermaid
flowchart LR
  subgraph inputs["Flake inputs"]
    direction TB
    np[nixpkgs]
    hm[home-manager]
    nd[nix-darwin]
    nod[nix-on-droid]
    sty[stylix]
    sec["infra-nixCfg-secrets<br/>(private)"]
    more["…+15 more"]
  end

  subgraph layers["Module layers"]
    direction TB
    L1["<b>common/all/</b><br/>shared by every config"]
    L2["<b>common/hosts/&lt;class&gt;/</b><br/>platform defaults"]
    L3["<b>hosts/&lt;class&gt;/&lt;name&gt;/</b><br/>per-host overrides"]
    L4["<b>home/&lt;domain&gt;/</b><br/>home-manager modules"]
    L1 --> L2 --> L3
    L1 --> L4
  end

  mkCfg(["<b>flake/builders/mkCfg.nix</b><br/>universal builder"])

  subgraph outs["Flake outputs"]
    direction TB
    O1[nixosConfigurations]
    O2[darwinConfigurations]
    O3[nixOnDroidConfigurations]
    O4[homeConfigurations]
  end

  inputs --> mkCfg
  layers --> mkCfg
  mkCfg --> outs
```

`mkCfg` is class-driven; each class picks a different system builder and a different slice of modules. See [`flake/README.md`](./flake/README.md) for the dispatch flowchart and [`common/README.md`](./common/README.md) for the override hierarchy.

<details>
<summary><b>Windows hosts and deployment</b></summary>

Windows hosts use `flake/builders/mkWinCfg.nix` and expose `winConfigurations.l1` and
`winConfigurations.l2`. On L2, `nixosConfigurations.L2W` manages the `NixOS`
WSL distro and its Linux tools; nix-win manages Windows apps, PowerShell, Git,
and Starship. The separate `homeConfigurations.WSL` dotfile sync applies only
to the older `WSL` host, so it does not overwrite L2's nix-win files.

From a configured Nix workstation, run `win-deploy L2` in `nix develop` to
deploy both sides, or use `--wsl-only`, `--win-only`, or `--build`. The Windows
user must be logged on for nix-win activation. `--build` builds the Windows
configuration without activating it. Only committed source is deployed.

</details>

---

## Project Structure

The repository is organized using [flake-parts](https://github.com/hercules-ci/flake-parts) for better modularity.

<details>
<summary>Directory tree</summary>

```
.
├── flake/      # flake-parts modules — mkCfg, devshells, checks, actions, topology
├── common/     # shared layers: all/, home/, hosts/{all,darwin,droid,iso,nixos}/
├── hosts/      # per-host overrides: darwin/L1, nixos/{L2,L1N,WSL}, droid/M1, iso/
├── home/       # home-manager modules by domain: tty/ gui/ tools/ media/ comms/ dev/ web/
├── modules/    # reusable NixOS/HM/darwin modules
├── overlays/   # nixpkgs overlays (custom, customDarwin)
├── pkgs/       # derivations: custom/ and darwin/
├── lib/        # custom Nix utility functions (palette, scanPaths, …)
├── utils/      # rebuild wrapper scripts
├── templates/  # flake templates (vanilla)
├── assets/     # topology SVGs, wallpapers, profile graph
└── flake.nix   # entry point — inputs, nixConfig, flake-parts wiring
```

</details>

## Theme Pipeline

A single source-of-truth palette (`lib/palette.nix`) — pitch-black background, neon cyan/magenta accents, soft white-blue foreground — feeds every themed surface in the repo. Stylix consumes it at three layers (home-manager / NixOS / nix-darwin) and theming-aware modules pull from it directly.

<details>
<summary>Theme flow diagram</summary>

```mermaid
flowchart LR
  palette[("<b>lib/palette.nix</b><br/>16-color base16 +<br/>fonts + opacity + wallpaper")]

  palette --> sHome["common/home/stylix.nix"]
  palette --> sNixos["common/hosts/nixos/stylix.nix"]
  palette --> sDarwin["common/hosts/darwin/stylix.nix"]
  palette --> wezterm["home/gui/emulators/wezterm.nix"]

  sHome --> aHome["bat · btop · fzf · gtk · qt<br/>firefox · helix · fish · mako<br/>sway · swaybar · i3status-rust<br/>swaylock · …all stylix targets"]
  sNixos --> aNixos["TTY console · GDM/SDDM<br/>plymouth · system GTK"]
  sDarwin --> aDarwin["nix-darwin system bits"]
  wezterm --> aWezterm["generated cyberpunk.toml<br/>consumed by term-nixCfg"]
```

</details>

See [`lib/README.md`](./lib/README.md) for the palette structure and how to retune it.

## Home Manager Profile Graph

This dependency graph visualizes the dependencies of the Home-Manager profile configuration:

![Home Manager Profile Dependency Graph](./assets/home_graph.png)

## USB DAC Profiles

Declarative parametric EQ profiles for USB DACs are declared under `home/media/music/` and modeled as device nodes (`D1`, `D2`) in `flake/network/topology.nix`. Profiles are **not** flashed automatically during activation; each wrapper defaults to a dry run.

| Device | Node | Hosts | Module / Profile | Tool | Apply command |
| --- | --- | --- | --- | --- | --- |
| FiiO BTR13 | `D1` | `L1`, `ASL1` | `fiio-btr13.nix`, `_btr13-profile.nix` | `fiioctl` ([fork](https://github.com/DivitMittal/fiioctl/tree/fix/btr13-interface-and-profile)) | `btr13-apply [--write]` |
| Audiocular Aura | `D2` | `L1` | `aura.nix`, `_aura-profile.nix` | `pkgs.custom.dac-peq` (`0x3302:0x43C9`) | `aura-apply [--ram\|--flash]` |

Profile files use a leading underscore so `import-tree` skips them and only the intended hosts import them via `home/configurations.nix`. Generated payloads are written to `$XDG_CONFIG_HOME/fiio/btr13.jsonl` and `$XDG_CONFIG_HOME/audiocular/aura.json`.

## Secrets Management

⚠️ **Building this configuration requires access to the private `DivitMittal/infra-nixCfg-secrets` repo and a corresponding [age](https://github.com/FiloSottile/age)-compatible `ssh` private key.**

<details>
<summary>How secrets are managed</summary>

Secrets (API keys, passwords, sensitive configurations) are managed via [agenix](https://github.com/ryantm/agenix), specifically [ragenix](https://github.com/yaxitech/ragenix).

1.  Secrets are encrypted against authorized maintainers' `ssh` public keys, registered explicitly with `ragenix`.
2.  The encrypted files reside in a **private** GitHub repository: `DivitMittal/infra-nixCfg-secrets`. This repository is referenced as a flake input.
3.  During the Nix build process, `agenix` decrypts these files using the matching private key held by the building maintainer.
4.  The decrypted files are placed in the Nix store & symlinked to their target locations.

</details>

## Satellite Repositories

Functionality is deliberately extracted into satellite repositories and consumed back as flake inputs, keeping this repository focused on fleet-wide orchestration rather than growing into a monolith:

- [DivitMittal/ai-nixCfg](https://github.com/DivitMittal/ai-nixCfg): AI/LLM tool configurations extracted for modularity (CLI tools, cloud services, MCP servers, REPL configurations).
- [DivitMittal/quant-nixCfg](https://github.com/DivitMittal/quant-nixCfg): Sandbox environment plus Nix home-manager modules/packages for open-source algorithmic-trading and quant workflows.
- [DivitMittal/playbooks-4-windows](https://github.com/DivitMittal/playbooks-4-windows): Ansible IaC for the Windows 11 boot on the x86_64 MacBook (triple-boot partner of L1 & L1N); manages Scoop/Winget/MSYS2 packages, registry, and dotfiles.
- [DivitMittal/nix-android-extensions](https://github.com/DivitMittal/nix-android-extensions): Typed Nix modules and Python reconcilers extending `nix-android` with KernelSU/Magisk root state, Vector/LSPosed scopes, app preferences, and shared-storage payloads, each exposing plan/apply tools.
- `DivitMittal/infra-nixCfg-secrets`: (Private) Contains encrypted secrets managed by `agenix` & `ragenix`.
- [DivitMittal/Vim-Cfg](https://github.com/DivitMittal/Vim-Cfg): Pure-Lua standalone Neovim configuration, deployed via `nix4nvchad`.
- [DivitMittal/Emacs-Cfg](https://github.com/DivitMittal/Emacs-Cfg): An Elisp Doom Emacs configuration, consumed as a flake input via `nix-doom-emacs-unstraightened`.
- [DivitMittal/TLTR](https://github.com/DivitMittal/TLTR): Cross-platform, multi-layer keyboard layout engineered for programmers.
- [DivitMittal/hammerspoon-nix](https://github.com/DivitMittal/hammerspoon-nix): Home-manager module for Hammerspoon, bundling a companion Lua automation configuration.
- [DivitMittal/firefox-nixCfg](https://github.com/DivitMittal/firefox-nixCfg): Shared Firefox configuration for Home Manager and Windows (nix-win).
- [DivitMittal/tidalcycles-nix](https://github.com/DivitMittal/tidalcycles-nix): A Nix flake for the TidalCycles live-coding environment.
- [DivitMittal/term-nixCfg](https://github.com/DivitMittal/term-nixCfg): Terminal emulator configuration module.
- [DivitMittal/forge-tofu](https://github.com/DivitMittal/forge-tofu): Terraform configurations for managing the GitHub organization's infrastructure.

<div align="right">

[![][back-to-top]](#top)

</div>

[back-to-top]: https://img.shields.io/badge/-BACK_TO_TOP-151515?style=flat-square&color=purple
