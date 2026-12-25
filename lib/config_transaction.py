#!/usr/bin/env python3
"""Node-side transactional config generator, validator, and LKG rollback engine.

Manages the synchronized Node configuration bundle:
- /etc/vincula/config.toml
- /etc/vincula/state.json
- /etc/vincula/users.json
- /etc/sing-box/config.json
- /etc/vincula/owner.uri

Provides staged / current / previous (LKG) generations under tx_dir,
precondition enforcement (PLAN_STALE), NOOP fast-path, crash recovery,
health-gated activation, automatic LKG rollback, and R-03 typed reconfiguration.
"""

from __future__ import annotations

import argparse
import hashlib
import importlib.util
import ipaddress
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable, Iterator, Optional

_LIB_DIR = Path(__file__).resolve().parent


def _load_sibling(name: str, filename: str) -> Any:
    path = _LIB_DIR / filename
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


inspect_snapshot = _load_sibling("vcl_tx_inspect", "inspect_snapshot.py")
verify_snapshot = _load_sibling("vcl_tx_verify", "verify_snapshot.py")
accountd_runtime = _load_sibling("vcl_tx_accountd", "accountd_runtime.py")

SCHEMA = "config-transaction/v1"
NODE_VERSION = "0.6.0"
BUILD_ID = "0.6.0-dev.1"
UUID_RE = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", re.I
)
TAG_RE = re.compile(r"^[a-z0-9][a-z0-9._-]{0,31}$")
HOSTNAME_RE = re.compile(
    r"^(?=.{1,253}$)(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+"
    r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?$"
)

BUNDLE_MEMBERS = (
    "config.toml",
    "state.json",
    "users.json",
    "config.json",
    "owner.uri",
)

EXIT_OK = 0
EXIT_INVALID = 1
EXIT_PLAN_STALE = 20
EXIT_ROLLED_BACK = 21
EXIT_PARTIAL = 22
EXIT_BUSY = 23


class TransactionCrashInjected(RuntimeError):
    """Raised when VCL_TX_FAIL_STAGE triggers a simulated crash."""


def _utc_now() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def _sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _chmod_if_posix(path: Path, mode: int) -> None:
    if os.name == "nt":
        return
    try:
        os.chmod(path, mode)
    except OSError:
        pass


def _sync_dir(path: Path) -> None:
    if os.name == "posix":
        fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)


