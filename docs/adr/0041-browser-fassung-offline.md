# ADR 0041 — Browser-Fassung offline

Status: **Angenommen** · Datum: 2026-12-19

## Kontext

Die Browser-Fassung (ISTQB) soll unterwegs mit wenig oder ohne Netz laufen, etwa in der
S-Bahn, wo öffentliches WLAN oft nur 100 MB am Tag erlaubt. Bisher hielt nur der HTTP-Cache
die rund 145 MB (Pack-Teile und `index.wasm`), jedes Laden fragte je Datei nach, und ohne
Netz startete die Seite gar nicht. Ob ein Mobil-Browser so viel im HTTP-Cache behält, ist
offen.

## Entscheidung

1. **Pack-Teile sind unveränderlich.** Ihr Name trägt den Hash (ADR 0038, Punkt 3); sie
   gehen mit `Cache-Control: public, max-age=31536000, immutable` hinaus. Alles andere
   bleibt `no-cache`. Ausgeliefert wird nur über Strato, die Header stehen allein in
   `tools/web/strato.htaccess`.
2. **Ein Service Worker hält genau eine Fassung** in Cache Storage (`ms-<Fassung>`).
   `tools/web/split_pack.py` schreibt ihm die Liste aller Dateien mit Größe und SHA-256 ein;
   die Fassung ist ein Hash darüber. Weil sich `sw.js` mit jeder Fassung ändert, erkennt der
   Browser ein Update selbst.
3. **Er antwortet nur für Dateien seiner Liste**, aus dem Cache. Alles andere, auch der
   Spielstand-Endpunkt, geht unberührt ans Netz.
4. **Eine neue Fassung wird erst vollständig gespeichert, dann übernimmt sie.** Jede Datei
   wird auf Größe und Hash geprüft, ein Captive-Portal lässt die Installation scheitern und
   die alte Fassung bleibt. Unveränderte Dateien kommen aus der alten Fassung, Teile auch
   aus dem HTTP-Cache. Danach wird die alte gelöscht; reicht der Platz nicht für zwei,
   weicht sie vorher.
5. **Beim Start mit Netz zählt die neueste Fassung.** Die Seite fragt höchstens 8 s nach
   einer neuen; gibt es eine, zeigt sie deren Download und lädt danach neu. Ohne Antwort
   startet die gespeicherte. So spielt niemand nach einem Release mit der alten Fassung
   weiter und bekommt einen Serverstand, den sie nicht lesen kann (`newer` in `RemoteSave`).
6. **Registriert wird erst nach dem Start des Spiels.** Die Pack-Teile, die die Seite beim
   ersten Besuch geladen und geprüft hat, legt sie in einen Zwischen-Cache, der Worker
   übernimmt sie von dort; der HTTP-Cache hält Dateien dieser Größe nicht verlässlich.
   Zugleich bittet die Seite um dauerhaften Speicher (`navigator.storage.persist()`).
7. **Nur über HTTPS oder localhost und nur mit Pack-Teilen**; sonst lädt die Seite wie
   bisher.
8. **Ein Offline-Modus hält den Spielstand zurück** (`UserSettings.offline`, für den
   Browser, nicht je Profil). `RemoteSave` sendet dann nichts, die Stände bleiben `dirty`
   und gehen beim Ausschalten sofort hinaus. Ein bekannter Code öffnet offline, ein neuer
   oder unbekannter braucht den Server. Die Einstellungen zeigen, ob der Stand beim Server
   ist. Andere Netzzugriffe hat die Browser-Fassung nicht: Neuigkeiten kommen aus dem Pack,
   Statistik und Melden sind dort aus.

## Folgen

- `index.wasm` lädt Godot selbst; hält der HTTP-Cache es nicht, kommt es beim ersten
  Besuch ein zweites Mal (über Strato komprimiert rund 10 MB).
- Ein Update kostet nicht nur die geänderten Daten: verschiebt eine Änderung den Pack,
  ändern sich alle Teile dahinter. Unverändert bleibt meist `index.wasm`.
- Bricht ein Download ab, etwa weil der Browser den Worker nach einigen Minuten beendet,
  bleiben die geprüften Dateien im neuen Cache und der nächste Versuch setzt dort fort.
- Wird eine neue Fassung aktiv, während eine Seite noch lädt, lädt diese neu. Lief das
  Spiel schon, hat es alles im Speicher und spielt weiter; die neue Fassung kommt beim
  nächsten Start.
- `sw.js` muss `no-cache` bleiben (die Regel für `.js` in der `.htaccess`).
