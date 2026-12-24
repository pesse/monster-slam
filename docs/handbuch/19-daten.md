# 21. Wo die Daten liegen

<!-- ohne istqb -->
Alles, was ein Profil sich erspielt (Lernstand, Gold, Erfahrung, Fähigkeiten, Boss-Siege,
Einstellungen, Meldungen und Protokoll), liegt im Benutzer-Datenordner des Spiels auf
diesem Rechner, nicht im Spielordner. Deshalb überlebt es auch ein Update. Unter Windows
ist das in der Regel `%APPDATA%\Godot\app_userdata\Monster Slam\`, auf dem Mac
`~/Library/Application Support/Godot/app_userdata/Monster Slam/`, unter Linux
`~/.local/share/godot/app_userdata/Monster Slam/`. Den genauen Pfad der
Protokolldatei zeigt der Reiter „Protokoll“ in den Einstellungen, und „Ordner öffnen“
führt direkt dorthin.

Im selben Ordner liegen die Sicherungen (`backups`, je Profil ein Ordner) und
beschädigte Dateien, die das Spiel beiseitegelegt hat (`quarantine`). Alte Sicherungen
räumt das Spiel selbst weg; beiseitegelegte Dateien bleiben liegen, damit nichts verloren
geht. Wie die Sicherungen funktionieren, steht in [Kapitel 20](23-spielstand-und-sicherungen.md).
<!-- /ohne istqb -->
<!-- nur istqb: Alles, was du dir erspielst (Lernstand, Gold, Erfahrung, Fähigkeiten und
Einstellungen), liegt im Speicher dieses Browsers. Der Spielstand geht nach jeder Welle
außerdem an unseren Server, unter deinem Spielstand-Code. Leert der Browser seinen Speicher,
etwa beim Abmelden in der Firma, holst du den Stand mit dem Code zurück. Nur dein
Name, die Einstellungen und das Protokoll bleiben allein im Browser
([Kapitel 20](23-spielstand-und-sicherungen.md#der-spielstand-auf-dem-server)). -->

Was davon für die Entwicklung an unseren Server geht, und was nie, steht in
[Kapitel 26: Spieldaten für die Entwicklung](21-spieldaten.md).

---

← [20. Spielstand und Sicherungen](23-spielstand-und-sicherungen.md) · [Inhalt](README.md) · [22. Wörter melden](14-woerter-melden.md) →
