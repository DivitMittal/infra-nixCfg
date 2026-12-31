# L2 Windows app checkpoint

- **WezTerm:** Check the shared Lua and Cyberpunk colors in `~/.config/wezterm` and confirm that a new Windows tab starts PowerShell.
- **Firefox:** The shared firefox-nixCfg Windows module manages Firefox. Check the active profile directory in `about:support` before testing preferences. Do not overwrite existing browsing data.
- **Starship:** Test the managed prompt in a fresh `pwsh` session without `-NoProfile`.
- **Activation:** The DSC and WinRM steps need an administrator shell. The L2 run initially hit an `Invoke-DscResource` busy error, then the elevated DSC retry succeeded. Windows and `git --version` worked after a reboot, but the cause of the earlier DLL initialization failures was not established.
