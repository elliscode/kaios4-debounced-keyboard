# KaiOS 4 keyboard fix (TCL Flip 4 5G / T440W)

The `kaios-debounced-keyboard` patch set, ported from
the Nokia 2780 (KaiOS 3.1) to the **TCL Flip 4 5G, model T440W** (KaiOS 4.0,
Gecko 123, Android 14 base).

Same feature set: same-key debounce/cooldown, the pink suggestion bar marker,
the four-page emoji panel (stock / stock page 2 / multi-tap search /
shortcuts), and predictive-mode next-word rules. Tuned on
`http://keyboard.localhost/config.html`.

Only the **keyboard** is ported here. Gallery / Video / System have their own
plan at the bottom.

## What "ported" means (and why it is safe)

The 2780 patch was built on the KaiOS 3.1 stock keyboard. The T440W ships a
**different** stock keyboard, so the patch could not simply be copied over. I
diffed the 2780 stock keyboard (`zzz-kaios-keyboard-fix/kbd_backup/original/`)
against `kaios-debounced-keyboard/app/` to isolate *your* changes from
base-version drift. The result is small:

**Added (9 files, unchanged):** `config.html`, `js/config.js`,
`js/debounce.js`, `js/debounce_config.js`, `js/debounce_core.js`,
`js/emoji_data.js`, `js/predict_config.js`, `js/predict_core.js`,
`js/predict_rules.js`

**Modified:** `index.html` (7 script tags), `js/keypad_emoji.js` (stock file +
appended emoji-panel block), manifests (version/origin).

Everything else in the 2780 `app/` that differs from 4.0 stock
(`keypad.js`, `keypad_t9.js`, `keypad_maps.js`, `keypad_symbols.js`,
`keypad.json`, `imeconnect_sdk.js`, `keyboard.css`, locales, manifests) is
**base-version drift, not your work** — so this build keeps the 4.0 stock
files.

Verified before building:

| Check | Result |
| --- | --- |
| 3.1 stock vs 4.0 stock `keypad_emoji.js` | **byte-identical** — so `app/js/keypad_emoji.js` is 4.0-stock + your block, and could be copied wholesale |
| `Keypad.prototype.handleKeyEvent` exists in 4.0 (the debounce hook) | yes |
| Every `Symbols.prototype.*` hook the emoji block wraps (`_focus`, `_next`, `_sendSymbolByKey`, `_showOrHideEmoji`, `setActive`, `handleKeyup`, `start`, `getPages`) exists in 4.0 | yes, all |
| `Emoji.prototype.start` (wrapped by the emoji block) exists in 4.0 | yes |

What 4.0 gained that the 2780 base never had, and this build **keeps**:
`js/copy_paste.js` (module), `js/keypad_ftu.js`, the `ko-KR` / `zh-CN`
locales, and the extra `style/images/img-input-*` / `img-keypad-*` icons.

The 2780 build dropped the `device-storage:sdcard` permission. This build
**keeps 4.0's stock permissions** — stay as close to stock as possible on a
newer OS until there is a reason not to.

## Build

```sh
./tools/build_deploy.sh          # -> build/deploy/application.zip + build/deploy/m
node tools/test_predict.mjs      # 32 passed
node tools/test_emoji.mjs        # 44 passed
node tools/test_debounce_keys.mjs# 14 passed
```

`build_deploy.sh` is your script, unchanged, including the install trick that
makes this an **update of the preloaded `keyboard` app** rather than a
side-by-side `keyboard1`: it injects `b2g_features.origin = "keyboard"`, so the
apps service repoints the `keyboard` vroot at
`/data/local/webapps/installed/keyboard` instead of keeping `/system`'s copy.
That is what makes the patched build the *live* keyboard without root.

Package: `build/deploy/application.zip`, 228,531 bytes, signed
(`META-INF/zigbert.rsa` + `manifest.mf` + `.sf`), manifest verified to carry
`origin=keyboard`, `role=input`, `name=Keyboard`.

## Deploy — the one open question on 4.0

Delivery is unchanged in shape: serve `build/deploy/` on the Mac, `adb reverse
tcp:8088 tcp:8088`, then call `AppsManager.installPackage('http://127.0.0.1:8088/m')`
from a **privileged** page on the phone.

