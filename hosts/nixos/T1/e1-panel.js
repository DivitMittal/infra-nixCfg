// Glanceable full-screen panel for E1 (Echo Show 5, 960x480, Chromium 118).
// Entities missing from Home Assistant are hidden, offline ones are dimmed.
const CAMERA_TIMEOUT_MS = 60000; // live video costs T1 CPU, so never leave it open

const CSS = `
:host { position: fixed; inset: 0; z-index: 5; background: #000; color: #fff;
  font-family: Roboto, sans-serif; user-select: none; -webkit-tap-highlight-color: transparent; }
.root { display: grid; grid-template-columns: 1fr 440px; gap: 24px; height: 100%;
  box-sizing: border-box; padding: 24px; }
.left { display: flex; flex-direction: column; justify-content: center; padding-left: 12px; }
.time { font-size: 148px; font-weight: 300; line-height: 1; letter-spacing: -5px; white-space: nowrap; }
.ampm { font-size: 40px; font-weight: 400; letter-spacing: 0; margin-left: 14px; color: #b8bcc4; }
.date { font-size: 30px; color: #b8bcc4; margin-top: 10px; }
.sensors { display: flex; flex-wrap: wrap; gap: 28px; margin-top: 32px; }
.sensor b { display: block; font-size: 38px; font-weight: 400; }
.sensor span { font-size: 18px; color: #9aa0aa; }
.right { display: grid; grid-auto-rows: 1fr; grid-template-columns: 1fr 1fr; gap: 16px; }
button { all: unset; box-sizing: border-box; border-radius: 28px; padding: 20px;
  background: #1d2026; display: flex; flex-direction: column; justify-content: space-between; min-height: 0; }
.compact button { flex-direction: row; justify-content: flex-start; align-items: center; gap: 14px;
  padding: 12px 16px; border-radius: 22px; }
.compact ha-icon { --mdc-icon-size: 38px; }
.compact .name { font-size: 22px; }
.compact .state { font-size: 16px; }
button.wide { grid-column: span 2; }
button:active { filter: brightness(1.35); }
button.on { background: #ffc94d; color: #221a00; }
button.off-line { opacity: .4; }
ha-icon { --mdc-icon-size: 48px; }
.name { font-size: 26px; font-weight: 500; }
.state { font-size: 19px; opacity: .75; }
.video { position: absolute; inset: 0; background: #000; display: none; align-items: center; justify-content: center; }
.video.open { display: flex; }
.video { --ha-card-background: #000; --card-background-color: #000; --ha-card-border-width: 0; }
.video > * { width: 100%; }
.hint { position: absolute; inset: 0; display: flex; align-items: flex-end; justify-content: center;
  padding-bottom: 14px; box-sizing: border-box; font-size: 20px; text-shadow: 0 0 6px #000; }
`;

class E1Panel extends HTMLElement {
  setConfig(config) {
    this._config = { lights: [], cameras: [], sensors: [], ...config };
  }

  set hass(hass) {
    this._hass = hass;
    if (this._player) this._player.hass = hass;
    this._render();
  }

  connectedCallback() {
    if (!this.shadowRoot) {
      this.attachShadow({ mode: "open" }).innerHTML = `<style>${CSS}</style>
        <div class="root"><div class="left"><div class="time"><span class="hm"></span><span class="ampm"></span></div><div class="date"></div>
        <div class="sensors"></div></div><div class="right"></div></div><div class="video"></div>`;
      this.shadowRoot
        .querySelector(".video")
        .addEventListener("click", () => this._closeCamera());
    }
    this._setKiosk(true);
    this._clock();
    this._timer = setInterval(() => this._clock(), 1000);
    this._render();
  }

  disconnectedCallback() {
    clearInterval(this._timer);
    this._closeCamera();
    this._setKiosk(false);
  }

  _setKiosk(enable) {
    window.dispatchEvent(
      new CustomEvent("hass-kiosk-mode", { detail: { enable } }),
    );
  }

  _clock() {
    const timeZone = this._hass?.config?.time_zone;
    const now = new Date();
    const format = (options) =>
      new Intl.DateTimeFormat("en-GB", { timeZone, ...options });
    const set = (sel, text) => {
      const el = this.shadowRoot.querySelector(sel);
      if (el.textContent !== text) el.textContent = text;
    };
    const time = Object.fromEntries(
      format({ hour: "numeric", minute: "2-digit", hourCycle: "h12" })
        .formatToParts(now)
        .map(({ type, value }) => [type, value]),
    );
    set(".hm", `${time.hour}:${time.minute}`);
    set(".ampm", time.dayPeriod);
    set(
      ".date",
      format({ weekday: "long", day: "numeric", month: "long" }).format(now),
    );
  }

