"""Automated tests for the CSP engine, the JSON protocol and the game data.

Run from the project root (standard library only):

    python -m unittest discover -s tests -v

SPOILER WARNING: this file contains the story's hidden solution (STORY_TRUTH). It is used
ONLY to prove that no combination of discovered clues can ever wrongly eliminate the real
answer. The game and the engine never read it. Don't open it until you've played Level 1.
"""
from __future__ import annotations

import itertools
import json
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "python"))

from csp_engine import (  # noqa: E402
    CSPEngine, EngineError, ModelError, validate_model,
    ST_ELIMINATED, ST_OPEN, ST_LEANING, ST_DOUBTFUL, ST_CONTESTED,
)
import protocol  # noqa: E402

MODEL_PATH = ROOT / "data" / "csp_model.json"
CLUES = json.loads((ROOT / "data" / "clues.json").read_text(encoding="utf-8"))
SUSPECTS = json.loads((ROOT / "data" / "suspects.json").read_text(encoding="utf-8"))

# --- SPOILER: the fixed internal solution the clues were written around --------------
STORY_TRUTH = {
    "thief": "blair",
    "theft_time": "845_900",
    "entry_route": "service_corridor",
    "access_card_user": "blair",
}
CLUE_IDS = [c["id"] for c in CLUES["clues"]]


def load_model() -> dict:
    return json.loads(MODEL_PATH.read_text(encoding="utf-8"))


def fresh() -> CSPEngine:
    return CSPEngine(load_model())


def status(engine: CSPEngine, var: str, val: str) -> str:
    cand = next(c for c in engine.snapshot()["variables"][var]["candidates"] if c["value"] == val)
    return cand["status"]


def remaining(engine: CSPEngine, var: str):
    return engine.candidates(var)


class ModelValidationTests(unittest.TestCase):
    def test_shipped_model_is_valid(self):
        self.assertEqual(validate_model(load_model()), [])

    def test_hard_constraints_only_use_confirmed_facts(self):
        model = load_model()
        for c in model["constraints"]:
            if c["kind"] == "hard":
                for e in c["requires"]:
                    self.assertEqual(model["evidence"][e]["class"], "confirmed", f"{c['id']} depends on {e}")

    def test_validator_rejects_hard_constraint_on_unverified_clue(self):
        model = load_model()
        model["constraints"][0]["requires"] = ["torn_fabric"]
        errors = validate_model(model)
        self.assertTrue(any("HARD constraint" in e for e in errors), errors)
        with self.assertRaises(ModelError):
            CSPEngine(model)

    def test_validator_rejects_unknown_values_and_evidence(self):
        model = load_model()
        model["constraints"][0]["rule"]["values"] = ["nonsense"]
        model["constraints"][1]["requires"] = ["no_such_clue"]
        errors = validate_model(model)
        self.assertGreaterEqual(len(errors), 2)

    def test_statement_cannot_be_hard_evidence(self):
        model = load_model()
        model["constraints"][0]["requires"] = ["st_drew_left"]
        self.assertTrue(validate_model(model))


class DataConsistencyTests(unittest.TestCase):
    def test_every_clue_is_registered_with_matching_class(self):
        model = load_model()
        for clue in CLUES["clues"]:
            self.assertIn(clue["id"], model["evidence"])
            self.assertEqual(clue["class"], model["evidence"][clue["id"]]["class"], clue["id"])

    def test_every_evidence_item_exists_in_game_data(self):
        model = load_model()
        known = set(CLUE_IDS) | set(SUSPECTS["statements"])
        self.assertEqual(set(model["evidence"]), known)

    def test_clue_links_match_what_the_engine_derives(self):
        engine = fresh()
        derived = engine.evidence_links()
        for clue in CLUES["clues"]:
            self.assertEqual(sorted(clue["links"]), sorted(derived[clue["id"]]), clue["id"])

    def test_at_least_six_clues_with_required_fields(self):
        self.assertGreaterEqual(len(CLUES["clues"]), 6)
        for clue in CLUES["clues"]:
            for field in ("id", "name", "description", "class", "links", "meaning", "limits", "room"):
                self.assertTrue(clue.get(field), f"{clue.get('id')} missing {field}")

    def test_dialogue_topics_grant_known_statements_and_require_known_clues(self):
        for s in SUSPECTS["suspects"]:
            for t in s["topics"]:
                for g in t["grants"]:
                    self.assertIn(g, SUSPECTS["statements"])
                    self.assertEqual(SUSPECTS["statements"][g]["suspect"], s["id"])
                for r in t["requires"]:
                    self.assertIn(r, CLUE_IDS)

    def test_every_statement_can_be_obtained_in_dialogue(self):
        granted = {g for s in SUSPECTS["suspects"] for t in s["topics"] for g in t["grants"]}
        self.assertEqual(granted, set(SUSPECTS["statements"]))

    def test_four_suspects_with_at_least_one_ungated_topic(self):
        self.assertEqual({s["id"] for s in SUSPECTS["suspects"]}, {"alex", "blair", "casey", "drew"})
        for s in SUSPECTS["suspects"]:
            self.assertTrue(any(not t["requires"] for t in s["topics"]))

    def test_level_can_be_finished_with_available_content(self):
        rules = load_model()["level_rules"]
        self.assertLessEqual(rules["min_clues"], len(CLUES["clues"]))
        self.assertLessEqual(rules["min_suspects"], len(SUSPECTS["suspects"]))


