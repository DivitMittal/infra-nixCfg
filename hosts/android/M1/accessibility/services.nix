# Accessibility services kept on, enforced by `m1-accessibility`
# (`nix run .#m1-accessibility -- --serial SERIAL plan|apply`).
#
# MacroDroid's "keep accessibility services running" rewrites
# secure/enabled_accessibility_services to its saved list whenever it changes, switching any
# other service off. m1-accessibility removes that saved list (turning the feature off) and
# writes this one. Services not listed are turned off.
[
  # MacroDroid triggers (NFC host cards) and UI interaction actions.
  "com.arlosoft.macrodroid/com.arlosoft.macrodroid.triggers.services.MacroDroidAccessibilityServiceJellyBean"
  "com.arlosoft.macrodroid/com.arlosoft.macrodroid.action.services.UIInteractionAccessibilityService"
  # Wispr Flow dictation.
  "com.wispr.flowapp/com.wispr.flowapp.service.FlowAccessibilityService"
  # RikkaHub phone-use agent.
  "me.rerere.rikkahub/me.rerere.rikkahub.phoneuse.PhoneUseAccessibilityService"
  # Bitwarden autofill.
  "com.x8bit.bitwarden/com.x8bit.bitwarden.Accessibility.AccessibilityService"
  # XGesture edge gestures.
  "com.slideindex.app/com.slideindex.app.service.SlideIndexAccessibilityService"
  # BlackOut app watcher.
  "com.umutk.blackout/com.umutk.blackout.AppWatch"
  # Eta Agent.
  "io.github.mangi.eta/io.github.mangi.eta.agent.accessibility.AgentAccessibilityService"
  # Shizuku+ Pairing Helper is not listed: it turns itself off about a minute after it
  # starts (written by `android`, not MacroDroid), so it would always show as drift.
  # Enable it by hand while pairing. Its "AICore+ Automation Bridge" stays off too.
]
