#!/usr/bin/env python3
"""Controller-side Authoritative Desired State, 6-State Diff, Plan & Operation service.

Implements 0.6.0 F06-02 / AC-6.0-01..06 without piling business logic into
lib/vincula-fleet.py CLI handlers:
- Authoritative Desired State model (desired-state/v1, secret-free)
- Workspace -> Desired State migration with backup and rollback
- 6-state Desired vs Observed diff (MATCH, DRIFT, MISSING, EXTRA, DEGRADED, UNKNOWN)
- Deterministic, secret-free plan-only reconciliation (with NOOP fast path)
- Unified Operation model (operation/v1), explicit approval, Precondition / PLAN_STALE
  enforcement, capability gating, per-node locking, LKG apply dispatch, and
  Operation Journal integration.
"""

from __future__ import annotations

import hashlib
import importlib.util
import ipaddress
import json
import os
import re
import shutil
import sqlite3
import sys
import tempfile
import time
import uuid
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable, Iterator, Optional

DESIRED_SCHEMA = "desired-state/v1"
OPERATION_SCHEMA = "operation/v1"

STATE_MATCH = "MATCH"
STATE_DRIFT = "DRIFT"
STATE_MISSING = "MISSING"
STATE_EXTRA = "EXTRA"
STATE_DEGRADED = "DEGRADED"
STATE_UNKNOWN = "UNKNOWN"
DIFF_STATES = (
    STATE_MATCH,
    STATE_DRIFT,
    STATE_MISSING,
    STATE_EXTRA,
    STATE_DEGRADED,
    STATE_UNKNOWN,
)

DEFAULT_FRESH_TTL_SECONDS = 600.0
CAP_DECLARATIVE_APPLY = "declarative-apply/v1"
CAP_RECONFIGURE = "reconfigure/v1"

MIGRATE_FAIL_ENV = "VCL_DESIRED_MIGRATE_FAIL_AFTER"

UUID_RE = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", re.I
)
TAG_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,31}$")
HOSTNAME_RE = re.compile(
    r"^(?=.{1,253}$)(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+"
    r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$"
)

FORBIDDEN_SECRET_KEYS = frozenset(
    {
        "uuid",
        "credential_uuid",
        "private_key",
        "reality_private_key",
        "clash_api_secret",
        "clash_secret",
        "vless_uri",
        "uri",
        "password",
        "ssh_password",
        "passphrase",
        "secret",
        "identity_file",
    }
)

EXIT_OK = 0
EXIT_ERROR = 1
EXIT_UNSUPPORTED = 2
EXIT_BUSY = 4
EXIT_PLAN_STALE = 20
EXIT_ROLLED_BACK = 21
EXIT_PARTIAL = 22


def _utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _canonical_json(value: Any) -> str:
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False, ensure_ascii=False)


def _sha256_obj(value: Any) -> str:
    return "sha256:" + hashlib.sha256(_canonical_json(value).encode("utf-8")).hexdigest()


def _sha256_text(text: str) -> str:
    return "sha256:" + hashlib.sha256(text.encode("utf-8")).hexdigest()


def _load_sibling(name: str, rel: str) -> Any:
    path = Path(__file__).resolve().parent / rel
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def assert_secret_free(value: Any, *, path: str = "root") -> None:
    """Reject any forbidden secret field name or embedded credential string."""
    if isinstance(value, dict):
        for k, v in value.items():
            kl = str(k).strip().lower()
            if kl in FORBIDDEN_SECRET_KEYS:
                raise ValueError(f"forbidden secret key {k!r} at {path}.{k}")
            assert_secret_free(v, path=f"{path}.{k}")
    elif isinstance(value, list):
        for idx, item in enumerate(value):
            assert_secret_free(item, path=f"{path}[{idx}]")
    elif isinstance(value, str):
        low = value.lower()
        if "vless://" in low or "begin openssh private key" in low or "begin private key" in low:
            raise ValueError(f"forbidden secret material embedded at {path}")


def _validate_port(port: Any) -> Optional[int]:
    if port is None:
        return None
    if isinstance(port, bool) or not isinstance(port, int) or not (1 <= port <= 65535):
        raise ValueError(f"invalid service port: {port!r}")
    return port


def _validate_sni(sni: Any) -> Optional[str]:
    if sni is None:
        return None
    if not isinstance(sni, str):
        raise ValueError("reality_server_name must be a string")
    val = sni.strip()
    if not val or len(val) > 253 or any(c.isspace() or c in "\"'\\/?#@[]" for c in val):
        raise ValueError(f"invalid reality_server_name: {sni!r}")
    if not HOSTNAME_RE.fullmatch(val):
        raise ValueError(f"invalid reality_server_name hostname: {val!r}")
    return val


