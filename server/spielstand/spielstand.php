<?php
declare(strict_types=1);
/**
 * Spielstand-Endpunkt (siehe docs/adr/0036-spielstand-code.md).
 *
 * Bewahrt den Spielstand der Browser-Fassung auf. Ein Spielstand gehört zu einem
 * Spielstand-Code (10 Zeichen); wer den Code kennt, darf lesen und schreiben. Einen
 * Namen kennt der Server nicht. Abgelegt wird unter einem HMAC des Codes, sodass die
 * Ablage selbst keine Codes verrät.
 *
 * Drei Aktionen, Body JSON, wahlweise gzip-gepackt:
 *   {"action":"create"}
 *       -> {"ok":true,"code":"y82KbQ9xHm","generation":0}
 *   {"action":"load","code":"…"}
 *       -> {"ok":true,"generation":n,"files":{suffix: Dateitext}}   (n = 0: noch leer)
 *   {"action":"save","code":"…","base":n,"files":{…}[,"force":true]}
 *       -> {"ok":true,"generation":n+1}
 *       -> 409 {"ok":false,"error":"conflict","generation":m}, wenn base nicht der Stand ist
 *
 * Die Dateien sind für den Server undurchsichtiger Text: geprüft werden nur die Endungen
 * (wie SaveCoordinator.PROFILE_SUFFIXES) und die Größen. Ob eine Datei heil ist, prüft
 * die App beim Laden selbst (SaveStore.decode).
 *
 * Ein Spielstand, den so lange niemand geöffnet oder gespeichert hat, wird gelöscht
 * (MS_SAVE_IDLE_DAYS). Letzte Nutzung ist die Änderungszeit von head.json.
 *
 * Fehler: bad_request, bad_code, unknown, conflict, too_large, rate_limited, quota,
 * bad_payload, server_error.
 *
 * Deployen: server/spielstand/README.md.
 */

/** Dieselbe Konfiguration wie melden.php; gebraucht wird nur MS_SECRET_HEX. */
const MS_CONFIG = __DIR__ . '/../../ms-secret.php';

/** Gepackt. Ein Spielstand nur mit Fachbegriffen hat gepackt wenige KB. */
const MS_SAVE_MAX_BODY = 1048576;

/** Entpackt. */
const MS_SAVE_MAX_JSON = 8388608;

const MS_SAVE_DEPTH = 8;

/** Wie SaveCoordinator.PROFILE_SUFFIXES. */
const MS_SAVE_SUFFIXES = ['', '_sessions', '_wallet', '_level', '_skills', '_inventory',
    '_bosses', '_badges', '_achievements', '_test_lists', '_writing', '_cloze'];

/** Wie SaveCode.ALPHABET in der App: ohne 0, O, o, 1, I, l. Groß und klein zählt. */
const MS_SAVE_ALPHABET = '23456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz';
const MS_SAVE_CODE_LENGTH = 10;

/** Codes der ersten Form gelten weiter, neue gibt es davon nicht. Wie SaveCode.OLD_ALPHABET. */
const MS_SAVE_OLD_ALPHABET = '23456789ABCDEFGHJKMNPQRSTUVWXYZ';
const MS_SAVE_OLD_CODE_LENGTH = 12;

/** Ältere Fassungen je Code, die liegen bleiben. */
const MS_SAVE_KEEP = 20;

/** Je IP und Tag: neue Codes. */
const MS_SAVE_CREATE_PER_IP_DAY = 30;

/**
 * Je IP und Tag: Anfragen mit einem Code, den es nicht gibt. Bremst das Raten; großzügig,
 * weil eine ganze Firma hinter einer IP sitzen und sich vertippen kann.
 */
const MS_SAVE_MISS_PER_IP_DAY = 300;

/** Je Code und Tag: Speichervorgänge. */
const MS_SAVE_PER_CODE_DAY = 1000;

/** Je IP und Tag, alle Anfragen. Eine Firma sitzt oft hinter einer IP. */
const MS_SAVE_PER_IP_DAY = 20000;

/** Mehr Codes nimmt die Ablage nicht an. */
const MS_SAVE_MAX_CODES = 2000;

/** Ungenutzte Tage bis zum Löschen, zwei Jahre. Die Frist nennt auch die Datenschutzerklärung. */
const MS_SAVE_IDLE_DAYS = 730;


