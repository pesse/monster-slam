#!/usr/bin/env bash
# Lädt die Browser-Fassung (exports/web/) per SFTP auf den Webspace, ohne dass jemand eine
# halbe Fassung lädt: erst alles nach <Ziel>.neu, Größen prüfen, dann umbenennen. Die
# vorige Fassung bleibt als <Ziel>.alt liegen.
#
#   tools/web/build_istqb.sh
#   WEB_SFTP=benutzer@ssh.strato.de WEB_REMOTE_DIR=istqb tools/web/deploy_strato.sh
#   … tools/web/deploy_strato.sh --rollback   # <Ziel> und <Ziel>.alt tauschen
#   … tools/web/deploy_strato.sh --dry-run    # nur zeigen, was an sftp ginge
#
# WEB_REMOTE_DIR ist der Spielordner relativ zum SFTP-Start, etwa `istqb` oder
# `meine-domain/istqb`; der Ordner darüber muss es geben. Statt staticwebapp.config.json
# (Azure) kommt tools/web/strato.htaccess als .htaccess mit. Spielstände (ms-saves/) und
# spielstand.php fasst das Skript nicht an (server/spielstand/README.md).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SOURCE="$ROOT/exports/web"
mode="deploy"
dry=false
for arg in "$@"; do
	case "$arg" in
		--rollback) mode="rollback" ;;
		--dry-run) dry=true ;;
		*) echo "tools/web/deploy_strato.sh: unbekannt: $arg" >&2; exit 2 ;;
	esac
done

if [[ -z "${WEB_SFTP:-}" ]] && ! $dry; then
	echo "tools/web/deploy_strato.sh: WEB_SFTP=benutzer@host fehlt." >&2
	exit 2
fi
dir="${WEB_REMOTE_DIR:-}"
# Die Namen gehen ungequotet in ein sftp-Skript.
if [[ ! "$dir" =~ ^[A-Za-z0-9._-]+(/[A-Za-z0-9._-]+)*$ || "$dir" =~ (^|/)\.\.?(/|$) ]]; then
	echo "tools/web/deploy_strato.sh: WEB_REMOTE_DIR fehlt oder ist kein einfacher Pfad (z. B. istqb)." >&2
	exit 2
fi
new="$dir.neu"
old="$dir.alt"

# Schickt ein sftp-Skript von stdin; ein Befehl mit "-" davor darf scheitern.
run_sftp() {
	if $dry; then
		echo "--- sftp ${WEB_SFTP:-<WEB_SFTP>}"
		cat
		return 0
	fi
	sftp -q -b - "$WEB_SFTP"
}

# Leert und entfernt einen flachen Ordner, wenn es ihn gibt. Eigener Lauf, damit die
# Meldungen über einen fehlenden Ordner nicht zwischen echten Fehlern stehen.
drop_dir() {
	printf -- '-rm %s/*\n-rm %s/.htaccess\n-rmdir %s\n' "$1" "$1" "$1" | run_sftp 2>/dev/null
}

if [[ "$mode" == "rollback" ]]; then
	if ! $dry && ! printf 'ls %s\n' "$old" | run_sftp >/dev/null 2>&1; then
		echo "tools/web/deploy_strato.sh: $old gibt es nicht, nichts zurückzunehmen." >&2
		exit 1
	fi
	run_sftp <<SFTP
rename $dir $dir.tausch
rename $old $dir
rename $dir.tausch $old
SFTP
	echo "tools/web/deploy_strato.sh: $dir und $old getauscht."
	exit 0
fi

parts=()
if [[ -f "$SOURCE/index.html" ]]; then
	mapfile -t parts < <(grep -oE 'index-[0-9]{2}-[0-9a-f]{12}\.pck' "$SOURCE/index.html")
fi
if [[ ${#parts[@]} -eq 0 ]]; then
	echo "tools/web/deploy_strato.sh: $SOURCE/index.html nennt keine Pack-Teile, erst tools/web/build_istqb.sh." >&2
	exit 1
fi
for file in index.html index.js index.wasm "${parts[@]}"; do
	if [[ ! -f "$SOURCE/$file" ]]; then
		echo "tools/web/deploy_strato.sh: $SOURCE/$file fehlt, erst tools/web/build_istqb.sh." >&2
		exit 1
	fi
done

stage="$(mktemp -d)"
trap 'rm -rf -- "$stage"' EXIT
find "$SOURCE" -maxdepth 1 -type f ! -name staticwebapp.config.json -exec cp -- {} "$stage/" \;
cp -- "$ROOT/tools/web/strato.htaccess" "$stage/.htaccess"
mapfile -t files < <(cd "$stage" && find . -maxdepth 1 -type f -printf '%f\n' | sort)

# 1. Hochladen, Reste eines abgebrochenen Laufs vorher weg.
drop_dir "$new"
{
	echo "mkdir $new"
	echo "lcd $stage"
	for file in "${files[@]}"; do
		echo "put $file $new/$file"
	done
} | run_sftp
echo "tools/web/deploy_strato.sh: ${#files[@]} Dateien nach $new hochgeladen."

# 2. Prüfen: jede Datei da und gleich groß.
if ! $dry; then
	listing="$(printf 'ls -la %s\n' "$new" | run_sftp)"
	for file in "${files[@]}"; do
		want="$(stat -c %s -- "$stage/$file")"
		have="$(awk -v f="$file" '{ n = $NF; sub(".*/", "", n) } n == f { print $5 }' <<<"$listing")"
		if [[ "$have" != "$want" ]]; then
			echo "tools/web/deploy_strato.sh: $new/$file hat ${have:-keine} statt $want Bytes; nichts umbenannt." >&2
			exit 1
		fi
	done
	echo "tools/web/deploy_strato.sh: Größen stimmen."
fi

# 3. Umbenennen. Scheitert das erste rename (erster Lauf, kein $dir), geht es trotzdem weiter;
# scheitert das zweite, bricht sftp ab und $dir bleibt, wie es war.
drop_dir "$old"
{
	echo "-rename $dir $old"
	echo "rename $new $dir"
} | run_sftp
echo "tools/web/deploy_strato.sh: $dir ist die neue Fassung, die vorige liegt in $old."
echo "  Zurück: WEB_SFTP=… WEB_REMOTE_DIR=$dir tools/web/deploy_strato.sh --rollback"
