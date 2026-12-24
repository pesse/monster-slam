<?php
declare(strict_types=1);
/**
 * Prüfstand für spielstand.php — wie server/statistik/test_endpoint.php: PHP-eigener
 * Webserver vor einem Wegwerf-Docroot mit der Ablage aus README.md.
 *
 *   tools/report/php.sh server/spielstand/test_endpoint.php
 *
 * Was er NICHT prüft: Strato selbst (PHP-Fassung, HTTPS, ob ein Hoster den gzip-Body
 * schon entpackt).
 */

if (php_sapi_name() !== 'cli') {
    http_response_code(404);
    exit;
}

const PORT_FIRST = 8470;
const PORT_LAST = 8500;

$GLOBALS['ms_checks'] = 0;
$GLOBALS['ms_failed'] = 0;


function check(string $label, bool $ok, string $detail = ''): void
{
    $GLOBALS['ms_checks']++;
    if (!$ok) {
        $GLOBALS['ms_failed']++;
    }
    printf("%s  %s%s\n", $ok ? 'ok  ' : 'FEHL', $label,
        $ok || $detail === '' ? '' : "\n      " . $detail);
}

/** Ein POST. `$body`: Array (als JSON) oder fertige Bytes. Rückgabe: [status, decoded|null, raw]. */
function post(string $url, $body, bool $gzip = false, string $method = 'POST'): array
{
    $bytes = is_string($body) ? $body : json_encode($body);
    $headers = ['Content-Type: application/json'];
    if ($gzip) {
        $bytes = gzencode($bytes);
        $headers[] = 'Content-Encoding: gzip';
    }
    $options = ['http' => ['method' => $method, 'ignore_errors' => true, 'timeout' => 10,
        'header' => implode("\r\n", $headers), 'content' => $bytes]];
    $raw = @file_get_contents($url, false, stream_context_create($options));
    $status = 0;
    foreach ($http_response_header ?? [] as $line) {
        if (preg_match('#^HTTP/\S+\s+(\d{3})#', $line, $m)) {
            $status = (int) $m[1];
        }
    }
    $decoded = is_string($raw) ? json_decode($raw, true) : null;
    return [$status, is_array($decoded) ? $decoded : null, (string) $raw];
}

function free_port(): int
{
    for ($port = PORT_FIRST; $port <= PORT_LAST; $port++) {
        $socket = @stream_socket_server("tcp://127.0.0.1:$port", $errno, $errstr);
        if ($socket !== false) {
            fclose($socket);
            return $port;
        }
    }
    fwrite(STDERR, "Kein freier Port zwischen " . PORT_FIRST . " und " . PORT_LAST . ".\n");
    exit(2);
}

function rmtree(string $path): void
{
    if (is_file($path) || is_link($path)) {
        @unlink($path);
        return;
    }
    if (!is_dir($path)) {
        return;
    }
    foreach (array_diff(scandir($path) ?: [], ['.', '..']) as $name) {
        rmtree($path . '/' . $name);
    }
    @rmdir($path);
}