def _validate_server(server: Any) -> Optional[str]:
    if server is None:
        return None
    if not isinstance(server, str):
        raise ValueError("server must be a string")
    val = server.strip()
    if not val or len(val) > 253 or any(c.isspace() or c in "\"'\\/?#[]" for c in val):
        raise ValueError(f"invalid server: {server!r}")
    try:
        ipaddress.ip_address(val)
        return val
    except ValueError:
        pass
    if HOSTNAME_RE.fullmatch(val) or re.fullmatch(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?", val):
        return val
    raise ValueError(f"invalid server host: {val!r}")


def _validate_tag(tag: Any) -> str:
    if not isinstance(tag, str) or not TAG_RE.fullmatch(tag):
        raise ValueError(f"invalid user tag: {tag!r}")
    return tag


def validate_desired_state(
    data: Any,
    *,
    nodes: Optional[list[dict[str, Any]]] = None,
) -> dict[str, Any]:
    """Validate and normalize desired-state/v1 without allowing secret fields."""
    if not isinstance(data, dict):
        raise ValueError("desired state must be a JSON object")
    assert_secret_free(data, path="desired")
    if data.get("schema") != DESIRED_SCHEMA:
        raise ValueError(f"unsupported desired schema: {data.get('schema')!r}")

    raw_policies = data.get("policies", [])
    if not isinstance(raw_policies, list):
        raise ValueError("desired.policies must be a list")
    policies: list[dict[str, Any]] = []
    policy_names: set[str] = set()
    for p in raw_policies:
        if not isinstance(p, dict) or not isinstance(p.get("name"), str) or not TAG_RE.fullmatch(p["name"]):
            raise ValueError("desired.policies item must have valid name")
        if p["name"] in policy_names:
            raise ValueError(f"duplicate policy name: {p['name']}")
        policy_names.add(p["name"])
        policies.append(dict(p))

    raw_egresses = data.get("egresses", [{"name": "direct", "type": "direct"}])
    if not isinstance(raw_egresses, list):
        raise ValueError("desired.egresses must be a list")
    egresses: list[dict[str, Any]] = []
    egress_names: set[str] = set()
    for eg in raw_egresses:
        if not isinstance(eg, dict) or not isinstance(eg.get("name"), str) or not TAG_RE.fullmatch(eg["name"]):
            raise ValueError("desired.egresses item must have valid name")
        etype = eg.get("type", "direct")
        if etype not in ("direct", "socks5"):
            raise ValueError(f"unsupported egress type: {etype!r}")
        if eg["name"] in egress_names:
            raise ValueError(f"duplicate egress name: {eg['name']}")
        egress_names.add(eg["name"])
        egresses.append({"name": eg["name"], "type": etype})
    if "direct" not in egress_names:
        egresses.insert(0, {"name": "direct", "type": "direct"})
        egress_names.add("direct")

    raw_users = data.get("users", [])
    if not isinstance(raw_users, list):
        raise ValueError("desired.users must be a list")
    users: list[dict[str, Any]] = []
    seen_tags: set[str] = set()
    for raw_u in raw_users:
        if not isinstance(raw_u, dict):
            raise ValueError("desired.users item must be an object")
        tag = _validate_tag(raw_u.get("tag"))
        if tag in seen_tags:
            raise ValueError(f"duplicate desired user tag: {tag}")
        seen_tags.add(tag)
        enabled = raw_u.get("enabled", True)
        if not isinstance(enabled, bool):
            raise ValueError(f"user {tag} enabled must be boolean")
        role = raw_u.get("role") or ("owner" if tag == "owner" else "member")
        if role not in ("owner", "member"):
            raise ValueError(f"invalid role for user {tag}: {role!r}")
        if tag == "owner" and not enabled:
            raise ValueError("owner user must stay enabled in desired state")
        rec: dict[str, Any] = {"tag": tag, "enabled": enabled, "role": role}
        if raw_u.get("display_name"):
            rec["display_name"] = str(raw_u["display_name"])[:64]
        if raw_u.get("department"):
            rec["department"] = str(raw_u["department"])[:64]
        users.append(rec)
    if "owner" not in seen_tags:
        users.insert(0, {"tag": "owner", "enabled": True, "role": "owner"})
        seen_tags.add("owner")
    users.sort(key=lambda u: (0 if u["tag"] == "owner" else 1, u["tag"]))

    known_node_ids = {n["node_id"]: n for n in (nodes or []) if isinstance(n, dict) and n.get("node_id")}
    raw_deps = data.get("deployments", [])
    if not isinstance(raw_deps, list):
        raise ValueError("desired.deployments must be a list")
    deployments: list[dict[str, Any]] = []
    seen_nodes: set[str] = set()
    for raw_d in raw_deps:
        if not isinstance(raw_d, dict):
            raise ValueError("desired.deployments item must be an object")
        nid = raw_d.get("node_id")
        if not isinstance(nid, str) or not UUID_RE.fullmatch(nid):
            raise ValueError(f"invalid deployment node_id: {nid!r}")
        if nid in seen_nodes:
            raise ValueError(f"duplicate deployment node_id: {nid}")
        seen_nodes.add(nid)
        if known_node_ids and nid not in known_node_ids:
            raise ValueError(f"deployment references unknown node_id: {nid}")
        node_name = raw_d.get("node_name") or (known_node_ids[nid].get("name") if nid in known_node_ids else "")
        if not isinstance(node_name, str) or not TAG_RE.fullmatch(node_name):
            raise ValueError(f"invalid deployment node_name: {node_name!r}")
        enabled = raw_d.get("enabled", True)
        if not isinstance(enabled, bool):
            raise ValueError(f"deployment {node_name} enabled must be boolean")

        svc_raw = raw_d.get("service") or {}
        if not isinstance(svc_raw, dict):
            raise ValueError(f"deployment {node_name} service must be an object")
        svc = {
            "port": _validate_port(svc_raw.get("port")),
            "reality_server_name": _validate_sni(svc_raw.get("reality_server_name")),
            "server": _validate_server(svc_raw.get("server")),
        }

        tags_raw = raw_d.get("user_tags", ["owner"])
        if not isinstance(tags_raw, list):
            raise ValueError(f"deployment {node_name} user_tags must be a list")
        user_tags: list[str] = []
        seen_ut: set[str] = set()
        for t in tags_raw:
            tag = _validate_tag(t)
            if tag not in seen_tags:
                raise ValueError(f"deployment {node_name} references undeclared user {tag}")
            if tag not in seen_ut:
                seen_ut.add(tag)
                user_tags.append(tag)
        if "owner" not in seen_ut:
            user_tags.insert(0, "owner")
        user_tags = ["owner"] + sorted(t for t in user_tags if t != "owner")

        manage_extra = bool(raw_d.get("manage_extra_users", False))
        p_refs = list(raw_d.get("policy_refs") or [])
        for pr in p_refs:
            if not isinstance(pr, str) or (policy_names and pr not in policy_names):
                raise ValueError(f"deployment {node_name} references unknown policy_ref {pr!r}")
        eg_ref = str(raw_d.get("egress_ref") or "direct")
        if eg_ref not in egress_names:
            raise ValueError(f"deployment {node_name} references unknown egress_ref {eg_ref!r}")

        deployments.append(
            {
                "node_id": nid,
                "node_name": node_name,
                "enabled": enabled,
                "service": svc,
                "user_tags": user_tags,
                "manage_extra_users": manage_extra,
                "policy_refs": p_refs,
                "egress_ref": eg_ref,
            }
        )
    deployments.sort(key=lambda d: d["node_name"])

    out: dict[str, Any] = {
        "schema": DESIRED_SCHEMA,
        "users": users,
        "deployments": deployments,
        "policies": policies,
        "egresses": egresses,
    }
    if data.get("migrated_at"):
        out["migrated_at"] = str(data["migrated_at"])
    return out


# ---------------------------------------------------------------------------
# Machine-local directories, locks, and stores
# ---------------------------------------------------------------------------


def _workspace_module(host: Any) -> Any:
    return getattr(host, "_WS", None) or _load_sibling("vcl_decl_ws", "workspace.py")


def _local_state_dir(host: Any, *, create: bool = True) -> Path:
    ws = _workspace_module(host)
    if ws.workspace_trust_active():
        manifest = ws.load_workspace_manifest()
        root = ws.fleet_local_state_dir(manifest["fleet_id"])
    else:
        root = ws.legacy_machine_local_dir()
    if create:
        root.mkdir(parents=True, exist_ok=True)
    return root


def _plans_dir(host: Any, *, create: bool = True) -> Path:
    d = _local_state_dir(host, create=create) / "declarative" / "plans"
    if create:
        d.mkdir(parents=True, exist_ok=True)
    return d


def _observed_dir(host: Any, *, create: bool = True) -> Path:
    d = _local_state_dir(host, create=create) / "declarative" / "observed"
    if create:
        d.mkdir(parents=True, exist_ok=True)
    return d


def _migrate_backup_dir(host: Any, *, create: bool = True) -> Path:
    d = _local_state_dir(host, create=create) / "declarative" / "migrate-backup"
    if create:
        d.mkdir(parents=True, exist_ok=True)
    return d


def _locks_dir(host: Any) -> Path:
    d = _local_state_dir(host) / "declarative" / "locks"
    d.mkdir(parents=True, exist_ok=True)
    return d


def _flock_exclusive(fd: int, timeout: float = 1.0) -> bool:
    deadline = time.monotonic() + max(0.0, timeout)
    while True:
        try:
            if sys.platform == "win32":
                import msvcrt

                msvcrt.locking(fd, msvcrt.LK_NBLCK, 1)
            else:
                import fcntl

                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            return True
        except OSError:
            if timeout <= 0 or time.monotonic() >= deadline:
                return False
            time.sleep(0.05)


@contextmanager
def _per_node_lock(host: Any, node_id: str, *, timeout: float = 0.2) -> Iterator[None]:
    lock_path = _locks_dir(host) / f"node-{node_id}.lock"
    fh = lock_path.open("a+b")
    locked = False
    try:
        locked = _flock_exclusive(fh.fileno(), timeout=timeout)
        if not locked:
            raise TimeoutError(f"NODE_LOCK_BUSY: apply already in progress for node {node_id}")
        yield
    finally:
        if locked:
            try:
                if sys.platform == "win32":
                    import msvcrt

                    msvcrt.locking(fh.fileno(), msvcrt.LK_UNLCK, 1)
                else:
                    import fcntl

                    fcntl.flock(fh.fileno(), fcntl.LOCK_UN)
            except OSError:
                pass
        fh.close()


def _atomic_write_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent))
    tmp = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(data, fh, indent=2, ensure_ascii=False, sort_keys=True)
            fh.write("\n")
        os.replace(tmp, path)
    except BaseException:
        try:
            tmp.unlink()
        except OSError:
            pass
        raise


def _workspace_meta(host: Any) -> tuple[bool, int, str]:
    ws = _workspace_module(host)
    if not ws.workspace_trust_active():
        reg_path = ws.fleet_registry_path()
        digest = _sha256_text(reg_path.read_text(encoding="utf-8")) if reg_path.is_file() else _sha256_text("{}")
        return False, 0, digest
    manifest = ws.load_workspace_manifest()
    return True, int(manifest["revision"]), str(manifest["state_digest"])


def _require_desired_state(registry: dict[str, Any]) -> dict[str, Any]:
    desired = registry.get("desired")
    if not isinstance(desired, dict):
        raise ValueError("DESIRED_STATE_MISSING: run 'vcl-fleet desired migrate' first")
    return validate_desired_state(desired, nodes=registry.get("nodes") or [])


def _find_node(registry: dict[str, Any], name_or_id: str) -> dict[str, Any]:
    for n in registry.get("nodes") or []:
        if n.get("name") == name_or_id or n.get("node_id") == name_or_id:
            return n
    raise ValueError(f"unknown node: {name_or_id}")


# ---------------------------------------------------------------------------
# Observation readers (strictly read-only cache)
# ---------------------------------------------------------------------------


def record_observed_node_config(
    host: Any,
    node_id: str,
    payload: dict[str, Any],
) -> None:
    """Persist sanitized secret-free observed config parameters locally."""
    assert_secret_free(payload, path="observed")
    doc = {
        "schema": "observed-config/v1",
        "node_id": node_id,
        "instance_id": payload.get("instance_id"),
        "observed_at": payload.get("observed_at") or _utc_now(),
        "port": payload.get("port"),
        "reality_server_name": payload.get("reality_server_name"),
        "server_fingerprint": payload.get("server_fingerprint"),
        "config_nonsecret_sha256": payload.get("config_nonsecret_sha256"),
        "generation": payload.get("generation"),
        "capabilities": list(payload.get("capabilities") or []),
        "users": sorted(
            [
                {"tag": str(u["tag"]), "enabled": bool(u.get("enabled", True))}
                for u in (payload.get("users") or [])
                if isinstance(u, dict) and isinstance(u.get("tag"), str)
            ],
            key=lambda u: u["tag"],
        ),
    }
    _atomic_write_json(_observed_dir(host) / f"{node_id}.json", doc)


def _read_fleet_db_snapshots(host: Any) -> tuple[dict[str, dict[str, Any]], dict[str, list[dict[str, Any]]]]:
    ws = _workspace_module(host)
    db_path = ws.fleet_db_path()
    if not db_path.is_file():
        return {}, {}
    node_snaps: dict[str, dict[str, Any]] = {}
    user_snaps: dict[str, list[dict[str, Any]]] = {}
    conn = None
    try:
        conn = sqlite3.connect(str(db_path), timeout=2.0)
        conn.row_factory = sqlite3.Row
        if conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='node_snapshot'").fetchone():
            for r in conn.execute("SELECT * FROM node_snapshot").fetchall():
                node_snaps[str(r["node_id"])] = dict(r)
        if conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='user_snapshot'").fetchone():
            for r in conn.execute("SELECT * FROM user_snapshot ORDER BY tag").fetchall():
                user_snaps.setdefault(str(r["node_id"]), []).append(dict(r))
    except sqlite3.Error:
        return {}, {}
    finally:
        if conn is not None:
            conn.close()
    return node_snaps, user_snaps