class InitialStateTests(unittest.TestCase):
    def test_nothing_is_eliminated_at_the_start(self):
        engine = fresh()
        for var in engine.var_order:
            self.assertEqual(len(remaining(engine, var)), len(engine.domain_ids[var]))
        snap = engine.snapshot()
        self.assertEqual(snap["deductions"], [])
        self.assertEqual(snap["contradictions"], [])
        self.assertEqual(snap["discovered"], [])

    def test_all_candidates_open_at_start(self):
        engine = fresh()
        for var, spec in engine.snapshot()["variables"].items():
            for cand in spec["candidates"]:
                self.assertEqual(cand["status"], ST_OPEN)

    def test_required_variables_exist(self):
        self.assertEqual(fresh().var_order, ["thief", "theft_time", "entry_route", "access_card_user"])


class ValidDeductionTests(unittest.TestCase):
    def test_camera_log_rules_out_only_the_early_window(self):
        engine = fresh()
        delta = engine.register_evidence("camera_log")
        self.assertEqual([(e["variable"], e["value"]) for e in delta["new_eliminations"]],
                         [("theft_time", "before_845")])
        self.assertEqual(remaining(engine, "theft_time"), ["845_900", "900_915"])
        self.assertEqual(len(remaining(engine, "thief")), 4)

    def test_elimination_has_reason_and_evidence(self):
        engine = fresh()
        engine.register_evidence("camera_log")
        exp = engine.explain("theft_time", "before_845")
        self.assertEqual(exp["status"], ST_ELIMINATED)
        self.assertIn("8:51", exp["steps"][0]["text"])
        self.assertEqual(exp["evidence"], ["camera_log"])

    def test_window_latch_rules_out_gallery_window(self):
        engine = fresh()
        engine.register_evidence("window_latch")
        self.assertEqual(remaining(engine, "entry_route"), ["main_door", "service_corridor"])

    def test_chain_deduction_main_door_needs_two_clues(self):
        engine = fresh()
        engine.register_evidence("perimeter_log")
        self.assertIn("main_door", remaining(engine, "entry_route"), "one clue alone must not eliminate")
        engine.register_evidence("camera_log")
        self.assertNotIn("main_door", remaining(engine, "entry_route"))
        steps = engine.explain("entry_route", "main_door")["steps"]
        self.assertGreaterEqual(len(steps), 2)
        self.assertEqual(steps[1]["kind"], "because")
        self.assertEqual(set(engine.explain("entry_route", "main_door")["evidence"]), {"perimeter_log", "camera_log"})

    def test_drew_is_cleared_only_by_combining_four_clues(self):
        for subset in itertools.combinations(["camera_log", "perimeter_log", "visitor_log", "window_latch"], 3):
            engine = fresh()
            for e in subset:
                engine.register_evidence(e)
            self.assertIn("drew", remaining(engine, "thief"), f"eliminated too early with {subset}")
        engine = fresh()
        for e in ["camera_log", "perimeter_log", "visitor_log", "window_latch"]:
            engine.register_evidence(e)
        self.assertNotIn("drew", remaining(engine, "thief"))
        self.assertEqual(set(engine.explain("thief", "drew")["evidence"]),
                         {"camera_log", "perimeter_log", "visitor_log", "window_latch"})

    def test_card_user_drew_ruled_out_only_with_all_three_clues(self):
        engine = fresh()
        engine.register_evidence("visitor_log")
        engine.register_evidence("perimeter_log")
        self.assertIn("drew", remaining(engine, "access_card_user"))
        engine.register_evidence("window_latch")
        self.assertNotIn("drew", remaining(engine, "access_card_user"))

    def test_single_swipe_rule_links_thief_and_card_user(self):
        engine = fresh()
        for e in ["window_latch", "perimeter_log", "camera_log", "access_log", "sc2_door"]:
            engine.register_evidence(e)
        self.assertEqual(remaining(engine, "entry_route"), ["service_corridor"])
        engine.register_evidence("visitor_log")
        self.assertEqual(remaining(engine, "thief"), ["alex", "blair", "casey"])
        self.assertEqual(remaining(engine, "access_card_user"), ["alex", "blair", "casey"])

    def test_register_returns_delta_only_for_new_things(self):
        engine = fresh()
        engine.register_evidence("camera_log")
        delta = engine.register_evidence("camera_log")
        self.assertTrue(delta["already_known"])
        self.assertFalse(delta["changed"])
        self.assertEqual(delta["new_eliminations"], [])

    def test_waiting_count_hints_without_naming_missing_clues(self):
        engine = fresh()
        delta = engine.register_evidence("visitor_log")
        self.assertGreaterEqual(delta["waiting"], 1)
        self.assertNotIn("perimeter_log", json.dumps(delta))

    def test_unknown_evidence_is_rejected(self):
        with self.assertRaises(EngineError) as ctx:
            fresh().register_evidence("not_a_clue")
        self.assertEqual(ctx.exception.code, "unknown_evidence")