function scenario(string $name, array $config, callable $body): void
{
    echo "\n--- $name\n";
    $root = sys_get_temp_dir() . '/ms-save-endpoint-' . bin2hex(random_bytes(6));
    $docroot = "$root/www";
    mkdir("$docroot/spielstand", 0700, true);
    copy(__DIR__ . '/spielstand.php', "$docroot/spielstand/spielstand.php");

    $secret = bin2hex(random_bytes(32));
    $settings = array_merge(['MS_SECRET_HEX' => $secret, 'MS_REQUIRE_HTTPS' => false], $config);
    $lines = ["<?php"];
    foreach ($settings as $key => $value) {
        $lines[] = sprintf("const %s = %s;", $key, var_export($value, true));
    }
    file_put_contents("$root/ms-secret.php", implode("\n", $lines) . "\n");

    $port = free_port();
    $log = "$root/server.log";
    $process = proc_open(
        [PHP_BINARY, '-S', "127.0.0.1:$port", '-t', $docroot],
        [1 => ['file', $log, 'a'], 2 => ['file', $log, 'a']],
        $pipes
    );
    if (!is_resource($process)) {
        fwrite(STDERR, "Server nicht startbar.\n");
        exit(2);
    }
    for ($i = 0; $i < 100; $i++) {
        $probe = @fsockopen('127.0.0.1', $port, $errno, $errstr, 0.2);
        if ($probe !== false) {
            fclose($probe);
            break;
        }
        usleep(100_000);
    }
    $context = [
        'base' => "http://127.0.0.1:$port",
        'url' => "http://127.0.0.1:$port/spielstand/spielstand.php",
        'saves' => "$root/ms-saves",
        'secret' => $secret,
    ];
    try {
        $body($context);
    } finally {
        proc_terminate($process);
        proc_close($process);
        rmtree($root);
    }
}

function create(array $ctx): string
{
    [, $data] = post($ctx['url'], ['action' => 'create']);
    return (string) ($data['code'] ?? '');
}

function save(array $ctx, string $code, int $base, array $files, array $extra = []): array
{
    return post($ctx['url'], array_merge(
        ['action' => 'save', 'code' => $code, 'base' => $base, 'files' => $files], $extra), true);
}

const FILES = ['' => '{"_save":{"format":1,"sha256":"aa"},"records":{}}', '_level' => '{"total_xp":40}'];


// ---------------------------------------------------------------------------------------

scenario('Anlegen, Speichern, Laden', [], function (array $ctx): void {
    [$status, $data] = post($ctx['url'], ['action' => 'create']);
    $code = (string) ($data['code'] ?? '');
    check('neuer Code', $status === 200 && preg_match('/^(?=.*[A-Z])[2-9A-HJ-NP-Za-km-np-z]{10}$/', $code) === 1,
        "Status $status, Code '$code'");
    check('beginnt bei Stand 0', ($data['generation'] ?? null) === 0);
    check('Ablage nennt den Code nicht',
        !file_exists($ctx['saves'] . "/$code") && count(glob($ctx['saves'] . '/*/head.json') ?: []) === 1);

    [$status, $data, $raw] = post($ctx['url'], ['action' => 'load', 'code' => $code]);
    check('leerer Spielstand', $status === 200 && ($data['generation'] ?? null) === 0
        && strpos($raw, '"files":{}') !== false, $raw);

    [$status, $data] = save($ctx, $code, 0, FILES);
    check('erstes Speichern', $status === 200 && ($data['generation'] ?? null) === 1, "Status $status");

    $pretty = substr($code, 0, 5) . '-' . substr($code, 5, 3) . ' ' . substr($code, 8);
    [$status, $data] = post($ctx['url'], ['action' => 'load', 'code' => $pretty]);
    check('Laden auch mit Trennern', $status === 200, "Status $status");
    check('Dateien kommen unverändert zurück', ($data['files'] ?? null) === FILES);
    check('Stand 1', ($data['generation'] ?? null) === 1);

    [$status, $data] = save($ctx, $code, 1, ['_level' => '{"total_xp":90}']);
    [, $data] = post($ctx['url'], ['action' => 'load', 'code' => $code]);
    check('nächste Fassung ersetzt ganz', ($data['files'] ?? null) === ['_level' => '{"total_xp":90}']
        && ($data['generation'] ?? null) === 2);
});

scenario('Gleichzeitig gespielt', [], function (array $ctx): void {
    $code = create($ctx);
    save($ctx, $code, 0, FILES);
    [$status, $data] = save($ctx, $code, 0, FILES);
    check('veralteter Stand wird abgewiesen',
        $status === 409 && ($data['error'] ?? '') === 'conflict' && ($data['generation'] ?? null) === 1,
        "Status $status");
    [$status, $data] = save($ctx, $code, 0, FILES, ['force' => true]);
    check('mit force überschreibt er', $status === 200 && ($data['generation'] ?? null) === 2);
});