function ms_send(array $body, int $status = 200): void
{
    http_response_code($status);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    echo json_encode($body, JSON_UNESCAPED_UNICODE), "\n";
    exit;
}

function ms_fail(string $code, int $status = 400, array $extra = []): void
{
    ms_send(array_merge(['ok' => false, 'error' => $code], $extra), $status);
}

function ms_is_https(): bool
{
    if (($_SERVER['HTTPS'] ?? '') !== '' && strtolower((string) $_SERVER['HTTPS']) !== 'off') {
        return true;
    }
    return strtolower($_SERVER['HTTP_X_FORWARDED_PROTO'] ?? '') === 'https';
}

/** Wie in statistik.php: Tageszähler als Dateigröße; gibt die Zahl davor zurück. */
function ms_count(string $rate_dir, string $key, string $day): int
{
    $path = "$rate_dir/$day-$key";
    if (!is_file($path)) {
        foreach (glob("$rate_dir/*") ?: [] as $old) {
            if (strpos(basename($old), "$day-") !== 0) {
                @unlink($old);
            }
        }
    }
    clearstatcache(true, $path);
    $before = is_file($path) ? (int) filesize($path) : 0;
    file_put_contents($path, '.', FILE_APPEND | LOCK_EX);
    return $before;
}

/** Wie oft `$key` heute schon gezählt wurde, ohne mitzuzählen. */
function ms_counted(string $rate_dir, string $key, string $day): int
{
    $path = "$rate_dir/$day-$key";
    clearstatcache(true, $path);
    return is_file($path) ? (int) filesize($path) : 0;
}

function ms_write_atomic(string $path, string $bytes): bool
{
    $tmp = $path . '.tmp' . bin2hex(random_bytes(4));
    if (file_put_contents($tmp, $bytes) === false) {
        return false;
    }
    @chmod($tmp, 0600);
    if (!rename($tmp, $path)) {
        @unlink($tmp);
        return false;
    }
    return true;
}

/** Ohne Trenner, alte Codes großgeschrieben; null, wenn es kein Code sein kann. */
function ms_normalize_code($value): ?string
{
    if (!is_string($value)) {
        return null;
    }
    $code = preg_replace('/[\s\-]+/', '', $value) ?? '';
    if (strlen($code) === MS_SAVE_OLD_CODE_LENGTH) {
        $code = strtoupper($code);
        return strspn($code, MS_SAVE_OLD_ALPHABET) === MS_SAVE_OLD_CODE_LENGTH ? $code : null;
    }
    if (strlen($code) !== MS_SAVE_CODE_LENGTH || strspn($code, MS_SAVE_ALPHABET) !== MS_SAVE_CODE_LENGTH
        || $code === strtolower($code)) {
        return null;
    }
    return $code;
}

/** Enthält immer einen Großbuchstaben (siehe SaveCode.normalize). */
function ms_new_code(): string
{
    $last = strlen(MS_SAVE_ALPHABET) - 1;
    do {
        $out = '';
        for ($i = 0; $i < MS_SAVE_CODE_LENGTH; $i++) {
            $out .= MS_SAVE_ALPHABET[random_int(0, $last)];
        }
    } while ($out === strtolower($out));
    return $out;
}

/** Stand eines Codes: ['generation' => int] oder null, wenn der Code unbekannt ist. */
function ms_head(string $dir): ?array
{
    $raw = @file_get_contents("$dir/head.json");
    if ($raw === false) {
        return null;
    }
    $head = json_decode($raw, true);
    return is_array($head) && is_int($head['generation'] ?? null) ? $head : null;
}

/** Fassungen über MS_SAVE_KEEP hinaus, die ältesten zuerst. */
function ms_prune(string $dir, int $keep): void
{
    $files = glob("$dir/v*.json.gz") ?: [];
    usort($files, fn($a, $b) => (int) substr(basename($a), 1) <=> (int) substr(basename($b), 1));
    foreach (array_slice($files, 0, max(0, count($files) - $keep)) as $old) {
        @unlink($old);
    }
}

/**
 * Löscht Spielstände, deren head.json älter als `$before` (unix) ist. Ein gerade benutzter
 * bleibt; head.json geht als letzte Datei, damit ein abgebrochener Lauf morgen weitermacht.
 */
