class_name SaveCode
extends RefCounted
## Der Spielstand-Code der Browser-Fassung (ADR 0036): 10 Zeichen, angezeigt als `y82Kb-Q9xHm`,
## Groß- und Kleinschreibung zählt. Der Code ist das Profil: die player_id ist seine
## Anzeige, der Anzeigename auch, bis der Spieler einen eigenen vergibt.
##
## Codes der ersten Form haben 12 Zeichen ohne Kleinbuchstaben (`K7M2-Q9XH-4TRW`) und gelten
## weiter; ihre player_id ist kleingeschrieben.

## Wie MS_SAVE_ALPHABET in server/spielstand/spielstand.php: ohne 0, O, o, 1, I, l.
const ALPHABET := "23456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz"
const LENGTH := 10
const GROUP := 5

## Wie MS_SAVE_OLD_ALPHABET.
const OLD_ALPHABET := "23456789ABCDEFGHJKMNPQRSTUVWXYZ"
const OLD_LENGTH := 12
const OLD_GROUP := 4


## Ohne Leerzeichen und Striche; "", wenn es kein Code sein kann.
static func normalize(text: String) -> String:
	var out := text.replace(" ", "").replace("-", "").replace("\t", "")
	if out.length() == OLD_LENGTH:
		out = out.to_upper()
		return out if _only(out, OLD_ALPHABET) else ""
	# Ein Code hat immer einen Großbuchstaben, die player_id eines Desktop-Profils nie.
	if out.length() != LENGTH or out == out.to_lower() or not _only(out, ALPHABET):
		return ""
	return out


## `y82KbQ9xHm` -> `y82Kb-Q9xHm`; auch für schon gruppierte Eingaben. "" bei Unfug.
static func pretty(text: String) -> String:
	var code := normalize(text)
	var group := OLD_GROUP if code.length() == OLD_LENGTH else GROUP
	var groups := PackedStringArray()
	for i in range(0, code.length(), group):
		groups.append(code.substr(i, group))
	return "-".join(groups)


## Die player_id zum Code, "" bei Unfug.
static func profile_id(text: String) -> String:
	var shown := pretty(text)
	return shown.to_lower() if normalize(text).length() == OLD_LENGTH else shown


## Der Code eines Profils (normalisiert) oder "", wenn das Profil kein Code-Profil ist.
static func of_profile(id: String) -> String:
	return normalize(id) if id == profile_id(id) else ""


static func _only(text: String, alphabet: String) -> bool:
	for c in text:
		if not alphabet.contains(c):
			return false
	return true
