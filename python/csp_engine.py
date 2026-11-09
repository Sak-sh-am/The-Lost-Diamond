"""csp_engine.py - evidence-driven Constraint Satisfaction model for "The Lost Diamond".

Design rules (see README, "How the CSP works"):

* The engine is an *investigation and constraint-management system*, not a solver.
  It never searches for, stores or returns "the" culprit. It only reports what the
  evidence the player has ACTUALLY DISCOVERED allows, forbids or merely hints at.
* VARIABLES hold unknown facts, DOMAINS list their possible values, CONSTRAINTS are
  logical rules that become ACTIVE only once every piece of evidence they depend on
  has been discovered.
* Two kinds of constraint:
    - HARD constraints depend only on confirmed facts. They prune domains using
      generalised arc-consistency propagation (no backtracking search).
    - SOFT effects come from unverified observations, statements or inferences.
      They never eliminate a value; they only mark it "leaning" or "doubtful".
* Statements are claims. A statement can be *contradicted* or *corroborated* by other
  evidence, but a contradiction never eliminates anybody: lying is not guilt.
* Every elimination records the constraint, the evidence and the earlier eliminations
  that caused it, so it can always be explained.

Only the standard library is used.
"""
from __future__ import annotations

import itertools
import json
from pathlib import Path
from typing import Any, Callable, Dict, Iterable, List, Optional, Sequence, Set, Tuple

CLASS_CONFIRMED = "confirmed"
CLASS_UNVERIFIED = "unverified"
CLASS_STATEMENT = "statement"
VALID_CLASSES = (CLASS_CONFIRMED, CLASS_UNVERIFIED, CLASS_STATEMENT)

# Status values a candidate can have on the evidence board.
ST_OPEN = "open"
ST_LEANING = "leaning"
ST_DOUBTFUL = "doubtful"
ST_CONTESTED = "contested"
ST_ELIMINATED = "eliminated"

Key = Tuple[str, str]  # (variable id, value id)


class ModelError(Exception):
    """Raised when the model file is malformed."""


class EngineError(Exception):
    """Raised for invalid requests. Carries a machine-readable code."""

    def __init__(self, code: str, message: str):
        super().__init__(message)
        self.code = code
        self.message = message


# --------------------------------------------------------------------------------------
# Hard constraint compilation
# --------------------------------------------------------------------------------------
def _as_set(value: Any) -> Set[str]:
    if isinstance(value, (list, tuple, set)):
        return {str(v) for v in value}
    return {str(value)}


def _matches(pattern: Dict[str, Set[str]], assignment: Dict[str, str]) -> bool:
    return all(assignment[var] in values for var, values in pattern.items())


class HardConstraint:
    """A declarative rule compiled to a predicate over a small scope of variables."""

    def __init__(self, raw: Dict[str, Any]):
        self.id: str = raw["id"]
        self.requires: List[str] = list(raw["requires"])
        self.reason: str = raw["reason"]
        rule = raw["rule"]
        self.type: str = rule["type"]
        self.rule = rule
        if self.type == "allowed":
            var = rule["var"]
            allowed = _as_set(rule["values"])
            self.scope = [var]
            self._pred: Callable[[Dict[str, str]], bool] = lambda a: a[var] in allowed
        elif self.type == "forbid":
            pattern = {k: _as_set(v) for k, v in rule["pattern"].items()}
            self.scope = list(pattern)
            self._pred = lambda a: not _matches(pattern, a)
        elif self.type == "implies":
            cond = {k: _as_set(v) for k, v in rule["if"].items()}
            (then_var, then_vals), = [(k, _as_set(v)) for k, v in rule["then"].items()]
            self.scope = _unique(list(cond) + [then_var])
            self._pred = lambda a: (not _matches(cond, a)) or a[then_var] in then_vals
        elif self.type == "same":
            cond = {k: _as_set(v) for k, v in rule["if"].items()}
            va, vb = rule["a"], rule["b"]
            self.scope = _unique(list(cond) + [va, vb])
            self._pred = lambda a: (not _matches(cond, a)) or a[va] == a[vb]
        else:
            raise ModelError(f"constraint {self.id}: unknown rule type {self.type!r}")

    def holds(self, assignment: Dict[str, str]) -> bool:
        return self._pred(assignment)

    def is_active(self, discovered: Set[str]) -> bool:
        return all(e in discovered for e in self.requires)


