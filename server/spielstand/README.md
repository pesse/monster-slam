# Spielstand-Endpunkt deployen

Der Spielstand der Browser-Fassung, je Spielstand-Code. Entscheidung und Begründung:
`docs/adr/0036-spielstand-code.md`.

Er nutzt das Geheimnis aus `ms-secret.php` wie Melde- und Statistik-Endpunkt (siehe
`server/melden/README.md`: PHP-Fassung, `ms-secret.php` über dem Docroot). Gebraucht wird
nur `MS_SECRET_HEX`, dazu **zlib** (`gzdecode`, `gzencode`).

## Was wohin gehört

```
<über dem Docroot>/
  ms-secret.php          ← wie beim Melden; optional MS_SAVES_DIR und die Grenzen unten
  ms-saves/              ← wird angelegt (Modus 0700/0600)
    <HMAC des Codes>/
      head.json          ← aktueller Stand
      v<n>.json.gz       ← die letzten 20 Fassungen; der Ordner geht nach zwei Jahren ohne Nutzung
    _rate/               ← Tageszähler je IP-HMAC und je Code

<Docroot>/spielstand/spielstand.php   ← der Endpunkt
<Docroot>/<Spiel>/                    ← Inhalt von exports/web/, z. B. istqb/
```

Spiel und Endpunkt müssen auf **derselben Domain** liegen: Das Spiel ruft
`/spielstand/spielstand.php` relativ zur eigenen Adresse auf (ohne CORS). Ein anderer Pfad
geht über die Projekteinstellung `monster_slam/remote_save/path`.

`ms-saves/` enthält Lernstände und darf über keine URL abrufbar sein, aus demselben Grund
wie `ms-reports/`.

## Schritte

1. **`spielstand.php`** nach `<Docroot>/spielstand/` hochladen. Die Datei bindet
   `../../ms-secret.php` ein.
2. **Spiel hochladen**, auch für jedes Update:

   ```bash
   tools/web/build_istqb.sh
   WEB_SFTP=<benutzer>@ssh.strato.de WEB_REMOTE_DIR=<Docroot>/istqb tools/web/deploy_strato.sh
   ```

   Das Skript lädt nach `istqb.neu`, prüft die Größen und benennt dann um. Die vorige
   Fassung bleibt als `istqb.alt`, `--rollback` tauscht zurück. Mit dabei ist
   `tools/web/strato.htaccess` als `.htaccess` (Typ für `.wasm`, kein Browser-Cache alter
   Fassungen, gepackter Programmcode). Spielstände berührt ein Update nicht.
3. **HTTPS** einschalten. Der Endpunkt lehnt unverschlüsselte Anfragen ab, außer
   `MS_REQUIRE_HTTPS` ist `false`.
4. **Optional in `ms-secret.php`**, mit diesen Vorgaben:

   ```php
   // const MS_SAVES_DIR = __DIR__ . '/ms-saves';
   // const MS_SAVES_CODES = 2000;        // Codes insgesamt
   // const MS_SAVES_RATE_CREATE = 30;    // neue Codes je IP und Tag
   // const MS_SAVES_RATE_MISS = 300;     // Anfragen mit unbekanntem Code je IP und Tag
   // const MS_SAVES_RATE_CODE = 1000;    // Speichervorgänge je Code und Tag
   // const MS_SAVES_RATE_IP = 20000;     // alle Anfragen je IP und Tag
   // const MS_SAVES_IDLE_DAYS = 730;     // so lange ungenutzt, dann gelöscht (steht im Datenschutz)
   ```

5. **Prüfen:**

   ```bash
   curl -s -X POST -d '{"action":"create"}' https://<domain>/spielstand/spielstand.php
   curl -s -o /dev/null -w '%{http_code}\n' https://<domain>/ms-saves/
   ```

   Die erste Zeile liefert einen Code. Die zweite muss 404 oder 403 liefern.

## Örtlich prüfen

```bash
tools/report/php.sh server/spielstand/test_endpoint.php
```

Der Prüfstand spielt Anlegen, Speichern und Laden durch, dazu Konflikte, ungültige Codes
und Inhalte, Größengrenzen (auch eine Zip-Bombe), Tagesgrenzen, das Abräumen alter
Fassungen, die Zahl der Codes und die Löschfrist.

## Einen Stand von Hand zurückholen

Der Ordner eines Codes ist der HMAC des Codes (ohne Striche, alte Codes mit 12 Zeichen großgeschrieben):

```bash
php -r 'require "ms-secret.php"; echo substr(hash_hmac("sha256", "y82KbQ9xHm", MS_SECRET_HEX), 0, 32), "\n";'
```

Eine ältere Fassung `v<n>.json.gz` wird zur aktuellen, wenn man sie als neue höchste
Nummer kopiert und `head.json` auf diese Nummer setzt.
