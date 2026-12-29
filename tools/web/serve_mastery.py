#!/usr/bin/env python3
"""Zeigt den Web-Build lokal mit fast gemeisterten Fachbegriffen, um die Feiern im Wehrgang
von Hand zu prüfen: jede im ersten Versuch richtige Antwort bringt eine Aufgabe über die
Schwelle.

  tools/web/build_istqb.sh            # falls exports/web/ fehlt oder alt ist
  tools/web/serve_mastery.py          # dann den ausgegebenen Code im Spiel eingeben

Drei Sorten Begriffe (--list nennt sie):
  begriff   die übrigen Aufgaben sitzen, die letzte war es noch nie: „Begriff gemeistert!“
  aufgabe   alle Aufgaben sind offen: „Aufgabe gemeistert!“
  rückfall  wie begriff, die letzte war aber schon einmal gemeistert und fiel zurück:
            auch „Begriff gemeistert!“

Der Server spielt den Spielstand-Endpunkt (ADR 0036) nur im Speicher: jeder unbekannte Code
beginnt mit dem vorbereiteten Stand, echte Spielstände sind nicht beteiligt.
"""
import argparse
import gzip
import json
import secrets
import time
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ENDPOINT = "/spielstand/spielstand.php"
# Wie SaveCode.ALPHABET und LENGTH.
ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz"
CODE_LENGTH = 10
DAY = 86400
# Knapp unter PlayerProgress.MASTERY_CONFIDENCE (0.8).
ALMOST = 0.79
# Sitzt so fest, dass die Aufgabe kaum gefragt wird (WaveGenerator.selection_weight).
MASTERED = 1.0
# Sorte eines Begriffs nach seiner Nummer modulo ihrer Zahl.
KINDS = ("begriff", "rückfall", "aufgabe", "begriff", "rückfall")


def new_code() -> str:
    while True:
        code = "".join(secrets.choice(ALPHABET) for _ in range(CODE_LENGTH))
        if code != code.lower():
            return code


def record(confidence: float, seen: int, mastered_at: int) -> dict:
    return {"confidence": confidence, "attempts": 3, "correct_total": 3, "current_streak": 3,
            "best_streak": 3, "last_correct": True, "last_response_time_ms": 0,
            "last_seen_at": seen, "first_seen_at": seen - 3 * DAY, "mastered_at": mastered_at}


def almost_mastered(terms: list[dict], now: int) -> dict:
    """learnable_id -> Record: je Begriff ist mindestens eine Aufgabe fällig und fast gemeistert."""
    records = {}
    seen = now - 2 * DAY
    for i, term in enumerate(terms):
        directions = ["term_to_def", "def_to_term"]
        if any(s.strip() for s in term.get("scenarios", [])):
            directions.append("scenario_to_term")
        kind = KINDS[i % len(KINDS)]
        for n, direction in enumerate(directions):
            if n < len(directions) - 1:
                entry = record(ALMOST, seen, 0) if kind == "aufgabe" else record(MASTERED, seen, seen)
            else:
                entry = record(ALMOST, seen, now - 9 * DAY if kind == "rückfall" else 0)
            records[f"term:{direction}:{term['id']}"] = entry
    return records


def load_terms() -> list[dict]:
    terms = []
    for path in sorted((ROOT / "data/language/terms").glob("de_istqb_*.json")):
        topics = json.loads(path.read_text(encoding="utf-8"))
        for topic in topics if isinstance(topics, list) else [topics]:
            terms += topic["terms"]
    return terms


class Handler(SimpleHTTPRequestHandler):
    saves: dict = {}

    def do_POST(self) -> None:
        if self.path != ENDPOINT:
            self.send_error(404)
            return
        raw = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        self._answer(self._handle(json.loads(gzip.decompress(raw) if raw[:2] == b"\x1f\x8b" else raw)))

    def _handle(self, body: dict) -> dict:
        action = body.get("action")
        if action == "create":
            code = new_code()
        else:
            code = str(body.get("code", ""))
        if code not in self.saves:
            progress = {"player_id": "", "records": almost_mastered(load_terms(), int(time.time()))}
            self.saves[code] = {"generation": 1, "files": {"": json.dumps(progress)}}
        save = self.saves[code]
        if action == "create":
            return {"ok": True, "code": code, "generation": save["generation"]}
        if action == "load":
            return {"ok": True, **save}
        if body.get("base") != save["generation"] and not body.get("force"):
            return {"ok": False, "error": "conflict", "generation": save["generation"]}
        save["generation"] += 1
        save["files"] = body["files"]
        return {"ok": True, "generation": save["generation"]}

    def _answer(self, answer: dict) -> None:
        data = json.dumps(answer).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def end_headers(self) -> None:
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, *_args) -> None:
        pass


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    # Eigener Port: Browser-Speicher und Service Worker gelten je Port, also getrennt von --serve.
    parser.add_argument("--port", type=int, default=8770)
    parser.add_argument("--list", action="store_true", help="nur zeigen, welcher Begriff welche Sorte ist")
    args = parser.parse_args()
    if args.list:
        for i, term in enumerate(load_terms()):
            print(f"{KINDS[i % len(KINDS)]:9} {term['term']}")
        raise SystemExit
    web = ROOT / "exports/web"
    if not (web / "index.html").is_file():
        raise SystemExit("serve_mastery.py: exports/web/ fehlt, erst tools/web/build_istqb.sh.")
    if not load_terms():
        raise SystemExit("serve_mastery.py: keine Begriffe unter data/language/terms (Submodule).")
    server = ThreadingHTTPServer(("127.0.0.1", args.port), partial(Handler, directory=str(web)))
    code = new_code()
    print(f"http://127.0.0.1:{args.port}   Spielstand-Code: {code[:5]}-{code[5:]}", flush=True)
    print("Noch eine Runde von vorn: Skript neu starten, neuen Code eingeben.", flush=True)
    server.serve_forever()