class SoftEffect:
    """Evidence that nudges candidates without ever eliminating them."""

    def __init__(self, raw: Dict[str, Any]):
        self.id: str = raw["id"]
        self.requires: List[str] = list(raw["requires"])
        self.text: str = raw["text"]
        self.leans: List[Key] = [(t["var"], t["value"]) for t in raw.get("leans", [])]
        self.doubts: List[Key] = [(t["var"], t["value"]) for t in raw.get("doubts", [])]
        self.conflict_note: Optional[str] = raw.get("conflict_note")

    def is_active(self, discovered: Set[str]) -> bool:
        return all(e in discovered for e in self.requires)


class Elimination:
    __slots__ = ("key", "constraint_id", "causes", "step")

    def __init__(self, key: Key, constraint_id: str, causes: List[Key], step: int):
        self.key = key
        self.constraint_id = constraint_id
        self.causes = causes
        self.step = step


def _unique(items: Sequence[str]) -> List[str]:
    seen: List[str] = []
    for item in items:
        if item not in seen:
            seen.append(item)
    return seen


# --------------------------------------------------------------------------------------
# The engine
# --------------------------------------------------------------------------------------
class CSPEngine:
    """Holds the model plus the player's discovered evidence and derives the board state."""

    def __init__(self, model: Dict[str, Any]):
        self.model = model
        errors = validate_model(model)
        if errors:
            raise ModelError("invalid CSP model:\n - " + "\n - ".join(errors))

        self.variables: Dict[str, Dict[str, Any]] = model["variables"]
        self.var_order: List[str] = list(self.variables)
        self.domain_ids: Dict[str, List[str]] = {
            v: [d["id"] for d in spec["domain"]] for v, spec in self.variables.items()
        }
        self.labels: Dict[Key, str] = {}
        self.details: Dict[Key, str] = {}
        for v, spec in self.variables.items():
            for d in spec["domain"]:
                self.labels[(v, d["id"])] = d["label"]
                self.details[(v, d["id"])] = d.get("detail", "")

        self.evidence: Dict[str, Dict[str, str]] = model["evidence"]
        self.hard: List[HardConstraint] = []
        self.soft: List[SoftEffect] = []
        for raw in model["constraints"]:
            if raw["kind"] == "hard":
                self.hard.append(HardConstraint(raw))
            else:
                self.soft.append(SoftEffect(raw))
        self.hard_by_id = {c.id: c for c in self.hard}
        self.contradiction_defs: List[Dict[str, Any]] = model.get("contradictions", [])
        self.corroboration_defs: List[Dict[str, Any]] = model.get("corroborations", [])
        self.claim_defs: List[Dict[str, Any]] = model.get("claims", [])

        self.discovered: List[str] = []
        self._discovered_set: Set[str] = set()
        self.eliminations: Dict[Key, Elimination] = {}
        self.domains: Dict[str, List[str]] = {}
        self.warnings: List[str] = []
        self._propagate()

    # ---------------------------------------------------------------- construction
    @classmethod
    def from_file(cls, path: str | Path) -> "CSPEngine":
        with open(path, "r", encoding="utf-8") as fh:
            return cls(json.load(fh))

    def reset(self) -> None:
        """Forget all evidence (new game / restart)."""
        self.discovered = []
        self._discovered_set = set()
        self._propagate()

    # ---------------------------------------------------------------- evidence
    def register_evidence(self, evidence_id: str) -> Dict[str, Any]:
        """Record that the player found a piece of evidence and report what changed.

        Returns a *delta*: only things that became newly visible because of this evidence.
        """
        if evidence_id not in self.evidence:
            raise EngineError("unknown_evidence", f"Unknown evidence id: {evidence_id!r}")
        if evidence_id in self._discovered_set:
            return {
                "evidence_id": evidence_id,
                "already_known": True,
                "new_eliminations": [],
                "new_doubts": [],
                "new_leans": [],
                "new_contradictions": [],
                "new_corroborations": [],
                "new_conflicts": [],
                "waiting": self._waiting_count(evidence_id),
                "changed": False,
            }
        before = self._visible_effects()
        self.discovered.append(evidence_id)
        self._discovered_set.add(evidence_id)
        self._propagate()
        after = self._visible_effects()

        new_elims = [self._elimination_summary(k) for k in after["eliminated"] if k not in before["eliminated"]]
        new_doubts = [self._tag_summary(i) for i in after["doubts"] if i not in before["doubts"]]
        new_leans = [self._tag_summary(i) for i in after["leans"] if i not in before["leans"]]
        new_x = [x for x in self._contradictions() if x["id"] not in before["contradictions"]]
        new_c = [c for c in self._corroborations() if c["id"] not in before["corroborations"]]
        new_conf = [c for c in self._conflicts() if c["id"] not in before["conflicts"]]
        changed = bool(new_elims or new_doubts or new_leans or new_x or new_c or new_conf)
        return {
            "evidence_id": evidence_id,
            "already_known": False,
            "new_eliminations": new_elims,
            "new_doubts": new_doubts,
            "new_leans": new_leans,
            "new_contradictions": new_x,
            "new_corroborations": new_c,
            "new_conflicts": new_conf,
            "waiting": self._waiting_count(evidence_id),
            "changed": changed,
        }

    def load_evidence(self, ids: Iterable[str]) -> None:
        """Restore a saved game: register evidence silently, in order."""
        self.discovered = []
        self._discovered_set = set()
        for eid in ids:
            if eid not in self.evidence:
                raise EngineError("unknown_evidence", f"Unknown evidence id: {eid!r}")
            if eid not in self._discovered_set:
                self.discovered.append(eid)
                self._discovered_set.add(eid)
        self._propagate()

    def _waiting_count(self, evidence_id: str) -> int:
        """How many deductions that use this evidence still wait for other evidence?

        Reveals only a number, never which evidence is missing."""
        n = 0
        for c in list(self.hard) + list(self.soft):
            if evidence_id in c.requires and not c.is_active(self._discovered_set):
                n += 1
        for d in self.contradiction_defs:
            ids = [d["subject"]] + list(d["against"])
            if evidence_id in ids and not all(i in self._discovered_set for i in ids):
                n += 1
        return n

    # ---------------------------------------------------------------- propagation
    def _propagate(self) -> None:
        """Generalised arc consistency over the ACTIVE hard constraints only."""
        domains = {v: list(ids) for v, ids in self.domain_ids.items()}
        removed: Dict[str, List[str]] = {v: [] for v in domains}
        eliminations: Dict[Key, Elimination] = {}
        warnings: List[str] = []
        active = [c for c in self.hard if c.is_active(self._discovered_set)]
        step = 0
        changed = True
        while changed:
            changed = False
            for c in active:
                for var in c.scope:
                    for val in list(domains[var]):
                        if self._has_support(c, var, val, domains):
                            continue
                        if len(domains[var]) == 1:
                            msg = f"{c.id} would empty the domain of {var}; evidence set is contradictory"
                            if msg not in warnings:
                                warnings.append(msg)
                            continue
                        causes = self._find_causes(c, var, val, domains, removed)
                        domains[var].remove(val)
                        removed[var].append(val)
                        step += 1
                        eliminations[(var, val)] = Elimination((var, val), c.id, causes, step)
                        changed = True
        self.domains = domains
        self.eliminations = eliminations
        self.warnings = warnings

    @staticmethod
    def _has_support(c: HardConstraint, var: str, val: str, domains: Dict[str, List[str]]) -> bool:
        others = [v for v in c.scope if v != var]
        for combo in itertools.product(*(domains[o] for o in others)):
            assignment = dict(zip(others, combo))
            assignment[var] = val
            if c.holds(assignment):
                return True
        return False

    def _find_causes(self, c: HardConstraint, var: str, val: str,
                     domains: Dict[str, List[str]], removed: Dict[str, List[str]]) -> List[Key]:
        """Which earlier eliminations would have supported (var=val) had they not happened?"""
        causes: List[Key] = []
        for other in c.scope:
            if other == var:
                continue
            for y in removed[other]:
                trial = {v: list(d) for v, d in domains.items()}
                trial[other] = trial[other] + [y]
                if self._has_support(c, var, val, trial):
                    causes.append((other, y))
        if not causes:  # needs a combination of earlier eliminations
            for other in c.scope:
                if other != var:
                    causes.extend((other, y) for y in removed[other])
        return causes

    # ---------------------------------------------------------------- explanations
    def _label(self, key: Key) -> str:
        return self.labels[key]

    def explain(self, variable: str, value: str) -> Dict[str, Any]:
        """Explain the current status of one candidate, citing only discovered evidence."""
        key = self._check_key(variable, value)
        status = self._status_of(key)
        label = self._label(key)
        result: Dict[str, Any] = {
            "variable": variable,
            "value": value,
            "label": label,
            "status": status,
            "steps": [],
            "evidence": [],
            "leans": [self._tag_summary(i) for i in self._active_tags("leans", key)],
            "doubts": [self._tag_summary(i) for i in self._active_tags("doubts", key)],
            "claims": self._claims_for(key),
        }
        if status == ST_ELIMINATED:
            steps, evidence = self._elimination_steps(key)
            result["steps"] = steps
            result["evidence"] = evidence
            result["headline"] = f"{label} is ruled out."
        elif status == ST_OPEN:
            result["headline"] = f"{label} is still possible. Nothing you have confirmed rules it out."
        elif status == ST_LEANING:
            result["headline"] = f"{label} is still possible, and some unverified evidence leans toward it."
        elif status == ST_DOUBTFUL:
            result["headline"] = f"{label} is still possible, but unverified evidence casts doubt on it."
        else:
            result["headline"] = f"{label} is contested: unverified evidence points both for and against it."
        if status != ST_ELIMINATED:
            ev: List[str] = []
            for tag in result["leans"] + result["doubts"]:
                ev.extend(tag["evidence"])
            for cl in result["claims"]:
                ev.append(cl["statement"])
            result["evidence"] = _unique(ev)
        return result

    def _elimination_steps(self, key: Key, depth: int = 0,
                           seen: Optional[Set[Key]] = None) -> Tuple[List[Dict[str, Any]], List[str]]:
        seen = seen if seen is not None else set()
        seen.add(key)
        elim = self.eliminations[key]
        c = self.hard_by_id[elim.constraint_id]
        steps: List[Dict[str, Any]] = [{
            "kind": "reason" if depth == 0 else "because",
            "text": c.reason if depth == 0 else f"{self._label(key)} is already ruled out: {c.reason}",
            "evidence": list(c.requires),
            "constraint": c.id,
        }]
        evidence: List[str] = list(c.requires)
        if depth < 3:
            for cause in elim.causes:
                if cause in self.eliminations and cause not in seen:
                    sub_steps, sub_ev = self._elimination_steps(cause, depth + 1, seen)
                    steps.extend(sub_steps)
                    evidence.extend(sub_ev)
        return steps, _unique(evidence)

    def _elimination_summary(self, key: Key) -> Dict[str, Any]:
        steps, evidence = self._elimination_steps(key)
        return {
            "variable": key[0],
            "value": key[1],
            "label": self._label(key),
            "reason": steps[0]["text"],
            "steps": steps,
            "evidence": evidence,
            "step": self.eliminations[key].step,
        }

    # ---------------------------------------------------------------- soft effects, tags
    def _active_tags(self, which: str, key: Key) -> List[str]:
        ids = []
        for s in self.soft:
            if s.is_active(self._discovered_set) and key in getattr(s, which):
                ids.append(s.id)
        return ids

    def _tag_summary(self, ident: Any) -> Dict[str, Any]:
        """ident is either a soft-effect id or a (soft id, key) tuple."""
        if isinstance(ident, tuple):
            sid, key = ident
        else:
            sid, key = ident, None
        s = next(x for x in self.soft if x.id == sid)
        out = {"id": s.id, "text": s.text, "evidence": list(s.requires)}
        if key is not None:
            out["variable"], out["value"] = key
            out["label"] = self._label(key)
        return out

    def _claims_for(self, key: Key) -> List[Dict[str, Any]]:
        out = []
        for c in self.claim_defs:
            if c["statement"] in self._discovered_set:
                for t in c["targets"]:
                    if (t["var"], t["value"]) == key:
                        out.append({"statement": c["statement"], "stance": c["stance"], "text": c["text"]})
        return out

    def _status_of(self, key: Key) -> str:
        if key in self.eliminations:
            return ST_ELIMINATED
        leans = bool(self._active_tags("leans", key))
        doubts = bool(self._active_tags("doubts", key))
        if leans and doubts:
            return ST_CONTESTED
        if doubts:
            return ST_DOUBTFUL
        if leans:
            return ST_LEANING
        return ST_OPEN

    def _visible_effects(self) -> Dict[str, Any]:
        """A comparable fingerprint of everything currently visible to the player."""
        doubts, leans = [], []
        for s in self.soft:
            if not s.is_active(self._discovered_set):
                continue
            for k in s.doubts:
                if k not in self.eliminations:
                    doubts.append((s.id, k))
            for k in s.leans:
                if k not in self.eliminations:
                    leans.append((s.id, k))
        return {
            "eliminated": set(self.eliminations),
            "doubts": doubts,
            "leans": leans,
            "contradictions": {x["id"] for x in self._contradictions()},
            "corroborations": {x["id"] for x in self._corroborations()},
            "conflicts": {x["id"] for x in self._conflicts()},
        }

    # ---------------------------------------------------------------- contradictions
    def _contradictions(self) -> List[Dict[str, Any]]:
        out = []
        for d in self.contradiction_defs:
            ids = [d["subject"]] + list(d["against"])
            if all(i in self._discovered_set for i in ids):
                out.append({
                    "id": d["id"], "type": d["type"], "subject": d["subject"],
                    "against": list(d["against"]), "text": d["text"], "evidence": ids,
                })
        return out

    def _corroborations(self) -> List[Dict[str, Any]]:
        out = []
        for d in self.corroboration_defs:
            ids = [d["statement"]] + list(d["facts"])
            if all(i in self._discovered_set for i in ids):
                out.append({
                    "id": d["id"], "statement": d["statement"], "facts": list(d["facts"]),
                    "partial": bool(d.get("partial", False)), "text": d["text"], "evidence": ids,
                })
        return out

    def _conflicts(self) -> List[Dict[str, Any]]:
        """Unverified evidence that leans toward something confirmed evidence has ruled out."""
        out = []
        for s in self.soft:
            if not s.is_active(self._discovered_set):
                continue
            dead = [k for k in s.leans if k in self.eliminations]
            if not dead:
                continue
            evidence = list(s.requires)
            for k in dead:
                evidence.extend(self._elimination_steps(k)[1])
            labels = ", ".join(self._label(k) for k in dead)
            text = s.conflict_note or (
                f"Unverified evidence leaned toward {labels}, but confirmed evidence rules that out. "
                "Treat the unverified clue as unreliable."
            )
            out.append({
                "id": f"conflict:{s.id}",
                "soft_id": s.id,
                "targets": [{"variable": k[0], "value": k[1], "label": self._label(k)} for k in dead],
                "text": text,
                "evidence": _unique(evidence),
            })
        return out

    def statement_status(self) -> Dict[str, str]:
        """verified / partly_verified / disputed / unverified for every discovered statement."""
        status: Dict[str, str] = {}
        for eid in self.discovered:
            if self.evidence[eid]["class"] == CLASS_STATEMENT:
                status[eid] = "unverified"
        for c in self._corroborations():
            status[c["statement"]] = "partly_verified" if c["partial"] else "verified"
        for x in self._contradictions():
            status[x["subject"]] = "disputed"
            for a in x["against"]:
                if self.evidence[a]["class"] == CLASS_STATEMENT:
                    status[a] = "disputed"
        return status

    # ---------------------------------------------------------------- snapshot
    def candidates(self, variable: str) -> List[str]:
        """Values of a variable not eliminated by discovered, confirmed evidence."""
        if variable not in self.variables:
            raise EngineError("unknown_variable", f"Unknown variable: {variable!r}")
        return list(self.domains[variable])

    def snapshot(self) -> Dict[str, Any]:
        variables: Dict[str, Any] = {}
        for var in self.var_order:
            spec = self.variables[var]
            cands = []
            for d in spec["domain"]:
                key = (var, d["id"])
                status = self._status_of(key)
                entry: Dict[str, Any] = {
                    "value": d["id"],
                    "label": d["label"],
                    "detail": d.get("detail", ""),
                    "status": status,
                    "reason": None,
                    "steps": [],
                    "evidence": [],
                    "leans": [],
                    "doubts": [],
                    "claims": self._claims_for(key),
                }
                if status == ST_ELIMINATED:
                    steps, ev = self._elimination_steps(key)
                    entry["reason"] = steps[0]["text"]
                    entry["steps"] = steps
                    entry["evidence"] = ev
                else:
                    entry["leans"] = [self._tag_summary(i) for i in self._active_tags("leans", key)]
                    entry["doubts"] = [self._tag_summary(i) for i in self._active_tags("doubts", key)]
                    ev = []
                    for t in entry["leans"] + entry["doubts"]:
                        ev.extend(t["evidence"])
                    entry["evidence"] = _unique(ev)
                cands.append(entry)
            variables[var] = {
                "question": spec["question"],
                "short": spec["short"],
                "candidates": cands,
                "remaining": len(self.domains[var]),
                "total": len(spec["domain"]),
            }
        deductions = sorted(self.eliminations.values(), key=lambda e: e.step)
        return {
            "level": self.model.get("level", 1),
            "discovered": list(self.discovered),
            "variables": variables,
            "deductions": [self._elimination_summary(e.key) for e in deductions],
            "contradictions": self._contradictions(),
            "corroborations": self._corroborations(),
            "conflicts": self._conflicts(),
            "statement_status": self.statement_status(),
            "warnings": list(self.warnings),
        }

    # ---------------------------------------------------------------- theory checking
    def check_theory(self, theory: Dict[str, Any]) -> Dict[str, Any]:
        """Validate an explicit player theory against ESTABLISHED evidence.

        Distinguishes:
          contradicted - breaks a confirmed constraint or uses a ruled-out value;
          doubtful     - not contradicted, but unverified evidence casts doubt;
          consistent   - not contradicted; still NOT proven;
          incomplete   - missing required choices.
        It never says "correct" and never reveals what the right answer is.
        """
        required = ["thief", "theft_time", "entry_route"]
        assignment: Dict[str, str] = {}
        for var in self.var_order:
            val = theory.get(var)
            if val in (None, ""):
                continue
            if not isinstance(val, str) or (var, val) not in self.labels:
                raise EngineError("invalid_value", f"{val!r} is not a possible value of {var!r}")
            assignment[var] = val
        selected = theory.get("evidence", []) or []
        if not isinstance(selected, list):
            raise EngineError("bad_request", "'evidence' must be a list of evidence ids")
        for e in selected:
            if e not in self.evidence:
                raise EngineError("unknown_evidence", f"Unknown evidence id: {e!r}")

        missing = [v for v in required if v not in assignment]
        if missing:
            names = ", ".join(self.variables[v]["short"].lower() for v in missing)
            return {
                "status": "incomplete",
                "headline": f"Your theory is incomplete. Choose: {names}.",
                "problems": [], "doubts": [], "supports": [],
                "evidence_review": [], "open_alternatives": {},
                "can_finish": False,
            }

        problems: List[Dict[str, Any]] = []
        seen_reasons: Set[str] = set()
        # (a) values already ruled out by propagation
        for var, val in assignment.items():
            key = (var, val)
            if key in self.eliminations:
                steps, ev = self._elimination_steps(key)
                problems.append({
                    "kind": "ruled_out", "variable": var, "value": val,
                    "text": f"{self._label(key)} ({self.variables[var]['short'].lower()}) is ruled out. {steps[0]['text']}",
                    "evidence": ev,
                })
                seen_reasons.add(steps[0]["text"])
        # (b) direct violations of active hard constraints over the chosen combination
        for c in self.hard:
            if not c.is_active(self._discovered_set):
                continue
            if all(v in assignment for v in c.scope) and not c.holds(assignment):
                if c.reason in seen_reasons:
                    continue
                problems.append({
                    "kind": "constraint", "constraint": c.id,
                    "text": f"This combination breaks a confirmed rule. {c.reason}",
                    "evidence": list(c.requires),
                })
                seen_reasons.add(c.reason)

        doubts, supports = [], []
        for s in self.soft:
            if not s.is_active(self._discovered_set):
                continue
            for k in s.doubts:
                if assignment.get(k[0]) == k[1]:
                    doubts.append({"text": f"Doubt on {self._label(k)}: {s.text}", "evidence": list(s.requires)})
            for k in s.leans:
                if assignment.get(k[0]) == k[1]:
                    supports.append({"text": f"Leans toward {self._label(k)}: {s.text}", "evidence": list(s.requires)})

        if problems:
            status = "contradicted"
            headline = "Your theory contradicts confirmed evidence. Re-check the highlighted clues."
        elif doubts:
            status = "doubtful"
            headline = "Your theory isn't contradicted, but unverified evidence casts doubt on part of it."
        else:
            status = "consistent"
            headline = "Your theory is consistent with everything you have found so far, but it is not proven."

        alternatives: Dict[str, List[str]] = {}
        for var in self.var_order:
            others = [self.labels[(var, v)] for v in self.domains[var] if v != assignment.get(var)]
            if others:
                alternatives[var] = others

        return {
            "status": status,
            "headline": headline,
            "problems": problems,
            "doubts": doubts,
            "supports": supports,
            "evidence_review": self._review_evidence(selected, assignment),
            "open_alternatives": alternatives,
            "can_finish": status in ("consistent", "doubtful"),
        }

    def _review_evidence(self, selected: Sequence[str], assignment: Dict[str, str]) -> List[Dict[str, str]]:
        review = []
        for eid in _unique(list(selected)):
            title = self.evidence[eid]["title"]
            if eid not in self._discovered_set:
                review.append({"id": eid, "title": title, "relevance": "not_discovered",
                               "text": "You haven't discovered this yet."})
                continue
            relevance, text = "not_relevant", "Doesn't bear on the choices in your theory."
            for s in self.soft:
                if eid not in s.requires or not s.is_active(self._discovered_set):
                    continue  # an effect still waiting on other evidence must not influence feedback
                if any(assignment.get(k[0]) == k[1] for k in s.leans):
                    relevance, text = "supports", "Unverified evidence that leans toward part of your theory."
                    break
                if any(assignment.get(k[0]) == k[1] for k in s.doubts):
                    relevance, text = "doubts", "Casts doubt on part of your theory."
                    break
                if any(k[0] in assignment and assignment[k[0]] != k[1] for k in s.leans):
                    relevance, text = "points_elsewhere", "Leans toward a different option for one of your choices."
            if relevance == "not_relevant":
                touched = set()
                for c in self.hard:
                    if eid in c.requires:
                        touched.update(c.scope)
                if touched & set(assignment):
                    relevance, text = "bears_on", "Constrains your theory; it is consistent with this evidence."
            if relevance == "not_relevant":
                for cl in self.claim_defs:
                    if cl["statement"] == eid and any(assignment.get(t["var"]) == t["value"] for t in cl["targets"]):
                        relevance, text = "claim", "A claim about someone in your theory. It is a statement, not proof."
            review.append({"id": eid, "title": title, "relevance": relevance, "text": text})
        return review

    # ---------------------------------------------------------------- helpers
    def _check_key(self, variable: str, value: str) -> Key:
        if variable not in self.variables:
            raise EngineError("unknown_variable", f"Unknown variable: {variable!r}")
        if (variable, value) not in self.labels:
            raise EngineError("invalid_value", f"{value!r} is not a possible value of {variable!r}")
        return (variable, value)

    def evidence_links(self) -> Dict[str, List[str]]:
        """Which variables each piece of evidence can influence (for UI and data checks)."""
        links: Dict[str, Set[str]] = {e: set() for e in self.evidence}
        for c in self.hard:
            for e in c.requires:
                links[e].update(c.scope)
        for s in self.soft:
            for e in s.requires:
                links[e].update(k[0] for k in s.leans + s.doubts)
        for cl in self.claim_defs:
            links[cl["statement"]].update(t["var"] for t in cl["targets"])
        return {e: [v for v in self.var_order if v in vs] for e, vs in links.items()}


