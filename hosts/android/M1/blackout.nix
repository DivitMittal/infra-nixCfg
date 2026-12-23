# BlackOut (com.umutk.blackout) OLED dark-mode configuration for M1.
# Applied by `nix run .#m1-blackout -- --serial SERIAL plan|apply|dump`.
# After apply, BlackOut launches briefly so SettingsMirror pushes these keys
# into Vector/LSPosed remote preferences.
{
  enable = true;
  prefer = "root";

  switches = {
    lsp_on = true;
    web_black = true;
    amo_soft = false;
    hook_test = false;
    fdsys_on = false;
    ly_on = false;
    ly_protect = true;
    pg_on = false;
    pg_hue = true;
    glob_pure = false;
    sysdark_on = false;
    inv_on = false;
  };

  sliders = {
    pg_r = 0.0;
    pg_g = 0.0;
    pg_b = 0.0;
    pg_text = 235.0;
  };

  # Keep apps using LSPosed hooks listed in vector/scopes.nix as well.
  appLists = {
    fd_apps = ["com.moonshot.kimichat"];
    smart_apps = ["com.moonshot.kimichat"];
  };

  # Compose apps bypass Resources.getColor; Canvas/Paint recolor rules crush dark greys to #000000.
  apps = {
    "com.moonshot.kimichat".recolor = "161616>000000>12;242424>000000>8";
    "com.anthropic.claude".recolor = "161616>000000>12;242424>000000>8";
    "com.openai.chatgpt".recolor = "161616>000000>12;242424>000000>8";
  };
}
