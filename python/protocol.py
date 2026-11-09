"""protocol.py - JSON-lines bridge between Godot and the CSP engine.

Godot starts this script as a subprocess and exchanges ONE JSON OBJECT PER LINE over
stdin/stdout. Every request carries an "id" and a "type"; every response echoes the id.

Request types
-------------
hello                                   -> handshake, model summary
state                                   -> full board snapshot
discover        {evidence_id}           -> delta + snapshot
load_evidence   {evidence_ids: [...]}   -> restore a saved game, returns snapshot
explain         {variable, value}       -> why a candidate has its status
check_theory    {theory: {...}}         -> consistency feedback for a player theory
reset                                   -> forget all evidence
shutdown                                -> exit cleanly

Response
--------
{"id": 7, "ok": true,  "type": "discover", "data": {...}}
{"id": 7, "ok": false, "error": {"code": "unknown_evidence", "message": "..."}}

Run manually:  python python/protocol.py --data data
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, Optional, TextIO

try:  # works both as "python python/protocol.py" and "import python.protocol"
    from csp_engine import CSPEngine, EngineError, ModelError
except ImportError:  # pragma: no cover
    from .csp_engine import CSPEngine, EngineError, ModelError

PROTOCOL_VERSION = 1


def error_response(req_id: Any, code: str, message: str) -> Dict[str, Any]:
    return {"id": req_id, "ok": False, "error": {"code": code, "message": message}}


def ok_response(req_id: Any, rtype: str, data: Dict[str, Any]) -> Dict[str, Any]:
    return {"id": req_id, "ok": True, "type": rtype, "data": data}


def _require(msg: Dict[str, Any], field: str, kind: type) -> Any:
    if field not in msg:
        raise EngineError("bad_request", f"missing field '{field}'")
    if not isinstance(msg[field], kind):
        raise EngineError("bad_request", f"field '{field}' must be {kind.__name__}")
    return msg[field]


def handle_message(engine: CSPEngine, msg: Any) -> Dict[str, Any]:
    """Pure function: one decoded request in, one response dict out. Never raises."""
    req_id = msg.get("id") if isinstance(msg, dict) else None
    try:
        if not isinstance(msg, dict):
            raise EngineError("bad_request", "request must be a JSON object")
        if "id" not in msg:
            raise EngineError("bad_request", "missing field 'id'")
        rtype = _require(msg, "type", str)

        if rtype == "hello":
            return ok_response(req_id, rtype, {
                "protocol": PROTOCOL_VERSION,
                "model_version": engine.model.get("model_version", 1),
                "level": engine.model.get("level", 1),
                "variables": engine.var_order,
                "evidence_links": engine.evidence_links(),
                "snapshot": engine.snapshot(),
            })
        if rtype == "state":
            return ok_response(req_id, rtype, {"snapshot": engine.snapshot()})
        if rtype == "discover":
            delta = engine.register_evidence(_require(msg, "evidence_id", str))
            return ok_response(req_id, rtype, {"delta": delta, "snapshot": engine.snapshot()})
        if rtype == "load_evidence":
            ids = _require(msg, "evidence_ids", list)
            if not all(isinstance(i, str) for i in ids):
                raise EngineError("bad_request", "'evidence_ids' must be a list of strings")
            engine.load_evidence(ids)
            return ok_response(req_id, rtype, {"snapshot": engine.snapshot()})
        if rtype == "explain":
            data = engine.explain(_require(msg, "variable", str), _require(msg, "value", str))
            return ok_response(req_id, rtype, data)
        if rtype == "check_theory":
            return ok_response(req_id, rtype, engine.check_theory(_require(msg, "theory", dict)))
        if rtype == "reset":
            engine.reset()
            return ok_response(req_id, rtype, {"snapshot": engine.snapshot()})
        if rtype == "shutdown":
            return ok_response(req_id, rtype, {"bye": True})
        raise EngineError("unknown_type", f"unknown request type {rtype!r}")
    except EngineError as exc:
        return error_response(req_id, exc.code, exc.message)
    except Exception as exc:  # defensive: a bug must not kill the game session
        return error_response(req_id, "internal_error", f"{type(exc).__name__}: {exc}")


def handle_line(engine: CSPEngine, line: str) -> Optional[Dict[str, Any]]:
    """Decode one line of text. Returns None for blank lines."""
    line = line.strip()
    if not line:
        return None
    try:
        msg = json.loads(line)
    except json.JSONDecodeError as exc:
        return error_response(None, "bad_json", f"could not parse request: {exc}")
    return handle_message(engine, msg)


def serve(engine: CSPEngine, stdin: TextIO, stdout: TextIO) -> None:
    """Blocking request/response loop. Ends on EOF or a 'shutdown' request."""
    for line in stdin:
        resp = handle_line(engine, line)
        if resp is None:
            continue
        stdout.write(json.dumps(resp, ensure_ascii=True) + "\n")
        stdout.flush()
        if resp.get("ok") and resp.get("type") == "shutdown":
            break


def main(argv: Optional[list] = None) -> int:
    parser = argparse.ArgumentParser(description="CSP engine server for The Lost Diamond")
    parser.add_argument("--data", default=str(Path(__file__).resolve().parent.parent / "data"),
                        help="folder containing csp_model.json")
    args = parser.parse_args(argv)
    for stream in (sys.stdin, sys.stdout):  # Windows: force UTF-8 and plain newlines
        try:
            stream.reconfigure(encoding="utf-8", newline="\n") if stream is sys.stdout else stream.reconfigure(encoding="utf-8")
        except Exception:
            pass
    try:
        engine = CSPEngine.from_file(Path(args.data) / "csp_model.json")
    except (OSError, ValueError, ModelError) as exc:
        sys.stderr.write(f"csp engine failed to start: {exc}\n")
        return 2
    serve(engine, sys.stdin, sys.stdout)
    return 0


if __name__ == "__main__":
    sys.exit(main())