function ms_purge(string $saves_dir, int $before): void
{
    foreach (glob("$saves_dir/*", GLOB_ONLYDIR) ?: [] as $dir) {
        if (preg_match('/^[0-9a-f]{32}$/', basename($dir)) !== 1) {
            continue;
        }
        $used = @filemtime("$dir/head.json");
        if ($used === false || $used >= $before) {
            continue;
        }
        $lock = @fopen("$dir/lock", 'c');
        if ($lock === false) {
            continue;
        }
        if (flock($lock, LOCK_EX | LOCK_NB)) {
            clearstatcache();
            $used = @filemtime("$dir/head.json");
            if ($used !== false && $used < $before) {
                foreach (array_merge(glob("$dir/v*.json.gz*") ?: [], glob("$dir/head.json.tmp*") ?: [],
                        ["$dir/lock", "$dir/head.json"]) as $file) {
                    @unlink($file);
                }
                @rmdir($dir);
            }
            flock($lock, LOCK_UN);
        }
        fclose($lock);
    }
}


// --- 1. Rahmen -----------------------------------------------------------------------

if (!is_file(MS_CONFIG)) {
    error_log('spielstand.php: Konfiguration fehlt: ' . MS_CONFIG);
    ms_fail('server_error', 500);
}
require MS_CONFIG;

if (!defined('MS_SECRET_HEX')) {
    error_log('spielstand.php: Konfiguration unvollstaendig');
    ms_fail('server_error', 500);
}
$require_https = !defined('MS_REQUIRE_HTTPS') || MS_REQUIRE_HTTPS;
$saves_dir = rtrim(defined('MS_SAVES_DIR') ? MS_SAVES_DIR : dirname(MS_CONFIG) . '/ms-saves', '/');
$max_codes = defined('MS_SAVES_CODES') ? MS_SAVES_CODES : MS_SAVE_MAX_CODES;
$create_per_ip = defined('MS_SAVES_RATE_CREATE') ? MS_SAVES_RATE_CREATE : MS_SAVE_CREATE_PER_IP_DAY;
$miss_per_ip = defined('MS_SAVES_RATE_MISS') ? MS_SAVES_RATE_MISS : MS_SAVE_MISS_PER_IP_DAY;
$per_code_day = defined('MS_SAVES_RATE_CODE') ? MS_SAVES_RATE_CODE : MS_SAVE_PER_CODE_DAY;
$per_ip_day = defined('MS_SAVES_RATE_IP') ? MS_SAVES_RATE_IP : MS_SAVE_PER_IP_DAY;
$idle_days = defined('MS_SAVES_IDLE_DAYS') ? MS_SAVES_IDLE_DAYS : MS_SAVE_IDLE_DAYS;

if ($require_https && !ms_is_https()) {
    ms_fail('bad_request', 400);
}
if (($_SERVER['REQUEST_METHOD'] ?? '') !== 'POST') {
    header('Allow: POST');
    ms_fail('bad_request', 405);
}
if ((int) ($_SERVER['CONTENT_LENGTH'] ?? 0) > MS_SAVE_MAX_BODY) {
    ms_fail('too_large', 413);
}
$raw = file_get_contents('php://input');
if ($raw === false || strlen($raw) > MS_SAVE_MAX_BODY) {
    ms_fail('too_large', 413);
}
if (strncmp($raw, "\x1f\x8b", 2) === 0) {
    $unpacked = @gzdecode($raw, MS_SAVE_MAX_JSON + 1);
    if ($unpacked === false) {
        ms_fail('too_large', 413);
    }
    $raw = $unpacked;
}
if (strlen($raw) > MS_SAVE_MAX_JSON) {
    ms_fail('too_large', 413);
}
$data = json_decode($raw, true, MS_SAVE_DEPTH);
if (!is_array($data)) {
    ms_fail('bad_payload');
}
$action = (string) ($data['action'] ?? '');
if (!in_array($action, ['create', 'load', 'save'], true)) {
    ms_fail('bad_request');
}

$rate_dir = "$saves_dir/_rate";
if (!is_dir($rate_dir) && !@mkdir($rate_dir, 0700, true)) {
    error_log('spielstand.php: Ablage nicht anlegbar: ' . $rate_dir);
    ms_fail('server_error', 500);
}
$day = gmdate('Y-m-d');
$ip_key = substr(hash_hmac('sha256', (string) ($_SERVER['REMOTE_ADDR'] ?? ''), MS_SECRET_HEX), 0, 16);
if (ms_count($rate_dir, "ip-$ip_key", $day) >= $per_ip_day) {
    ms_fail('rate_limited', 429);
}
if (ms_count($rate_dir, 'purge', $day) === 0) {
    ms_purge($saves_dir, time() - $idle_days * 86400);
}

