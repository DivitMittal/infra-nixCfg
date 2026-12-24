# Home Assistant Terranix stack

Home Assistant areas, labels, entity metadata, and opt-in integrations are
declared with Terranix in `network/home-assistant/` and exposed by
`flake/network/home-assistant.nix` as `nix run .#home-assistant-tf -- <command>`.

The stack uses OpenTofu (`>= 1.10.0`) with the pinned `toelke/homeassistant`
(`= 1.2.0`) provider and enforced PBKDF2 + AES-GCM encryption for both state and
saved plans. Local state lives outside the repository at:

```
${XDG_STATE_HOME:-$HOME/.local/state}/infra-nixCfg/tofu/home-assistant
```

## 1. One-time Home Assistant onboarding

1. Open `http://192.168.2.3:8123` on the LAN (or via Tailscale subnet routing)
   and complete the initial Home Assistant onboarding wizard (create the admin
   user, set home location/units).
2. Create a Long-Lived Access Token:
   - Open your user profile (bottom-left) → **Security** → **Long-lived access
     tokens** → **Create token** (e.g. `infra-nixCfg-tofu`).
   - Copy the token immediately; Home Assistant only displays it once.

## 2. Store encrypted secrets

Encrypt both the Long-Lived Access Token and a persistent state encryption
passphrase (at least 32 random characters; retain it for state recovery) in the
private `infra-nixCfg-secrets` repo:

- `secrets/homelab/home-assistant-token.age`
- `secrets/homelab/home-assistant-state-passphrase.age`

```bash
# Example using the private secrets recipient:
printf '%s' '<ha-long-lived-token>' \
  | age --encrypt --recipient '<recipient>' \
  > /path/to/infra-nixCfg-secrets/secrets/homelab/home-assistant-token.age

openssl rand -base64 36 \
  | age --encrypt --recipient '<recipient>' \
  > /path/to/infra-nixCfg-secrets/secrets/homelab/home-assistant-state-passphrase.age
```

When those files exist in `infra-nixCfg-secrets`, `home-assistant-tf` decrypts
them automatically at runtime using `~/.ssh/agenix/id_ed25519` (override with
`HA_AGE_IDENTITY`) without writing plaintext to disk or stdout.

You can also supply credentials explicitly via environment variables:

- `HA_TOKEN` / `TF_VAR_ha_token` / `HOMEASSISTANT_TOKEN` (supports `file:/path`)
  or `HA_TOKEN_FILE=/path/to/token.age`
- `TF_VAR_state_passphrase` / `HA_STATE_PASSPHRASE` (supports `file:/path`) or
  `HA_STATE_PASSPHRASE_FILE=/path/to/passphrase.age`
- `HA_URL` (defaults to `http://192.168.2.3:8123`)

## 3. Initialize, plan, and apply

```bash
nix run .#home-assistant-tf -- init
nix run .#home-assistant-tf -- validate
nix run .#home-assistant-tf -- plan
nix run .#home-assistant-tf -- show
nix run .#home-assistant-tf -- apply
```

- `plan` removes any previous saved plan and writes a new encrypted
  `reviewed.tfplan`. Extra arguments (such as `-var-file=/path/to/devices.tfvars`)
  are forwarded to `tofu plan`.
- `apply` executes only the reviewed saved plan and deletes it afterward.
- `import <resource_address> <id>` imports existing Home Assistant resources
  (for example, `nix run .#home-assistant-tf -- import homeassistant_area.study study`).

## 4. Device integration with static R1 DHCP leases

Assign static DHCP leases for IoT devices in `hosts/openwrt/R1` first so LAN
addresses remain stable across router reboots, then wire discovered entity IDs
into `network/home-assistant/scaffolding.nix` (or a private `.tfvars` file):

- **WLED + DHT11 desk light and sensors**:
  - Give the ESP controller a static R1 DHCP lease (e.g. `192.168.2.50`).
  - Add it to `wled_hosts` to manage the `wled` integration declaratively, then
    bind its DHT11 temperature/humidity sensors via `study_temperature_entity_id`
    and `study_humidity_entity_id`, and assign `light.wled_*` / `sensor.wled_*`
    in `entity_assignments` with the `lighting` and `sensors` labels.
