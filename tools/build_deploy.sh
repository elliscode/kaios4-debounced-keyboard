#!/usr/bin/env bash
# build_deploy.sh — build the packages that replace the stock keyboard entry
# through the apps service (no root).
#
# The trick: the apps service derives an install's name from
# b2g_features.origin when present (apps_registry::get_unique_name). Setting
# `"origin": "keyboard"` makes installPackage treat the package as an UPDATE of
# the preloaded `keyboard` app instead of deduping it to keyboard1. The
# service then removes the vroot/keyboard symlink into /system and points it at
# the newly installed copy under /data/local/webapps/installed/keyboard.
#
# Produces:
#   build/deploy/application.zip        our patched keyboard (pink marker build)
#   build/deploy/m                      update manifest (absolute package_path)
#   build/deploy_selfcontained.js is generated separately by
#   tools/build_selfcontained_deploy.py from build/deploy/application.zip.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REF="$ROOT/tools/ref-zigbert.rsa"
BASE_URL="${BASE_URL:-http://127.0.0.1:8088}"

[ -f "$REF" ] || { echo "error: missing $REF"; exit 1; }

# KaiOS 4 validates the declared origin against the app's real origin URL; the
# 3.1 build used the bare app name here, which 4.0 rejects as InvalidOrigin.
ORIGIN="${ORIGIN:-http://keyboard.localhost}"; export ORIGIN
inject_origin() {
  python3 -I - "$1" <<'PY'
import json, os, sys
p = sys.argv[1]
m = json.load(open(p))
b = m.setdefault("b2g_features", {})
b["origin"] = os.environ.get("ORIGIN", "http://keyboard.localhost")
json.dump(m, open(p, "w"), separators=(",", ":"))
PY
}

build_one() {
  local name="$1" src="$2" out="$ROOT/build/$3"
  local work="$ROOT/build/.work-$name"

  rm -rf "$out" "$work"
  mkdir -p "$out" "$work"
  cp -R "$src"/. "$work"/
  find "$work" -name '.DS_Store' -delete
  inject_origin "$work/manifest.webmanifest"

  # Cache-bust local asset URLs. Gecko caches JS/CSS by URL, and a reinstall
  # keeps the same URLs, so changed files are served from cache (observed: a
  # "304 Not Modified" for emoji_data.js, and three rounds of patches that had
  # no visible effect). Stamping the query string forces a fresh fetch.
  local stamp; stamp=$(date +%Y%m%d%H%M%S)
  python3 -I - "$work/index.html" "$stamp" <<'PYCB'
import re, sys
p, ver = sys.argv[1], sys.argv[2]
s = open(p).read()
s = re.sub(r'(src=")(js/[^"?]+\.js)(")',
           lambda m: f'{m.group(1)}{m.group(2)}?v={ver}{m.group(3)}', s)
s = re.sub(r'(href=")(style/[^"?]+\.css)(")',
           lambda m: f'{m.group(1)}{m.group(2)}?v={ver}{m.group(3)}', s)
open(p, 'w').write(s)
print("cache-busted local assets with v=" + ver)
PYCB

  ( cd "$work" && zip -r -X -q "$out/application.plain.zip" . )
  python3 -I "$ROOT/tools/add_meta_inf.py" \
    "$out/application.plain.zip" "$REF" "$out/application.zip" >/dev/null

  local size
  size=$(stat -f %z "$out/application.zip" 2>/dev/null || stat -c %s "$out/application.zip")
  cat > "$out/m" <<JSON
{
  "name": "Keyboard",
  "version": "1.0",
  "package_path": "$BASE_URL/${out#$ROOT/}/application.zip",
  "size": $size,
  "developer": { "name": "local" }
}
JSON

  ( cd "$out" && shasum -a 256 application.zip m > SHA256SUMS.txt )
  echo "$name: $out/application.zip ($size bytes)"
  unzip -p "$out/application.zip" manifest.webmanifest | head -c 400; echo
}

build_one ours "$ROOT/app" deploy

rm -rf "$ROOT/build/.work-ours" "$ROOT/build/.work-stock"
echo
echo "Serve with: python3 tools/serve.py --bind 0.0.0.0"
echo "Deploy:     javascript:import('$BASE_URL/d')  (after JScalated loader)"
