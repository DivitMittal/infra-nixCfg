# M1's KernelSU modules, pinned by URL + sha256 and applied by `nix run .#m1-ksu -- --serial SERIAL [plan|apply]`.
# Each hash was checked against the GitHub release asset digest (HideNavBar's release predates digests),
# and each attribute name equals the zip's module.prop `id=` (ksu.py enforces this).
# Optional per module: `enable` (default true), `order` (default 100, lower installs first).
# `susfs_manager` from the Nord's list is not here: it was the built-in SUSFS module some KernelSU forks
# generate, not a standalone release, and KernelSU Next has no equivalent.
let
  gh = repo: tag: file: "https://github.com/${repo}/releases/download/${tag}/${file}";
  jhc = gh "j-hc/revanced-magisk-module";
in {
  Re-Malwack = {
    url = gh "ZG089/Re-Malwack" "v8.2" "Re-Malwack_v8.2.zip";
    sha256 = "687100afaa9172a472f343509a84ca6ffbad92f514c4da75a7f9a0739c7a7290";
  };
  # Metamodule: once staged, KernelSU blocks every other install until a reboot, so it goes first
  # and the first apply on a fresh phone needs apply -> reboot -> apply.
  nomount = {
    order = 5;
    url = gh "maxsteeel/nomount" "v2.3.1" "NoMount-v2.3.1-release-785.zip";
    sha256 = "f430f0c881521dc8e3bf84d29ef8c6ac1ff86af152a44ef0735613f30bac445e";
  };
  # Installed first: HMA-OSS, Vector and zygisk-detach installers abort without a Zygisk framework.
  zygisksu = {
    order = 10;
    url = gh "Dr-TSNG/ZygiskNext" "v1.5.3" "Zygisk-Next-1.5.3-880-22a1bf5-release.zip";
    sha256 = "186a0a26c9fcb895af1954b42de831433c23d72d1bd0758b986069154359db67";
  };
  zygisk_vector = {
    url = gh "JingMatrix/Vector" "v2.2" "Vector-v2.2-3080-Release.zip";
    sha256 = "9ee8323575d615f7b3f1076ff60b2a63a49390ef11881b52632311a37f6f79cc";
  };
  hma_oss_zygisk = {
    url = gh "frknkrc44/HMA-OSS" "oss-177" "HMA-OSS-ZYGISK-oss-177-release.zip";
    sha256 = "fad6d3224398f09ad2fbbd52ee5328b9b38fc6ad65d751cb6a8e8acfec1fd770";
  };
  zygisk-detach = {
    url = gh "j-hc/zygisk-detach" "v1.24.0" "zygisk-detach-v1.24.0.zip";
    sha256 = "109acaa58bd0eaf9582099a2c3399464580011da8f0b1caeaedb988f2c04235f";
  };
  playintegrityfix = {
    url = gh "KOWX712/PlayIntegrityFix" "v4.9-inject-s" "PlayIntegrityFix_v4.9-inject-s.zip";
    sha256 = "bc7a9d92638a6bd90a41b70d3aaf86bc549dd8d3a1e5e901b315a6c425852697";
  };
  teesim = {
    url = gh "JingMatrix/TEESimulator" "v4.0" "TEESimulator-v4.0-34-Release.zip";
    sha256 = "a1ff73f687d6e0341c023e3ea108fc31b7c5dc713175531c9848fa505ac6e0f1";
  };
  susfs4ksu = {
    url = gh "sidex15/susfs4ksu-module" "v1.5.2%2B_R28" "ksu_module_susfs_1.5.2%2B.zip";
    sha256 = "abcd6bf456ea8189298d9e496faa440201d90e4f0bd93b83c0527589001c9376";
  };
  BetterKnownInstalled = {
    url = gh "Pixel-Props/BetterKnownInstalled" "1610" "BetterKnownInstalled-v1.6.1.zip";
    sha256 = "aeaa0b6ba5f4785da526aa9e94b1e87da8ea47b005eb700e752c70f0018fec19";
  };
  ih8SecureLock = {
    url = gh "j-hc/ih8SecureLock" "v11" "ih8SecureLock-v11.zip";
    sha256 = "7537d01ac63e5624730baf2a52917ccab0489fb706749fcba94e2f80b4c47790";
  };
  livebootmagisk = {
    url = gh "symbuzzer/livebootmodule" "v6.0.1" "livebootmodule.zip";
    sha256 = "33cf2c1a4ce84226de6f8eec5204b249d0d0fe38413aada5cbffbbcad4c655cd";
  };
  system_app_nuker = {
    url = gh "chisewaguri/systemapp_nuker" "v2.2.6" "SAN_v2.2.6.zip";
    sha256 = "7440d60829929836cddcac8de04817872a4ec0d412864cc9c3a37425e4c74e91";
  };
  # HideNavBar (Magisk-Modules-Repo/HideNavBar v13.0) was on the Nord but its customize.sh
  # aborts on Android 14+ (MAXAPI=33), so it can't install here. Upstream is unmaintained.
  rclone = {
    url = gh "NewFuture/rclone-fuse3-magisk" "v1.76.0" "magisk-rclone_arm64-v8a.zip";
    sha256 = "152453c46361c8cf99ead3011201c01f27e3fa77db78778e8aaa6a29ea6ca01f";
  };
  youtube-morphe-jhc = {
    url = jhc "20221133" "youtube-morphe-module-v21.35.448-all.zip";
    sha256 = "8e2c4f3ca09ceffc561ff397edd5975613294947e770f06aeac3b84e1d0ec9ca";
  };
  music-morphe-jhc-arm64 = {
    url = jhc "20221133" "music-morphe-module-v9.35.54-arm64-v8a.zip";
    sha256 = "c49e2b7ef9a292a23cede855f561d72105388d4780e9d65b4c95c46e97a51190";
  };
  reddit-morphe-jhc = {
    url = jhc "20221123" "reddit-morphe-module-v2026.40.0-all.zip";
    sha256 = "0071a6383563d661675c821649e557098e37357ae65f4900ed1c61637ca580af";
  };
  googlephotos-jhc = {
    url = jhc "20221131" "googlephotos-devanced-module-v7.92.0.977185651-all.zip";
    sha256 = "f25470f8ae83dd4c2189be76cbac04a3820d36e690f57b476e50f4f29c635333";
  };
}
