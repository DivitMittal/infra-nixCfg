# Morphe-patched apps, mounted over the stock install by root
# (`nix run .#m1-morphe -- --serial SERIAL plan|apply`). Patches come from
# hxreborn/morphe-patches; each app is pinned to a version that bundle supports.
#
# Stock bundles are fetched by URL and hash. APKPure's versionCode URLs redirect,
# but the bytes at each versionCode are stable and pinned below.
_: {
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
      stockFormat = "xapk";
      stock = {
        url = "https://d.apkpure.net/b/XAPK/com.microsoft.office.outlook?versionCode=72647119";
        hash = "sha256-ncKblGFz6+2OBJz3RT6NwHGfFCKFG4rjMhqPBdLHQsk=";
      };
      # Google sign-in through GmsCore; the stock signature keeps Play Services working.
      exclude = ["GmsCore support"];
    };

    "ai.perplexity.app.android" = {
      version = "2.107.0";
      stockFormat = "xapk";
      stock = {
        url = "https://d.apkpure.net/b/XAPK/ai.perplexity.app.android?versionCode=260688";
        hash = "sha256-TKpn4Qhx4beBbRfYppSE+yat1tE0qkAWkn+QxlBlm4s=";
      };
      exclude = ["GmsCore support"];
    };

    "com.alibaba.aliexpresshd" = {
      version = "8.180.6";
      stockFormat = "xapk";
      stock = {
        url = "https://d.apkpure.net/b/XAPK/com.alibaba.aliexpresshd?versionCode=80006006";
        hash = "sha256-fnkph42Xadr5pOocMXJMreVeGrVgepMPAIn/xOh3Bso=";
      };
      exclude = ["GmsCore support"];
    };

    "com.tradingview.tradingviewapp" = {
      version = "1.20.87.2.1002610";
      stockFormat = "xapk";
      stock = {
        url = "https://d.apkpure.net/b/XAPK/com.tradingview.tradingviewapp?versionCode=1002610";
        hash = "sha256-wolefa9WD02wsLAykO4ylafinIWoyR+CyNYMRLZ3IFo=";
      };
      exclude = ["GmsCore support"];
    };

    # Kick: only the AMOLED theme patch exists (no Xposed module; PurpleTV is Twitch-only).
    "com.kick.mobile" = {
      version = "40.35.10";
      stockFormat = "xapk";
      stock = {
        url = "https://d.apkpure.net/b/XAPK/com.kick.mobile?versionCode=60007011";
        hash = "sha256-refcjUVBLKtA1ct46Vf/yJ1CVGcbJuV4ASpiCw9e0bw=";
      };
    };

    "com.duolingo" = {
      version = "6.106.7";
      stockFormat = "xapk";
      stock = {
        url = "https://d.apkpure.net/b/XAPK/com.duolingo?versionCode=2508";
        hash = "sha256-Z6H17eRaQTvzpU1wpQOgOMbG6quG9FKX6wPKtO7NNLw=";
      };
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