def _read_monitor_latest(host: Any, nodes: list[dict[str, Any]], now_ts: float) -> dict[str, dict[str, Any]]:
    try:
        monitor = _load_sibling("vcl_decl_monitor", "observation/monitor.py")
        store_path = monitor.cache_path(host) if hasattr(monitor, "cache_path") else None
        if store_path is None or not Path(store_path).is_file():
            return {}
        active = [n for n in nodes if n.get("enabled", True)]
        if not active:
            return {}
        health = monitor.Store(Path(store_path)).read(active, now_ts)
        return {n["node_id"]: n for n in (health.get("nodes") or []) if isinstance(n, dict) and n.get("node_id")}
    except Exception:
        return {}


def refresh_observed_nodes(
    host: Any,
    *,
    node_name: Optional[str] = None,
    ssh_call: Optional[Callable[..., tuple[int, Optional[dict[str, Any]], str]]] = None,
) -> dict[str, Any]:
    """Explicit opt-in SSH refresh of node transaction status into local observed cache."""
    caller = ssh_call or _default_ssh_json
    registry = host.load_registry()
    nodes = [
        n
        for n in (registry.get("nodes") or [])
        if n.get("status") != "retired" and (node_name is None or n.get("name") == node_name)
    ]
    if node_name and not nodes:
        raise ValueError(f"unknown node: {node_name}")
    refreshed: list[dict[str, Any]] = []
    for n in nodes:
        nid = n["node_id"]
        pf = _remote_preflight(host, n, ssh_call=caller)
        if pf.get("ok"):
            sdoc = pf["status_doc"]
            record_observed_node_config(
                host,
                nid,
                {
                    "instance_id": sdoc.get("instance_id"),
                    "port": sdoc.get("port"),
                    "reality_server_name": sdoc.get("reality_server_name"),
                    "server_fingerprint": sdoc.get("server_fingerprint"),
                    "config_nonsecret_sha256": sdoc.get("config_nonsecret_sha256"),
                    "generation": sdoc.get("current_generation"),
                    "capabilities": pf["capabilities"],
                    "users": sdoc.get("users") or [],
                },
            )
            refreshed.append({"node_id": nid, "node_name": n["name"], "ok": True})
        else:
            refreshed.append({"node_id": nid, "node_name": n["name"], "ok": False, "code": pf.get("code"), "detail": pf.get("detail")})
    return {"schema": "observed-refresh/v1", "nodes": refreshed}


def readonly_ui_summary(host: Any) -> dict[str, Any]:
    """Strictly read-only cache summary for /api/declarative (zero SSH, zero writes)."""
    registry = host.load_registry()
    has_desired = isinstance(registry.get("desired"), dict)
    plans = list_plans(host, limit=20)
    plan_rows = [
        {
            "plan_id": p.get("plan_id"),
            "type": p.get("type"),
            "target": p.get("target"),
            "action": p.get("action"),
            "noop": p.get("noop"),
            "approved": bool((p.get("approval") or {}).get("approved")),
            "status": (p.get("result") or {}).get("status"),
            "workspace_revision": p.get("workspace_revision"),
        }
        for p in plans
    ]
    if not has_desired:
        return {
            "schema": "declarative-summary/v1",
            "desired_active": False,
            "diff": None,
            "plans": plan_rows,
        }
    try:
        diff = compute_desired_diff(host)
    except Exception as exc:
        return {
            "schema": "declarative-summary/v1",
            "desired_active": True,
            "error": str(exc),
            "diff": None,
            "plans": plan_rows,
        }
    return {
        "schema": "declarative-summary/v1",
        "desired_active": True,
        "diff": diff,
        "plans": plan_rows,
    }


def _read_inspection_latest(host: Any, nodes: list[dict[str, Any]]) -> dict[str, dict[str, Any]]:
    try:
        ic = _load_sibling("vcl_decl_ic", "observation/inspection_cache.py")
        res = ic.cached(host, nodes, detail=True)
        return {n["node_id"]: n for n in (res.get("nodes") or []) if isinstance(n, dict) and n.get("node_id")}
    except Exception:
        return {}


