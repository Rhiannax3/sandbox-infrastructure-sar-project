"""Unit tests for Project A Django SAR portal services (SSM cache, SQLite mock store, contracts)."""

from __future__ import annotations

import importlib
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent.parent
PORTAL_DIR = REPO_ROOT / "app" / "django-sar-portal"
CONTRACTS_DIR = REPO_ROOT / "project-deployments" / "project-a" / "lambda" / "contracts"


def _ensure_stub_django_and_requests() -> types.SimpleNamespace:
    """Provide minimal django.conf.settings and requests stubs when running without venv deps."""
    if str(PORTAL_DIR) not in sys.path:
        sys.path.insert(0, str(PORTAL_DIR))

    if "requests" not in sys.modules:
        req_mod = types.ModuleType("requests")

        class RequestException(Exception):
            pass

        req_mod.RequestException = RequestException
        req_mod.request = mock.Mock()
        sys.modules["requests"] = req_mod

    try:
        from django.conf import settings as django_settings

        if not django_settings.configured:
            django_settings.configure(
                DATABASES={"default": {"ENGINE": "django.db.backends.sqlite3", "NAME": ":memory:"}},
                SAR_API_MODE="mock",
                SAR_API_AUTH_ENABLED=False,
                SAR_API_BASE_URL_OVERRIDE="",
                SSM_API_BASE_URL_PARAM="/sar-sandbox/test/api-base-url",
                SSM_CACHE_TTL_SECONDS=30,
                AWS_REGION="eu-west-2",
                CONTRACTS_DIR=CONTRACTS_DIR,
            )
        return django_settings
    except ImportError:
        fake_settings = types.SimpleNamespace(
            DATABASES={"default": {"NAME": str(Path(tempfile.gettempdir()) / "test_db.sqlite3")}},
            SAR_API_MODE="mock",
            SAR_API_AUTH_ENABLED=False,
            SAR_API_BASE_URL_OVERRIDE="",
            SSM_API_BASE_URL_PARAM="/sar-sandbox/test/api-base-url",
            SSM_CACHE_TTL_SECONDS=30,
            AWS_REGION="eu-west-2",
            CONTRACTS_DIR=CONTRACTS_DIR,
        )
        django_mod = types.ModuleType("django")
        conf_mod = types.ModuleType("django.conf")
        conf_mod.settings = fake_settings
        django_mod.conf = conf_mod
        sys.modules["django"] = django_mod
        sys.modules["django.conf"] = conf_mod
        return fake_settings


class DjangoServicesTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.settings = _ensure_stub_django_and_requests()
        cls.ssm = importlib.import_module("sar.services.ssm")
        cls.sar_api = importlib.import_module("sar.services.sar_api")
        cls.contracts = importlib.import_module("sar.services.contracts")

    def setUp(self) -> None:
        self.ssm.clear_cache()
        self.settings.SAR_API_BASE_URL_OVERRIDE = ""
        self.settings.SSM_CACHE_TTL_SECONDS = 30
        self.settings.SAR_API_MODE = "mock"
        self.settings.SAR_API_AUTH_ENABLED = False
        self.settings.CONTRACTS_DIR = CONTRACTS_DIR

    def test_ssm_caches_valid_url_with_ttl_and_skips_placeholder(self) -> None:
        fake_client = mock.Mock()
        fake_boto3 = types.SimpleNamespace(client=mock.Mock(return_value=fake_client))

        with mock.patch.dict(sys.modules, {"boto3": fake_boto3}):
            # Placeholder URL must not be cached
            fake_client.get_parameter.return_value = {
                "Parameter": {"Value": "https://placeholder.invalid"}
            }
            self.assertEqual(self.ssm.get_api_base_url(), "https://placeholder.invalid")
            self.assertEqual(self.ssm.get_api_base_url(), "https://placeholder.invalid")
            self.assertEqual(fake_client.get_parameter.call_count, 2)

            # Live URL is cached until TTL expires
            fake_client.get_parameter.return_value = {
                "Parameter": {"Value": "https://abc.execute-api.eu-west-2.amazonaws.com/prod"}
            }
            with mock.patch.object(self.ssm.time, "monotonic", side_effect=[100.0, 110.0, 131.0]):
                first = self.ssm.get_api_base_url()
                second = self.ssm.get_api_base_url()
                third = self.ssm.get_api_base_url()

            self.assertEqual(first, "https://abc.execute-api.eu-west-2.amazonaws.com/prod")
            self.assertEqual(second, first)
            self.assertEqual(third, first)
            # 2 placeholder calls + 1 initial live fetch + 1 post-TTL refresh = 4
            self.assertEqual(fake_client.get_parameter.call_count, 4)

    def test_mock_store_persists_across_client_instances(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            self.settings.SAR_MOCK_DB_PATH = Path(tmp) / "mock_sar_requests.sqlite3"

            worker_one = self.sar_api.get_client()
            created = worker_one.create_request(
                {
                    "document_type": "user_profile_summary",
                    "priority": "High",
                    "subject": {"subject_id": "SUBJ-1", "email": "a@example.com"},
                    "requestor": {"officer_id": "OFF-001", "email": "o@example.com"},
                    "payload": {},
                }
            )
            req_id = created["request_id"]

            # Simulate a different Gunicorn worker reading/updating/deleting the same request
            worker_two = self.sar_api.get_client()
            fetched = worker_two.get_request(req_id)
            self.assertEqual(fetched["priority"], "High")
            self.assertEqual(len(worker_two.list_requests()), 1)

            updated = worker_two.update_request(req_id, {"priority": "Critical"})
            self.assertEqual(updated["priority"], "Critical")
            self.assertEqual(worker_one.get_request(req_id)["priority"], "Critical")

            worker_one.delete_request(req_id)
            with self.assertRaises(self.sar_api.SarApiError) as ctx:
                worker_two.get_request(req_id)
            self.assertEqual(ctx.exception.status_code, 404)

    def test_contracts_load_all_document_types(self) -> None:
        self.contracts.load_schema.cache_clear()
        cards = self.contracts.document_type_cards()
        values = [c["value"] for c in cards]
        self.assertEqual(
            values,
            ["user_profile_summary", "user_activity_report", "user_consent_log"],
        )
        for doc_type in values:
            fields = self.contracts.payload_field_defs(doc_type)
            self.assertTrue(fields, f"Expected payload fields for {doc_type}")


if __name__ == "__main__":
    unittest.main()
