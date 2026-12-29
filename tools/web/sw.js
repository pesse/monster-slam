// Service Worker der Browser-Fassung (ADR 0041): hält genau eine Fassung des Spiels in
// Cache Storage, damit es ohne Netz startet. tools/web/split_pack.py setzt die Fassung ein:
// { version, label, files: [{ file, size, sha256 }, …] }, Pfade relativ zu diesem Skript;
// `label` ist die Fassung für Menschen.
const MANIFEST = /*SW_MANIFEST*/null;

// Mit dem Ordner im Namen: ein zweites Spiel auf demselben Host behält seine Caches.
const PREFIX = `ms:${self.registration.scope}:`;
const CACHE = PREFIX + MANIFEST.version;
// Hier legt die Seite beim ersten Besuch die Pack-Teile ab, die sie schon geladen hat
// (tools/web/shell.html, gleicher Name).
const STAGING = PREFIX + 'staging';
// Unter diesem Namen liegt im Cache die Liste der Fassung, damit eine spätere Fassung
// unveränderte Dateien übernimmt statt sie neu zu laden.
const MANIFEST_ENTRY = 'sw-manifest.json';
const PARALLEL_DOWNLOADS = 3;
// So lange darf eine Verbindung stumm bleiben, bevor der Download als gescheitert gilt (ms).
const STALL_MS = 60000;
const TYPES = {
	html: 'text/html; charset=utf-8',
	js: 'text/javascript',
	wasm: 'application/wasm',
	pck: 'application/octet-stream',
	png: 'image/png',
};

const scopeUrl = (file) => new URL(file, self.registration.scope).href;

function typeOf(file) {
	return TYPES[file.split('.').pop()] || 'application/octet-stream';
}

async function sha256(bytes) {
	const digest = await crypto.subtle.digest('SHA-256', bytes);
	return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, '0')).join('');
}

async function tell(message) {
	for (const client of await self.clients.matchAll({ type: 'window', includeUncontrolled: true })) {
		client.postMessage(Object.assign({ source: 'ms-sw' }, message));
	}
}

// Lädt eine Datei und prüft Größe und Hash: ein Captive-Portal oder Proxy, der etwas anderes
// liefert, lässt die Installation scheitern, die alte Fassung bleibt.
async function download(entry, onBytes) {
	const abort = new AbortController();
	let timer = 0;
	const touch = () => {
		clearTimeout(timer);
		timer = setTimeout(() => abort.abort(), STALL_MS);
	};
	const chunks = [];
	let received = 0;
	try {
		touch();
		// Pack-Teile sind unveränderlich und dürfen aus dem HTTP-Cache kommen, alles andere
		// fragt nach.
		const mode = entry.file.endsWith('.pck') ? 'default' : 'no-cache';
		const response = await fetch(scopeUrl(entry.file), { signal: abort.signal, cache: mode });
		if (!response.ok) {
			throw new Error(`${entry.file}: Status ${response.status}`);
		}
		const reader = response.body.getReader();
		for (;;) {
			const { done, value } = await reader.read();
			if (done) {
				break;
			}
			touch();
			chunks.push(value);
			received += value.length;
			onBytes(received);
		}
	} finally {
		clearTimeout(timer);
	}
	const bytes = new Uint8Array(received);
	let at = 0;
	for (const chunk of chunks) {
		bytes.set(chunk, at);
		at += chunk.length;
	}
	if (!await matches(entry, bytes)) {
		throw new Error(`${entry.file}: Inhalt passt nicht zur Fassung`);
	}
	return bytes;
}

async function matches(entry, body) {
	return body.byteLength === entry.size && await sha256(body) === entry.sha256;
}

