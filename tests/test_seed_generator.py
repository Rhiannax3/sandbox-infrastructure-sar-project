"""Unit tests for the Project B deterministic seed-data generator."""

from __future__ import annotations

import csv
import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
GENERATOR_PATH = REPO_ROOT / "seed-data" / "generator" / "generate.py"


def _load_generator():
    spec = importlib.util.spec_from_file_location("seed_generator", GENERATOR_PATH)
    module = importlib.util.module_from_spec(spec)
    assert spec.loader is not None
    spec.loader.exec_module(module)
    return module


class SeedGeneratorTests(unittest.TestCase):
    def test_generate_is_deterministic_and_injects_documented_anomalies(self) -> None:
        gen = _load_generator()
        with tempfile.TemporaryDirectory() as tmp_a, tempfile.TemporaryDirectory() as tmp_b:
            out_a = Path(tmp_a)
            out_b = Path(tmp_b)
            gen.generate(out_a, seed=42)
            gen.generate(out_b, seed=42)

            manifest = json.loads((out_a / "manifest.json").read_text(encoding="utf-8"))
            self.assertEqual(
                manifest["record_counts"],
                {"requests": 120, "events": 102, "logs": 200, "officers": 4},
            )

            # All generated data files (excluding generated_at timestamp in manifest) match byte-for-byte
            for rel in manifest["files"]:
                self.assertEqual(
                    (out_a / rel).read_bytes(),
                    (out_b / rel).read_bytes(),
                    f"Non-deterministic output for {rel}",
                )

            requests_rows = json.loads(
                (out_a / "sar_requests" / "requests_2024.json").read_text(encoding="utf-8")
            )
            self.assertEqual(len(requests_rows), 120)

            # Documented anomalies (1-indexed i corresponds to index i - 1)
            self.assertEqual(requests_rows[9]["request_id"], "SAR-2024-0010")
            self.assertEqual(requests_rows[10]["request_id"], "SAR-2024-0010")
            self.assertEqual(requests_rows[11]["request_id"], "SAR-2024-0010 ")
            self.assertIsNone(requests_rows[19]["subject_id"])
            self.assertEqual(requests_rows[20]["priority"], "HIGH")
            self.assertEqual(requests_rows[21]["status"], "In_Progress")
            self.assertRegex(requests_rows[29]["created_at"], r"^\d{4}-\d{2}-\d{2}$")
            self.assertRegex(requests_rows[30]["created_at"], r"^\d{2}/\d{2}/\d{4} \d{2}:\d{2}$")
            self.assertEqual(requests_rows[39]["sla_days"], "thirty")
            self.assertLess(requests_rows[49]["completed_at"], requests_rows[49]["created_at"])
            self.assertEqual(requests_rows[59]["requestor_id"], "OFF-999")

            # Schema drift from i >= 80
            self.assertIn("requestor_id", requests_rows[78])
            self.assertNotIn("requester_id", requests_rows[78])
            self.assertNotIn("requestor_id", requests_rows[79])
            self.assertIn("requester_id", requests_rows[79])

            # Mojibake encoding anomaly at i == 90
            self.assertEqual(requests_rows[89]["subject_name"], "José García")
            self.assertNotEqual(
                requests_rows[89]["subject_name_raw"], requests_rows[89]["subject_name"]
            )
            self.assertEqual(
                requests_rows[89]["subject_name_raw"].encode("latin-1").decode("utf-8"),
                "José García",
            )

            # Truncated JSON file fails standard JSON parsing
            with self.assertRaises(json.JSONDecodeError):
                json.loads(
                    (out_a / "sar_requests" / "requests_2024_tail_truncated.json").read_text(
                        encoding="utf-8"
                    )
                )

            # Status events include duplicate and null actor
            with (out_a / "events" / "status_events.csv").open(encoding="utf-8") as handle:
                event_rows = list(csv.DictReader(handle))
            self.assertEqual(len(event_rows), 102)
            self.assertEqual(event_rows[0], event_rows[100])
            self.assertEqual(event_rows[101]["event_id"], "EVT-NULL-ACTOR")
            self.assertEqual(event_rows[101]["changed_by"], "")

            # Logs include mixed timestamp at index 3
            log_lines = (out_a / "logs" / "api_access.jsonl").read_text(encoding="utf-8").splitlines()
            self.assertEqual(len(log_lines), 200)
            self.assertEqual(json.loads(log_lines[3])["timestamp"], "01-06-2024 12:00:00")


if __name__ == "__main__":
    unittest.main()