  _render() {
    if (!this.shadowRoot || !this._hass) return;
    const known = (items) => items.filter((i) => this._hass.states[i.entity]);
    const lights = known(this._config.lights);
    const cameras = known(this._config.cameras);
    const missing = (s) =>
      ["unavailable", "unknown"].includes(this._hass.states[s.entity].state);
    // Offline sensors are hidden unless marked `always`, which shows a dash.
    const sensors = known(this._config.sensors).filter(
      (s) => s.always || !missing(s),
    );
    const key = JSON.stringify(
      [lights, cameras, sensors].map((l) =>
        l.map((i) => [i.entity, this._hass.states[i.entity].state]),
      ),
    );
    if (key === this._key) return; // Home Assistant pushes every state change
    this._key = key;

    this.shadowRoot.querySelector(".sensors").replaceChildren(
      ...sensors.map((s) => {
        const st = this._hass.states[s.entity];
        const el = document.createElement("div");
        el.className = "sensor";
        const value = document.createElement("b");
        const number = Number(st.state);
        value.textContent = missing(s)
          ? "–"
          : `${Number.isFinite(number) ? Math.round(number * 10) / 10 : st.state}${s.unit ?? st.attributes.unit_of_measurement ?? ""}`;
        const label = document.createElement("span");
        label.textContent = s.name;
        el.append(value, label);
        return el;
      }),
    );

    const offline = (state) => state === "unavailable";
    const tiles = [
      ...lights.map((l) => {
        const { state } = this._hass.states[l.entity];
        return this._tile(
          l,
          state === "on" ? "on" : offline(state) ? "off-line" : "",
          offline(state) ? "Offline" : state === "on" ? "On" : "Off",
          () =>
            this._hass.callService("light", "toggle", { entity_id: l.entity }),
        );
      }),
      ...cameras.map((c) => {
        const { state } = this._hass.states[c.entity];
        return this._tile(
          c,
          offline(state) ? "off-line" : "",
          offline(state) ? "Offline" : "Tap to view",
          () => this._openCamera(c.entity),
        );
      }),
    ];
    if (tiles.length % 2) tiles[0]?.classList.add("wide");
    const right = this.shadowRoot.querySelector(".right");
    right.classList.toggle("compact", tiles.length > 4); // more than two rows
    right.replaceChildren(...tiles);
  }

  _tile(item, cls, stateText, onTap) {
    const el = document.createElement("button");
    if (cls) el.classList.add(cls);
    const icon = document.createElement("ha-icon");
    icon.icon = item.icon;
    const text = document.createElement("div");
    for (const [c, t] of [
      ["name", item.name],
      ["state", stateText],
    ]) {
      const line = document.createElement("div");
      line.className = c;
      line.textContent = t;
      text.append(line);
    }
    el.append(icon, text);
    if (cls !== "off-line") el.addEventListener("click", onTap);
    return el;
  }

  async _openCamera(entity) {
    const helpers = await window.loadCardHelpers();
    this._player = helpers.createCardElement({
      type: "picture-entity",
      entity,
      camera_view: "live",
      show_name: false,
      show_state: false,
      tap_action: { action: "none" },
      hold_action: { action: "none" },
    });
    this._player.hass = this._hass;
    // Covers the player, which would otherwise swallow the closing tap.
    const hint = document.createElement("div");
    hint.className = "hint";
    hint.textContent = "Tap to close";
    const box = this.shadowRoot.querySelector(".video");
    box.replaceChildren(this._player, hint);
    box.classList.add("open");
    clearTimeout(this._cameraTimer);
    this._cameraTimer = setTimeout(
      () => this._closeCamera(),
      CAMERA_TIMEOUT_MS,
    );
  }

  _closeCamera() {
    clearTimeout(this._cameraTimer);
    this._player = undefined;
    const box = this.shadowRoot?.querySelector(".video");
    box?.classList.remove("open");
    box?.replaceChildren();
  }

  getCardSize() {
    return 8;
  }
}

customElements.define("e1-panel", E1Panel);

// The Companion app always starts on the user's default dashboard. Send E1, and
// only E1 (model AEOCN), to its panel without changing that default elsewhere.
if (
  /\bAEOCN\b/.test(navigator.userAgent) &&
  /^\/(home|lovelace)?(\/|$)/.test(location.pathname)
) {
  history.replaceState(null, "", "/e1-panel/home");
  window.dispatchEvent(
    new CustomEvent("location-changed", { detail: { replace: true } }),
  );
}
