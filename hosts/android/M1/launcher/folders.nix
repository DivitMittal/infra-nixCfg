# App folders in Termux Launcher's drawer, set by `m1-launcher apply`.
#
# Only apps this config installs or configures go here; `checks.m1-launcher-folders`
# enforces it. Apps are package names; Linux apps and the launcher's own entries are written
# as `x11:linux/<desktop file id>` and `launcher:entry/<name>`. Apply puts each one in its folder and takes it out
# of the others. Everything else is set on the phone and stays: other folders, apps added
# to these ones, and the order. An app dropped from here stays where it is.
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
      "org.fossify.math" # Calculator
      "org.fossify.clock"
      "org.fossify.calendar"
      "org.fossify.contacts"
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
      "at.bitfire.davdroid" # DAVx5
    ];
  };
  passwords = {
    title = "Passwords";
    apps = [
      "keepass2android.keepass2android"
      "io.ente.auth.independent"
    ];
  };
  government = {
    title = "Government";
    apps = ["com.digilocker.android"];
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
      "com.yeapguy.volumescroll"
      "de.moekadu.tuner"
      "com.kitsumed.shizucallrecorder"
      "org.fossify.voicerecorder"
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
      "juloo.keyboard2"
      "com.arlosoft.macrodroid"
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
      "com.slideindex.app" # XGesture
      "app.mauri.cucuto"
      "io.github.chimio.inxlocker"
      "eu.hxreborn.cleanshare"
      "eu.hxreborn.amznkiller"
      "com.wmods.wppenhacer"
      "com.wmods.wppenhacer.w4b"
      "io.github.rushiranpise.aanext"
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
      "com.dp.logcatapp"
      "com.lightning.dsp"
      # Root and integrity checks
      "com.eltavine.duckdetector"
      "com.reveny.nativecheck"
      "io.github.vvb2060.keyattestation"
      "gr.nikolasspyr.integritycheck"
    ];
  };
  # The drawer's "Linux apps", from the M1 nix-on-droid profile
  linux = {
    title = "Linux";
    apps = [
      "x11:linux/org.neovim.nvim"
      "x11:linux/vim"
      "x11:linux/swayimg"
      "x11:linux/session:openbox"
      "launcher:entry/display"
    ];
  };
}