class HiddenCluesDoNotLeakTests(unittest.TestCase):
    def test_board_depends_only_on_discovered_evidence(self):
        """Two engines that found the same clue must show identical boards, no matter
        what other clues exist in the game."""
        a, b = fresh(), fresh()
        a.register_evidence("window_latch")
        b.register_evidence("window_latch")
        self.assertEqual(a.snapshot(), b.snapshot())
        self.assertEqual(len(remaining(a, "thief")), 4)
        self.assertEqual(remaining(a, "theft_time"), ["before_845", "845_900", "900_915"])

    def test_evidence_order_does_not_change_the_result(self):
        ids = ["camera_log", "perimeter_log", "visitor_log", "window_latch", "access_log", "sc2_door"]
        a, b = fresh(), fresh()
        for e in ids:
            a.register_evidence(e)
        for e in reversed(ids):
            b.register_evidence(e)
        for var in a.var_order:
            self.assertEqual(remaining(a, var), remaining(b, var))

    def test_state_snapshot_never_names_a_solution(self):
        engine = fresh()
        for e in CLUE_IDS + list(SUSPECTS["statements"]):
            engine.register_evidence(e)
        text = json.dumps(engine.snapshot()).lower()
        for forbidden in ("culprit is", "solution", "the thief is", "guilty"):
            self.assertNotIn(forbidden, text)


