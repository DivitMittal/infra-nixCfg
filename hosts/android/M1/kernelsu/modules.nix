# M1's KernelSU modules, pinned by URL + sha256 and applied by `nix run .#m1-ksu -- --serial SERIAL [plan|apply]`.
# Each hash was checked against the GitHub release asset digest (HideNavBar's release predates digests),
# and each attribute name equals the zip's module.prop `id=` (ksu.py enforces this).
# Optional per module: `enable` (default true), `order` (default 100, lower installs first).
# `susfs_manager` from the Nord's list is not here: it was the built-in SUSFS module some KernelSU forks
# generate, not a standalone release, and KernelSU Next has no equivalent.
let
  sources = import ../../release-sources.nix;
  tracked = name: {inherit (sources.${name}.src) url sha256;};
  gh = repo: tag: file: "https://github.com/${repo}/releases/download/${tag}/${file}";
  jhc = gh "j-hc/revanced-magisk-module";
in {
  Re-Malwack = tracked "re-malwack";
  # Mountless, offline ARM64 payload. Authentication state is outside the module tree.
  shellscaled = {
    url = gh "KyuubiRan/Shellscaled" "v1.104.7-r1" "Shellscaled-1.104.7-r1-arm64.zip";
    sha256 = "688b3849a985580fc9fc4e24b85d6e7180c5c1f3c09958bfa109a49acb1109ea";
  };
  # Metamodule: once staged, KernelSU blocks every other install until a reboot, so it goes first
  # and the first apply on a fresh phone needs apply -> reboot -> apply.
  nomount = {
    order = 5;
    url = gh "maxsteeel/nomount" "v2.3.1" "NoMount-v2.3.1-release-785.zip";
    sha256 = "f430f0c881521dc8e3bf84d29ef8c6ac1ff86af152a44ef0735613f30bac445e";
  };
  # Installed first: HMA-OSS, Vector and zygisk-detach installers abort without a Zygisk framework.
  # Both NeoZygisk and Zygisk Next use this ID; the pinned archive selects NeoZygisk.
  zygisksu = {
    order = 10;
    url = gh "JingMatrix/NeoZygisk" "v2.4" "NeoZygisk-v2.4-289-release.zip";
    sha256 = "93a1425c67bb89f58a0dcb9fc823ec93f6472214f221e667a70b67c6a6e061a1";
  };
  zygisk_vector = {
    url = gh "JingMatrix/Vector" "v2.2" "Vector-v2.2-3080-Release.zip";
    sha256 = "9ee8323575d615f7b3f1076ff60b2a63a49390ef11881b52632311a37f6f79cc";
  };
  hma_oss_zygisk = tracked "hma_oss_zygisk";
  # Hides USB/wireless debugging and Developer Options from chosen apps. Needs Zygisk
  # (installer aborts otherwise); config and targets are declared in duckusb.nix (`m1-ksu apply`)
  # and persist in /data/adb/modules/duckusb_zygisk/config.json across updates.
  duckusb_zygisk = {
    url = gh "Bouteillepleine/DuckUSB" "zygisk-v2.2.0" "DuckUSB-Zygisk-2.2.0-release.zip";
    sha256 = "5ffe0b35db9eb264ad00d699d0818548382ed5a81f16c33cf2607f8510ef71f7";
  };
  zygisk-detach = tracked "zygisk-detach";
  # Earlier occupants of the playintegrityfix ID, kept for rollback.
  # playintegrityfix = {
  #   url = gh "KOWX712/PlayIntegrityFix" "v4.9-inject-s" "PlayIntegrityFix_v4.9-inject-s.zip";
  #   sha256 = "bc7a9d92638a6bd90a41b70d3aaf86bc549dd8d3a1e5e901b315a6c425852697";
  # };
  # MeowDump/Integrity-Box bundle (PIF + TrickyStoreOSS + extras); KernelSU-Next flagged it
  # as possible bootloop / AI-generated code and it read volume keys during install.
  # playintegrityfix = {
  #   url = gh "MeowDump/Integrity-Box" "v51" "v51-Integrity-Box-04-12-2026.zip";
  #   sha256 = "fbf3bba02aae911aba1069c39061bebda3154a2201ca349b984a6e22a0b05e5c";
  # };
  # Standalone upstream PIF; keystore/keybox duties stay with OhMyKeymint below.
  playintegrityfix = {
    url = gh "osm0sis/PlayIntegrityFork" "v19" "PlayIntegrityFork-v19.zip";
    sha256 = "83b4d5f32743805c5b5a69361d73b8ab9c095325e24f20711afa1abea837b58f";
  };
  # Replaced by OhMyKeymint (oh_my_keymint below); kept for rollback.
  # teesim = {
  #   url = gh "JingMatrix/TEESimulator" "v4.0" "TEESimulator-v4.0-34-Release.zip";
  #   sha256 = "a1ff73f687d6e0341c023e3ea108fc31b7c5dc713175531c9848fa505ac6e0f1";
  # };
  teesim.absent = true;
  # Full AOSP-style keystore replacement (Rust). Runtime config lives in
  # /data/misc/keystore/omk/{config,injector}.toml.
  oh_my_keymint = {
    url = gh "qwq233/OhMyKeymint" "1.3.0-7742865" "OhMyKeymint-release-arm64-v8a-1.3.0-7742865.zip";
    sha256 = "8991387df497c2b0feb1a61f101d1cfc5513a859c54633358a45ef65a642d8c8";
  };
  susfs4ksu = {
    url = gh "sidex15/susfs4ksu-module" "v1.5.2%2B_R28" "ksu_module_susfs_1.5.2%2B.zip";
    sha256 = "abcd6bf456ea8189298d9e496faa440201d90e4f0bd93b83c0527589001c9376";
  };
  BetterKnownInstalled = {
    url = gh "Pixel-Props/BetterKnownInstalled" "1610" "BetterKnownInstalled-v1.6.1.zip";
    sha256 = "aeaa0b6ba5f4785da526aa9e94b1e87da8ea47b005eb700e752c70f0018fec19";
  };
  ih8SecureLock = tracked "ih8SecureLock";
  livebootmagisk = tracked "livebootmagisk";
  system_app_nuker = tracked "system_app_nuker";
  # HideNavBar (Magisk-Modules-Repo/HideNavBar v13.0) was on the Nord but its customize.sh
  # aborts on Android 14+ (MAXAPI=33), so it can't install here. Upstream is unmaintained.
  # Rootful AIDL/AELI audio DSP (replaces RootlessJamesDSP on M1). Bundles com.lightning.dsp APK.
  ainur_lightningdsp = {
    url = gh "zahahah/LightningDSP" "v6.7.7" "LightningDSP-v6.7.7.zip";
    sha256 = "4b54525dab3e9e645f47065de5bc9a80e08c348dc30aaf3763212ac8c45ba546";
  };
  rclone = tracked "rclone";
  youtube-morphe-jhc = {
    url = jhc "20221133" "youtube-morphe-module-v21.35.448-all.zip";
    sha256 = "8e2c4f3ca09ceffc561ff397edd5975613294947e770f06aeac3b84e1d0ec9ca";
  };
  # Removed by request; `m1-ksu apply` stages its uninstall. Kept for re-enable.
  # music-morphe-jhc-arm64 = {
  #   url = jhc "20221133" "music-morphe-module-v9.35.54-arm64-v8a.zip";
  #   sha256 = "c49e2b7ef9a292a23cede855f561d72105388d4780e9d65b4c95c46e97a51190";
  # };
  music-morphe-jhc-arm64.absent = true;
  reddit-morphe-jhc = {
    url = jhc "20221123" "reddit-morphe-module-v2026.40.0-all.zip";
    sha256 = "0071a6383563d661675c821649e557098e37357ae65f4900ed1c61637ca580af";
  };
  googlephotos-jhc = {
    url = jhc "20221131" "googlephotos-devanced-module-v7.92.0.977185651-all.zip";
    sha256 = "f25470f8ae83dd4c2189be76cbac04a3820d36e690f57b476e50f4f29c635333";
  };
}
