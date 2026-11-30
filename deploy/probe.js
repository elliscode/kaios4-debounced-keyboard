/* probe.js — KaiOS 4 privilege probe.
 *
 * Serve at /p and run on the phone with:
 *     javascript:import('http://127.0.0.1:8088/p')
 *
 * Reports: the page's origin, which privileged APIs exist, and whether
 * navigator.b2g.externalapi.getToken() yields an api-daemon session token.
 * Results go two ways, because a CSP may block one of them:
 *   - an Image() beacon back to http://127.0.0.1:8088/report?d=... (shows in the
 *     serve.py log on the Mac)
 *   - printed on the phone screen, one item per line
 */
(function () {
  "use strict";

  function send(line) {
    try {
      var img = new Image();
      img.src = "http://127.0.0.1:8088/report?d=" + encodeURIComponent(line);
    } catch (e) {}
  }

  function show(text) {
    try {
      var pre = document.createElement("pre");
      pre.setAttribute(
        "style",
        "position:fixed;inset:0;z-index:2147483647;background:#000;color:#0f0;" +
          "font:11px/1.35 monospace;white-space:pre-wrap;padding:6px;margin:0;" +
          "overflow:auto"
      );
      pre.textContent = text;
      document.documentElement.appendChild(pre);
    } catch (e) {}
  }

  var facts = [];
  function add(k, v) {
    facts.push(k + "=" + v);
  }

  add("origin", location.origin);
  add("path", location.pathname);
  add("b2g", typeof navigator.b2g);
  add("externalapi", !!(navigator.b2g && navigator.b2g.externalapi));
  add("engmode", !!(navigator.b2g && navigator.b2g.engmodeManager));
  add("settingsmgr", !!(window.api && window.api.settingsmanager));
  add("libSession", typeof window.lib_session);
  add("libApps", typeof window.lib_apps);

  var base = facts.join(" | ");
  send("Q1 " + base);

  var token =
    navigator.b2g &&
    navigator.b2g.externalapi &&
    navigator.b2g.externalapi.getToken
      ? navigator.b2g.externalapi.getToken()
      : Promise.reject(new Error("no externalapi.getToken"));

  token.then(
    function (t) {
      var line =
        base +
        " | TOKEN_OK len=" +
        String(t).length +
        " head=" +
        String(t).slice(0, 8);
      send("Q2 " + line);
      show(line.split(" | ").join("\n"));
    },
    function (err) {
      var line = base + " | TOKEN_FAIL " + (err && err.message ? err.message : err);
      send("Q3 " + line);
      show(line.split(" | ").join("\n"));
    }
  );
})();