- **Xiaomi Air Purifier (`ha_xiaomi_home` or `xiaomi_miio`)**:
  - `XiaoMi/ha_xiaomi_home` (`v0.5.0`, `hacs.json` min HA `2024.4.4`, runtime
    state stored under `/config/.storage/xiaomi_home`) is declaratively pinned
    in `hosts/nixos/T1/home-assistant.nix` and mounted read-only into T1's
    Home Assistant container at `/config/custom_components/xiaomi_home` (no
    HACS required).
  - Reserve a static R1 DHCP lease (`hosts/openwrt/R1`) so LAN addresses remain
    fixed across router reboots.
  - Zero reset or re-pairing is required: in Home Assistant, open
    **Settings → Devices & services → Add integration → Xiaomi Home**, accept
    the user agreement, select your Mi Home cloud region (e.g. `i2` for India),
    and complete the browser Mi Home OAuth login. Because `ha_xiaomi_home`
    hardcodes the registered Xiaomi OAuth redirect URL to
    `http://homeassistant.local:8123`, if `homeassistant.local` does not resolve
    from your browser machine, either replace `homeassistant.local` with
    `192.168.2.3` in the redirected `/api/webhook/...` URL or temporarily map
    `homeassistant.local` to `192.168.2.3` in `/etc/hosts` during onboarding.
  - As a local-only alternative for air purifiers, onboard via the built-in
    `xiaomi_miio` integration using the extracted local device token.
  - Assign the resulting `fan.*` and `sensor.*` entities to `study` (or
    another area from `areas.nix`) in `entity_assignments` with the `air_quality` (and `sensors`) label.
- **Xiaomi Mi Home Camera**:
  - Reserve a static R1 DHCP lease (`hosts/openwrt/R1`).
  - `ha_xiaomi_home` `v0.5.0` does **not** include a `camera.py` platform, so it
    only exposes supported non-camera MIoT entities (controls/sensors/events)
    after Mi Home OAuth login rather than live video streams.
  - Live video comes from the `go2rtc-xiaomi` container on T1
    (`hosts/nixos/T1/home-assistant.nix`), tested with
    `chuangmi.camera.026c05`. The service is skipped until
    `/var/lib/go2rtc-xiaomi/go2rtc.yaml` exists. That file is runtime state
    (mode `0600`) because go2rtc stores the Xiaomi login token in it. Never
    commit it.
  - To recreate the file, start from the settings below, then sign in through
    go2rtc's own API (`POST /api/xiaomi`), which is separate from the Mi Home
    OAuth login. The API listens on T1's loopback only, so use an SSH tunnel.

    ```yaml
    api:
      listen: "127.0.0.1:11984"
    rtsp:
      listen: "10.88.0.1:18554" # podman0, reachable from Home Assistant
    webrtc:
      listen: ""
    streams:
      balcony: "xiaomi://<user-id>:i2@<camera-ip>?did=<did>&model=chuangmi.camera.026c05&transport=udp"
      balcony_h264: "ffmpeg:balcony#video=h264#width=1280#raw=-g 10"
    preload:
      balcony: "video&audio" # reconnecting on demand is unreliable
    ```

    Preload one camera at most. Keeping four streams open saturated the 2.4 GHz
    Wi-Fi on R0: devices there went from about 20 ms to over 1000 ms, and the
    Study bulb and the ONVIF camera dropped out of Home Assistant.

  - Add `rtsp://10.88.0.1:18554/<name>_h264` through the **Generic Camera**
    integration. The cameras send H.265, which many browsers cannot play.
  - The camera must keep the same IP address, so reserve its DHCP lease on the
    router that serves it.

- **CP Plus ezyKam+ (local ONVIF/RTSP)**:
  - Reserve a static R1 DHCP lease and enable ONVIF/RTSP local streaming in the
    camera settings (blocking cloud WAN egress on R1 once local streaming works).
  - Onboard via Home Assistant's **ONVIF** or **Generic Camera** (RTSP)
    integration, then assign the `camera.*` entity in `entity_assignments` with
    the `cameras` label.
- **Smart Life / Tuya Wi-Fi bulbs (`tuya_local`)**:
  - `make-all/tuya-local` is declaratively pinned in
    `hosts/nixos/T1/home-assistant.nix` and mounted read-only into T1's Home
    Assistant container at `/config/custom_components/tuya_local` (no HACS
    required).
  - Bulbs and cameras on R0's Wi-Fi need a fixed address, because Home
    Assistant and go2rtc store it. Add new ones to `_dhcp` in `R0-vendor.age`
    (see `hosts/vendor/R0/README.md`).
  - No device reset or re-pairing is required: in Home Assistant, open
    **Settings → Devices & services → Add integration → Tuya Local** and sign
    in with the Smart Life mobile app QR code to fetch local keys for existing
    bulbs and control them locally over LAN.
  - Wire the discovered `light.*` entity IDs into `entity_assignments` (which
    manages `homeassistant_entity_settings` and additive
    `homeassistant_entity_label` resources):

    ```hcl
    entity_assignments = {
      "light.study_bulb" = {
        area_key = "study"
        name     = "Living Room Bulb"
        icon     = "mdi:lightbulb"
        labels   = ["lighting"]
      }
      "light.desk_bulb" = {
        area_key = "study"
        name     = "Desk Bulb"
        icon     = "mdi:lightbulb"
        labels   = ["lighting"]
      }
    }
    ```