def _parse_iso_age(iso_text: Optional[str], now_ts: float) -> Optional[float]:
    if not iso_text or not isinstance(iso_text, str):
        return None
    try:
        dt = datetime.fromisoformat(iso_text.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            return None
        return now_ts - dt.timestamp()
    except (ValueError, TypeError, OverflowError):
        return None


def _collect_node_observation(
    host: Any,
    node: dict[str, Any],
    *,
    now_ts: float,
    fresh_ttl: float,
    fleet_node_snap: Optional[dict[str, Any]],
    fleet_user_snaps: list[dict[str, Any]],
    monitor_row: Optional[dict[str, Any]],
    inspect_row: Optional[dict[str, Any]],
) -> dict[str, Any]:
    """Combine local read-only observations without inferring deletions from stale/missing data."""
    nid = node["node_id"]
    obs_cfg_path = _observed_dir(host, create=False) / f"{nid}.json"
    obs_cfg: Optional[dict[str, Any]] = None
    if obs_cfg_path.is_file():
        try:
            raw = json.loads(obs_cfg_path.read_text(encoding="utf-8"))
            if isinstance(raw, dict) and raw.get("node_id") == nid:
                obs_cfg = raw
        except (OSError, json.JSONDecodeError):
            obs_cfg = None

    timestamps: list[tuple[str, float]] = []
    if obs_cfg and obs_cfg.get("observed_at"):
        age = _parse_iso_age(obs_cfg.get("observed_at"), now_ts)
        if age is not None:
            timestamps.append(("observed_config", age))
    if inspect_row and inspect_row.get("observed_at"):
        age = _parse_iso_age(inspect_row.get("observed_at"), now_ts)
        if age is not None:
            timestamps.append(("inspect", age))
    if fleet_node_snap and fleet_node_snap.get("synced_at"):
        age = _parse_iso_age(fleet_node_snap.get("synced_at"), now_ts)
        if age is not None:
            timestamps.append(("fleet_db", age))

    # Extract instance_id
    instance_id = (
        (obs_cfg or {}).get("instance_id")
        or (inspect_row or {}).get("instance_id")
        or (monitor_row or {}).get("instance_id")
        or (fleet_node_snap or {}).get("instance_id")
    )

    # Extract config_nonsecret hash from observed_config or inspect/v1
    cfg_nonsecret = (obs_cfg or {}).get("config_nonsecret_sha256")
    insp_snap = (inspect_row or {}).get("snapshot")
    if not cfg_nonsecret and isinstance(insp_snap, dict):
        fp_items = ((insp_snap.get("fingerprints") or {}).get("items")) or []
        for item in fp_items:
            if item.get("name") == "config_nonsecret" and item.get("state") == "OK":
                cfg_nonsecret = "sha256:" + str(item.get("sha256"))
                break

    # Extract port, sni, server_fingerprint
    port = (obs_cfg or {}).get("port")
    sni = (obs_cfg or {}).get("reality_server_name")
    server_fp = (obs_cfg or {}).get("server_fingerprint")
    if port is None and isinstance(insp_snap, dict):
        listeners = ((insp_snap.get("listeners") or {}).get("items")) or []
        for item in listeners:
            if item.get("protocol") == "TCP" and item.get("scope") != "LOOPBACK" and item.get("port"):
                port = int(item["port"])
                break

    # Extract users map
    users_by_tag: Optional[dict[str, bool]] = None
    if obs_cfg and isinstance(obs_cfg.get("users"), list):
        users_by_tag = {str(u["tag"]): bool(u.get("enabled", True)) for u in obs_cfg["users"]}
    elif fleet_user_snaps:
        users_by_tag = {
            str(u["tag"]): bool(int(u.get("enabled", 1)))
            for u in fleet_user_snaps
            if u.get("tag")
        }

    # Check freshness & health degradation
    if not timestamps and monitor_row is None:
        fresh = False
        freshness_reason = "MISSING_OBSERVATION"
    else:
        min_age = min((a for _, a in timestamps), default=None)
        if min_age is None:
            # monitor_row present without ISO age -> check monitor observation state
            m_obs_state = (monitor_row or {}).get("observation_state")
            if m_obs_state in ("OK", "UNSUPPORTED"):
                fresh = True
                freshness_reason = "OK"
            else:
                fresh = False
                freshness_reason = "NO_OBSERVATION"
        elif min_age < -30 or min_age > fresh_ttl:
            fresh = False
            freshness_reason = "CLOCK_SKEW" if min_age < -30 else "STALE_OBSERVATION"
        else:
            fresh = True
            freshness_reason = "OK"

    if monitor_row and monitor_row.get("observation_state") in ("TIMEOUT", "ERROR", "AUTH_FAILED"):
        fresh = False
        freshness_reason = f"OBSERVATION_{monitor_row.get('observation_state')}"

    degraded = False
    degraded_reasons: list[str] = []
    if monitor_row:
        overall = monitor_row.get("overall")
        if overall == "DEGRADED":
            degraded = True
            degraded_reasons.append("MONITOR_DEGRADED")
        elif overall == "UNKNOWN" and fresh_ttl > 0 and not obs_cfg:
            fresh = False
            freshness_reason = "MONITOR_UNKNOWN"
        services = monitor_row.get("services") or {}
        if services.get("sing_box_active") is False:
            degraded = True
            degraded_reasons.append("SING_BOX_INACTIVE")
    if fleet_node_snap and fleet_node_snap.get("proxy") in ("DOWN", "FAIL", "ERROR", "DEGRADED"):
        degraded = True
        degraded_reasons.append(f"PROXY_{fleet_node_snap['proxy']}")
    if inspect_row and inspect_row.get("state") in ("PARTIAL", "UNREADABLE"):
        degraded = True
        degraded_reasons.append(f"INSPECT_{inspect_row['state']}")

    return {
        "node_id": nid,
        "node_name": node["name"],
        "fresh": fresh,
        "freshness_reason": freshness_reason,
        "degraded": degraded,
        "degraded_reasons": degraded_reasons,
        "instance_id": instance_id,
        "port": port,
        "reality_server_name": sni,
        "server_fingerprint": server_fp,
        "config_nonsecret_sha256": cfg_nonsecret,
        "generation": (obs_cfg or {}).get("generation"),
        "capabilities": list((obs_cfg or {}).get("capabilities") or []),
        "users": users_by_tag,
    }


# ---------------------------------------------------------------------------
# Workspace Migration -> Desired State (with backup & rollback)
# ---------------------------------------------------------------------------


def _maybe_fail_migrate(stage: str) -> None:
    if os.environ.get(MIGRATE_FAIL_ENV, "").strip() == stage:
        raise RuntimeError(f"injected desired migration failure at stage={stage}")


def rollback_desired_migration(host: Any) -> dict[str, Any]:
    """Restore fleet.json and workspace.json from local migration backup."""
    bdir = _migrate_backup_dir(host, create=False)
    manifest_file = bdir / "backup_manifest.json"
    if not manifest_file.is_file():
        raise ValueError("no desired migration backup found to roll back")
    ws = _workspace_module(host)
    fleet_bak = bdir / "fleet.json.bak"
    ws_bak = bdir / "workspace.json.bak"
    if fleet_bak.is_file():
        ws.fleet_registry_path().write_bytes(fleet_bak.read_bytes())
    if ws_bak.is_file() and ws.workspace_manifest_path().parent.is_dir():
        ws.workspace_manifest_path().write_bytes(ws_bak.read_bytes())
        # Refresh controller workspace view so local controller doesn't flag stale conflict
        if ws.workspace_trust_active():
            ws.remember_workspace_view(ws.load_workspace_manifest())
    shutil.rmtree(bdir, ignore_errors=True)
    return {"ok": True, "rolled_back": True}


def migrate_workspace_to_desired(
    host: Any,
    *,
    force: bool = False,
) -> dict[str, Any]:
    """Explicitly migrate existing Workspace + Fleet cache into Desired State."""
    with host.fleet_op_lock():
        ws = _workspace_module(host)
        registry = host.load_registry()
        if isinstance(registry.get("desired"), dict) and not force:
            return {
                "ok": True,
                "already_migrated": True,
                "desired": validate_desired_state(registry["desired"], nodes=registry.get("nodes") or []),
            }

        # Stage local backup outside portable $FLEET_HOME
        bdir = _migrate_backup_dir(host, create=True)
        reg_path = ws.fleet_registry_path()
        if reg_path.is_file():
            (bdir / "fleet.json.bak").write_bytes(reg_path.read_bytes())
        ws_path = ws.workspace_manifest_path()
        if ws.workspace_trust_active() and ws_path.is_file():
            (bdir / "workspace.json.bak").write_bytes(ws_path.read_bytes())
        _atomic_write_json(
            bdir / "backup_manifest.json",
            {"created_at": _utc_now(), "workspace_active": ws.workspace_trust_active()},
        )

        try:
            _maybe_fail_migrate("stage")
            nodes = registry.get("nodes") or []
            _, user_snaps = _read_fleet_db_snapshots(host)
            now_ts = time.time()
            inspect_rows = _read_inspection_latest(host, nodes)

            user_map: dict[str, dict[str, Any]] = {
                "owner": {"tag": "owner", "enabled": True, "role": "owner"}
            }
            deployments: list[dict[str, Any]] = []

            for n in nodes:
                if n.get("status") == "retired":
                    continue
                nid = n["node_id"]
                obs_cfg_path = _observed_dir(host, create=False) / f"{nid}.json"
                obs_cfg: dict[str, Any] = {}
                if obs_cfg_path.is_file():
                    try:
                        obs_cfg = json.loads(obs_cfg_path.read_text(encoding="utf-8"))
                    except (OSError, json.JSONDecodeError):
                        obs_cfg = {}

                insp = inspect_rows.get(nid)
                port = obs_cfg.get("port")
                sni = obs_cfg.get("reality_server_name")
                if port is None and isinstance((insp or {}).get("snapshot"), dict):
                    for lr in (insp["snapshot"].get("listeners") or {}).get("items") or []:
                        if lr.get("protocol") == "TCP" and lr.get("scope") != "LOOPBACK" and lr.get("port"):
                            port = int(lr["port"])
                            break

                node_user_tags = ["owner"]
                if isinstance(obs_cfg.get("users"), list) and obs_cfg["users"]:
                    for u in obs_cfg["users"]:
                        tag = str(u["tag"])
                        enabled = bool(u.get("enabled", True))
                        if tag not in user_map:
                            user_map[tag] = {
                                "tag": tag,
                                "enabled": enabled,
                                "role": "owner" if tag == "owner" else "member",
                            }
                        if enabled and tag not in node_user_tags:
                            node_user_tags.append(tag)
                else:
                    for u in user_snaps.get(nid, []):
                        tag = str(u.get("tag") or "")
                        if not tag or not TAG_RE.fullmatch(tag):
                            continue
                        enabled = bool(int(u.get("enabled", 1)))
                        if tag not in user_map:
                            user_map[tag] = {
                                "tag": tag,
                                "enabled": enabled,
                                "role": "owner" if tag == "owner" else "member",
                            }
                        if enabled and tag not in node_user_tags:
                            node_user_tags.append(tag)

                deployments.append(
                    {
                        "node_id": nid,
                        "node_name": n["name"],
                        "enabled": bool(n.get("enabled", True)),
                        "service": {
                            "port": port,
                            "reality_server_name": sni,
                            "server": None,
                        },
                        "user_tags": ["owner"] + sorted(t for t in node_user_tags if t != "owner"),
                        "manage_extra_users": False,
                        "policy_refs": [],
                        "egress_ref": "direct",
                    }
                )

            desired = validate_desired_state(
                {
                    "schema": DESIRED_SCHEMA,
                    "migrated_at": _utc_now(),
                    "users": list(user_map.values()),
                    "deployments": deployments,
                    "policies": [],
                    "egresses": [{"name": "direct", "type": "direct"}],
                },
                nodes=nodes,
            )

            _maybe_fail_migrate("write")
            new_registry = dict(registry)
            new_registry["desired"] = desired
            host.save_registry(None, new_registry)

            _maybe_fail_migrate("verify")
            verified_reg = host.load_registry()
            if "desired" not in verified_reg:
                raise RuntimeError("desired state verification after save failed")
            if ws.workspace_trust_active():
                ws.load_workspace_manifest()
            shutil.rmtree(bdir, ignore_errors=True)
            return {
                "ok": True,
                "already_migrated": False,
                "rolled_back": False,
                "desired": desired,
                "counts": {
                    "users": len(desired["users"]),
                    "deployments": len(desired["deployments"]),
                },
                "now_ts": now_ts,
            }
        except Exception as exc:
            try:
                rollback_desired_migration(host)
                rb_ok = True
            except Exception:
                rb_ok = False
            raise RuntimeError(
                f"DESIRED_MIGRATION_FAILED (rolled_back={rb_ok}): {exc}"
            ) from exc


# ---------------------------------------------------------------------------
# Desired State Mutators (Controller local, Workspace CAS)
# ---------------------------------------------------------------------------


def get_desired_state(host: Any) -> dict[str, Any]:
    registry = host.load_registry()
    return _require_desired_state(registry)


def set_desired_user(
    host: Any,
    tag: str,
    *,
    enabled: bool = True,
    node_names: Optional[list[str]] = None,
    display_name: Optional[str] = None,
    department: Optional[str] = None,
) -> dict[str, Any]:
    tag = _validate_tag(tag)
    if tag == "owner" and not enabled:
        raise ValueError("owner user cannot be disabled in desired state")
    with host.fleet_op_lock():
        registry = host.load_registry()
        desired = _require_desired_state(registry)
        users = [dict(u) for u in desired["users"]]
        found = next((u for u in users if u["tag"] == tag), None)
        if found is None:
            rec: dict[str, Any] = {
                "tag": tag,
                "enabled": enabled,
                "role": "owner" if tag == "owner" else "member",
            }
            if display_name:
                rec["display_name"] = display_name
            if department:
                rec["department"] = department
            users.append(rec)
        else:
            found["enabled"] = enabled
            if display_name is not None:
                found["display_name"] = display_name
            if department is not None:
                found["department"] = department

        target_set = set(node_names) if node_names is not None else None
        deployments = [dict(d) for d in desired["deployments"]]
        for dep in deployments:
            if target_set is not None and dep["node_name"] not in target_set:
                continue
            tags = list(dep["user_tags"])
            if tag not in tags:
                tags.append(tag)
                dep["user_tags"] = tags

        desired["users"] = users
        desired["deployments"] = deployments
        validated = validate_desired_state(desired, nodes=registry.get("nodes") or [])
        new_registry = dict(registry)
        new_registry["desired"] = validated
        host.save_registry(None, new_registry)
        return validated


def remove_desired_user(
    host: Any,
    tag: str,
    *,
    node_names: Optional[list[str]] = None,
) -> dict[str, Any]:
    tag = _validate_tag(tag)
    if tag == "owner":
        raise ValueError("owner user cannot be removed from desired state")
    with host.fleet_op_lock():
        registry = host.load_registry()
        desired = _require_desired_state(registry)
        target_set = set(node_names) if node_names is not None else None
        deployments = [dict(d) for d in desired["deployments"]]
        for dep in deployments:
            if target_set is None or dep["node_name"] in target_set:
                dep["user_tags"] = [t for t in dep["user_tags"] if t != tag]
        if target_set is None:
            desired["users"] = [u for u in desired["users"] if u["tag"] != tag]
        desired["deployments"] = deployments
        validated = validate_desired_state(desired, nodes=registry.get("nodes") or [])
        new_registry = dict(registry)
        new_registry["desired"] = validated
        host.save_registry(None, new_registry)
        return validated


def set_desired_node_service(
    host: Any,
    node_name: str,
    *,
    port: Optional[int] = None,
    reality_server_name: Optional[str] = None,
    server: Optional[str] = None,
    manage_extra_users: Optional[bool] = None,
) -> dict[str, Any]:
    with host.fleet_op_lock():
        registry = host.load_registry()
        node = _find_node(registry, node_name)
        desired = _require_desired_state(registry)
        dep = next((d for d in desired["deployments"] if d["node_id"] == node["node_id"]), None)
        if dep is None:
            dep = {
                "node_id": node["node_id"],
                "node_name": node["name"],
                "enabled": bool(node.get("enabled", True)),
                "service": {"port": None, "reality_server_name": None, "server": None},
                "user_tags": ["owner"],
                "manage_extra_users": False,
                "policy_refs": [],
                "egress_ref": "direct",
            }
            desired["deployments"].append(dep)
        svc = dict(dep["service"])
        if port is not None:
            svc["port"] = _validate_port(port)
        if reality_server_name is not None:
            svc["reality_server_name"] = _validate_sni(reality_server_name)
        if server is not None:
            svc["server"] = _validate_server(server)
        dep["service"] = svc
        if manage_extra_users is not None:
            dep["manage_extra_users"] = bool(manage_extra_users)
        validated = validate_desired_state(desired, nodes=registry.get("nodes") or [])
        new_registry = dict(registry)
        new_registry["desired"] = validated
        host.save_registry(None, new_registry)
        return validated


# ---------------------------------------------------------------------------
# 6-State Diff Engine & Deterministic Plan Builder (zero remote mutation)
# ---------------------------------------------------------------------------


def _evaluate_deployment_diff(
    dep: dict[str, Any],
    *,
    users_by_tag: dict[str, dict[str, Any]],
    obs: dict[str, Any],
    allow_remove_extra: bool,
) -> dict[str, Any]:
    items: list[dict[str, Any]] = []
    changes: list[dict[str, Any]] = []
    extra_warnings: list[str] = []

    if not obs["fresh"]:
        items.append(
            {
                "resource": "observation",
                "state": STATE_UNKNOWN,
                "reason": obs["freshness_reason"],
                "detail": "Observation missing or stale; never infer deletion or drift.",
            }
        )
        return {
            "node_id": dep["node_id"],
            "node_name": dep["node_name"],
            "state": STATE_UNKNOWN,
            "reason": obs["freshness_reason"],
            "instance_id": obs.get("instance_id"),
            "config_nonsecret_sha256": obs.get("config_nonsecret_sha256"),
            "generation": obs.get("generation"),
            "capabilities": list(obs.get("capabilities") or []),
            "items": items,
            "changes": [],
            "extra_warnings": [],
            "blocked": True,
        }

    # Check service parameters: port, reality_server_name, server
    svc = dep["service"]
    want_port = svc.get("port")
    obs_port = obs.get("port")
    if want_port is not None:
        if obs_port is None:
            items.append({"resource": "service.port", "state": STATE_UNKNOWN, "desired": want_port, "observed": None})
        elif int(obs_port) == int(want_port):
            items.append({"resource": "service.port", "state": STATE_MATCH, "desired": want_port, "observed": int(obs_port)})
        else:
            items.append({"resource": "service.port", "state": STATE_DRIFT, "desired": want_port, "observed": int(obs_port)})
            changes.append(
                {
                    "kind": "reconfigure",
                    "field": "port",
                    "from": int(obs_port),
                    "to": int(want_port),
                }
            )

    want_sni = svc.get("reality_server_name")
    obs_sni = obs.get("reality_server_name")
    if want_sni is not None:
        if obs_sni is None:
            items.append({"resource": "service.reality_server_name", "state": STATE_UNKNOWN, "desired": want_sni, "observed": None})
        elif obs_sni == want_sni:
            items.append({"resource": "service.reality_server_name", "state": STATE_MATCH, "desired": want_sni, "observed": obs_sni})
        else:
            items.append({"resource": "service.reality_server_name", "state": STATE_DRIFT, "desired": want_sni, "observed": obs_sni})
            changes.append(
                {
                    "kind": "reconfigure",
                    "field": "reality_server_name",
                    "from": obs_sni,
                    "to": want_sni,
                }
            )

    want_server = svc.get("server")
    obs_server_fp = obs.get("server_fingerprint")
    if want_server is not None:
        want_server_fp = _sha256_text(str(want_server))
        if obs_server_fp is None:
            items.append({"resource": "service.server", "state": STATE_UNKNOWN, "desired_fingerprint": want_server_fp, "observed_fingerprint": None})
        elif obs_server_fp == want_server_fp:
            items.append({"resource": "service.server", "state": STATE_MATCH, "desired_fingerprint": want_server_fp, "observed_fingerprint": obs_server_fp})
        else:
            items.append({"resource": "service.server", "state": STATE_DRIFT, "desired_fingerprint": want_server_fp, "observed_fingerprint": obs_server_fp})
            changes.append(
                {
                    "kind": "reconfigure",
                    "field": "server",
                    "from_fingerprint": obs_server_fp,
                    "to": want_server,
                    "to_fingerprint": want_server_fp,
                }
            )

    # Check users
    obs_users = obs.get("users")
    if obs_users is None:
        items.append({"resource": "users", "state": STATE_UNKNOWN, "reason": "USERS_UNOBSERVED"})
    else:
        desired_tag_set = set(dep["user_tags"])
        for tag in dep["user_tags"]:
            u_def = users_by_tag.get(tag, {"tag": tag, "enabled": True})
            want_enabled = bool(u_def.get("enabled", True))
            if tag not in obs_users:
                items.append(
                    {
                        "resource": f"user:{tag}",
                        "state": STATE_MISSING,
                        "desired_enabled": want_enabled,
                        "observed_enabled": None,
                    }
                )
                changes.append(
                    {
                        "kind": "add_user",
                        "tag": tag,
                        "enabled": want_enabled,
                        "display_name": u_def.get("display_name") or tag,
                        "department": u_def.get("department") or "",
                    }
                )
            elif bool(obs_users[tag]) != want_enabled:
                items.append(
                    {
                        "resource": f"user:{tag}",
                        "state": STATE_DRIFT,
                        "desired_enabled": want_enabled,
                        "observed_enabled": bool(obs_users[tag]),
                    }
                )
                changes.append(
                    {
                        "kind": "enable_user" if want_enabled else "disable_user",
                        "tag": tag,
                        "enabled": want_enabled,
                    }
                )
            else:
                items.append(
                    {
                        "resource": f"user:{tag}",
                        "state": STATE_MATCH,
                        "desired_enabled": want_enabled,
                        "observed_enabled": bool(obs_users[tag]),
                    }
                )

        explicit_remove = bool(allow_remove_extra or dep.get("manage_extra_users"))
        for obs_tag in sorted(obs_users):
            if obs_tag not in desired_tag_set and bool(obs_users[obs_tag]):
                items.append(
                    {
                        "resource": f"user:{obs_tag}",
                        "state": STATE_EXTRA,
                        "observed_enabled": True,
                        "requires_explicit_removal": not explicit_remove,
                    }
                )
                if explicit_remove:
                    changes.append(
                        {
                            "kind": "remove_extra_user",
                            "tag": obs_tag,
                            "enabled": False,
                            "explicit_deletion": True,
                        }
                    )
                else:
                    extra_warnings.append(obs_tag)

    # Check degraded health
    if obs.get("degraded"):
        items.append(
            {
                "resource": "node_health",
                "state": STATE_DEGRADED,
                "reasons": list(obs.get("degraded_reasons") or []),
            }
        )

    item_states = {it["state"] for it in items}
    if STATE_UNKNOWN in item_states:
        agg = STATE_UNKNOWN
    elif STATE_DEGRADED in item_states:
        agg = STATE_DEGRADED
    elif STATE_DRIFT in item_states:
        agg = STATE_DRIFT
    elif STATE_MISSING in item_states:
        agg = STATE_MISSING
    elif STATE_EXTRA in item_states:
        agg = STATE_EXTRA
    else:
        agg = STATE_MATCH

    blocked = agg == STATE_UNKNOWN
    return {
        "node_id": dep["node_id"],
        "node_name": dep["node_name"],
        "state": agg,
        "reason": obs["freshness_reason"] if agg == STATE_UNKNOWN else agg,
        "instance_id": obs.get("instance_id"),
        "config_nonsecret_sha256": obs.get("config_nonsecret_sha256"),
        "generation": obs.get("generation"),
        "capabilities": list(obs.get("capabilities") or []),
        "items": items,
        "changes": changes,
        "extra_warnings": extra_warnings,
        "blocked": blocked,
    }


def compute_desired_diff(
    host: Any,
    *,
    node_name: Optional[str] = None,
    allow_remove_extra: bool = False,
    now_ts: Optional[float] = None,
    fresh_ttl: float = DEFAULT_FRESH_TTL_SECONDS,
) -> dict[str, Any]:
    """Compute 6-state diff using local observations only (zero SSH)."""
    registry = host.load_registry()
    desired = _require_desired_state(registry)
    nodes = [n for n in (registry.get("nodes") or []) if n.get("status") != "retired"]
    node_by_id = {n["node_id"]: n for n in nodes}
    users_by_tag = {u["tag"]: u for u in desired["users"]}

    if node_name:
        target_node = _find_node(registry, node_name)
        target_deps = [d for d in desired["deployments"] if d["node_id"] == target_node["node_id"]]
    else:
        target_deps = list(desired["deployments"])

    ts = time.time() if now_ts is None else float(now_ts)
    fleet_node_snaps, fleet_user_snaps = _read_fleet_db_snapshots(host)
    monitor_rows = _read_monitor_latest(host, nodes, ts)
    inspect_rows = _read_inspection_latest(host, nodes)

    results: list[dict[str, Any]] = []
    counts = {s: 0 for s in DIFF_STATES}
    for dep in target_deps:
        nid = dep["node_id"]
        node = node_by_id.get(nid)
        if node is None:
            continue
        obs = _collect_node_observation(
            host,
            node,
            now_ts=ts,
            fresh_ttl=fresh_ttl,
            fleet_node_snap=fleet_node_snaps.get(nid),
            fleet_user_snaps=fleet_user_snaps.get(nid, []),
            monitor_row=monitor_rows.get(nid),
            inspect_row=inspect_rows.get(nid),
        )
        res = _evaluate_deployment_diff(
            dep,
            users_by_tag=users_by_tag,
            obs=obs,
            allow_remove_extra=allow_remove_extra,
        )
        results.append(res)
        counts[res["state"]] = counts.get(res["state"], 0) + 1

    _, ws_rev, ws_digest = _workspace_meta(host)
    doc = {
        "schema": "desired-diff/v1",
        "workspace_revision": ws_rev,
        "workspace_state_digest": ws_digest,
        "summary": counts,
        "nodes": results,
    }
    assert_secret_free(doc, path="diff")
    return doc


def build_reconcile_plan(
    host: Any,
    *,
    node_name: Optional[str] = None,
    allow_remove_extra: bool = False,
    operation_type: str = "declarative.reconcile",
    now_ts: Optional[float] = None,
    fresh_ttl: float = DEFAULT_FRESH_TTL_SECONDS,
    save: bool = True,
) -> dict[str, Any]:
    """Build deterministic, secret-free plan (plan-only, zero SSH mutation)."""
    diff = compute_desired_diff(
        host,
        node_name=node_name,
        allow_remove_extra=allow_remove_extra,
        now_ts=now_ts,
        fresh_ttl=fresh_ttl,
    )
    _, ws_rev, ws_digest = _workspace_meta(host)
    registry = host.load_registry()
    desired = _require_desired_state(registry)
    desired_digest = _sha256_obj(desired)

    preconditions: dict[str, dict[str, Any]] = {}
    all_changes: list[dict[str, Any]] = []
    blocked_nodes: list[dict[str, Any]] = []
    extra_warnings: list[dict[str, Any]] = []
    targets: list[str] = []
    has_reconfig = False
    explicit_deletions = False

    for nres in diff["nodes"]:
        nid = nres["node_id"]
        nname = nres["node_name"]
        targets.append(nname)
        node_changes = list(nres["changes"])
        if any(c.get("kind") == "reconfigure" for c in node_changes):
            has_reconfig = True
        if any(c.get("explicit_deletion") for c in node_changes):
            explicit_deletions = True
        req_caps = [CAP_DECLARATIVE_APPLY]
        if any(c.get("kind") == "reconfigure" for c in node_changes):
            req_caps.append(CAP_RECONFIGURE)
        preconditions[nid] = {
            "node_id": nid,
            "node_name": nname,
            "instance_id": nres.get("instance_id"),
            "config_nonsecret_sha256": nres.get("config_nonsecret_sha256"),
            "required_capabilities": req_caps,
            "expected_state": nres["state"],
        }
        if nres["blocked"]:
            blocked_nodes.append({"node_id": nid, "node_name": nname, "reason": nres["reason"]})
        if nres["extra_warnings"]:
            extra_warnings.append(
                {
                    "node_id": nid,
                    "node_name": nname,
                    "extra_user_tags": list(nres["extra_warnings"]),
                    "message": "EXTRA users preserved; pass --allow-remove-extra or enable manage_extra_users to remove.",
                }
            )
        for ch in node_changes:
            all_changes.append({"node_id": nid, "node_name": nname, **ch})

    is_noop = (len(all_changes) == 0) and (len(blocked_nodes) == 0)
    action = "BLOCKED_UNKNOWN" if blocked_nodes else ("NOOP" if is_noop else "APPLY")

    canonical_basis = {
        "schema": OPERATION_SCHEMA,
        "type": operation_type,
        "workspace_revision": ws_rev,
        "workspace_state_digest": ws_digest,
        "desired_digest": desired_digest,
        "allow_remove_extra": bool(allow_remove_extra),
        "target": targets,
        "action": action,
        "precondition": preconditions,
        "changes": all_changes,
        "blocked_nodes": blocked_nodes,
        "extra_warnings": extra_warnings,
    }
    plan_digest = _sha256_obj(canonical_basis)
    plan_id = "plan-" + plan_digest.split(":", 1)[1][:12]

    plan: dict[str, Any] = {
        **canonical_basis,
        "operation_id": plan_id,
        "plan_id": plan_id,
        "plan_digest": plan_digest,
        "noop": is_noop,
        "risk": {
            "level": "medium" if all_changes else "none",
            "service_restart": bool(all_changes),
            "client_refresh_required": bool(has_reconfig),
            "explicit_deletions": bool(explicit_deletions),
        },
        "postcondition": {
            "expected_diff_state": STATE_MATCH if not blocked_nodes else STATE_UNKNOWN,
            "client_refresh_required": bool(has_reconfig),
        },
        "rollback": {
            "strategy": "node_lkg_auto_rollback",
            "automatic": True,
        },
        "approval": {
            "required": bool(all_changes),
            "approved": False,
            "approved_plan_digest": None,
            "approved_workspace_revision": None,
        },
        "result": {
            "status": "NOOP" if is_noop else ("BLOCKED" if blocked_nodes else "PLANNED"),
            "applied": False,
        },
    }
    assert_secret_free(plan, path="plan")
    if save:
        _atomic_write_json(_plans_dir(host) / f"{plan_id}.json", plan)
    return plan


def load_plan(host: Any, plan_id: str) -> dict[str, Any]:
    if not isinstance(plan_id, str) or not re.fullmatch(r"plan-[0-9a-f]{12}", plan_id):
        raise ValueError(f"invalid plan_id: {plan_id!r}")
    path = _plans_dir(host, create=False) / f"{plan_id}.json"
    if not path.is_file():
        raise ValueError(f"unknown plan_id: {plan_id}")
    doc = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(doc, dict) or doc.get("plan_id") != plan_id:
        raise ValueError(f"corrupt plan file: {plan_id}")
    return doc


def list_plans(host: Any, *, limit: int = 20) -> list[dict[str, Any]]:
    pdir = _plans_dir(host, create=False)
    if not pdir.is_dir():
        return []
    files = sorted(pdir.glob("plan-*.json"), key=lambda p: p.stat().st_mtime, reverse=True)
    out: list[dict[str, Any]] = []
    for f in files[: max(1, min(int(limit), 200))]:
        try:
            doc = json.loads(f.read_text(encoding="utf-8"))
            if isinstance(doc, dict):
                out.append(doc)
        except (OSError, json.JSONDecodeError):
            continue
    return out


# ---------------------------------------------------------------------------
# Explicit Approval & Precondition / PLAN_STALE Enforcement + Apply
# ---------------------------------------------------------------------------


def approve_plan(host: Any, plan_id: str) -> tuple[int, dict[str, Any]]:
    """Bind explicit operator approval to plan_digest and current workspace revision."""
    with host.fleet_op_lock():
        plan = load_plan(host, plan_id)
        _, ws_rev, ws_digest = _workspace_meta(host)
        registry = host.load_registry()
        desired = _require_desired_state(registry)
        desired_digest = _sha256_obj(desired)
        if (
            ws_rev != plan["workspace_revision"]
            or ws_digest != plan["workspace_state_digest"]
            or desired_digest != plan["desired_digest"]
        ):
            return EXIT_PLAN_STALE, {
                "ok": False,
                "status": "PLAN_STALE",
                "code": "PLAN_STALE",
                "plan_id": plan_id,
                "detail": "workspace or desired state changed since plan was generated",
            }
        if plan["action"] == "BLOCKED_UNKNOWN":
            return EXIT_ERROR, {
                "ok": False,
                "status": "BLOCKED",
                "code": "OBSERVATION_UNKNOWN_OR_STALE",
                "plan_id": plan_id,
                "detail": "cannot approve plan with UNKNOWN node observations; refresh observations first",
            }
        plan["approval"] = {
            "required": bool(plan["changes"]),
            "approved": True,
            "approved_at": _utc_now(),
            "approved_plan_digest": plan["plan_digest"],
            "approved_workspace_revision": ws_rev,
        }
        if plan["result"]["status"] == "PLANNED":
            plan["result"]["status"] = "APPROVED"
        _atomic_write_json(_plans_dir(host) / f"{plan_id}.json", plan)
        return EXIT_OK, plan


def _default_ssh_json(host: Any, node: dict[str, Any], remote_cmd: list[str], *, credential_class: str = "admin", timeout: float = 30.0) -> tuple[int, Optional[dict[str, Any]], str]:
    ssh_host = node["ssh_host"]
    ssh_user = node.get("observe_ssh_user") if credential_class == "observe" else node["ssh_user"]
    if not ssh_user:
        ssh_user = node["ssh_user"]
    ssh_port = int(node.get("ssh_port") or 22)
    extra, batch = host.prepare_ssh_host_key(ssh_host, ssh_port, None)
    identity = host.node_identity_file_for_class(node, credential_class)
    proc = host.ssh_run(
        ssh_host,
        ssh_user,
        ssh_port,
        remote_cmd,
        batch=batch,
        extra=extra,
        identity_file=identity,
        timeout=timeout,
    )
    payload: Optional[dict[str, Any]] = None
    if proc.stdout and proc.stdout.strip():
        try:
            parsed = json.loads(proc.stdout)
            if isinstance(parsed, dict):
                payload = parsed
        except json.JSONDecodeError:
            payload = None
    detail = (proc.stderr or proc.stdout or "").strip()[:300]
    return int(proc.returncode), payload, detail


def _remote_preflight(
    host: Any,
    node: dict[str, Any],
    *,
    ssh_call: Callable[..., tuple[int, Optional[dict[str, Any]], str]],
) -> dict[str, Any]:
    rc_cap, cap_doc, cap_detail = ssh_call(host, node, ["vcl", "capabilities", "--json"])
    if rc_cap != 0 or not isinstance(cap_doc, dict) or cap_doc.get("schema") != "capabilities/v1":
        return {"ok": False, "code": "CAPABILITIES_UNAVAILABLE", "detail": cap_detail or "capabilities unavailable"}
    caps = list(cap_doc.get("capabilities") or [])
    if CAP_DECLARATIVE_APPLY not in caps:
        return {
            "ok": False,
            "code": "UNSUPPORTED",
            "status": "UNSUPPORTED",
            "capabilities": caps,
            "detail": f"node lacks required capability {CAP_DECLARATIVE_APPLY}",
        }
    rc_tx, tx_doc, tx_detail = ssh_call(host, node, ["vcl", "config", "transaction", "status", "--json"])
    if rc_tx != 0 or not isinstance(tx_doc, dict) or tx_doc.get("schema") != "config-transaction/v1":
        return {"ok": False, "code": "NODE_STATUS_UNAVAILABLE", "detail": tx_detail or "config transaction status failed"}
    return {
        "ok": True,
        "capabilities": caps,
        "status_doc": tx_doc,
    }


def _update_fleet_db_user_snapshot(
    host: Any,
    node_id: str,
    users_summary: list[dict[str, Any]],
) -> None:
    ws = _workspace_module(host)
    db_path = ws.fleet_db_path()
    if not db_path.is_file():
        return
    conn = None
    try:
        conn = sqlite3.connect(str(db_path), timeout=2.0)
        if not conn.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name='user_snapshot'").fetchone():
            return
        now_iso = _utc_now()
        for row in users_summary:
            tag = row.get("tag")
            if not tag:
                continue
            enabled = 1 if row.get("enabled", True) else 0
            existing = conn.execute(
                "SELECT user_id FROM user_snapshot WHERE node_id = ? AND tag = ?",
                (node_id, tag),
            ).fetchone()
            if existing:
                conn.execute(
                    "UPDATE user_snapshot SET enabled = ?, synced_at = ? WHERE node_id = ? AND tag = ?",
                    (enabled, now_iso, node_id, tag),
                )
        conn.commit()
    except sqlite3.Error:
        pass
    finally:
        if conn is not None:
            conn.close()


def apply_plan(
    host: Any,
    plan_id: str,
    *,
    yes: bool = False,
    ssh_call: Optional[Callable[..., tuple[int, Optional[dict[str, Any]], str]]] = None,
    lock_timeout: float = 0.2,
) -> tuple[int, dict[str, Any]]:
    """Execute an explicitly approved Plan with strict Precondition / PLAN_STALE enforcement."""
    caller = ssh_call or _default_ssh_json
    started_at = _utc_now()
    plan = load_plan(host, plan_id)
    targets_label = ",".join(plan.get("target") or [])
    op_type = plan.get("type") or "declarative.reconcile"

    def _finish(exit_code: int, status: str, result_doc: dict[str, Any], detail: str = "") -> tuple[int, dict[str, Any]]:
        plan["result"] = result_doc
        try:
            _atomic_write_json(_plans_dir(host) / f"{plan_id}.json", plan)
        except OSError:
            pass
        if hasattr(host, "append_operation_journal"):
            host.append_operation_journal(
                operation=op_type,
                target=targets_label,
                state=status,
                exit_code=exit_code,
                started_at=started_at,
                finished_at=_utc_now(),
                detail=detail or f"{plan_id}:{status}",
                operation_id=plan_id,
                ok=(exit_code == 0),
            )
        return exit_code, plan

    # Require explicit confirmation
    if not yes:
        return EXIT_ERROR, {
            "ok": False,
            "code": "CONFIRMATION_REQUIRED",
            "status": "REFUSED",
            "plan_id": plan_id,
            "detail": "apply requires --yes explicit confirmation",
        }
    approval = plan.get("approval") or {}
    if plan.get("changes") and (
        approval.get("approved") is not True
        or approval.get("approved_plan_digest") != plan.get("plan_digest")
    ):
        return EXIT_ERROR, {
            "ok": False,
            "code": "APPROVAL_REQUIRED",
            "status": "REFUSED",
            "plan_id": plan_id,
            "detail": "plan must be explicitly approved via 'vcl-fleet approve <plan_id>' before apply",
        }

    # NOOP fast path: zero SSH, zero config writes, zero restarts
    if plan.get("noop") is True:
        return _finish(
            EXIT_OK,
            "NOOP",
            {"status": "NOOP", "applied": False, "changed": False, "restarted": False, "nodes": {}},
            detail=f"{plan_id}:NOOP",
        )

    if plan.get("action") == "BLOCKED_UNKNOWN":
        return _finish(
            EXIT_ERROR,
            "BLOCKED",
            {"status": "BLOCKED", "code": "OBSERVATION_UNKNOWN_OR_STALE", "applied": False},
            detail="cannot apply blocked UNKNOWN plan",
        )

    try:
        with host.fleet_op_lock():
            # Controller-side precondition re-check against live Workspace / Desired State
            _, ws_rev, ws_digest = _workspace_meta(host)
            registry = host.load_registry()
            desired = _require_desired_state(registry)
            desired_digest = _sha256_obj(desired)
            if (
                ws_rev != plan["workspace_revision"]
                or ws_digest != plan["workspace_state_digest"]
                or desired_digest != plan["desired_digest"]
            ):
                return _finish(
                    EXIT_PLAN_STALE,
                    "PLAN_STALE",
                    {
                        "status": "PLAN_STALE",
                        "code": "PLAN_STALE",
                        "applied": False,
                        "detail": "workspace or desired state modified since plan creation",
                    },
                    detail="PLAN_STALE: workspace modified",
                )

            node_by_id = {n["node_id"]: n for n in (registry.get("nodes") or [])}
            dep_by_id = {d["node_id"]: d for d in desired["deployments"]}
            users_by_tag = {u["tag"]: u for u in desired["users"]}

            # Group planned changes by node
            changes_by_node: dict[str, list[dict[str, Any]]] = {}
            for ch in plan["changes"]:
                changes_by_node.setdefault(ch["node_id"], []).append(ch)

            from contextlib import ExitStack

            with ExitStack() as stack:
                # Acquire per-node locks in deterministic order before any preflight/mutation
                for nid in sorted(changes_by_node):
                    stack.enter_context(_per_node_lock(host, nid, timeout=lock_timeout))

                # Preflight every target node BEFORE mutating any node
                preflights: dict[str, dict[str, Any]] = {}
                for nid in sorted(changes_by_node):
                    node = node_by_id.get(nid)
                    pre = (plan.get("precondition") or {}).get(nid) or {}
                    if node is None:
                        return _finish(
                            EXIT_PLAN_STALE,
                            "PLAN_STALE",
                            {"status": "PLAN_STALE", "code": "PLAN_STALE", "detail": f"node {nid} removed"},
                        )
                    pf = _remote_preflight(host, node, ssh_call=caller)
                    if not pf.get("ok"):
                        if pf.get("code") == "UNSUPPORTED":
                            return _finish(
                                EXIT_UNSUPPORTED,
                                "UNSUPPORTED",
                                {"status": "UNSUPPORTED", "code": "UNSUPPORTED", "detail": pf["detail"], "applied": False},
                                detail=pf["detail"],
                            )
                        return _finish(
                            EXIT_ERROR,
                            "FAILED",
                            {"status": "FAILED", "code": pf.get("code") or "PREFLIGHT_FAILED", "detail": pf["detail"]},
                            detail=pf["detail"],
                        )
                    need_caps = pre.get("required_capabilities") or [CAP_DECLARATIVE_APPLY]
                    for req_cap in need_caps:
                        if req_cap not in pf["capabilities"]:
                            return _finish(
                                EXIT_UNSUPPORTED,
                                "UNSUPPORTED",
                                {
                                    "status": "UNSUPPORTED",
                                    "code": "UNSUPPORTED",
                                    "detail": f"node {node['name']} lacks capability {req_cap}",
                                    "applied": False,
                                },
                                detail=f"missing capability {req_cap}",
                            )
                    sdoc = pf["status_doc"]
                    if pre.get("node_id") and sdoc.get("node_id") != pre["node_id"]:
                        return _finish(
                            EXIT_PLAN_STALE,
                            "PLAN_STALE",
                            {"status": "PLAN_STALE", "code": "PLAN_STALE", "detail": f"node_id mismatch on {node['name']}"},
                        )
                    if pre.get("instance_id") and sdoc.get("instance_id") != pre["instance_id"]:
                        return _finish(
                            EXIT_PLAN_STALE,
                            "PLAN_STALE",
                            {"status": "PLAN_STALE", "code": "PLAN_STALE", "detail": f"instance_id changed on {node['name']}"},
                        )
                    if pre.get("config_nonsecret_sha256") and sdoc.get("config_nonsecret_sha256") != pre["config_nonsecret_sha256"]:
                        return _finish(
                            EXIT_PLAN_STALE,
                            "PLAN_STALE",
                            {
                                "status": "PLAN_STALE",
                                "code": "PLAN_STALE",
                                "detail": f"config_nonsecret_sha256 drifted on {node['name']}",
                            },
                            detail=f"PLAN_STALE: config drift on {node['name']}",
                        )
                    preflights[nid] = sdoc

                # Execute atomic transaction on each target node
                node_results: dict[str, Any] = {}
                overall_rc = EXIT_OK
                overall_status = "SUCCEEDED"
                for nid in sorted(changes_by_node):
                    node = node_by_id[nid]
                    dep = dep_by_id[nid]
                    pre = (plan.get("precondition") or {}).get(nid) or {}
                    n_changes = changes_by_node[nid]

                    tx_spec: dict[str, Any] = {
                        "operation_id": plan_id,
                        "expected_node_id": pre.get("node_id") or nid,
                    }
                    if pre.get("instance_id"):
                        tx_spec["expected_instance_id"] = pre["instance_id"]
                    if pre.get("config_nonsecret_sha256"):
                        tx_spec["expected_config_nonsecret_sha256"] = pre["config_nonsecret_sha256"]

                    # User mutations (always keep owner + desired deployment tags + explicit removals)
                    has_user_changes = any(
                        c.get("kind") in ("add_user", "enable_user", "disable_user", "remove_extra_user")
                        for c in n_changes
                    )
                    if has_user_changes:
                        tx_users = []
                        for tag in dep["user_tags"]:
                            udef = users_by_tag.get(tag, {"tag": tag, "enabled": True})
                            tx_users.append(
                                {
                                    "tag": tag,
                                    "enabled": bool(udef.get("enabled", True)),
                                    "display_name": udef.get("display_name") or tag,
                                    "department": udef.get("department") or "",
                                }
                            )
                        for ch in n_changes:
                            if ch.get("kind") == "remove_extra_user":
                                tx_users.append({"tag": ch["tag"], "enabled": False, "explicit_remove": True})
                        tx_spec["users"] = tx_users

                    for ch in n_changes:
                        if ch.get("kind") == "reconfigure":
                            field = ch.get("field")
                            if field in ("port", "reality_server_name", "server"):
                                tx_spec[field] = ch.get("to")

                    assert_secret_free(tx_spec, path=f"tx_spec.{nid}")
                    rc_apply, tx_res, tx_err = caller(
                        host,
                        node,
                        ["vcl", "config", "transaction", "apply", "--json", "--spec-json", _canonical_json(tx_spec)],
                    )
                    if not isinstance(tx_res, dict):
                        node_results[nid] = {"ok": False, "status": "FAILED", "detail": tx_err or "empty transaction response"}
                        overall_rc = EXIT_ERROR
                        overall_status = "FAILED"
                        continue

                    node_results[nid] = tx_res
                    status = str(tx_res.get("status") or "")
                    if rc_apply == EXIT_PLAN_STALE or status == "PLAN_STALE":
                        overall_rc = EXIT_PLAN_STALE
                        overall_status = "PLAN_STALE"
                    elif rc_apply == EXIT_PARTIAL or status == "PARTIAL":
                        overall_rc = EXIT_PARTIAL
                        overall_status = "PARTIAL"
                    elif rc_apply == EXIT_ROLLED_BACK or status == "ROLLED_BACK":
                        overall_rc = EXIT_ROLLED_BACK
                        overall_status = "ROLLED_BACK"
                        # Cache stays on active LKG configuration
                        if tx_res.get("active_config_nonsecret_sha256"):
                            pf = preflights[nid]
                            record_observed_node_config(
                                host,
                                nid,
                                {
                                    "instance_id": pf.get("instance_id"),
                                    "port": tx_res.get("port") or pf.get("port"),
                                    "reality_server_name": tx_res.get("reality_server_name") or pf.get("reality_server_name"),
                                    "server_fingerprint": pf.get("server_fingerprint"),
                                    "config_nonsecret_sha256": tx_res.get("active_config_nonsecret_sha256"),
                                    "generation": tx_res.get("generation") or pf.get("current_generation"),
                                    "capabilities": pre.get("required_capabilities") or [CAP_DECLARATIVE_APPLY, CAP_RECONFIGURE],
                                    "users": pf.get("users") or [],
                                },
                            )
                    elif rc_apply == 0 and tx_res.get("ok") is True:
                        record_observed_node_config(
                            host,
                            nid,
                            {
                                "instance_id": tx_res.get("instance_id") or preflights[nid].get("instance_id"),
                                "port": tx_res.get("port"),
                                "reality_server_name": tx_res.get("reality_server_name"),
                                "server_fingerprint": tx_res.get("server_fingerprint") or preflights[nid].get("server_fingerprint"),
                                "config_nonsecret_sha256": tx_res.get("config_nonsecret_sha256"),
                                "generation": tx_res.get("generation"),
                                "capabilities": pre.get("required_capabilities") or [CAP_DECLARATIVE_APPLY, CAP_RECONFIGURE],
                                "users": tx_res.get("users") or [],
                            },
                        )
                        _update_fleet_db_user_snapshot(host, nid, tx_res.get("users") or [])
                    else:
                        overall_rc = EXIT_ERROR
                        overall_status = "FAILED"

                result_doc = {
                    "status": overall_status,
                    "applied": overall_rc == 0,
                    "nodes": node_results,
                    "client_refresh_required": any(
                        bool((r or {}).get("client_refresh_required")) for r in node_results.values() if isinstance(r, dict)
                    ),
                    "client_refresh_hints": {
                        nid: r["client_refresh_hint"]
                        for nid, r in node_results.items()
                        if isinstance(r, dict) and r.get("client_refresh_hint")
                    },
                }
                assert_secret_free(result_doc, path="apply_result")
                return _finish(overall_rc, overall_status, result_doc, detail=f"{plan_id}:{overall_status}")
    except TimeoutError as exc:
        return _finish(
            EXIT_BUSY,
            "BUSY",
            {"status": "BUSY", "code": "NODE_LOCK_BUSY", "detail": str(exc)},
            detail=str(exc),
        )