# --------------------------------------------------------------------------------------
# Model validation
# --------------------------------------------------------------------------------------
def validate_model(model: Dict[str, Any]) -> List[str]:
    """Return a list of problems (empty list = valid). Enforces the evidence-strength rules."""
    errors: List[str] = []
    variables = model.get("variables")
    evidence = model.get("evidence")
    if not isinstance(variables, dict) or not variables:
        return ["'variables' is missing or empty"]
    if not isinstance(evidence, dict) or not evidence:
        return ["'evidence' is missing or empty"]

    domains: Dict[str, Set[str]] = {}
    for v, spec in variables.items():
        ids = [d.get("id") for d in spec.get("domain", [])]
        if not ids:
            errors.append(f"variable {v}: empty domain")
        if len(ids) != len(set(ids)):
            errors.append(f"variable {v}: duplicate domain ids")
        domains[v] = set(ids)
    for eid, spec in evidence.items():
        if spec.get("class") not in VALID_CLASSES:
            errors.append(f"evidence {eid}: invalid class {spec.get('class')!r}")
        if not spec.get("title"):
            errors.append(f"evidence {eid}: missing title")

    def check_key(owner: str, var: Any, val: Any) -> None:
        if var not in domains:
            errors.append(f"{owner}: unknown variable {var!r}")
        elif val not in domains[var]:
            errors.append(f"{owner}: {val!r} is not in the domain of {var}")

    def check_pattern(owner: str, pattern: Dict[str, Any]) -> None:
        for var, vals in pattern.items():
            for val in (vals if isinstance(vals, list) else [vals]):
                check_key(owner, var, val)

    seen_ids: Set[str] = set()
    for raw in model.get("constraints", []):
        cid = raw.get("id", "<no id>")
        if cid in seen_ids:
            errors.append(f"duplicate constraint id {cid}")
        seen_ids.add(cid)
        reqs = raw.get("requires", [])
        if not reqs:
            errors.append(f"{cid}: must require at least one piece of evidence")
        for e in reqs:
            if e not in evidence:
                errors.append(f"{cid}: unknown evidence {e!r}")
        kind = raw.get("kind")
        if kind == "hard":
            for e in reqs:
                if e in evidence and evidence[e]["class"] != CLASS_CONFIRMED:
                    errors.append(f"{cid}: a HARD constraint may only depend on confirmed facts, but {e} is {evidence[e]['class']}")
            rule = raw.get("rule", {})
            rtype = rule.get("type")
            try:
                if rtype == "allowed":
                    check_pattern(cid, {rule["var"]: rule["values"]})
                elif rtype == "forbid":
                    check_pattern(cid, rule["pattern"])
                elif rtype == "implies":
                    check_pattern(cid, rule["if"])
                    check_pattern(cid, rule["then"])
                    if len(rule["then"]) != 1:
                        errors.append(f"{cid}: 'then' must name exactly one variable")
                elif rtype == "same":
                    check_pattern(cid, rule["if"])
                    for side in ("a", "b"):
                        if rule[side] not in domains:
                            errors.append(f"{cid}: unknown variable {rule[side]!r}")
                    if rule["a"] in domains and rule["b"] in domains and domains[rule["a"]] != domains[rule["b"]]:
                        errors.append(f"{cid}: 'same' needs two variables with identical domains")
                else:
                    errors.append(f"{cid}: unknown rule type {rtype!r}")
            except KeyError as exc:
                errors.append(f"{cid}: rule is missing field {exc}")
            if not raw.get("reason"):
                errors.append(f"{cid}: hard constraint needs a 'reason'")
        elif kind == "soft":
            targets = raw.get("leans", []) + raw.get("doubts", [])
            if not targets:
                errors.append(f"{cid}: soft effect needs at least one lean or doubt")
            for t in targets:
                check_key(cid, t.get("var"), t.get("value"))
            if not raw.get("text"):
                errors.append(f"{cid}: soft effect needs 'text'")
        else:
            errors.append(f"{cid}: kind must be 'hard' or 'soft'")

    for d in model.get("contradictions", []):
        did = d.get("id", "<no id>")
        if d.get("subject") not in evidence:
            errors.append(f"{did}: unknown subject")
        elif evidence[d["subject"]]["class"] != CLASS_STATEMENT:
            errors.append(f"{did}: subject must be a statement")
        if not d.get("against"):
            errors.append(f"{did}: needs at least one 'against' evidence id")
        for a in d.get("against", []):
            if a not in evidence:
                errors.append(f"{did}: unknown evidence {a!r}")
    for d in model.get("corroborations", []):
        did = d.get("id", "<no id>")
        if d.get("statement") not in evidence:
            errors.append(f"{did}: unknown statement")
        for a in d.get("facts", []):
            if a not in evidence:
                errors.append(f"{did}: unknown evidence {a!r}")
    for cl in model.get("claims", []):
        if cl.get("statement") not in evidence:
            errors.append(f"claim: unknown statement {cl.get('statement')!r}")
        if cl.get("stance") not in ("clears", "points_to", "neutral"):
            errors.append(f"claim {cl.get('statement')}: invalid stance")
        for t in cl.get("targets", []):
            check_key(f"claim {cl.get('statement')}", t.get("var"), t.get("value"))
    return errors
