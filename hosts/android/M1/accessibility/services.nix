# Accessibility services kept on, enforced by `m1-accessibility`
# (`nix run .#m1-accessibility -- --serial SERIAL plan|apply`).
#
# MacroDroid's "keep accessibility services running" rewrites
# secure/enabled_accessibility_services to its own list whenever it changes, switching any
# other service off about a second later. m1-accessibility writes this list and briefly
# revokes MacroDroid's WRITE_SECURE_SETTINGS so its loop picks the list up, then checks
# that it held. Services not listed are turned off.
[
  # MacroDroid triggers (NFC host cards) and UI interaction actions.
  "com.arlosoft.macrodroid/com.arlosoft.macrodroid.triggers.services.MacroDroidAccessibilityServiceJellyBean"
  "com.arlosoft.macrodroid/com.arlosoft.macrodroid.action.services.UIInteractionAccessibilityService"
  # Wispr Flow dictation.
  "com.wispr.flowapp/com.wispr.flowapp.service.FlowAccessibilityService"
  # RikkaHub phone-use agent.
  "me.rerere.rikkahub/me.rerere.rikkahub.phoneuse.PhoneUseAccessibilityService"
]
