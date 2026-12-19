#!/usr/bin/env bash
# Holt die Releases über gh und schreibt docs/news.json für einen lokalen Build
# (tools/release/news.py). Ohne Netz oder gh bleibt eine leere Liste: der Dialog zeigt dann
# nur den Verweis auf die Release-Seite, der Build läuft weiter.
#   tools/release/write_news.sh [desktop|web]
set -euo pipefail
cd "$(dirname "$0")/../.."

target="${1:-desktop}"
out=docs/news.json
releases="$(mktemp)"
trap 'rm -f "$releases"' EXIT

if gh api --paginate "repos/pesse/monster-slam/releases?per_page=100" --jq '.[]' 2>/dev/null \
		| jq -s . > "$releases" && [[ -s "$releases" ]]; then
	python3 tools/release/news.py "$releases" "$out" --target "$target"
else
	echo "WARNUNG: Releases nicht abrufbar, $out bleibt leer." >&2
	echo "[]" > "$out"
fi