// Sucht eine gleiche Datei (Name und Hash) in einer früheren Fassung oder unter dem, was die
// Seite schon geladen hat.
async function reusable(entry) {
	if (await caches.has(STAGING)) {
		const staged = await (await caches.open(STAGING)).match(scopeUrl(entry.file));
		if (staged) {
			const body = await staged.arrayBuffer();
			if (await matches(entry, body)) {
				return body;
			}
		}
	}
	for (const name of await caches.keys()) {
		if (!name.startsWith(PREFIX) || name === CACHE) {
			continue;
		}
		const cache = await caches.open(name);
		const listed = await cache.match(scopeUrl(MANIFEST_ENTRY));
		if (!listed) {
			continue;
		}
		const files = (await listed.json()).files || [];
		if (files.some((f) => f.file === entry.file && f.sha256 === entry.sha256)) {
			const hit = await cache.match(scopeUrl(entry.file));
			if (hit) {
				return hit.arrayBuffer();
			}
		}
	}
	return null;
}

async function fill() {
	const cache = await caches.open(CACHE);
	const total = MANIFEST.files.reduce((sum, entry) => sum + entry.size, 0);
	const loaded = MANIFEST.files.map(() => 0);
	let lastTold = 0;
	const progress = () => {
		const now = Date.now();
		if (now - lastTold > 250) {
			lastTold = now;
			tell({ type: 'progress', label: MANIFEST.label, loaded: loaded.reduce((a, b) => a + b, 0), total });
		}
	};
	let next = 0;
	async function worker() {
		while (next < MANIFEST.files.length) {
			const i = next++;
			const entry = MANIFEST.files[i];
			const url = scopeUrl(entry.file);
			if (!await cache.match(url)) {
				const body = await reusable(entry) || await download(entry, (count) => {
					loaded[i] = count;
					progress();
				});
				await cache.put(url, new Response(body, { headers: { 'Content-Type': typeOf(entry.file) } }));
			}
			loaded[i] = entry.size;
			progress();
		}
	}
	await Promise.all(Array.from({ length: PARALLEL_DOWNLOADS }, worker));
	await cache.put(scopeUrl(MANIFEST_ENTRY), new Response(JSON.stringify(MANIFEST),
		{ headers: { 'Content-Type': 'application/json' } }));
}

async function dropOthers() {
	for (const name of await caches.keys()) {
		if (name.startsWith(PREFIX) && name !== CACHE) {
			await caches.delete(name);
		}
	}
}

async function install() {
	try {
		await fill();
	} catch (err) {
		// Geprüfte Dateien bleiben im neuen Cache, der nächste Versuch setzt dort fort. Reicht
		// der Platz nicht für zwei Fassungen, weicht die alte; ihre Teile kommen dann aus dem
		// HTTP-Cache oder dem Netz.
		if (!err || err.name !== 'QuotaExceededError') {
			throw err;
		}
		await dropOthers();
		await fill();
	}
	// Die neue Fassung übernimmt sofort; eine laufende Seite hat ihre Dateien schon im Speicher.
	await self.skipWaiting();
}

self.addEventListener('install', (event) => {
	event.waitUntil(install().catch(async (err) => {
		await tell({ type: 'failed', message: String((err && err.message) || err) });
		throw err;
	}));
});

self.addEventListener('activate', (event) => {
	event.waitUntil(dropOthers().then(() => self.clients.claim()));
});

// Antwortet nur für Dateien der Fassung; alles andere (Spielstand, Neuigkeiten) geht
// unberührt ans Netz.
self.addEventListener('fetch', (event) => {
	const request = event.request;
	if (request.method !== 'GET') {
		return;
	}
	const url = new URL(request.url);
	const scope = new URL(self.registration.scope);
	if (url.origin !== scope.origin || !url.pathname.startsWith(scope.pathname)) {
		return;
	}
	let file = url.pathname.slice(scope.pathname.length);
	if (file === '') {
		file = 'index.html';
	}
	if (!MANIFEST.files.some((entry) => entry.file === file)) {
		return;
	}
	event.respondWith(caches.open(CACHE)
		.then((cache) => cache.match(scopeUrl(file)))
		.then((hit) => hit || fetch(request)));
});
