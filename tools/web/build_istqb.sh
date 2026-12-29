#!/usr/bin/env bash
# Baut die Browser-Fassung nur mit ISTQB (Preset „Web ISTQB“) nach exports/web/, den
# Pack in Teilen (tools/web/split_pack.py, ADR 0038).
# Braucht die Web-Templates von Godot 4.7 und das Submodule data/language mit
# terms/de_istqb_*.json. Hochladen auf Strato: tools/web/deploy_strato.sh; den
# Server-Spielstand dazu beschreibt server/spielstand/README.md.
#   tools/web/build_istqb.sh            # bauen
#   tools/web/build_istqb.sh --serve    # bauen und auf http://127.0.0.1:8765 zeigen
set -euo pipefail
cd "$(dirname "$0")/../.."

out=exports/web
mkdir -p "$out"
# Mit Commit, weil zwischen zwei Releases mehrere Fassungen online gehen; „+“ heißt: mit
# Änderungen, die nicht committet sind.
version="$(grep -oP '^config/version="\K[^"]+' project.godot)"
commit="$(git rev-parse --short HEAD)"
git diff --quiet --ignore-submodules=untracked HEAD || commit+="+"
label="$version ($commit)"
# Sonst importiert der Editor die exportierten Icons als Projektdateien.
touch exports/.gdignore
# Nur Neuerungen mit <!-- web --> (tools/release/news.py).
tools/release/write_news.sh web
tools/godot.sh --export-release "Web ISTQB" "$out/index.html"
python3 tools/web/split_pack.py "$out" "$label"
echo "Fassung: $label"
du -ch "$out"/index-*.pck "$out"/index.wasm | tail -1

if [[ "${1:-}" == "--serve" ]]; then
	cd "$out" && exec python3 -m http.server 8765 --bind 127.0.0.1
fi
