"""Resolve the engineer-built API Gateway base URL from SSM Parameter Store."""

from __future__ import annotations

import logging
import time

from django.conf import settings

logger = logging.getLogger(__name__)

# Maps parameter name -> (value, monotonic expiry timestamp)
_cache: dict[str, tuple[str, float]] = {}


def _is_cacheable_url(value: str) -> bool:
    return bool(value) and not value.startswith("https://placeholder")


def get_api_base_url() -> str:
    """Return the API base URL, preferring env override then SSM with a short TTL."""
    if settings.SAR_API_BASE_URL_OVERRIDE:
        return settings.SAR_API_BASE_URL_OVERRIDE

    param = settings.SSM_API_BASE_URL_PARAM
    now = time.monotonic()
    cached = _cache.get(param)
    if cached is not None:
        value, expires_at = cached
        if now < expires_at:
            return value
        _cache.pop(param, None)

    try:
        import boto3

        client = boto3.client("ssm", region_name=settings.AWS_REGION)
        response = client.get_parameter(Name=param)
        value = (response["Parameter"]["Value"] or "").strip()
        ttl = max(0, int(getattr(settings, "SSM_CACHE_TTL_SECONDS", 30)))
        if ttl > 0 and _is_cacheable_url(value):
            _cache[param] = (value, now + ttl)
        return value
    except Exception as exc:  # noqa: BLE001 — sandbox should degrade gracefully
        logger.warning("Could not read SSM parameter %s: %s", param, exc)
        return ""


def clear_cache() -> None:
    _cache.clear()
