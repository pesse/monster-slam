class_name SaveCode
extends RefCounted
## Der Spielstand-Code der Browser-Fassung (ADR 0036): 12 Zeichen, angezeigt als
## `K7M2-Q9XH-4TRW`. Der Code ist das Profil: die player_id ist seine Anzeige in
## Kleinbuchstaben (`k7m2-q9xh-4trw`), der Anzeigename die Anzeige selbst.

## Wie MS_SAVE_ALPHABET in server/spielstand/spielstand.php: ohne 0, 1, I, L, O.
const ALPHABET := "23456789ABCDEFGHJKMNPQRSTUVWXYZ"
const LENGTH := 12
const GROUP := 4


## Großgeschrieben, ohne Leerzeichen und Striche; "", wenn es kein Code sein kann.
static func normalize(text: String) -> String:
	var out := text.to_upper().replace(" ", "").replace("-", "").replace("\t", "")
	if out.length() != LENGTH:
		return ""
	for c in out:
		if not ALPHABET.contains(c):
			return ""
	return out


## `K7M2Q9XH4TRW` -> `K7M2-Q9XH-4TRW`; auch für schon gruppierte Eingaben. "" bei Unfug.
static func pretty(text: String) -> String:
	var code := normalize(text)
	if code.is_empty():
		return ""
	var groups := PackedStringArray()
	for i in range(0, LENGTH, GROUP):
		groups.append(code.substr(i, GROUP))
	return "-".join(groups)


## Die player_id zum Code, "" bei Unfug.
static func profile_id(text: String) -> String:
	return pretty(text).to_lower()


## Der Code eines Profils (normalisiert) oder "", wenn das Profil kein Code-Profil ist.
static func of_profile(id: String) -> String:
	return normalize(id) if id == profile_id(id) else ""