scenario('Codes und Inhalte prüfen', [], function (array $ctx): void {
    [$status, $data] = post($ctx['url'], ['action' => 'load', 'code' => 'K7M2Q9XH4TRW']);
    check('unbekannter Code', $status === 404 && ($data['error'] ?? '') === 'unknown', "Status $status");
    [$status, $data] = post($ctx['url'], ['action' => 'load', 'code' => 'K7M2Q9XH4TR0']);
    check('Zeichen außerhalb des Alphabets', $status === 400 && ($data['error'] ?? '') === 'bad_code');
    foreach (['y82KbQ9xH0', 'y82KbQ9xHl', 'y82kbq9xhm', 'y82KbQ9xH'] as $bad) {
        [$status, $data] = post($ctx['url'], ['action' => 'load', 'code' => $bad]);
        check("kein Code: $bad", $status === 400 && ($data['error'] ?? '') === 'bad_code');
    }
    $old = $ctx['saves'] . '/' . substr(hash_hmac('sha256', 'K7M2Q9XH4TRX', $ctx['secret']), 0, 32);
    mkdir($old, 0700, true);
    file_put_contents("$old/head.json", '{"generation":0}');
    [$status] = post($ctx['url'], ['action' => 'load', 'code' => 'k7m2-q9xh-4trx']);
    check('alter Code mit 12 Zeichen gilt weiter', $status === 200, "Status $status");
    $own = create($ctx);
    [$status] = post($ctx['url'], ['action' => 'load', 'code' => strtolower($own)]);
    check('Groß und klein zählt', $status === 400, "Status $status");
    [$status] = post($ctx['url'], ['action' => 'load', 'code' => '../../etc']);
    check('Pfad statt Code', $status === 400);
    [$status] = post($ctx['url'], ['action' => 'delete', 'code' => 'K7M2Q9XH4TRW']);
    check('unbekannte Aktion', $status === 400);
    [$status] = post($ctx['url'], ['action' => 'create'], false, 'GET');
    check('nur POST', $status === 405);

    $code = create($ctx);
    [$status] = save($ctx, $code, 0, ['_runs' => '{}']);
    check('fremde Endung', $status === 400);
    [$status] = save($ctx, $code, 0, ['_level' => ['total_xp' => 4]]);
    check('Datei muss Text sein', $status === 400);
    [$status] = save($ctx, $code, 0, []);
    check('leere Sendung', $status === 400);
    [$status] = post($ctx['url'], ['action' => 'save', 'code' => $code, 'files' => FILES]);
    check('ohne base', $status === 400);
    [$status] = post($ctx['url'], str_repeat('x', 1048577));
    check('zu großer Body', $status === 413);
    $bomb = gzencode(json_encode(['action' => 'save', 'code' => $code, 'base' => 0,
        'files' => ['' => str_repeat('a', 9 * 1048576)]]), 9);
    [$status] = post($ctx['url'], $bomb);
    check('Zip-Bombe', $status === 413, "Status $status");
});

scenario('Grenzen', ['MS_SAVES_RATE_CREATE' => 2, 'MS_SAVES_RATE_MISS' => 3, 'MS_SAVES_CODES' => 3,
        'MS_SAVES_RATE_CODE' => 2], function (array $ctx): void {
    create($ctx);
    $code = create($ctx);
    [$status] = post($ctx['url'], ['action' => 'create']);
    check('neue Codes je IP und Tag', $status === 429, "Status $status");

    save($ctx, $code, 0, FILES);
    save($ctx, $code, 1, FILES);
    [$status] = save($ctx, $code, 2, FILES);
    check('Speichern je Code und Tag', $status === 429, "Status $status");

    for ($i = 0; $i < 3; $i++) {
        post($ctx['url'], ['action' => 'load', 'code' => 'K7M2Q9XH4TR' . 'ABC'[$i]]);
    }
    [$status] = post($ctx['url'], ['action' => 'load', 'code' => $code]);
    check('nach zu vielen falschen Codes auch der richtige gesperrt', $status === 429, "Status $status");
});