class SoftEvidenceTests(unittest.TestCase):
    def test_unverified_clue_never_eliminates_anyone(self):
        for clue in ["torn_fabric", "footprints_gallery", "footprints_storage"]:
            engine = fresh()
            engine.register_evidence(clue)
            self.assertEqual(engine.snapshot()["deductions"], [], clue)

    def test_unverified_clue_can_cast_doubt_or_lean(self):
        engine = fresh()
        engine.register_evidence("torn_fabric")
        self.assertEqual(status(engine, "thief", "casey"), ST_DOUBTFUL)
        self.assertEqual(status(engine, "thief", "alex"), ST_LEANING)
        self.assertIn("casey", remaining(engine, "thief"))

    def test_conflicting_unverified_evidence_is_contested(self):
        engine = fresh()
        engine.register_evidence("torn_fabric")        # doubts Casey
        engine.register_evidence("footprints_storage")  # leans Casey
        self.assertEqual(status(engine, "thief", "casey"), ST_CONTESTED)

    def test_statements_alone_never_eliminate(self):
        engine = fresh()
        for sid, spec in load_model()["evidence"].items():
            if spec["class"] == "statement":
                engine.register_evidence(sid)
        self.assertEqual(engine.snapshot()["deductions"], [])
        for var in engine.var_order:
            self.assertEqual(len(remaining(engine, var)), len(engine.domain_ids[var]))

    def test_alex_note_only_doubts_the_early_window(self):
        engine = fresh()
        engine.register_evidence("security_notes")
        self.assertEqual(status(engine, "theft_time", "before_845"), ST_DOUBTFUL)
        self.assertIn("before_845", remaining(engine, "theft_time"))

    def test_doubt_disappears_when_confirmed_evidence_takes_over(self):
        engine = fresh()
        engine.register_evidence("security_notes")
        engine.register_evidence("camera_log")
        self.assertEqual(status(engine, "theft_time", "before_845"), ST_ELIMINATED)

    def test_case_clue_makes_key_holders_likelier_but_rules_out_nobody(self):
        engine = fresh()
        engine.register_evidence("empty_case")
        self.assertEqual(len(remaining(engine, "thief")), 4)
        self.assertEqual(status(engine, "thief", "drew"), ST_DOUBTFUL)

    def test_claims_are_shown_but_do_not_change_status(self):
        engine = fresh()
        engine.register_evidence("st_drew_left")
        snap = engine.snapshot()
        drew = next(c for c in snap["variables"]["thief"]["candidates"] if c["value"] == "drew")
        self.assertEqual(drew["status"], ST_OPEN)
        self.assertEqual(drew["claims"][0]["stance"], "clears")


class ContradictionTests(unittest.TestCase):
    def test_statement_alone_is_not_a_contradiction(self):
        engine = fresh()
        engine.register_evidence("st_alex_post")
        self.assertEqual(engine.snapshot()["contradictions"], [])

    def test_statement_contradicted_by_fact_is_flagged_and_explained(self):
        engine = fresh()
        engine.register_evidence("st_alex_post")
        delta = engine.register_evidence("generator_report")
        ids = [x["id"] for x in delta["new_contradictions"]]
        self.assertEqual(ids, ["X01_alex_generator_time"])
        self.assertIn("9:09", delta["new_contradictions"][0]["text"])
        self.assertEqual(engine.statement_status()["st_alex_post"], "disputed")

    def test_contradiction_needs_all_its_evidence(self):
        engine = fresh()
        engine.register_evidence("st_alex_cameras")
        engine.register_evidence("camera_log")
        self.assertEqual(engine.snapshot()["contradictions"], [])
        engine.register_evidence("generator_report")
        self.assertEqual([x["id"] for x in engine.snapshot()["contradictions"]], ["X02_alex_cameras"])

    def test_a_contradicted_statement_never_eliminates_the_speaker(self):
        engine = fresh()
        for e in ["st_blair_archive", "access_log", "visitor_log", "st_alex_post", "generator_report",
                  "st_casey_generator"]:
            engine.register_evidence(e)
        self.assertGreaterEqual(len(engine.snapshot()["contradictions"]), 4)
        self.assertIn("blair", remaining(engine, "thief"))
        self.assertIn("alex", remaining(engine, "thief"))
        self.assertIn("casey", remaining(engine, "thief"))

    def test_statement_versus_statement_conflict(self):
        engine = fresh()
        engine.register_evidence("st_blair_archive")
        engine.register_evidence("st_drew_blair")
        self.assertEqual([x["type"] for x in engine.snapshot()["contradictions"]], ["statement_vs_statement"])
        self.assertEqual(engine.statement_status()["st_drew_blair"], "disputed")

    def test_corroboration_verifies_a_statement(self):
        engine = fresh()
        engine.register_evidence("st_drew_left")
        self.assertEqual(engine.statement_status()["st_drew_left"], "unverified")
        delta = engine.register_evidence("visitor_log")
        self.assertEqual([c["id"] for c in delta["new_corroborations"]], ["C01_drew_exit"])
        self.assertEqual(engine.statement_status()["st_drew_left"], "verified")

    def test_partial_corroboration_is_not_full_verification(self):
        engine = fresh()
        engine.register_evidence("st_casey_generator")
        engine.register_evidence("generator_report")
        self.assertEqual(engine.statement_status()["st_casey_generator"], "partly_verified")

    def test_unverified_clue_pointing_at_ruled_out_option_is_reported_as_conflict(self):
        engine = fresh()
        engine.register_evidence("footprints_gallery")
        self.assertEqual(engine.snapshot()["conflicts"], [])
        delta = engine.register_evidence("window_latch")
        self.assertEqual([c["id"] for c in delta["new_conflicts"]], ["conflict:S02_gallery_prints"])
        self.assertIn("window", delta["new_conflicts"][0]["text"].lower())
        # the unverified clue did NOT win: the window is still ruled out
        self.assertNotIn("gallery_window", remaining(engine, "entry_route"))


