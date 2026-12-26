# App folders in Termux Launcher's drawer, set by `m1-launcher apply`.
#
# Only apps this config installs or configures go here; `checks.m1-launcher-folders`
# enforces it. Folders for everything else are made on the phone, and apply keeps them.
# Apps are package names. Moving one in takes it out of its folder on the phone, and
# dropping one puts it back in the drawer. A folder needs at least two apps.
{
  ai = {
    title = "AI";
    apps = [
      "com.openai.chatgpt"
      "com.anthropic.claude"
      "com.anthropic.aibo"
      "ai.x.grok"
      "ai.x.grok.bot"
      "me.rerere.rikkahub"
      "io.github.mangi.eta"
      "com.wispr.flowapp"
    ];
  };
  messages = {
    title = "Messages";
    apps = [
      "com.truecaller"
      "org.telegram.messenger.web"
      "chat.simplex.app"
      "net.thunderbird.android.beta"
    ];
  };
  open-social = {
    title = "Open social";
    apps = [
      "xyz.blueskyweb.app"
      "org.joinmastodon.android"
      "com.jerboa"
    ];
  };
  china = {
    title = "China";
    apps = [
      "com.tencent.mm"
      "com.sina.weibo"
      "tv.danmaku.bili"
    ];
  };
  everyday = {
    title = "Everyday";
    apps = [
      "io.github.jqssun.helium" # Titanium
      "com.google.android.apps.maps"
      "fi.zendit.aven"
      "com.google.android.calculator"
    ];
  };
  files = {
    title = "Files";
    apps = [
      "org.fossify.filemanager"
      "org.fossify.gallery"
      "com.onlyoffice.documents"
      "org.koreader.launcher"
    ];
  };
  sync = {
    title = "Sync";
    apps = [
      "com.github.catfriend1.syncthingfork"
      "app.uniclipboard.android"
      "com.github.howeyc.crocgui"
      "io.heckel.ntfy"
    ];
  };
  vault = {
    title = "Vault";
    apps = [
      "keepass2android.keepass2android"
      "io.ente.auth.independent"
      "com.digilocker.android"
    ];
  };
  home = {
    title = "Home";
    apps = [
      "io.homeassistant.companion.android"
      "com.xiaomi.smarthome"
      "com.google.android.apps.adm" # Find Hub
    ];
  };
  audio = {
    title = "Audio";
    apps = [
      "com.lightning.dsp"
      "com.yeapguy.volumescroll"
      "de.moekadu.tuner"
      "com.kitsumed.shizucallrecorder"
    ];
  };
  terminal = {
    title = "Terminal";
    apps = [
      "com.termux.launcher.nix"
      "com.termux.launcher.nix.api"
      "com.termux.launcher.nix.boot"
      "me.leaver.rexpocket"
    ];
  };
  device = {
    title = "Device";
    apps = [
      "com.slideindex.app" # XGesture
      "juloo.keyboard2"
      "com.arlosoft.macrodroid"
      "app.mauri.cucuto"
      "io.github.codeg0blin.videowallpaper"
    ];
  };
  vector = {
    title = "Vector";
    apps = [
      "merbah3266.lsposed.start"
      "io.github.tophtab.lspstore"
      "io.github.a092devs.nexfusion"
      "com.umutk.blackout"
      "com.mi.onextbox"
      "io.github.kvmy666.duostatusbar"
      "io.github.linoleic.multiroute"
      "eu.hxreborn.cleanshare"
      "eu.hxreborn.amznkiller"
      "com.wmods.wppenhacer"
      "ps.reso.instaeclipse"
      "com.aoya.telegami"
      "one.dot.rex"
      "ymg.pwcca.facebookgoodies"
      "com.Bilibili_Innocent_Lab.xposedmodule"
    ];
  };
  root = {
    title = "Root";
    apps = [
      "moe.shizuku.privileged.api"
      "org.frknkrc44.hma_oss"
      "com.strawing.duckusb.zygisk"
      "com.akylas.enforcedoze"
      "com.rosan.installer.x.revived"
      "io.github.chimio.inxlocker"
      "com.dp.logcatapp"
    ];
  };
  checks = {
    title = "Root checks";
    apps = [
      "com.eltavine.duckdetector"
      "com.reveny.nativecheck"
      "io.github.vvb2060.keyattestation"
      "gr.nikolasspyr.integritycheck"
    ];
  };
}
