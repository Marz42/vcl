"""Fetch and validate Node telemetry/v1 (0.5.0)."""

from __future__ import annotations

import importlib.util
import json
from pathlib import Path
from typing import Any, Callable, Optional

_sv_path = Path(__file__).resolve().parent / "schema_validate.py"
_sv_spec = importlib.util.spec_from_file_location("observation_schema_validate", _sv_path)
if _sv_spec is None or _sv_spec.loader is None:
    raise RuntimeError(f"cannot load {_sv_path}")
_sv = importlib.util.module_from_spec(_sv_spec)
_sv_spec.loader.exec_module(_sv)
validate_telemetry_v1 = _sv.validate_telemetry_v1

TELEMETRY_SCHEMA = "telemetry/v1"
TELEMETRY_CAPABILITY = "telemetry/v1"
TELEMETRY_MAX_BYTES = 65536
IDENTITY_MAX_BYTES = 4096
REMOTE_CMD = ["vcl", "telemetry", "snapshot", "--json"]
IDENTITY_CMD = ["vcl", "identity", "--json"]


def _failure_result(
    state: str,
    detail: str,
    *,
    facts: Optional[dict[str, Any]] = None,
    source: Optional[dict[str, Any]] = None,
    default_phase: Optional[str] = None,
) -> dict[str, Any]:
    res: dict[str, Any] = {
        "state": state,
        "schema": TELEMETRY_SCHEMA,
        "detail": detail,
        "credential_class": "observe",
    }
    meta = facts or {}
    phase = meta.get("phase") or (source.get("phase") if source else None) or default_phase
    reason = meta.get("code") or (source.get("reason") if source else None)
    hint = meta.get("hint") or (source.get("hint") if source else None)
    cstate = meta.get("credential_state") or (
        source.get("credential_state") if source else None
    )
    if phase:
        res["phase"] = phase
    if reason:
        res["reason"] = reason
    if hint:
        res["hint"] = hint
    if cstate:
        res["credential_state"] = cstate
    return res


def fetch_telemetry(
    node: dict[str, Any],
    *,
    capabilities: dict[str, Any],
    ssh_json: Callable[..., tuple[str, Optional[dict[str, Any]], str]],
) -> dict[str, Any]:
    """Negotiate via capabilities, then fetch telemetry/v1."""
    cap_state = capabilities.get("state")
    if cap_state == "UNSUPPORTED":
        return {
            "state": "UNSUPPORTED",
            "schema": TELEMETRY_SCHEMA,
            "detail": capabilities.get("detail") or "capabilities not available",
            "credential_class": "observe",
            "reason": capabilities.get("reason", "CAPABILITY_UNSUPPORTED"),
            "support": capabilities.get("support"),
        }
    if cap_state in ("AUTH_FAILED", "TIMEOUT") or cap_state != "OK":
        out_state = cap_state if cap_state in ("AUTH_FAILED", "TIMEOUT") else "ERROR"
        default_detail = (
            "observe auth failed"
            if out_state == "AUTH_FAILED"
            else "capability negotiation failed"
        )
        return _failure_result(
            out_state,
            capabilities.get("detail") or default_detail,
            source=capabilities,
            default_phase="capabilities",
        )
    caps = capabilities.get("capabilities")
    if not isinstance(caps, list) or TELEMETRY_CAPABILITY not in caps:
        return {
            "state": "UNSUPPORTED",
            "schema": TELEMETRY_SCHEMA,
            "detail": f"node does not declare {TELEMETRY_CAPABILITY}",
            "credential_class": "observe",
        }
    tel_facts: dict[str, Any] = {}
    state, payload, detail = ssh_json(
        node=node,
        remote_cmd=REMOTE_CMD,
        unsupported_on_missing_command=True,
        max_stdout_bytes=TELEMETRY_MAX_BYTES,
        facts=tel_facts,
    )
    if state == "UNSUPPORTED":
        return {
            "state": "UNSUPPORTED",
            "schema": TELEMETRY_SCHEMA,
            "detail": detail or "telemetry not available on node",
            "credential_class": "observe",
        }
    if state in ("AUTH_FAILED", "TIMEOUT") or state != "OK" or payload is None:
        out_state = state if state in ("AUTH_FAILED", "TIMEOUT") else "ERROR"
        return _failure_result(
            out_state,
            tel_facts.get("summary") or detail or "telemetry fetch failed",
            facts=tel_facts,
            default_phase="telemetry",
        )
    raw = json.dumps(payload, separators=(",", ":"), ensure_ascii=False)
    if len(raw.encode("utf-8")) > TELEMETRY_MAX_BYTES:
        return {
            "state": "ERROR",
            "schema": TELEMETRY_SCHEMA,
            "detail": "telemetry response exceeds size limit",
            "credential_class": "observe",
        }
    errors = validate_telemetry_v1(payload)
    if errors:
        return {
            "state": "ERROR",
            "schema": TELEMETRY_SCHEMA,
            "detail": "; ".join(errors),
            "credential_class": "observe",
        }
    # The telemetry schema proves that the IDs are well formed, but not that
    # this snapshot belongs to the registered node or its current instance.
    # Read identity through the same observe credential and fail closed on a
    # mismatch, including a physical replacement between observations.
    id_facts: dict[str, Any] = {}
    identity_state, identity, identity_detail = ssh_json(
        node=node,
        remote_cmd=IDENTITY_CMD,
        require_exit_0=True,
        max_stdout_bytes=IDENTITY_MAX_BYTES,
        facts=id_facts,
    )
    if identity_state in ("AUTH_FAILED", "TIMEOUT") or identity_state != "OK" or not isinstance(identity, dict):
        out_state = (
            identity_state
            if identity_state in ("AUTH_FAILED", "TIMEOUT")
            else "ERROR"
        )
        default_detail = (
            "observe auth failed" if out_state == "AUTH_FAILED" else "identity fetch failed"
        )
        return _failure_result(
            out_state,
            id_facts.get("summary") or identity_detail or default_detail,
            facts=id_facts,
            default_phase="identity",
        )
    if identity.get("node_id") != node.get("node_id"):
        return {
            "state": "ERROR",
            "schema": TELEMETRY_SCHEMA,
            "detail": "remote identity node_id does not match registry",
            "credential_class": "observe",
        }
    if payload["node_id"] != identity.get("node_id"):
        return {
            "state": "ERROR",
            "schema": TELEMETRY_SCHEMA,
            "detail": "telemetry node_id does not match remote identity",
            "credential_class": "observe",
        }
    if payload["instance_id"] != identity.get("instance_id"):
        return {
            "state": "ERROR",
            "schema": TELEMETRY_SCHEMA,
            "detail": "telemetry instance_id does not match remote identity",
            "credential_class": "observe",
        }
    return {
        "state": "OK",
        "schema": TELEMETRY_SCHEMA,
        "credential_class": "observe",
        "snapshot": payload,
    }