class TheoryCheckTests(unittest.TestCase):
    def setUp(self):
        self.engine = fresh()

    def test_incomplete_theory(self):
        result = self.engine.check_theory({"thief": "alex"})
        self.assertEqual(result["status"], "incomplete")
        self.assertFalse(result["can_finish"])

    def test_not_yet_proven_is_different_from_invalid(self):
        theory = {"thief": "casey", "theft_time": "900_915", "entry_route": "gallery_window"}
        # with no evidence nothing can contradict it
        result = self.engine.check_theory(theory)
        self.assertEqual(result["status"], "consistent")
        self.assertTrue(result["can_finish"])
        self.assertIn("not proven", result["headline"])
        # once the window is shown to be sealed it becomes invalid
        self.engine.register_evidence("window_latch")
        result = self.engine.check_theory(theory)
        self.assertEqual(result["status"], "contradicted")
        self.assertFalse(result["can_finish"])
        self.assertIn("window_latch", result["problems"][0]["evidence"])

    def test_undiscovered_clues_cannot_invalidate_a_theory(self):
        theory = {"thief": "drew", "theft_time": "845_900", "entry_route": "gallery_window"}
        self.assertEqual(self.engine.check_theory(theory)["status"], "consistent")
        self.engine.register_evidence("visitor_log")          # not enough on its own
        self.assertEqual(self.engine.check_theory(theory)["status"], "consistent")

    def test_ruled_out_value_is_explained(self):
        for e in ["camera_log"]:
            self.engine.register_evidence(e)
        result = self.engine.check_theory({"thief": "alex", "theft_time": "before_845", "entry_route": "service_corridor"})
        self.assertEqual(result["status"], "contradicted")
        self.assertIn("8:51", result["problems"][0]["text"])

    def test_combination_that_breaks_a_confirmed_rule(self):
        for e in ["access_log", "sc2_door"]:
            self.engine.register_evidence(e)
        theory = {"thief": "casey", "theft_time": "845_900", "entry_route": "service_corridor",
                  "access_card_user": "alex"}
        result = self.engine.check_theory(theory)
        self.assertEqual(result["status"], "contradicted")
        self.assertTrue(any(p["kind"] == "constraint" for p in result["problems"]))
        theory["access_card_user"] = "casey"
        self.assertEqual(self.engine.check_theory(theory)["status"], "consistent")

    def test_doubtful_theory_is_allowed_but_flagged(self):
        self.engine.register_evidence("torn_fabric")
        result = self.engine.check_theory({"thief": "casey", "theft_time": "845_900", "entry_route": "service_corridor"})
        self.assertEqual(result["status"], "doubtful")
        self.assertTrue(result["can_finish"])
        self.assertTrue(result["doubts"])

    def test_feedback_lists_open_alternatives_and_never_says_correct(self):
        result = self.engine.check_theory({"thief": "alex", "theft_time": "845_900", "entry_route": "service_corridor"})
        self.assertIn("Blair", result["open_alternatives"]["thief"])
        self.assertNotIn("correct", json.dumps(result).lower())
        self.assertNotIn("right answer", json.dumps(result).lower())

    def test_evidence_review(self):
        self.engine.register_evidence("empty_case")
        self.engine.register_evidence("camera_log")
        result = self.engine.check_theory({
            "thief": "alex", "theft_time": "845_900", "entry_route": "service_corridor",
            "evidence": ["empty_case", "camera_log", "visitor_log"],
        })
        rel = {r["id"]: r["relevance"] for r in result["evidence_review"]}
        self.assertEqual(rel["empty_case"], "supports")
        self.assertEqual(rel["camera_log"], "bears_on")
        self.assertEqual(rel["visitor_log"], "not_discovered")

    def test_invalid_theory_values_raise(self):
        with self.assertRaises(EngineError):
            self.engine.check_theory({"thief": "nobody", "theft_time": "845_900", "entry_route": "main_door"})
        with self.assertRaises(EngineError):
            self.engine.check_theory({"thief": "alex", "theft_time": "845_900", "entry_route": "main_door",
                                      "evidence": ["bogus"]})


