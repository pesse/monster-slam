#!/usr/bin/env bash
# Nennt den Release, der „latest“ sein soll: die höchste Version unter den veröffentlichten
# Releases (keine Entwürfe, keine Vorabfassungen), an denen schon ein latest.json hängt.
# Die App fragt `releases/latest/download/latest.json`; ein Release ohne Manifest dort
# hieße für jeden Client „kein Update“. Ein erneut gestarteter alter Release wird so nicht
# wieder latest.
#
# Eingabe ist die GitHub-API-Liste der Releases (`gh api …/releases`, ein JSON-Array).
# Ausgabe: der Tag, leer, wenn keiner passt.
#
# Nutzung:
#   latest_tag.sh <releases.json> [<auszulassender Tag>]
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
	sed -n '2,12p' "$0" >&2
	exit 2
fi

jq -r --arg skip "${2:-}" '
	[ .[]
	  | select(.draft | not) | select(.prerelease | not)
	  | select(.tag_name != $skip)
	  | select(any(.assets[]?; .name == "latest.json"))
	  | select(.tag_name | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$")) ]
	| sort_by(.tag_name | ltrimstr("v") | split(".") | map(tonumber))
	| last | .tag_name // empty
' "$1"
