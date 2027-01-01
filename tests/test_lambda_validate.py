"""Unit tests for Project A Lambda JSON Schema validation."""

from __future__ import annotations

import base64
import json
import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
LAMBDA_DIR = REPO_ROOT / "project-deployments" / "project-a" / "lambda"

try:
    import jsonschema  # noqa: F401

    HAS_JSONSCHEMA = True
except ImportError:
    HAS_JSONSCHEMA = False


def _valid_envelope(document_type: str, payload: dict) -> dict:
    return {
        "request_id": "11111111-2222-4333-8444-555555555555",
        "document_type": document_type,
        "subject": {
            "subject_id": "SUBJ-12345",
            "email": "subject@example.com",
            "display_name": "Jane Doe",
        },
        "requestor": {
            "officer_id": "OFF-001",
            "email": "officer.standard@sar-sandbox.local",
            "role": "Standard Officer",
        },
        "priority": "Medium",
        "status": "Submitted",
        "created_at": "2025-01-15T10:30:00+00:00",
        "updated_at": "2025-01-15T10:30:00+00:00",
        "completed_at": None,
        "payload": payload,
    }


@unittest.skipUnless(HAS_JSONSCHEMA, "jsonschema not installed in this Python environment")
class LambdaValidateTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        if str(LAMBDA_DIR) not in sys.path:
            sys.path.insert(0, str(LAMBDA_DIR))
        import validate  # type: ignore[import-not-found]

        cls.validate = validate

    def test_parse_body_plain_and_base64(self) -> None:
        body = {"hello": "world"}
        self.assertEqual(self.validate.parse_body({"body": json.dumps(body)}), body)

        encoded = base64.b64encode(json.dumps(body).encode("utf-8")).decode("ascii")
        self.assertEqual(
            self.validate.parse_body({"body": encoded, "isBase64Encoded": True}),
            body,
        )

    def test_parse_body_rejects_invalid_json_and_non_object(self) -> None:
        with self.assertRaises(self.validate.ContractError):
            self.validate.parse_body({"body": "{not-json"})
        with self.assertRaises(self.validate.ContractError):
            self.validate.parse_body({"body": "[1, 2, 3]"})

    def test_validate_request_accepts_all_three_document_types(self) -> None:
        samples = [
            (
                "user_profile_summary",
                {
                    "include_contact_details": True,
                    "include_employment_history": False,
                    "include_preferences": True,
                    "reference_date": "2025-01-15",
                    "fields_of_interest": ["Identity", "Contact"],
                },
            ),
            (
                "user_activity_report",
                {
                    "date_from": "2025-01-01",
                    "date_to": "2025-01-15",
                    "activity_categories": ["Login", "Data Export"],
                    "include_ip_addresses": False,
                    "aggregation": "Daily",
                },
            ),
            (
                "user_consent_log",
                {
                    "consent_types": ["Marketing Email", "Analytics"],
                    "include_withdrawals": True,
                    "include_policy_versions": True,
                },
            ),
        ]
        for doc_type, payload in samples:
            with self.subTest(document_type=doc_type):
                self.validate.validate_request(_valid_envelope(doc_type, payload))

    def test_validate_request_rejects_unknown_document_type(self) -> None:
        record = _valid_envelope("unknown_type", {})
        with self.assertRaises(self.validate.ContractError) as ctx:
            self.validate.validate_request(record)
        resp = ctx.exception.to_response()
        self.assertEqual(resp["statusCode"], 400)
        parsed = json.loads(resp["body"])
        self.assertEqual(parsed["errors"][0]["path"], "document_type")

    def test_validate_request_rejects_missing_required_envelope_field(self) -> None:
        record = _valid_envelope(
            "user_profile_summary",
            {
                "include_contact_details": True,
                "include_employment_history": False,
                "include_preferences": True,
            },
        )
        del record["subject"]
        with self.assertRaises(self.validate.ContractError) as ctx:
            self.validate.validate_request(record)
        self.assertTrue(ctx.exception.errors)


if __name__ == "__main__":
    unittest.main()