class MultiplePossibilitiesTests(unittest.TestCase):
    def test_after_every_level_one_clue_several_candidates_remain(self):
        engine = fresh()
        for e in CLUE_IDS:
            engine.register_evidence(e)
        self.assertGreaterEqual(len(remaining(engine, "thief")), 2)
        self.assertGreaterEqual(len(remaining(engine, "theft_time")), 2)
        self.assertEqual(remaining(engine, "thief"), ["alex", "blair", "casey"])

    def test_even_with_every_clue_and_statement_nobody_is_singled_out(self):
        engine = fresh()
        for e in CLUE_IDS + list(SUSPECTS["statements"]):
            engine.register_evidence(e)
        self.assertEqual(len(remaining(engine, "thief")), 3)
        # but the evidence board does show real progress
        self.assertEqual(remaining(engine, "entry_route"), ["service_corridor"])
        self.assertNotIn("before_845", remaining(engine, "theft_time"))

    def test_leaning_is_not_a_conclusion(self):
        engine = fresh()
        for e in CLUE_IDS:
            engine.register_evidence(e)
        self.assertEqual(status(engine, "theft_time", "845_900"), ST_LEANING)
        self.assertIn("900_915", remaining(engine, "theft_time"))


class StoryConsistencyTests(unittest.TestCase):
    """Uses the hidden truth to prove the clue set is fair."""

    def test_truth_satisfies_every_hard_constraint(self):
        engine = fresh()
        for c in engine.hard:
            self.assertTrue(c.holds(STORY_TRUTH), f"{c.id} contradicts the fixed solution")

    def test_soft_effects_never_doubt_the_truth(self):
        engine = fresh()
        truth = {(v, val) for v, val in STORY_TRUTH.items()}
        for s in engine.soft:
            self.assertFalse(truth & set(s.doubts), f"{s.id} doubts a true value")

    def test_no_subset_of_clues_ever_eliminates_the_truth(self):
        engine = fresh()
        for r in range(len(CLUE_IDS) + 1):
            for subset in itertools.combinations(CLUE_IDS, r):
                engine.load_evidence(subset)
                for var, val in STORY_TRUTH.items():
                    self.assertIn(val, engine.candidates(var), f"{subset} eliminated {var}={val}")

    def test_truth_theory_is_never_called_contradicted(self):
        engine = fresh()
        for e in CLUE_IDS + list(SUSPECTS["statements"]):
            engine.register_evidence(e)
        result = engine.check_theory(STORY_TRUTH)
        self.assertIn(result["status"], ("consistent", "doubtful"))

    def test_every_clue_changes_something_or_feeds_a_deduction(self):
        engine = fresh()
        links = engine.evidence_links()
        for cid in CLUE_IDS:
            self.assertTrue(links[cid], f"{cid} is connected to no variable")

    def test_not_every_clue_is_decisive(self):
        """No single clue may leave a variable with one candidate."""
        for cid in CLUE_IDS:
            engine = fresh()
            engine.register_evidence(cid)
            for var in engine.var_order:
                self.assertGreaterEqual(len(engine.candidates(var)), 2, f"{cid} decides {var} alone")

    def test_save_and_restore_gives_same_board(self):
        a = fresh()
        order = ["perimeter_log", "visitor_log", "camera_log", "window_latch", "st_drew_left", "access_log"]
        for e in order:
            a.register_evidence(e)
        b = fresh()
        b.load_evidence(order)
        self.assertEqual(a.snapshot(), b.snapshot())

    def test_reset(self):
        engine = fresh()
        engine.register_evidence("camera_log")
        engine.reset()
        self.assertEqual(engine.discovered, [])
        self.assertEqual(len(remaining(engine, "theft_time")), 3)


