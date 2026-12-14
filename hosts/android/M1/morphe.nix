# Morphe-patched apps, mounted over the stock install by root
# (`nix run .#m1-morphe -- --serial SERIAL plan|apply`). Patches come from
# hxreborn/morphe-patches; each app is pinned to a version that bundle supports.
#
# APKMirror has no stable download URLs, so its bundles are pinned by hash only.
# Fetch them once per controller (arm64-v8a bundle variant of each release page
# below) and run `nix-store --add-fixed sha256 <file>`.
{pkgs, ...}: let
  apkmirror = name: hash: release:
    pkgs.requireFile {
      inherit name hash;
      message = ''
        ${name} is not in the store. Download the arm64-v8a bundle from
          ${release}
        save it as ${name}, then run: nix-store --add-fixed sha256 ${name}
      '';
    };
in {
  enable = true;

  bundles.hxreborn = {
    url = "https://github.com/hxreborn/morphe-patches/releases/download/v1.104.0/patches-1.104.0.mpp";
    hash = "sha256-5sm3wUH5RNUUYA+Fg9F1HWSbx/eJbkf8V0y82M1QT4o=";
  };

  apps = {
    "com.bereal.ft" = {
      version = "3.98.0";
      stockFormat = "xapk";
      stock = {
        url = "https://d.apkpure.net/b/XAPK/com.bereal.ft?versionCode=3600852";
        hash = "sha256-O+wji/O31FHS1p+27c9y272GWViHGWsNSY+YGsaLLaw=";
      };
    };

    "com.microsoft.office.outlook" = {
      version = "5.2647.1";
      stock.path = apkmirror "outlook-5.2647.1.apkm" "sha256-CgLFk1DoWMtJUOD8CF4j3YSmge0zAsbaw/BiWKNRMq8=" "https://www.apkmirror.com/apk/microsoft-corporation/outlook/microsoft-outlook-5-2647-1-release/";
      # Google sign-in through GmsCore; the stock signature keeps Play Services working.
      exclude = ["GmsCore support"];
    };

    "ai.perplexity.app.android" = {
      version = "2.107.0";
      stock.path = apkmirror "perplexity-2.107.0.apkm" "sha256-eBDtiPKu/mgGDwwcsgmMgCJGBpaxNU3DFNr0deEDBGk=" "https://www.apkmirror.com/apk/perplexityai/perplexity-ask-anything/perplexity-ask-anything-2-107-0-release/";
      exclude = ["GmsCore support"];
    };

    "com.alibaba.aliexpresshd" = {
      version = "8.180.6";
      stock.path = apkmirror "aliexpress-8.180.6.apkm" "sha256-dBFfLjWVwgaHf3Ay3gBHqf6Cq8eLMn55gni7MsokN0o=" "https://www.apkmirror.com/apk/alibaba-mobile/aliexpress-shopping-app/aliexpress-shopping-app-8-180-6-release/";
      exclude = ["GmsCore support"];
    };

    "com.tradingview.tradingviewapp" = {
      version = "1.20.87.2.1002610";
      # APKMirror blocks TradingView; APKPure's arm64 XAPK of the same build.
      stockFormat = "xapk";
      stock.path = apkmirror "tradingview-1.20.87.2.1002610.xapk" "sha256-wolefa9WD02wsLAykO4ylafinIWoyR+CyNYMRLZ3IFo=" "https://apkpure.com/tradingview-track-all-markets/com.tradingview.tradingviewapp/download/1.20.87.2.1002610";
      exclude = ["GmsCore support"];
    };

    "com.duolingo" = {
      version = "6.106.7";
      stock.path = apkmirror "duolingo-6.106.7.apkm" "sha256-k6bELBrcxpfDWcWhEhmKv4zZQsjaD0ERRjOLVNqrORg=" "https://www.apkmirror.com/apk/duolingo/duolingo-duolingo/duolingo-learn-languages-6-106-7-release/";
    };

    "proton.android.pass.fdroid" = {
      version = "1.43.0";
      stockFormat = "apk";
      stock = {
        url = "https://f-droid.org/repo/proton.android.pass.fdroid_14300000.apk";
        hash = "sha256-ScVWPtSQm5ruvP1Criy9FWRybePiAbImIPXgw2xnHjE=";
      };
    };
  };
}
