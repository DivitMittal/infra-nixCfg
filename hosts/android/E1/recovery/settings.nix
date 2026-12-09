# Settings TWRP persists in .twrps and reapplies every time recovery starts.
# Both default to on in the builds that carry them, and either one reboots
# the Show out of Android: tw_auto_reflashtwrp rewrites boot, tw_app_prompt
# reboots to ask about installing the app. 0 keeps recovery from doing either.
{
  tw_auto_reflashtwrp = "0";
  tw_app_prompt = "0";
}