class ProtocolTests(unittest.TestCase):
    def setUp(self):
        self.engine = fresh()

    def call(self, **msg):
        return protocol.handle_message(self.engine, msg)

    def test_hello(self):
        r = self.call(id=1, type="hello")
        self.assertTrue(r["ok"])
        self.assertEqual(r["id"], 1)
        self.assertEqual(r["data"]["protocol"], protocol.PROTOCOL_VERSION)
        self.assertEqual(r["data"]["variables"], self.engine.var_order)

    def test_discover_roundtrip_is_json_serialisable(self):
        r = self.call(id="a", type="discover", evidence_id="camera_log")
        self.assertTrue(r["ok"])
        json.dumps(r)
        self.assertEqual(r["data"]["delta"]["new_eliminations"][0]["value"], "before_845")

    def test_bad_requests_return_errors_not_exceptions(self):
        cases = [
            ({"id": 1, "type": "discover"}, "bad_request"),
            ({"id": 2, "type": "discover", "evidence_id": 5}, "bad_request"),
            ({"id": 3, "type": "discover", "evidence_id": "zzz"}, "unknown_evidence"),
            ({"id": 4, "type": "explode"}, "unknown_type"),
            ({"id": 5}, "bad_request"),
            ({"type": "state"}, "bad_request"),
            ({"id": 6, "type": "explain", "variable": "thief", "value": "nobody"}, "invalid_value"),
            ({"id": 7, "type": "explain", "variable": "nope", "value": "x"}, "unknown_variable"),
            ({"id": 8, "type": "check_theory", "theory": "alex"}, "bad_request"),
            ({"id": 9, "type": "load_evidence", "evidence_ids": [1, 2]}, "bad_request"),
        ]
        for msg, code in cases:
            r = protocol.handle_message(self.engine, msg)
            self.assertFalse(r["ok"], msg)
            self.assertEqual(r["error"]["code"], code, msg)

    def test_non_object_and_bad_json(self):
        self.assertEqual(protocol.handle_message(self.engine, [1, 2])["error"]["code"], "bad_request")
        self.assertEqual(protocol.handle_line(self.engine, "{not json")["error"]["code"], "bad_json")
        self.assertIsNone(protocol.handle_line(self.engine, "   "))

    def test_check_theory_and_explain_over_protocol(self):
        self.call(id=1, type="discover", evidence_id="window_latch")
        r = self.call(id=2, type="check_theory",
                      theory={"thief": "casey", "theft_time": "845_900", "entry_route": "gallery_window"})
        self.assertEqual(r["data"]["status"], "contradicted")
        r = self.call(id=3, type="explain", variable="entry_route", value="gallery_window")
        self.assertEqual(r["data"]["status"], "eliminated")

    def test_load_evidence_and_reset(self):
        r = self.call(id=1, type="load_evidence", evidence_ids=["camera_log", "perimeter_log"])
        cands = {c["value"]: c["status"] for c in r["data"]["snapshot"]["variables"]["entry_route"]["candidates"]}
        self.assertEqual(cands["main_door"], "eliminated")
        r = self.call(id=2, type="reset")
        self.assertEqual(r["data"]["snapshot"]["discovered"], [])

    def test_subprocess_end_to_end(self):
        """Start the real server like Godot does and talk to it over stdin/stdout."""
        proc = subprocess.Popen(
            [sys.executable, str(ROOT / "python" / "protocol.py"), "--data", str(ROOT / "data")],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, encoding="utf-8",
        )
        try:
            def ask(obj):
                proc.stdin.write(json.dumps(obj) + "\n")
                proc.stdin.flush()
                return json.loads(proc.stdout.readline())

            self.assertTrue(ask({"id": 1, "type": "hello"})["ok"])
            r = ask({"id": 2, "type": "discover", "evidence_id": "camera_log"})
            self.assertEqual(r["id"], 2)
            self.assertTrue(r["data"]["delta"]["changed"])
            proc.stdin.write("garbage\n")
            proc.stdin.flush()
            self.assertEqual(json.loads(proc.stdout.readline())["error"]["code"], "bad_json")
            self.assertTrue(ask({"id": 3, "type": "shutdown"})["ok"])
            proc.wait(timeout=5)
            self.assertEqual(proc.returncode, 0)
        finally:
            if proc.poll() is None:
                proc.kill()
            for stream in (proc.stdin, proc.stdout, proc.stderr):
                if stream:
                    stream.close()

    def test_server_reports_missing_data_folder(self):
        proc = subprocess.run(
            [sys.executable, str(ROOT / "python" / "protocol.py"), "--data", str(ROOT / "nope")],
            capture_output=True, text=True, timeout=10,
        )
        self.assertEqual(proc.returncode, 2)
        self.assertIn("failed to start", proc.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)