// --- 2. Neuer Code -------------------------------------------------------------------

if ($action === 'create') {
    if (ms_count($rate_dir, "create-$ip_key", $day) >= $create_per_ip) {
        ms_fail('rate_limited', 429);
    }
    $known = count(glob("$saves_dir/*", GLOB_ONLYDIR) ?: []) - 1;   // ohne _rate
    if ($known >= $max_codes) {
        ms_fail('quota', 507);
    }
    // Eine Kollision ist bei 56^10 Codes praktisch ausgeschlossen; mkdir entscheidet.
    for ($try = 0; $try < 5; $try++) {
        $code = ms_new_code();
        $dir = "$saves_dir/" . substr(hash_hmac('sha256', $code, MS_SECRET_HEX), 0, 32);
        if (@mkdir($dir, 0700)) {
            if (!ms_write_atomic("$dir/head.json", json_encode(['generation' => 0, 'created' => gmdate('c')]))) {
                ms_fail('server_error', 500);
            }
            ms_send(['ok' => true, 'code' => $code, 'generation' => 0]);
        }
    }
    error_log('spielstand.php: kein Code anlegbar in ' . $saves_dir);
    ms_fail('server_error', 500);
}

// --- 3. Vorhandener Code -------------------------------------------------------------

if (ms_counted($rate_dir, "miss-$ip_key", $day) >= $miss_per_ip) {
    ms_fail('rate_limited', 429);
}
$code = ms_normalize_code($data['code'] ?? null);
if ($code === null) {
    ms_fail('bad_code');
}
$dir = "$saves_dir/" . substr(hash_hmac('sha256', $code, MS_SECRET_HEX), 0, 32);
if (ms_head($dir) === null) {
    ms_count($rate_dir, "miss-$ip_key", $day);
    ms_fail('unknown', 404);
}

$lock = fopen("$dir/lock", 'c');
if ($lock === false || !flock($lock, $action === 'save' ? LOCK_EX : LOCK_SH)) {
    ms_fail('server_error', 500);
}
$head = ms_head($dir);
if ($head === null) {   // zwischen Prüfung und Sperre gelöscht
    ms_fail('unknown', 404);
}
$generation = (int) $head['generation'];

if ($action === 'load') {
    $files = [];
    if ($generation > 0) {
        $stored = @gzdecode((string) @file_get_contents("$dir/v$generation.json.gz"));
        $files = $stored === false ? null : json_decode($stored, true);
        if (!is_array($files)) {
            error_log('spielstand.php: Fassung unlesbar: ' . "$dir/v$generation");
            ms_fail('server_error', 500);
        }
    }
    @touch("$dir/head.json");
    // Ein leeres Objekt bleibt in JSON ein Objekt.
    ms_send(['ok' => true, 'generation' => $generation, 'files' => (object) $files]);
}

// --- 4. Speichern --------------------------------------------------------------------

if (ms_count($rate_dir, "code-" . basename($dir), $day) >= $per_code_day) {
    ms_fail('rate_limited', 429);
}
$files = $data['files'] ?? null;
if (!is_array($files) || $files === []) {
    ms_fail('bad_payload');
}
foreach ($files as $suffix => $text) {
    if (!in_array((string) $suffix, MS_SAVE_SUFFIXES, true) || !is_string($text) || $text === '') {
        ms_fail('bad_payload');
    }
}
$base = $data['base'] ?? null;
if (!is_int($base) || $base < 0) {
    ms_fail('bad_payload');
}
if ($base !== $generation && ($data['force'] ?? false) !== true) {
    ms_fail('conflict', 409, ['generation' => $generation]);
}

$next = $generation + 1;
if (!ms_write_atomic("$dir/v$next.json.gz", gzencode(json_encode($files, JSON_UNESCAPED_UNICODE), 6))
    || !ms_write_atomic("$dir/head.json", json_encode(['generation' => $next, 'saved' => gmdate('c')]))) {
    error_log('spielstand.php: Fassung nicht schreibbar: ' . "$dir/v$next");
    ms_fail('server_error', 500);
}
ms_prune($dir, MS_SAVE_KEEP);
flock($lock, LOCK_UN);
fclose($lock);

ms_send(['ok' => true, 'generation' => $next]);