scenario('Ablage', ['MS_SAVES_CODES' => 1], function (array $ctx): void {
    $code = create($ctx);
    for ($i = 0; $i < 23; $i++) {
        save($ctx, $code, $i, FILES);
    }
    $kept = glob($ctx['saves'] . '/*/v*.json.gz') ?: [];
    check('alte Fassungen werden abgeräumt', count($kept) === 20, count($kept) . ' Fassungen');
    [$status, $data] = post($ctx['url'], ['action' => 'create']);
    check('Zahl der Codes begrenzt', $status === 507 && ($data['error'] ?? '') === 'quota', "Status $status");
    [$status] = post($ctx['base'] . '/../ms-saves/', ['action' => 'load']);
    check('Ablage über keine URL', $status === 404 || $status === 405 || $status === 400, "Status $status");
});

scenario('Löschfrist', [], function (array $ctx): void {
    $day = 86400;
    $dir_of = fn(string $code): string =>
        $ctx['saves'] . '/' . substr(hash_hmac('sha256', $code, $ctx['secret']), 0, 32);
    // Als wäre heute noch nicht aufgeräumt worden.
    $new_day = function () use ($ctx): void {
        foreach (glob($ctx['saves'] . '/_rate/*-purge') ?: [] as $marker) {
            unlink($marker);
        }
    };
    $idle = create($ctx);
    $opened = create($ctx);
    $recent = create($ctx);
    foreach ([$idle, $opened, $recent] as $code) {
        save($ctx, $code, 0, FILES);
    }
    touch($dir_of($idle) . '/head.json', time() - 731 * $day);
    touch($dir_of($opened) . '/head.json', time() - 731 * $day);
    touch($dir_of($recent) . '/head.json', time() - 729 * $day);
    mkdir($ctx['saves'] . '/fremd');
    file_put_contents($ctx['saves'] . '/fremd/head.json', '{"generation":0}');
    touch($ctx['saves'] . '/fremd/head.json', time() - 731 * $day);

    [$status] = post($ctx['url'], ['action' => 'load', 'code' => $opened]);
    check('aufgeräumt wird nur einmal am Tag', $status === 200 && is_dir($dir_of($idle)), "Status $status");
    $new_day();
    [$status, $data] = post($ctx['url'], ['action' => 'load', 'code' => $idle]);
    check('zwei Jahre ungenutzt: gelöscht', $status === 404 && ($data['error'] ?? '') === 'unknown'
        && !file_exists($dir_of($idle)), "Status $status");
    check('Öffnen zählt als Nutzung', is_file($dir_of($opened) . '/v1.json.gz'));
    [$status, $data] = post($ctx['url'], ['action' => 'load', 'code' => $recent]);
    check('kurz vor der Frist bleibt er', $status === 200 && ($data['files'] ?? null) === FILES, "Status $status");
    check('fremde Ordner bleiben', is_file($ctx['saves'] . '/fremd/head.json'));

    touch($dir_of($recent) . '/head.json', time() - 731 * $day);
    $lock = fopen($dir_of($recent) . '/lock', 'c');
    flock($lock, LOCK_SH);
    $new_day();
    post($ctx['url'], ['action' => 'load', 'code' => $opened]);
    check('ein gerade benutzter bleibt', is_file($dir_of($recent) . '/v1.json.gz'));
    fclose($lock);
});

printf("\n%d Prüfungen, %d fehlgeschlagen\n", $GLOBALS['ms_checks'], $GLOBALS['ms_failed']);
exit($GLOBALS['ms_failed'] === 0 ? 0 : 1);