On the 2780 that privileged context came from the browser +
`javascript:` URLs (JScalated loader, then `javascript:import('http://127.0.0.1:8088/d')`).
**That is the piece not yet proven on KaiOS 4.** Two candidate routes, both
unverified on this device:

1. **Developer mode -> devtools (preferred).** 4.0 has
   `Settings -> ... -> More information`, where the soft-key sequence
   **Left, Left, Right, Left, Right, Right** toggles developer mode and sets
   `debugger.remote-mode = adb-devtools` (see
   `/system/b2g/webapps/settings/js/panels/about_more_info/panel.js`; the
   regular Developer panel also exposes `debugger.remote-mode` as a select with
   `adb-only` / `adb-devtools`). With that on, attach a DevTools client over
   `adb forward` and evaluate JS in the `system` app frame — which has
   `navigator.b2g.externalapi`, so it can mint the api-daemon session token and
   drive `AppsManager` directly.
2. **`javascript:` in the browser.** The known-3.1 route. Untested on 4.0.

Note `system.localhost/proxy.html` — the privileged page the 2780 flow leaned
on — is on 4.0 only a service-worker message relay
(`/system/b2g/webapps/system/proxy.html`), so it is no longer an injection
surface itself.

## Why not root

Not needed for this. The api-daemon that performs the install runs as root and
writes `/data/local/webapps/installed/keyboard` itself. Root is only needed for
things like the SIM slot or `/system` edits. See
`unlock-kaios-4-sim-slot/KAIOS4-ADB-NOTES.md`.

## Path forward for Gallery / Video / System

Your `kaios-debounced-keyboard` repo already keeps the stock packages it builds
against in `vendor/stock/{gallery,video,system,shared}` — pulled from the 2780.
For 4.0 those bases are wrong, exactly like the keyboard was.

Suggested shape, when we get to them:

1. `tools/pull_stock.sh` already pulls
   `/system/b2g/webapps/<app>/application.zip` over adb — on this phone it also
   needs `keyboard` and `settings`. Pull from the **T440W** to
   `vendor/stock-4.0/<app>/` (keep the 2780 copies where they are; the two sets
   are not interchangeable).
2. Port one app at a time, using the same method that worked here: diff
   *their* changes against the base they were written on, confirm each hook
   the patch wraps still exists in the 4.0 file, then build stock-4.0 + patch.
   Do not copy a 3.1 app wholesale onto 4.0.
3. Keep the `b2g_features.origin` trick per app. `origin` must equal that app's
   preloaded folder name (`gallery`, `video`, `system`) for the install to
   repoint the vroot instead of creating a sibling.
4. System is the risky one: it is `role: system`, `core: true`, and owns the
   window manager and service worker frame. Treat it as last, and only after
   Gallery and Video have proven the install path on 4.0.

Layout when we start:

```
kaios4-keyboard-fix/     # this repo (keyboard only)
kaios4-apps/             # optional: gallery, video, system
  vendor/stock-4.0/...
  apps/{gallery,video,system}/...
  tools/build_media_apps.py
```

Splitting them keeps the keyboard — the thing you actually boot into and type
with — independent of the app ports, so a bad Gallery build can never take the
keyboard down with it.

## Updating the build on the phone: THE CACHE TRAP

Installing a new package is **not enough**. Gecko caches app documents and scripts **by URL**, and
a reinstall keeps the same URLs, so the phone keeps running the old JS. This is silent: the server
sends the new bytes, `curl` shows the new bytes, and nothing on screen changes.

Three separate patches were written and installed during the KaiOS 4 port with **zero** visible
effect because of this. Diagnose it by comparing the *file the server sends* against the *URL the
keyboard actually requests* (the api-daemon logs each request):

```
"GET /js/keypad_emoji.js HTTP/1.1" keyboard.localhost 200 7358
```

If that request has **no query string**, the browser is running a cached `index.html` and never
sees a versioned `<script src>`.

Two defences, both in place now:

1. `tools/build_deploy.sh` stamps every local `js/*.js` and `style/*.css` reference in
   `index.html` with `?v=<build timestamp>`, so a new package means new URLs.
2. `scripts/kaios4-install-app.sh` (in the sibling `tcl-flip-4-root` repo) wipes
   `/data/cache/*` after installing, so a cached `index.html` cannot survive.

When debugging "my change did nothing", check the cache **before** re-reading your code.