def _atomic_write_text(path: Path, text: str, mode: int = 0o600, *, service_config: bool = False) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=f".{path.name}.", suffix=".tmp", dir=str(path.parent))
    tmp = Path(tmp_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(text)
            fh.flush()
            if os.name == "posix":
                if service_config and os.geteuid() == 0:
                    import grp
                    os.fchown(fh.fileno(), 0, grp.getgrnam("sing-box").gr_gid)
                os.fchmod(fh.fileno(), mode)
            os.fsync(fh.fileno())
        os.replace(tmp, path)
        _sync_dir(path.parent)
    except BaseException:
        try:
            tmp.unlink()
        except OSError:
            pass
        raise


def _atomic_copy_file(src: Path, dest: Path, mode: int = 0o600) -> None:
    _atomic_write_text(dest, src.read_text(encoding="utf-8"), mode=mode)


def _flock_exclusive(fd: int, timeout: float = 5.0) -> bool:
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
def _tx_lock(tx_dir: Path, timeout: float = 5.0) -> Iterator[None]:
    tx_dir.mkdir(parents=True, exist_ok=True)
    _chmod_if_posix(tx_dir, 0o700)
    lock_path = tx_dir / ".lock"
    fh = lock_path.open("a+b")
    locked = False
    try:
        locked = _flock_exclusive(fh.fileno(), timeout)
        if not locked:
            raise TimeoutError("node config transaction lock busy")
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


def _parse_settings(toml_text: str) -> dict[str, str]:
    raw_pairs = inspect_snapshot.pairs(toml_text)
    out: dict[str, str] = {}
    for k, v in raw_pairs.items():
        key = k.strip()
        val = v.strip()
        if len(val) >= 2 and val.startswith('"') and val.endswith('"'):
            val = val[1:-1]
        out[key] = val
    return out


def _update_toml_text(toml_text: str, updates: dict[str, Any]) -> str:
    rendered: dict[str, str] = {}
    for key, val in updates.items():
        if isinstance(val, bool):
            rendered[key] = "true" if val else "false"
        elif isinstance(val, int):
            rendered[key] = str(val)
        else:
            escaped = str(val).replace("\\", "\\\\").replace('"', '\\"')
            rendered[key] = f'"{escaped}"'
    lines_out: list[str] = []
    seen: set[str] = set()
    for line in toml_text.splitlines():
        if "=" in line and not line.lstrip().startswith("#"):
            raw_key, _, _ = line.partition("=")
            key = raw_key.strip()
            if key in rendered:
                lines_out.append(f"{key} = {rendered[key]}")
                seen.add(key)
                continue
        lines_out.append(line)
    for key, formatted in rendered.items():
        if key not in seen:
            lines_out.append(f"{key} = {formatted}")
    return "\n".join(lines_out) + "\n"


def _uri_authority_host(server: str) -> str:
    return f"[{server}]" if ":" in server else server


def _render_vless_uri(
    *,
    owner_uuid: str,
    server: str,
    port: int,
    server_name: str,
    public_key: str,
    short_id: str,
    tag: str = "owner",
) -> str:
    authority = _uri_authority_host(server)
    return (
        f"vless://{owner_uuid}@{authority}:{port}"
        f"?encryption=none&flow=xtls-rprx-vision&security=reality"
        f"&sni={server_name}&fp=chrome&pbk={public_key}&sid={short_id}"
        f"&type=tcp#vincula-{tag}\n"
    )


def validate_port(port: Any, *, clash_port: Optional[int] = None) -> int:
    if isinstance(port, bool):
        raise ValueError("port must be an integer")
    try:
        p = int(port)
    except (TypeError, ValueError) as exc:
        raise ValueError(f"invalid port: {port}") from exc
    if not 1 <= p <= 65535:
        raise ValueError(f"port out of range 1..65535: {p}")
    if clash_port is not None and p == int(clash_port):
        raise ValueError(f"port {p} collides with clash_api_port")
    return p


def validate_reality_server_name(host: Any) -> str:
    if not isinstance(host, str):
        raise ValueError("reality_server_name must be a string")
    val = host.strip()
    if not val or len(val) > 253:
        raise ValueError("reality_server_name length invalid")
    if any(ch.isspace() or ch in "\"'\\/?#@[]" for ch in val):
        raise ValueError("reality_server_name contains unsafe characters")
    if (val != host or not HOSTNAME_RE.fullmatch(val) or val.split(".")[-1].isdigit()
            or val.lower() == "www.microsoft.com"):
        raise ValueError(f"invalid reality_server_name: {val}")
    return val


def validate_server_address(server: Any) -> str:
    if not isinstance(server, str):
        raise ValueError("server must be a string")
    val = server.strip()
    if not val or len(val) > 253 or any(ch.isspace() or ch in "\"'\\/?#[]" for ch in val):
        raise ValueError("invalid server address")
    try:
        ipaddress.ip_address(val)
        return val
    except ValueError:
        pass
    if HOSTNAME_RE.fullmatch(val) or re.fullmatch(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?", val):
        return val
    raise ValueError(f"invalid server host: {val}")


def _validate_user_tag(tag: Any) -> str:
    if not isinstance(tag, str) or not TAG_RE.fullmatch(tag):
        raise ValueError(f"invalid user tag: {tag}")
    return tag


def _owner_active_uuid(users_doc: dict[str, Any]) -> str:
    for user in users_doc.get("users") or []:
        if user.get("tag") == "owner":
            if user.get("enabled") is not True:
                raise ValueError("owner user must stay enabled")
            creds = [c for c in user.get("credentials") or [] if c.get("status") == "active"]
            if len(creds) != 1 or not UUID_RE.fullmatch(str(creds[0].get("uuid") or "")):
                raise ValueError("owner active credential missing or invalid")
            return str(creds[0]["uuid"])
    raise ValueError("owner user missing from users.json")


def _users_summary(users_doc: dict[str, Any]) -> list[dict[str, Any]]:
    rows = []
    for u in users_doc.get("users") or []:
        if not isinstance(u, dict) or not isinstance(u.get("tag"), str):
            continue
        rows.append(
            {
                "tag": u["tag"],
                "user_id": u["user_id"],
                "enabled": bool(u.get("enabled") is True),
                "has_active_credential": any(
                    c.get("status") == "active" for c in (u.get("credentials") or [])
                ),
            }
        )
    rows.sort(key=lambda r: r["tag"])
    return rows


def _generation_dir(tx_dir: Path, name: str) -> Path:
    return tx_dir / name


def _read_generation_meta(gen_dir: Path) -> Optional[dict[str, Any]]:
    meta_path = gen_dir / "meta.json"
    if not meta_path.is_file():
        return None
    try:
        doc = json.loads(meta_path.read_text(encoding="utf-8"))
        return doc if isinstance(doc, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def _bundle_hashes(gen_dir: Path) -> dict[str, str]:
    return {name: _sha256_text((gen_dir / name).read_text(encoding="utf-8")) for name in BUNDLE_MEMBERS}


def _bundle_valid(gen_dir: Path) -> bool:
    for name in BUNDLE_MEMBERS:
        if not (gen_dir / name).is_file():
            return False
    meta = _read_generation_meta(gen_dir)
    if not meta:
        return False
    try:
        if meta.get("hashes") != _bundle_hashes(gen_dir):
            return False
        settings = _parse_settings((gen_dir / "config.toml").read_text(encoding="utf-8"))
        state = json.loads((gen_dir / "state.json").read_text(encoding="utf-8"))
        users = json.loads((gen_dir / "users.json").read_text(encoding="utf-8"))
        cfg_text = (gen_dir / "config.json").read_text(encoding="utf-8")
        cfg = json.loads(cfg_text)
        expected = verify_snapshot.desired(settings, state, users)
        if cfg != expected:
            return False
        node = state.get("node", state)
        if (node.get("node_id") != meta["node_id"] or node.get("instance_id") != meta["instance_id"]
                or meta["config_sha256"] != _sha256_text(cfg_text)
                or meta["config_nonsecret_sha256"] != inspect_snapshot.config_hash(cfg_text)):
            return False
        if inspect_snapshot.config_hash(cfg_text) is None:
            return False
        return True
    except Exception:
        return False


def _save_generation(
    gen_dir: Path,
    *,
    toml_text: str,
    state_text: str,
    users_text: str,
    config_text: str,
    owner_uri_text: str,
    meta: dict[str, Any],
) -> None:
    if gen_dir.exists():
        shutil.rmtree(gen_dir)
    gen_dir.mkdir(parents=True, exist_ok=True)
    _chmod_if_posix(gen_dir, 0o700)
    _atomic_write_text(gen_dir / "config.toml", toml_text, 0o600)
    _atomic_write_text(gen_dir / "state.json", state_text, 0o600)
    _atomic_write_text(gen_dir / "users.json", users_text, 0o600)
    _atomic_write_text(gen_dir / "config.json", config_text, 0o640)
    _atomic_write_text(gen_dir / "owner.uri", owner_uri_text, 0o600)
    meta = {**meta, "hashes": _bundle_hashes(gen_dir)}
    _atomic_write_text(
        gen_dir / "meta.json",
        json.dumps(meta, indent=2, ensure_ascii=False, sort_keys=True) + "\n",
        0o600,
    )


def _read_live_bundle(
    *,
    state_dir: Path,
    config_path: Path,
) -> dict[str, Any]:
    toml_path = state_dir / "config.toml"
    state_path = state_dir / "state.json"
    users_path = state_dir / "users.json"
    uri_path = state_dir / "owner.uri"
    for p in (toml_path, state_path, users_path, config_path, uri_path):
        if not p.is_file():
            raise FileNotFoundError(f"missing required live config file: {p}")
    toml_text = toml_path.read_text(encoding="utf-8")
    state_text = state_path.read_text(encoding="utf-8")
    users_text = users_path.read_text(encoding="utf-8")
    config_text = config_path.read_text(encoding="utf-8")
    owner_uri_text = uri_path.read_text(encoding="utf-8") if uri_path.is_file() else ""
    settings = _parse_settings(toml_text)
    state_doc = json.loads(state_text)
    users_doc = json.loads(users_text)
    node = state_doc.get("node", state_doc) if isinstance(state_doc, dict) else {}
    node_id = node.get("node_id") or settings.get("node_id")
    instance_id = node.get("instance_id")
    nonsecret_sha = inspect_snapshot.config_hash(config_text)
    port = int(settings.get("port") or node.get("port") or 0)
    sni = settings.get("reality_server_name") or node.get("reality_server_name") or ""
    server = settings.get("server") or node.get("server") or ""
    hashes = dict(zip(BUNDLE_MEMBERS, map(_sha256_text, (
        toml_text, state_text, users_text, config_text, owner_uri_text
    ))))
    return {
        "hashes": hashes,
        "revision": _sha256_text(json.dumps(hashes, sort_keys=True)),
        "toml_text": toml_text,
        "state_text": state_text,
        "users_text": users_text,
        "config_text": config_text,
        "owner_uri_text": owner_uri_text,
        "settings": settings,
        "state_doc": state_doc,
        "users_doc": users_doc,
        "node_id": node_id,
        "instance_id": instance_id,
        "port": port,
        "reality_server_name": sni,
        "server": server,
        "config_sha256": _sha256_text(config_text),
        "config_nonsecret_sha256": nonsecret_sha,
        "users_summary": _users_summary(users_doc),
    }


def _install_bundle_to_live(
    gen_dir: Path,
    *,
    state_dir: Path,
    config_path: Path,
    data_dir: Optional[Path] = None,
    runtime_output: Optional[Path] = None,
    accountd_refresh: Optional[Callable[..., None]] = None,
) -> None:
    if not _bundle_valid(gen_dir):
        raise ValueError("invalid transaction bundle")
    _atomic_copy_file(gen_dir / "config.toml", state_dir / "config.toml", 0o600)
    _atomic_copy_file(gen_dir / "state.json", state_dir / "state.json", 0o600)
    _atomic_copy_file(gen_dir / "users.json", state_dir / "users.json", 0o600)
    _atomic_copy_file(gen_dir / "owner.uri", state_dir / "owner.uri", 0o600)
    _atomic_write_text(config_path, (gen_dir / "config.json").read_text(encoding="utf-8"),
                       0o640, service_config=config_path == Path("/etc/sing-box/config.json"))
    if accountd_refresh is not None:
        accountd_refresh(state_dir=state_dir, data_dir=data_dir, output=runtime_output)
    elif os.name != "nt" and hasattr(os, "geteuid") and os.geteuid() == 0:
        unit = Path("/etc/systemd/system/vincula-accountd.service")
        if unit.is_file() and "--runtime /etc/vincula-accountd/runtime.json" in unit.read_text(
            encoding="utf-8", errors="ignore"
        ):
            accountd_runtime.prepare(
                state_dir,
                data_dir or Path("/var/lib/vincula"),
                runtime_output or Path("/etc/vincula-accountd/runtime.json"),
            )


def _default_check_runner(binary_path: Path, staged_config_path: Path) -> tuple[bool, str]:
    if not binary_path.exists():
        return False, f"sing-box binary missing: {binary_path}"
    proc = subprocess.run(
        [str(binary_path), "check", "-c", str(staged_config_path)],
        capture_output=True,
        text=True,
        timeout=15,
    )
    if proc.returncode == 0:
        return True, ""
    detail = (proc.stderr or proc.stdout or "sing-box check failed").strip()
    return False, detail[:300]


def _default_restart_runner(port: int) -> tuple[bool, str]:
    del port
    if os.name == "nt":
        return True, ""
    proc = subprocess.run(
        ["systemctl", "restart", "sing-box.service"],
        capture_output=True,
        text=True,
        timeout=30,
    )
    if proc.returncode == 0:
        return True, ""
    detail = (proc.stderr or proc.stdout or "systemctl restart failed").strip()
    return False, detail[:300]


def _default_health_runner(
    port: int,
    *,
    state_dir: Path,
    config_path: Path,
    binary_path: Path,
    lib_dir: Path,
    accounting_db: Path,
    root: Path,
) -> tuple[bool, str]:
    del port
    if os.name == "nt":
        # Non-Linux unit runs use verify_snapshot configuration/identity verification
        snap = verify_snapshot.build_snapshot(
            state_dir=state_dir,
            config_path=config_path,
            binary_path=binary_path,
            lib_dir=lib_dir,
            accounting_db=accounting_db,
            root=root,
        )
        checks = snap.get("checks") or {}
        if checks.get("configuration", {}).get("state") != "PASS":
            return False, f"configuration check={checks.get('configuration')}"
        if checks.get("identity", {}).get("state") != "PASS":
            return False, f"identity check={checks.get('identity')}"
        return True, ""
    for _ in range(15):
        snap = verify_snapshot.build_snapshot(
            state_dir=state_dir,
            config_path=config_path,
            binary_path=binary_path,
            lib_dir=lib_dir,
            accounting_db=accounting_db,
            root=root,
        )
        checks = snap.get("checks") or {}
        cfg_ok = checks.get("configuration", {}).get("state") == "PASS"
        svc_ok = checks.get("services", {}).get("state") == "PASS"
        lst_ok = checks.get("listeners", {}).get("state") == "PASS"
        if cfg_ok and svc_ok and lst_ok and all(
            checks.get(k, {}).get("state") == "PASS" for k in ("identity", "permissions", "integrity")
        ):
            return True, ""
        time.sleep(1.0)
    return False, "health gate failed: configuration/identity/permissions/integrity/services/listeners did not reach PASS"


def _apply_mutations_to_docs(
    live: dict[str, Any],
    *,
    desired_users: Optional[list[dict[str, Any]]] = None,
    port: Optional[int] = None,
    reality_server_name: Optional[str] = None,
    server: Optional[str] = None,
) -> tuple[dict[str, Any], str, dict[str, Any], dict[str, Any], list[str]]:
    """Build candidate bundle in memory; validate before touching disk."""
    settings = dict(live["settings"])
    state_doc = json.loads(json.dumps(live["state_doc"]))
    users_doc = json.loads(json.dumps(live["users_doc"]))
    node = state_doc.get("node", state_doc)
    node_id = live["node_id"]
    if not node_id or not UUID_RE.fullmatch(str(node_id)):
        raise ValueError("live node_id missing or invalid")

    sni = validate_reality_server_name(live["reality_server_name"])
    if any(source.get(key) != sni for source in (settings, node)
           for key in ("reality_server_name", "reality_handshake_server")):
        raise ValueError("stored REALITY target is missing or inconsistent")
    changed_reconfig: list[str] = []
    clash_port = int(settings.get("clash_api_port") or 9090)

    new_port = live["port"]
    if port is not None:
        new_port = validate_port(port, clash_port=clash_port)
        if new_port != live["port"]:
            changed_reconfig.append("port")
        settings["port"] = str(new_port)
        node["port"] = new_port

    new_sni = live["reality_server_name"]
    if reality_server_name is not None:
        new_sni = validate_reality_server_name(reality_server_name)
        if new_sni != live["reality_server_name"]:
            changed_reconfig.append("reality_server_name")
        settings["reality_server_name"] = new_sni
        settings["reality_handshake_server"] = new_sni
        node["reality_server_name"] = new_sni
        node["reality_handshake_server"] = new_sni

    new_server = live["server"]
    if server is not None:
        new_server = validate_server_address(server)
        if new_server != live["server"]:
            changed_reconfig.append("server")
        settings["server"] = new_server
        node["server"] = new_server

    if desired_users is not None:
        by_tag: dict[str, dict[str, Any]] = {}
        order: list[str] = []
        for u in users_doc.get("users") or []:
            tag = str(u.get("tag") or "")
            if tag:
                by_tag[tag] = u
                order.append(tag)
        now = _utc_now()
        want_by_tag: dict[str, bool] = {}
        for item in desired_users:
            if not isinstance(item, dict):
                raise ValueError("desired user item must be an object")
            tag = _validate_user_tag(item.get("tag"))
            enabled = item.get("enabled")
            if not isinstance(enabled, bool):
                raise ValueError(f"user {tag} enabled must be boolean")
            if tag in want_by_tag:
                raise ValueError(f"duplicate desired user {tag}")
            if set(item) - {"tag", "user_id", "enabled", "display_name", "department", "explicit_remove", "action"}:
                raise ValueError(f"unsupported user fields for {tag}")
            uid = item.get("user_id")
            if uid is not None:
                if not isinstance(uid, str) or not UUID_RE.fullmatch(uid):
                    raise ValueError("invalid user_id")
                if tag in by_tag and by_tag[tag]["user_id"] != uid:
                    raise ValueError(f"user_id mismatch for {tag}")
            elif tag != "owner" and not (item.get("explicit_remove") and tag in by_tag):
                raise ValueError(f"user_id required for {tag}")
            want_by_tag[tag] = enabled

        if "owner" not in want_by_tag or want_by_tag["owner"] is not True:
            raise ValueError("owner user cannot be removed or disabled")

        # Update existing users: only toggle users explicitly included in desired_users;
        # users marked explicit_remove=True in item are disabled cleanly preserving audit history.
        remove_tags = {
            _validate_user_tag(item["tag"])
            for item in desired_users
            if item.get("action") == "remove" or item.get("explicit_remove") is True
        }
        for tag in order:
            if tag in remove_tags:
                if tag == "owner":
                    raise ValueError("owner user cannot be removed")
                by_tag[tag]["enabled"] = False
                for cred in by_tag[tag].get("credentials") or []:
                    if cred.get("status") == "active":
                        cred["status"] = "revoked"
                        cred["revoked_at"] = now
            elif tag in want_by_tag:
                by_tag[tag]["enabled"] = want_by_tag[tag]
                if want_by_tag[tag]:
                    active = [
                        c for c in (by_tag[tag].get("credentials") or []) if c.get("status") == "active"
                    ]
                    if not active:
                        by_tag[tag].setdefault("credentials", []).append(
                            {
                                "credential_id": str(uuid.uuid4()),
                                "node_id": node_id,
                                "uuid": str(uuid.uuid4()),
                                "status": "active",
                                "created_at": now,
                                "revoked_at": None,
                            }
                        )

        # Add brand new desired users not yet present on the node
        for item in desired_users:
            tag = _validate_user_tag(item["tag"])
            if item.get("explicit_remove") is True or item.get("action") == "remove":
                continue
            if tag not in by_tag:
                rec = {
                    "user_id": item["user_id"],
                    "tag": tag,
                    "display_name": str(item.get("display_name") or tag),
                    "department": str(item.get("department") or ""),
                    "enabled": bool(item["enabled"]),
                    "created_at": now,
                    "credentials": [
                        {
                            "credential_id": str(uuid.uuid4()),
                            "node_id": node_id,
                            "uuid": str(uuid.uuid4()),
                            "status": "active",
                            "created_at": now,
                            "revoked_at": None,
                        }
                    ],
                }
                by_tag[tag] = rec
                order.append(tag)

        users_doc["users"] = [by_tag[t] for t in order]
        if len({u["user_id"] for u in users_doc["users"]}) != len(order):
            raise ValueError("duplicate user_id")

    toml_updates: dict[str, Any] = {}
    if port is not None:
        toml_updates["port"] = new_port
    if reality_server_name is not None:
        toml_updates["reality_server_name"] = new_sni
        toml_updates["reality_handshake_server"] = new_sni
    if server is not None:
        toml_updates["server"] = new_server
    new_toml_text = (
        _update_toml_text(live["toml_text"], toml_updates) if toml_updates else live["toml_text"]
    )
    new_settings = _parse_settings(new_toml_text)

    # Render sing-box config via canonical verify_snapshot.desired()
    cfg_doc = verify_snapshot.desired(new_settings, state_doc, users_doc)
    owner_uuid = _owner_active_uuid(users_doc)
    new_uri = _render_vless_uri(
        owner_uuid=owner_uuid,
        server=new_server,
        port=new_port,
        server_name=new_sni,
        public_key=str(node["reality_public_key"]),
        short_id=str(node["reality_short_id"]),
        tag="owner",
    )
    return (
        {
            "toml_text": new_toml_text,
            "state_doc": state_doc,
            "users_doc": users_doc,
            "config_doc": cfg_doc,
            "owner_uri_text": new_uri,
            "port": new_port,
            "reality_server_name": new_sni,
            "server": new_server,
        },
        new_toml_text,
        state_doc,
        users_doc,
        changed_reconfig,
    )


def _client_refresh_hint(
    *,
    changed_fields: list[str],
    port: int,
    reality_server_name: str,
    server: str,
) -> Optional[dict[str, Any]]:
    if not changed_fields:
        return None
    return {
        "changed_fields": list(changed_fields),
        "port": int(port),
        "reality_server_name": reality_server_name,
        "server_fingerprint": "sha256:" + _sha256_text(f"{server}:{port}:{reality_server_name}"),
        "action": "Client connection parameters changed; re-export user link on node via 'vcl user link <tag>'.",
    }


def _boot_id() -> str:
    if sys.platform != "linux":
        return "offline"
    return Path("/proc/sys/kernel/random/boot_id").read_text().strip()


def _arm_watchdog(operation_id: str, seconds: int) -> bool:
    # Transient timer is independent of the SSH session. Old timers identify
    # their own operation and cannot roll back a later candidate.
    result = subprocess.run([
        "systemd-run", "--quiet", "--collect", "--timer-property=AccuracySec=1s",
        f"--on-active={seconds}s", "/usr/local/bin/vcl", "config", "transaction",
        "expire", "--operation-id", operation_id, "--json",
    ], capture_output=True, timeout=10)
    return result.returncode == 0


def _commit_generation(tx_dir: Path) -> None:
    previous = tx_dir / "previous"
    if previous.exists():
        shutil.rmtree(previous)
    os.replace(tx_dir / "current", previous)
    _sync_dir(tx_dir)
    if _fail_stage_hook() == "before_commit":
        raise TransactionCrashInjected("crash before commit")
    os.replace(tx_dir / "staged", tx_dir / "current")
    _sync_dir(tx_dir)
    if _fail_stage_hook() == "after_commit":
        raise TransactionCrashInjected("crash after commit")
    (tx_dir / "active_txn.json").unlink()
    _sync_dir(tx_dir)


def _read_marker(tx_dir: Path) -> dict:
    data = json.loads((tx_dir / "active_txn.json").read_text(encoding="utf-8"))
    if not isinstance(data, dict) or not data.get("operation_id"):
        raise ValueError("corrupt transaction marker")
    return data


def _record_marker(tx_dir: Path, data: dict) -> None:
    _atomic_write_text(tx_dir / "active_txn.json", json.dumps(data, sort_keys=True) + "\n")


def _recovery_source(tx_dir: Path, marker: dict) -> Path:
    current = tx_dir / "current"
    source = current if current.exists() else tx_dir / "previous"
    meta = _read_generation_meta(source) or {}
    committed = (meta.get("generation") == marker.get("target_generation")
                 and meta.get("operation_id") == marker.get("operation_id"))
    if (not _bundle_valid(source) or not (committed or meta.get("generation") == marker.get("from_generation"))
            or any(meta.get(k) != marker.get(k) for k in ("node_id", "instance_id"))):
        raise ValueError("invalid recovery generation")
    return source


def guard_start(*, state_dir: Path, config_path: Path, tx_dir: Path) -> None:
    """ExecStartPre. Never start mixed files or an unconfirmed candidate after reboot."""
    if not (tx_dir / "active_txn.json").exists():
        return
    marker = _read_marker(tx_dir)
    source = _recovery_source(tx_dir, marker)
    if marker.get("boot_id") != _boot_id():
        # Restore before starting. A later recover must still restart and verify.
        _install_bundle_to_live(source, state_dir=state_dir, config_path=config_path)
    live = _read_live_bundle(state_dir=state_dir, config_path=config_path)
    if live["hashes"] == _bundle_hashes(source):
        return
    staged = tx_dir / "staged"
    if (source.name != "current" or marker.get("state") != "ACTIVATING"
            or time.monotonic() >= marker.get("deadline", float("inf")) or not _bundle_valid(staged)
            or live["hashes"] != _bundle_hashes(staged)
            or marker.get("boot_id") != _boot_id()):
        raise ValueError("unverified or incomplete configuration generation")


def _pending_recheck(tx_dir: Path, marker: dict, generation: int) -> dict:
    """Local recovery is complete. Retain a write fence until the client path is confirmed."""
    pending = {**marker, "state": "RECOVERY_PROBE_REQUIRED", "local_generation": generation}
    if pending != marker:
        _record_marker(tx_dir, pending)
    return {
        "schema": SCHEMA, "ok": False, "recovered": False, "status": "PARTIAL",
        "operation_id": marker["operation_id"], "state": pending["state"], "code": pending["state"],
        "generation": generation, "proxy_verification": "REQUIRED",
        "recovery_guidance": "Verify the restored endpoint with vcl-fleet verify-recovery before another write.",
    }


def _recover_locked(
    *,
    state_dir: Path,
    config_path: Path,
    tx_dir: Path,
    data_dir: Optional[Path] = None,
    runtime_output: Optional[Path] = None,
    restart_runner: Optional[Callable[[int], tuple[bool, str]]] = None,
    accountd_refresh: Optional[Callable[..., None]] = None,
    health_runner: Optional[Callable[[int], tuple[bool, str]]] = None,
    binary_path: Path = Path("/usr/local/bin/sing-box"),
    lib_dir: Path = Path("/usr/local/lib/vincula"),
    accounting_db: Path = Path("/var/lib/vincula/accounting.db"),
    root: Path = Path("/"),
) -> dict[str, Any]:
    """Recover cleanly if an interrupted ACTIVATING/ROLLBACK_FAILED marker exists."""
    active_file = tx_dir / "active_txn.json"
    if not active_file.is_file():
        return {"recovered": False, "state": "CLEAN"}
    try:
        marker = json.loads(active_file.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        marker = {"state": "CORRUPT"}

    def failure(code: str, state: str = "PARTIAL") -> dict[str, Any]:
        return {"schema": SCHEMA, "ok": False, "recovered": False, "state": state,
                "status": "PARTIAL", "operation_id": marker.get("operation_id"), "code": code,
                "recovery_guidance": "Keep active_txn.json and generation files. Check services and retry vcl config transaction recover."}

    if not isinstance(marker, dict):
        marker = {}
    if marker.get("state") == "RECOVERY_PROBE_REQUIRED":
        return _pending_recheck(tx_dir, marker, marker["local_generation"])
    if marker.get("state") not in ("ACTIVATING", "ROLLBACK_FAILED", "AWAITING_CONFIRMATION") or not marker.get("operation_id"):
        return failure("INVALID_RECOVERY_MARKER", "UNRECOVERABLE")
    try:
        gen_dir = _recovery_source(tx_dir, marker)
    except ValueError:
        return failure("INVALID_RECOVERY_BUNDLE", "UNRECOVERABLE")
    chosen_name = gen_dir.name
    meta = _read_generation_meta(gen_dir) or {}
    try:
        _install_bundle_to_live(
            gen_dir, state_dir=state_dir, config_path=config_path, data_dir=data_dir,
            runtime_output=runtime_output, accountd_refresh=accountd_refresh,
        )
        port = int(meta["port"])
        if not (restart_runner or _default_restart_runner)(port)[0]:
            return failure("RECOVERY_RESTART_FAILED")
        healthy, _ = health_runner(port) if health_runner else _default_health_runner(
            port, state_dir=state_dir, config_path=config_path, binary_path=binary_path,
            lib_dir=lib_dir, accounting_db=accounting_db, root=root,
        )
        if not healthy or _read_live_bundle(state_dir=state_dir, config_path=config_path)["hashes"] != meta["hashes"]:
            return failure("RECOVERY_HEALTH_FAILED")
        if chosen_name == "previous":
            os.replace(gen_dir, tx_dir / "current")
        shutil.rmtree(tx_dir / "staged", ignore_errors=True)
        if "deadline" in marker:
            return _pending_recheck(tx_dir, marker, meta["generation"])
        active_file.unlink()
        _sync_dir(tx_dir)
    except (OSError, ValueError, KeyError, RuntimeError, subprocess.SubprocessError):
        return failure("RECOVERY_FAILED")
    return {
        "recovered": True,
        "state": "RECOVERED",
        "operation_id": marker["operation_id"],
        "proxy_verification": "REQUIRED",
        "restored_from": chosen_name,
        "generation": meta.get("generation"),
        "config_nonsecret_sha256": meta.get("config_nonsecret_sha256"),
    }


def recover_if_needed(*, tx_dir: Path, **kwargs: Any) -> dict[str, Any]:
    with _tx_lock(tx_dir):
        return _recover_locked(tx_dir=tx_dir, **kwargs)


def transaction_status(
    *,
    state_dir: Path = Path("/etc/vincula"),
    config_path: Path = Path("/etc/sing-box/config.json"),
    tx_dir: Path = Path("/var/lib/vincula/transactions"),
) -> dict[str, Any]:
    live = _read_live_bundle(state_dir=state_dir, config_path=config_path)
    cur_meta = _read_generation_meta(_generation_dir(tx_dir, "current"))
    prev_meta = _read_generation_meta(_generation_dir(tx_dir, "previous"))
    active_file = tx_dir / "active_txn.json"
    active_txn = None
    if active_file.is_file():
        try:
            active_txn = json.loads(active_file.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            active_txn = {"state": "CORRUPT"}
    return {
        "schema": SCHEMA,
        "build_id": BUILD_ID,
        "node_id": live["node_id"],
        "instance_id": live["instance_id"],
        "port": live["port"],
        "reality_server_name": live["reality_server_name"],
        "server_fingerprint": "sha256:" + _sha256_text(str(live["server"])),
        "config_nonsecret_sha256": live["config_nonsecret_sha256"],
        "users": live["users_summary"],
        "current_generation": (cur_meta or {}).get("generation", 1),
        "revision": live["revision"],
        "previous_lkg_generation": (prev_meta or {}).get("generation"),
        "pending_transaction": active_txn,
        "last_operation": (cur_meta or {}).get("receipt"),
        "last_recovery_id": (cur_meta or {}).get("last_recovery_id"),
    }


def finalize_transaction(
    *, operation_id: str, decision: str, state_dir: Path, config_path: Path, tx_dir: Path,
    binary_path: Path = Path("/usr/local/bin/sing-box"), lib_dir: Path = Path("/usr/local/lib/vincula"),
    accounting_db: Path = Path("/var/lib/vincula/accounting.db"), root: Path = Path("/"),
    restart_runner=None, health_runner=None,
) -> tuple[int, dict]:
    """Confirm a probed candidate, explicitly abort, or expire it locally."""
    with _tx_lock(tx_dir):
        stale = {"schema": SCHEMA, "operation_id": operation_id, "ok": False, "status": "PLAN_STALE"}
        current = _read_generation_meta(tx_dir / "current") or {}
        if not (tx_dir / "active_txn.json").exists():
            if (decision == "confirm" and current.get("operation_id") == operation_id
                    and _bundle_valid(tx_dir / "current") and current.get("receipt")):
                return EXIT_OK, current["receipt"]
            if decision == "expire":
                return EXIT_OK, {"status": "CLEAN"}
            return EXIT_PLAN_STALE, stale
        marker = _read_marker(tx_dir)
        if marker["operation_id"] != operation_id:
            return EXIT_PLAN_STALE, stale
        if decision == "confirm-recovery":
            if marker.get("state") != "RECOVERY_PROBE_REQUIRED":
                return EXIT_PLAN_STALE, stale
            source = _recovery_source(tx_dir, marker)
            live = _read_live_bundle(state_dir=state_dir, config_path=config_path)
            if (source != tx_dir / "current" or current.get("generation") != marker["local_generation"]
                    or live["hashes"] != current.get("hashes")):
                return EXIT_PLAN_STALE, stale
            healthy, _ = health_runner(live["port"]) if health_runner else _default_health_runner(
                live["port"], state_dir=state_dir, config_path=config_path, binary_path=binary_path,
                lib_dir=lib_dir, accounting_db=accounting_db, root=root)
            if not healthy:
                return EXIT_PARTIAL, _pending_recheck(tx_dir, marker, marker["local_generation"])
            # A new plan after recovery must not collide with a partially completed attempt.
            _atomic_write_text(source / "meta.json", json.dumps({**current, "last_recovery_id": operation_id}) + "\n")
            (tx_dir / "active_txn.json").unlink()
            _sync_dir(tx_dir)
            committed = current.get("operation_id") == operation_id
            if committed and current.get("receipt"):
                return EXIT_OK, current["receipt"]
            return EXIT_ROLLED_BACK, {"schema": SCHEMA, "ok": False, "operation_id": operation_id,
                                      "status": "ROLLED_BACK", "lkg_restored": True,
                                      "generation": current["generation"], "proxy_verification": "CONFIRMED",
                                      "active_config_nonsecret_sha256": live["config_nonsecret_sha256"]}
        if decision not in ("confirm", "abort", "expire"):
            return EXIT_PLAN_STALE, stale
        same_boot = marker.get("boot_id") == _boot_id()
        expired = not same_boot or time.monotonic() >= marker.get("deadline", 0)
        if decision == "expire" and not expired:
            return EXIT_PLAN_STALE, stale
        if decision == "confirm" and not expired and marker.get("state") == "AWAITING_CONFIRMATION":
            staged = tx_dir / "staged"
            meta = _read_generation_meta(staged) or {}
            live = _read_live_bundle(state_dir=state_dir, config_path=config_path)
            if (meta.get("operation_id") != operation_id or not _bundle_valid(staged)
                    or meta.get("hashes") != live["hashes"] or not meta.get("receipt")
                    or _recovery_source(tx_dir, marker) != tx_dir / "current"):
                return EXIT_PLAN_STALE, stale
            healthy, _ = health_runner(live["port"]) if health_runner else _default_health_runner(
                live["port"], state_dir=state_dir, config_path=config_path, binary_path=binary_path,
                lib_dir=lib_dir, accounting_db=accounting_db, root=root)
            if healthy and time.monotonic() < marker["deadline"]:
                _commit_generation(tx_dir)
                return EXIT_OK, meta["receipt"]
        restored = _recover_locked(state_dir=state_dir, config_path=config_path, tx_dir=tx_dir,
                                   binary_path=binary_path, lib_dir=lib_dir, accounting_db=accounting_db,
                                   root=root, restart_runner=restart_runner, health_runner=health_runner)
        if not restored["recovered"]:
            return EXIT_PARTIAL, restored
        if restored["generation"] == marker.get("target_generation"):
            return EXIT_OK, current["receipt"]
        return EXIT_ROLLED_BACK, {**restored, "schema": SCHEMA, "ok": False, "status": "ROLLED_BACK",
                                  "code": "CONFIRMATION_EXPIRED" if expired else "CONFIRMATION_FAILED"}


def _fail_stage_hook() -> str:
    return os.environ.get("VCL_TX_FAIL_STAGE", "").strip()


def apply_transaction(
    *,
    spec: dict[str, Any],
    state_dir: Path = Path("/etc/vincula"),
    config_path: Path = Path("/etc/sing-box/config.json"),
    binary_path: Path = Path("/usr/local/bin/sing-box"),
    lib_dir: Path = Path("/usr/local/lib/vincula"),
    accounting_db: Path = Path("/var/lib/vincula/accounting.db"),
    tx_dir: Path = Path("/var/lib/vincula/transactions"),
    root: Path = Path("/"),
    data_dir: Optional[Path] = None,
    runtime_output: Optional[Path] = None,
    check_runner: Optional[Callable[[Path], tuple[bool, str]]] = None,
    restart_runner: Optional[Callable[[int], tuple[bool, str]]] = None,
    health_runner: Optional[Callable[[int], tuple[bool, str]]] = None,
    accountd_refresh: Optional[Callable[..., None]] = None,
    lock_timeout: float = 5.0,
    watchdog: Optional[Callable[[str, int], bool]] = None,
) -> tuple[int, dict[str, Any]]:
    """Execute staged -> validate -> check -> activate -> health-gate -> LKG commit."""
    operation_id = str(spec.get("operation_id") or uuid.uuid4())
    try:
        with _tx_lock(tx_dir, timeout=lock_timeout):
            if not re.fullmatch(r"[A-Za-z0-9._-]{1,100}", operation_id):
                return EXIT_INVALID, {"ok": False, "status": "FAILED", "code": "INVALID_OPERATION_ID"}
            window = spec.get("confirmation_timeout")
            if window is not None and (type(window) is not int or not 30 <= window <= 300):
                return EXIT_INVALID, {"ok": False, "status": "FAILED", "code": "INVALID_CONFIRMATION_TIMEOUT"}
            current = _read_generation_meta(tx_dir / "current") or {}
            if current.get("operation_id") == operation_id and current.get("receipt"):
                if (tx_dir / "active_txn.json").exists() or not _bundle_valid(tx_dir / "current"):
                    return EXIT_PARTIAL, {"ok": False, "operation_id": operation_id, "status": "PARTIAL",
                                          "code": "RECOVERY_REQUIRED"}
                if current.get("request_digest") != _sha256_text(json.dumps(spec, sort_keys=True)):
                    return EXIT_PLAN_STALE, {"ok": False, "operation_id": operation_id, "status": "PLAN_STALE",
                                             "code": "OPERATION_ID_REUSED"}
                return EXIT_OK, current["receipt"]
            if (tx_dir / "active_txn.json").exists():
                marker = _read_marker(tx_dir)
                if marker.get("state") == "AWAITING_CONFIRMATION":
                    return EXIT_BUSY, {"ok": False, "operation_id": marker["operation_id"],
                                       "status": "AWAITING_CONFIRMATION", "code": "PENDING_TRANSACTION"}
            recovery = _recover_locked(
                state_dir=state_dir,
                config_path=config_path,
                tx_dir=tx_dir,
                data_dir=data_dir,
                runtime_output=runtime_output,
                restart_runner=restart_runner,
                accountd_refresh=accountd_refresh, health_runner=health_runner,
                binary_path=binary_path, lib_dir=lib_dir, accounting_db=accounting_db, root=root,
            )
            if recovery["state"] not in ("CLEAN", "RECOVERED"):
                return EXIT_PARTIAL, recovery
            live = _read_live_bundle(state_dir=state_dir, config_path=config_path)

            cur_dir = tx_dir / "current"
            cur_meta = _read_generation_meta(cur_dir)
            cur_gen = int((cur_meta or {}).get("generation", 1))
            prev_meta = _read_generation_meta(_generation_dir(tx_dir, "previous"))
            prev_gen = (prev_meta or {}).get("generation")

            # Step 1: Precondition enforcement (zero mutation on mismatch)
            exp_nid = spec.get("expected_node_id")
            exp_iid = spec.get("expected_instance_id")
            exp_cfg = spec.get("expected_config_nonsecret_sha256")
            exp_gen = spec.get("expected_generation")
            stale_reasons: list[str] = []
            if exp_nid and exp_nid != live["node_id"]:
                stale_reasons.append(f"node_id mismatch: expected {exp_nid}, got {live['node_id']}")
            if exp_iid and exp_iid != live["instance_id"]:
                stale_reasons.append(f"instance_id mismatch: expected {exp_iid}, got {live['instance_id']}")
            if exp_cfg and exp_cfg != live["config_nonsecret_sha256"]:
                stale_reasons.append(
                    f"config_nonsecret_sha256 drifted: expected {exp_cfg}, got {live['config_nonsecret_sha256']}"
                )
            if exp_gen is not None and int(exp_gen) != cur_gen:
                stale_reasons.append(f"generation mismatch: expected {exp_gen}, got {cur_gen}")
            if "expected_recovery_id" in spec and spec["expected_recovery_id"] != (cur_meta or {}).get("last_recovery_id"):
                stale_reasons.append("a recovery intervened")
            if spec.get("expected_revision") is not None and spec["expected_revision"] != live["revision"]:
                stale_reasons.append("live bundle changed")
            if stale_reasons:
                return EXIT_PLAN_STALE, {
                    "schema": SCHEMA,
                    "ok": False,
                    "status": "PLAN_STALE",
                    "code": "PLAN_STALE",
                    "stage": "precondition",
                    "operation_id": operation_id,
                    "detail": "; ".join(stale_reasons),
                    "observed": {
                        "node_id": live["node_id"],
                        "instance_id": live["instance_id"],
                        "generation": cur_gen,
                        "config_nonsecret_sha256": live["config_nonsecret_sha256"],
                    },
                    "recovered_from_crash": bool(recovery.get("recovered")),
                }

            # Step 2: Generate & validate candidate bundle in memory
            try:
                unknown = set(spec) - {"confirmation_timeout", "operation_id", "expected_node_id", "expected_instance_id",
                                       "expected_config_nonsecret_sha256", "expected_generation", "expected_revision",
                                       "expected_recovery_id",
                                       "users", "port", "reality_server_name", "server"}
                if unknown:
                    raise ValueError("unsupported transaction fields")
                if (live["settings"].get("project_version") != NODE_VERSION or
                        live["state_doc"].get("project_version") != NODE_VERSION or
                        (state_dir / "VERSION").read_text(encoding="utf-8").strip() != NODE_VERSION):
                    raise ValueError("UNSUPPORTED: incompatible Node version")
                if json.loads(live["config_text"]) != verify_snapshot.desired(
                    live["settings"], live["state_doc"], live["users_doc"]
                ):
                    raise ValueError("live configuration is inconsistent")
                candidate, new_toml_text, new_state_doc, new_users_doc, changed_reconfig = _apply_mutations_to_docs(
                    live,
                    desired_users=spec.get("users"),
                    port=spec.get("port"),
                    reality_server_name=spec.get("reality_server_name"),
                    server=spec.get("server"),
                )
                new_config_text = json.dumps(candidate["config_doc"], indent=2, ensure_ascii=False) + "\n"
                new_nonsecret = inspect_snapshot.config_hash(new_config_text)
                if new_nonsecret is None:
                    raise ValueError("generated config failed managed-config/v1 projection")
            except (ValueError, TypeError, KeyError) as exc:
                return EXIT_INVALID, {
                    "schema": SCHEMA,
                    "ok": False,
                    "status": "FAILED",
                    "code": "CONFIG_INVALID",
                    "stage": "validate",
                    "operation_id": operation_id,
                    "detail": str(exc),
                    "changed": False,
                    "restarted": False,
                    "config_nonsecret_sha256": live["config_nonsecret_sha256"],
                    "recovered_from_crash": bool(recovery.get("recovered")),
                }

            new_state_text = json.dumps(new_state_doc, indent=2, ensure_ascii=False) + "\n"
            new_users_text = json.dumps(new_users_doc, indent=2, ensure_ascii=False) + "\n"
            new_summary = _users_summary(new_users_doc)

            # Step 3: NOOP fast path (preserve file mtimes/hashes and skip restarts)
            if (
                new_nonsecret == live["config_nonsecret_sha256"]
                and not changed_reconfig
                and new_users_doc == live["users_doc"]
                and candidate["owner_uri_text"] == live["owner_uri_text"]
            ):
                return EXIT_OK, {
                    "schema": SCHEMA,
                    "ok": True,
                    "status": "NOOP",
                    "operation_id": operation_id,
                    "node_id": live["node_id"],
                    "instance_id": live["instance_id"],
                    "changed": False,
                    "restarted": False,
                    "generation": cur_gen,
                    "lkg_generation": prev_gen,
                    "config_nonsecret_sha256": live["config_nonsecret_sha256"],
                    "port": live["port"],
                    "reality_server_name": live["reality_server_name"],
                    "users": live["users_summary"],
                    "revision": live["revision"],
                    "client_refresh_required": False,
                    "recovered_from_crash": bool(recovery.get("recovered")),
                }

            # Check both filesystems before writing a candidate or replacing the LKG.
            required = sum(len(t.encode("utf-8")) for t in (
                new_toml_text, new_state_text, new_users_text, new_config_text, candidate["owner_uri_text"],
                live["toml_text"], live["state_text"], live["users_text"], live["config_text"], live["owner_uri_text"],
            )) * 2 + 1024 * 1024
            if any(shutil.disk_usage(p).free < required for p in (state_dir, config_path.parent, tx_dir)):
                return EXIT_INVALID, {"ok": False, "status": "FAILED", "code": "INSUFFICIENT_SPACE",
                                      "operation_id": operation_id, "changed": False, "restarted": False}

            # Step 4: Stage candidate generation
            next_gen = cur_gen + 1
            staged_dir = _generation_dir(tx_dir, "staged")
            staged_meta = {
                "schema": SCHEMA,
                "generation": next_gen,
                "operation_id": operation_id,
                "request_digest": _sha256_text(json.dumps(spec, sort_keys=True)),
                "created_at": _utc_now(),
                "node_id": live["node_id"],
                "instance_id": live["instance_id"],
                "port": candidate["port"],
                "reality_server_name": candidate["reality_server_name"],
                "server_fingerprint": "sha256:" + _sha256_text(str(candidate["server"])),
                "config_sha256": _sha256_text(new_config_text),
                "config_nonsecret_sha256": new_nonsecret,
                "users_summary": new_summary,
            }
            _save_generation(
                staged_dir,
                toml_text=new_toml_text,
                state_text=new_state_text,
                users_text=new_users_text,
                config_text=new_config_text,
                owner_uri_text=candidate["owner_uri_text"],
                meta=staged_meta,
            )

            # Step 5: sing-box check on staged config (zero activation on failure)
            fail_stage = _fail_stage_hook()
            if fail_stage == "check":
                chk_ok, chk_detail = False, "injected sing-box check failure"
            elif check_runner is not None:
                chk_ok, chk_detail = check_runner(staged_dir / "config.json")
            else:
                chk_ok, chk_detail = _default_check_runner(binary_path, staged_dir / "config.json")
            if not chk_ok:
                shutil.rmtree(staged_dir, ignore_errors=True)
                return EXIT_INVALID, {
                    "schema": SCHEMA,
                    "ok": False,
                    "status": "FAILED",
                    "code": "SING_BOX_CHECK_FAILED",
                    "stage": "check",
                    "operation_id": operation_id,
                    "detail": chk_detail,
                    "changed": False,
                    "restarted": False,
                    "generation": cur_gen,
                    "config_nonsecret_sha256": live["config_nonsecret_sha256"],
                    "recovered_from_crash": bool(recovery.get("recovered")),
                }

            if cur_meta is None or cur_meta.get("hashes") != live["hashes"]:
                cur_meta = {
                    "schema": SCHEMA,
                    "generation": cur_gen,
                    "operation_id": "baseline",
                    "created_at": _utc_now(),
                    "node_id": live["node_id"],
                    "instance_id": live["instance_id"],
                    "port": live["port"],
                    "reality_server_name": live["reality_server_name"],
                    "server_fingerprint": "sha256:" + _sha256_text(str(live["server"])),
                    "config_sha256": live["config_sha256"],
                    "config_nonsecret_sha256": live["config_nonsecret_sha256"],
                    "users_summary": live["users_summary"],
                }
                _save_generation(
                    cur_dir,
                    toml_text=live["toml_text"],
                    state_text=live["state_text"],
                    users_text=live["users_text"],
                    config_text=live["config_text"],
                    owner_uri_text=live["owner_uri_text"],
                    meta=cur_meta,
                )
            if not _bundle_valid(cur_dir) or not _bundle_valid(staged_dir):
                return EXIT_INVALID, {"ok": False, "status": "FAILED", "code": "INVALID_BUNDLE",
                                      "operation_id": operation_id, "changed": False, "restarted": False}
            # Step 6: Record ACTIVATING marker & atomically install live bundle
            active_file = tx_dir / "active_txn.json"
            marker = {
                "schema": SCHEMA, "state": "ACTIVATING", "operation_id": operation_id,
                "node_id": live["node_id"], "instance_id": live["instance_id"],
                "from_generation": cur_gen, "target_generation": next_gen,
                "started_at": _utc_now(), "boot_id": _boot_id(),
            }
            if window is not None:
                marker["deadline"] = time.monotonic() + window
                if not (watchdog or _arm_watchdog)(operation_id, window):
                    return EXIT_INVALID, {"status": "FAILED", "code": "WATCHDOG_UNAVAILABLE",
                                          "ok": False, "changed": False, "restarted": False}
            _record_marker(tx_dir, marker)

            if fail_stage == "mid_activate":
                # Simulate mid-activation crash after writing partial live file
                _atomic_copy_file(staged_dir / "config.toml", state_dir / "config.toml", 0o600)
                raise TransactionCrashInjected("injected crash during atomic activation")

            _install_bundle_to_live(
                staged_dir,
                state_dir=state_dir,
                config_path=config_path,
                data_dir=data_dir,
                runtime_output=runtime_output,
                accountd_refresh=accountd_refresh,
            )

            # Step 7: Restart/reload service & verify health gate
            if restart_runner is not None:
                rst_ok, rst_detail = restart_runner(candidate["port"])
            else:
                rst_ok, rst_detail = _default_restart_runner(candidate["port"])

            if not rst_ok:
                hg_ok, hg_detail = False, f"service restart failed: {rst_detail}"
            elif fail_stage == "health_gate":
                hg_ok, hg_detail = False, "injected post-activation health gate failure"
            elif health_runner is not None:
                hg_ok, hg_detail = health_runner(candidate["port"])
            else:
                hg_ok, hg_detail = _default_health_runner(
                    candidate["port"],
                    state_dir=state_dir,
                    config_path=config_path,
                    binary_path=binary_path,
                    lib_dir=lib_dir,
                    accounting_db=accounting_db,
                    root=root,
                )

            if not hg_ok:
                # Automatic rollback to LKG (`current`, which was not overwritten yet)
                _install_bundle_to_live(
                    cur_dir,
                    state_dir=state_dir,
                    config_path=config_path,
                    data_dir=data_dir,
                    runtime_output=runtime_output,
                    accountd_refresh=accountd_refresh,
                )
                if restart_runner is not None:
                    rb_rst_ok, rb_rst_detail = restart_runner(live["port"])
                else:
                    rb_rst_ok, rb_rst_detail = _default_restart_runner(live["port"])
                if not rb_rst_ok:
                    rb_hg_ok, rb_hg_detail = False, f"rollback restart failed: {rb_rst_detail}"
                elif fail_stage == "rollback_health":
                    rb_hg_ok, rb_hg_detail = False, "injected rollback health gate failure"
                elif health_runner is not None:
                    rb_hg_ok, rb_hg_detail = health_runner(live["port"])
                else:
                    rb_hg_ok, rb_hg_detail = _default_health_runner(
                        live["port"],
                        state_dir=state_dir,
                        config_path=config_path,
                        binary_path=binary_path,
                        lib_dir=lib_dir,
                        accounting_db=accounting_db,
                        root=root,
                    )
                if rb_hg_ok:
                    shutil.rmtree(staged_dir, ignore_errors=True)
                    if window is not None:
                        return EXIT_PARTIAL, _pending_recheck(tx_dir, marker, cur_gen)
                    active_file.unlink(missing_ok=True)
                    return EXIT_ROLLED_BACK, {
                        "schema": SCHEMA,
                        "ok": False,
                        "status": "ROLLED_BACK",
                        "code": "HEALTH_GATE_FAILED_ROLLED_BACK",
                        "stage": "health_gate",
                        "operation_id": operation_id,
                        "detail": hg_detail,
                        "lkg_restored": True,
                        "generation": cur_gen,
                        "lkg_generation": cur_gen,
                        "active_config_nonsecret_sha256": live["config_nonsecret_sha256"],
                        "port": live["port"],
                        "reality_server_name": live["reality_server_name"],
                        "recovered_from_crash": bool(recovery.get("recovered")),
                    }
                _atomic_write_text(
                    active_file,
                    json.dumps(
                        {
                            **marker,
                            "state": "ROLLBACK_FAILED",
                            "detail": "rollback health verification failed",
                            "failed_at": _utc_now(),
                        },
                        indent=2,
                    )
                    + "\n",
                    0o600,
                )
                return EXIT_PARTIAL, {
                    "schema": SCHEMA,
                    "ok": False,
                    "status": "PARTIAL",
                    "code": "ROLLBACK_FAILED",
                    "stage": "rollback",
                    "operation_id": operation_id,
                    "detail": f"activation failed ({hg_detail}); rollback verification failed ({rb_hg_detail})",
                    "lkg_restored": False,
                    "generation": cur_gen,
                    "recovery_guidance": (
                        f"Run 'vcl config transaction recover' or inspect {cur_dir} and systemd units."
                    ),
                    "recovered_from_crash": bool(recovery.get("recovered")),
                }

            # Commit only after the required local and external checks.
            hint = _client_refresh_hint(
                changed_fields=changed_reconfig,
                port=candidate["port"],
                reality_server_name=candidate["reality_server_name"],
                server=candidate["server"],
            )
            receipt = {
                "schema": SCHEMA,
                "ok": True,
                "status": "SUCCEEDED",
                "operation_id": operation_id,
                "node_id": live["node_id"],
                "instance_id": live["instance_id"],
                "changed": True,
                "restarted": True,
                "generation": next_gen,
                "lkg_generation": cur_gen,
                "config_nonsecret_sha256": new_nonsecret,
                "port": candidate["port"],
                "reality_server_name": candidate["reality_server_name"],
                "server_fingerprint": "sha256:" + _sha256_text(str(candidate["server"])),
                "users": new_summary,
                "revision": _read_live_bundle(state_dir=state_dir, config_path=config_path)["revision"],
                "client_refresh_required": bool(changed_reconfig),
                "client_refresh_hint": hint,
                "recovered_from_crash": bool(recovery.get("recovered")),
            }
            meta = _read_generation_meta(staged_dir)
            if not meta or _read_live_bundle(state_dir=state_dir, config_path=config_path)["hashes"] != meta["hashes"]:
                raise ValueError("candidate changed during activation")
            if window is not None:
                receipt["proxy_verification"] = "CONFIRMED"
            _atomic_write_text(staged_dir / "meta.json", json.dumps({**meta, "receipt": receipt}) + "\n")
            if window is not None:
                _record_marker(tx_dir, {**marker, "state": "AWAITING_CONFIRMATION"})
                return EXIT_OK, {"schema": SCHEMA, "status": "AWAITING_CONFIRMATION",
                                 "operation_id": operation_id, "node_id": live["node_id"],
                                 "instance_id": live["instance_id"], "generation": next_gen}
            _commit_generation(tx_dir)
            return EXIT_OK, receipt
    except TimeoutError as exc:
        return EXIT_BUSY, {
            "schema": SCHEMA,
            "ok": False,
            "status": "FAILED",
            "code": "LOCK_BUSY",
            "stage": "lock",
            "operation_id": operation_id,
            "detail": str(exc),
        }

    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as exc:
        pending = (tx_dir / "active_txn.json").exists()
        return (EXIT_PARTIAL if pending else EXIT_INVALID), {
            "schema": SCHEMA, "ok": False, "status": "PARTIAL" if pending else "FAILED",
            "code": "ACTIVATION_INTERRUPTED" if pending else "PREPARATION_FAILED",
            "operation_id": operation_id, "detail": type(exc).__name__,
            "recovery_guidance": "Inspect transaction status and recover before retrying." if pending else None,
        }


def main(argv: Optional[list[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Vincula Node config transaction manager")
    sub = parser.add_subparsers(dest="subcommand")

    for name in ("status", "recover", "apply", "confirm", "abort", "expire", "confirm-recovery", "guard-start"):
        p = sub.add_parser(name)
        p.add_argument("--state-dir", type=Path, default=Path(os.environ.get("VCL_STATE_DIR", "/etc/vincula")))
        p.add_argument("--config-path", type=Path, default=Path(os.environ.get("VCL_CONFIG_FILE", "/etc/sing-box/config.json")))
        p.add_argument("--binary-path", type=Path, default=Path(os.environ.get("VCL_SING_BOX_BIN", "/usr/local/bin/sing-box")))
        p.add_argument("--lib-dir", type=Path, default=Path(os.environ.get("VCL_LIB_DIR", "/usr/local/lib/vincula")))
        p.add_argument("--accounting-db", type=Path, default=Path(os.environ.get("VCL_ACCOUNTING_DB_FILE", "/var/lib/vincula/accounting.db")))
        p.add_argument("--tx-dir", type=Path, default=Path(os.environ.get("VCL_TX_DIR", "/var/lib/vincula/transactions")))
        p.add_argument("--json", action="store_true", dest="as_json")
        if name in ("confirm", "abort", "expire", "confirm-recovery"):
            p.add_argument("--operation-id", required=True)
        if name == "apply":
            p.add_argument("--spec-json", help="Inline JSON transaction spec")
            p.add_argument("--spec-file", type=Path, help="Path to JSON transaction spec")
            p.add_argument("--port", type=int)
            p.add_argument("--reality-server-name")
            p.add_argument("--server")
            p.add_argument("--operation-id")
            p.add_argument("--expected-node-id")
            p.add_argument("--expected-instance-id")
            p.add_argument("--expected-config-hash")

    args = parser.parse_args(argv)
    if args.subcommand == "guard-start":
        guard_start(state_dir=args.state_dir, config_path=args.config_path, tx_dir=args.tx_dir)
        return EXIT_OK
    if args.subcommand in ("confirm", "abort", "expire", "confirm-recovery"):
        rc, doc = finalize_transaction(
            operation_id=args.operation_id, decision=args.subcommand, state_dir=args.state_dir,
            config_path=args.config_path, tx_dir=args.tx_dir, binary_path=args.binary_path,
            lib_dir=args.lib_dir, accounting_db=args.accounting_db,
        )
        sys.stdout.write(json.dumps(doc) + "\n")
        return EXIT_OK if args.subcommand == "expire" and rc == EXIT_ROLLED_BACK else rc
    if args.subcommand == "status":
        doc = transaction_status(state_dir=args.state_dir, config_path=args.config_path, tx_dir=args.tx_dir)
        sys.stdout.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
        return EXIT_OK
    if args.subcommand == "recover":
        doc = recover_if_needed(state_dir=args.state_dir, config_path=args.config_path, tx_dir=args.tx_dir,
                                binary_path=args.binary_path, lib_dir=args.lib_dir, accounting_db=args.accounting_db)
        sys.stdout.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
        return EXIT_OK if doc.get("state") in ("CLEAN", "RECOVERED") else EXIT_PARTIAL
    if args.subcommand == "apply":
        spec: dict[str, Any] = {}
        if args.spec_file:
            spec = json.loads(args.spec_file.read_text(encoding="utf-8"))
        elif args.spec_json:
            spec = json.loads(args.spec_json)
        if args.port is not None:
            spec["port"] = args.port
        if args.reality_server_name is not None:
            spec["reality_server_name"] = args.reality_server_name
        if args.server is not None:
            spec["server"] = args.server
        if args.operation_id is not None:
            spec["operation_id"] = args.operation_id
        if args.expected_node_id is not None:
            spec["expected_node_id"] = args.expected_node_id
        if args.expected_instance_id is not None:
            spec["expected_instance_id"] = args.expected_instance_id
        if args.expected_config_hash is not None:
            spec["expected_config_nonsecret_sha256"] = args.expected_config_hash
        if spec.get("confirmation_timeout") is None:
            spec["confirmation_timeout"] = 120
        rc, doc = apply_transaction(
            spec=spec,
            state_dir=args.state_dir,
            config_path=args.config_path,
            binary_path=args.binary_path,
            lib_dir=args.lib_dir,
            accounting_db=args.accounting_db,
            tx_dir=args.tx_dir,
        )
        sys.stdout.write(json.dumps(doc, indent=2, ensure_ascii=False) + "\n")
        return rc
    parser.print_help()
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
