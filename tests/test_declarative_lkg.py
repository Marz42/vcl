#!/usr/bin/env python3
"""Tests for 0.6.0 F06-02/03, AC-6.0-01..09:
Authoritative Desired State, 6-state Diff, Plan/Approve/Precondition (PLAN_STALE),
Node Config Transaction & LKG Rollback, Crash Recovery, and R-03 Typed Reconfiguration.
"""

from __future__ import annotations

import hashlib
import importlib.machinery
import importlib.util
import io
import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest
import uuid
from contextlib import redirect_stdout
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent


def _load_mod(name: str, rel: str):
    path = ROOT / rel
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None:
        loader = importlib.machinery.SourceFileLoader(name, str(path))
        spec = importlib.util.spec_from_loader(name, loader)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"cannot load {path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


fleet = _load_mod("vincula_fleet_decl_test", "lib/vincula-fleet.py")
config_tx = _load_mod("vincula_config_tx_test", "lib/config_transaction.py")
declarative = _load_mod("vincula_declarative_test", "lib/declarative.py")
inspect_snap = _load_mod("vincula_inspect_decl_test", "lib/inspect_snapshot.py")
verify_snap = _load_mod("vincula_verify_decl_test", "lib/verify_snapshot.py")
ui_server = _load_mod("vincula_ui_decl_test", "lib/vincula-ui/server.py")
ui_server.set_fleet_module(fleet)

FAKE_ED25519_PUB = (
    "ssh-ed25519 "
    "AAAAC3NzaC1lZDI1NTE5AAAAIMockTestKeyMaterialForVinculaUnitTestsOnly01"
)


def _create_node_fixture(
    root: Path,
    *,
    node_id: str,
    instance_id: str,
    server: str = "203.0.113.10",
    port: int = 443,
    sni: str = "www.cloudflare.com",
    extra_users: list[dict] | None = None,
) -> dict[str, Path]:
    state_dir = root / "etc" / "vincula"
    cfg_dir = root / "etc" / "sing-box"
    tx_dir = root / "var" / "lib" / "vincula" / "transactions"
    lib_dir = root / "usr" / "local" / "lib" / "vincula"
    bin_path = root / "usr" / "local" / "bin" / "sing-box"
    acc_db = root / "var" / "lib" / "vincula" / "accounting.db"
    for d in (state_dir, cfg_dir, tx_dir, lib_dir, bin_path.parent, acc_db.parent):
        d.mkdir(parents=True, exist_ok=True)

    owner_uuid = "11111111-1111-4111-8111-111111111111"
    owner_uid = "22222222-2222-4222-8222-222222222222"
    priv_key = "cPrivKeyMock000000000000000000000000000000A"
    pub_key = "cPubKeyMock0000000000000000000000000000000B"
    short_id = "abcd1234"
    clash_secret = "mock-clash-secret-123"

    settings_text = "\n".join(
        [
            'project_version = "0.6.0"',
            'sing_box_version = "1.13.18"',
            'architecture = "amd64"',
            f'node_id = "{node_id}"',
            'node_name = "lax"',
            f'server = "{server}"',
            'listen = "0.0.0.0"',
            f"port = {port}",
            f'reality_handshake_server = "{sni}"',
            f'reality_server_name = "{sni}"',
            "clash_api_port = 9090",
            f'clash_api_secret = "{clash_secret}"',
            "accounting_raw_retention_days = 90",
            "accounting_daily_retention_days = 90",
            "billing_cycle_start_day = 1",
        ]
    ) + "\n"
    (state_dir / "config.toml").write_text(settings_text, encoding="utf-8")

    state_doc = {
        "schema_version": 2,
        "project_version": "0.6.0",
        "sing_box_version": "1.13.18",
        "architecture": "amd64",
        "installed_at": "2026-01-01T00:00:00Z",
        "node": {
            "node_id": node_id,
            "instance_id": instance_id,
            "node_name": "lax",
            "server": server,
            "listen": "0.0.0.0",
            "port": port,
            "reality_handshake_server": sni,
            "reality_server_name": sni,
            "reality_private_key": priv_key,
            "reality_public_key": pub_key,
            "reality_short_id": short_id,
        },
        "service_account": {"user": "sing-box", "uid": 0, "group": "sing-box", "gid": 0},
    }
    (state_dir / "state.json").write_text(json.dumps(state_doc, indent=2) + "\n", encoding="utf-8")

    users_list = [
        {
            "user_id": owner_uid,
            "tag": "owner",
            "display_name": "Owner",
            "department": "",
            "enabled": True,
            "created_at": "2026-01-01T00:00:00Z",
            "credentials": [
                {
                    "credential_id": str(uuid.uuid4()),
                    "node_id": node_id,
                    "uuid": owner_uuid,
                    "status": "active",
                    "created_at": "2026-01-01T00:00:00Z",
                    "revoked_at": None,
                }
            ],
        }
    ]
    for eu in extra_users or []:
        users_list.append(eu)
    users_doc = {"schema_version": 2, "users": users_list}
    (state_dir / "users.json").write_text(json.dumps(users_doc, indent=2) + "\n", encoding="utf-8")

    settings = config_tx._parse_settings(settings_text)
    cfg_doc = verify_snap.desired(settings, state_doc, users_doc)
    cfg_path = cfg_dir / "config.json"
    cfg_path.write_text(json.dumps(cfg_doc, indent=2) + "\n", encoding="utf-8")

    uri_text = config_tx._render_vless_uri(
        owner_uuid=owner_uuid,
        server=server,
        port=port,
        server_name=sni,
        public_key=pub_key,
        short_id=short_id,
        tag="owner",
    )
    (state_dir / "owner.uri").write_text(uri_text, encoding="utf-8")
    (state_dir / "VERSION").write_text("0.6.0\n", encoding="utf-8")

    bin_path.write_text("#!/bin/sh\nexit 0\n", encoding="utf-8")
    bin_sha = hashlib.sha256(bin_path.read_bytes()).hexdigest()
    (lib_dir / "sing-box.lock").write_text(f"sing_box_version=1.13.18\nbinary_sha256={bin_sha}\n", encoding="utf-8")

    # Minimal accounting.db to verify continuity across R-03 & migrations
    conn = sqlite3.connect(str(acc_db))
    conn.execute("CREATE TABLE IF NOT EXISTS connections (id INTEGER PRIMARY KEY, user_id TEXT, bytes INTEGER)")
    conn.execute("INSERT INTO connections(user_id, bytes) VALUES (?, ?)", (owner_uid, 12345))
    conn.commit()
    conn.close()

    return {
        "root": root,
        "state_dir": state_dir,
        "config_path": cfg_path,
        "tx_dir": tx_dir,
        "lib_dir": lib_dir,
        "binary_path": bin_path,
        "accounting_db": acc_db,
    }


class DeclarativeAndLKGTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.base = Path(self.tmp.name)
        self.home = self.base / "fleet-home"
        self.app_cfg = self.base / "appcfg"
        self.app_state = self.base / "appstate"
        self.known_hosts = self.base / "known_hosts"
        self.key_file = self.base / "id_ed25519"
        self.key_file.write_text("-----BEGIN OPENSSH PRIVATE KEY-----\nmock\n-----END OPENSSH PRIVATE KEY-----\n", encoding="utf-8")
        self.known_hosts.write_text(f"203.0.113.10 {FAKE_ED25519_PUB}\n", encoding="utf-8")

        self.node_id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
        self.instance_id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
        self.node_paths = _create_node_fixture(
            self.base / "node-lax",
            node_id=self.node_id,
            instance_id=self.instance_id,
        )

        self.env_patch = mock.patch.dict(
            os.environ,
            {
                "VCL_FLEET_HOME": str(self.home),
                "APPDATA": str(self.app_cfg),
                "LOCALAPPDATA": str(self.app_state),
                "XDG_CONFIG_HOME": str(self.app_cfg),
                "XDG_STATE_HOME": str(self.app_state),
                "VCL_KNOWN_HOSTS_FILE": str(self.known_hosts),
                "VCL_TX_FAIL_STAGE": "",
                "VCL_DESIRED_MIGRATE_FAIL_AFTER": "",
            },
            clear=False,
        )
        self.env_patch.start()
        self.addCleanup(self.env_patch.stop)

        # Initialize Workspace & register node with admin binding and fleet.db history
        with redirect_stdout(io.StringIO()):
            fleet.main(["workspace", "init"])
        reg = fleet.load_registry()
        admin_ref = fleet.allocate_node_credential_ref("lax", "admin")
        fleet.bind_identity_file(admin_ref, str(self.key_file))
        fleet.add_node(
            reg,
            node_id=self.node_id,
            name="lax",
            ssh_host="203.0.113.10",
            ssh_user="root",
            ssh_port=22,
            admin_credential_ref=admin_ref,
        )
        fleet.save_registry(None, reg)

        # Seed fleet.db snapshots & accounting continuity rows
        conn = fleet.open_fleet_db()
        try:
            conn.execute(
                """
                INSERT OR REPLACE INTO node_snapshot
                (node_id, instance_id, name, vincula_version, ssh, proxy, accounting, registry, clock, synced_at)
                VALUES (?, ?, 'lax', '0.6.0', 'OK', 'OK', 'OK', 'OK', 'OK', ?)
                """,
                (self.node_id, self.instance_id, declarative._utc_now()),
            )
            conn.execute(
                """
                INSERT OR REPLACE INTO user_snapshot
                (node_id, user_id, tag, enabled, status, active_credential_id, synced_at)
                VALUES (?, '22222222-2222-4222-8222-222222222222', 'owner', 1, 'active', 'cred-1', ?)
                """,
                (self.node_id, declarative._utc_now()),
            )
            conn.execute(
                """
                INSERT OR REPLACE INTO daily_usage
                (date, node_id, user_id, user_tag, destination_host, upload_bytes, download_bytes, connection_count)
                VALUES ('2026-11-20', ?, '22222222-2222-4222-8222-222222222222', 'owner', 'example.com', 100, 200, 1)
                """,
                (self.node_id,),
            )
            conn.commit()
        finally:
            conn.close()

        # Seed local observed config matching node fixture
        live = config_tx.transaction_status(
            state_dir=self.node_paths["state_dir"],
            config_path=self.node_paths["config_path"],
            tx_dir=self.node_paths["tx_dir"],
        )
        declarative.record_observed_node_config(
            fleet._FLEET_HOST,
            self.node_id,
            {
                "instance_id": live["instance_id"],
                "port": live["port"],
                "reality_server_name": live["reality_server_name"],
                "server_fingerprint": live["server_fingerprint"],
                "config_nonsecret_sha256": live["config_nonsecret_sha256"],
                "generation": 1,
                "revision": live["revision"],
                "capabilities": ["telemetry/v1", "declarative-apply/v1", "reconfigure/v1"],
                "users": live["users"],
            },
        )

    @staticmethod
    def _probe(node, *, timeout):
        return {"success": True, "reason": "OK"}

    def _make_ssh_dispatcher(
        self,
        *,
        capabilities: list[str] | None = None,
        check_ok: bool = True,
        health_ok: bool = True,
    ):
        calls: list[list[str]] = []
        restarts = [0]
        caps = (
            list(capabilities)
            if capabilities is not None
            else ["telemetry/v1", "declarative-apply/v1", "reconfigure/v1"]
        )

        def _dispatch(host_proxy, node, remote_cmd, **kwargs):
            del host_proxy, node, kwargs
            calls.append(list(remote_cmd))
            args = list(remote_cmd)
            if args[:1] == ["vcl"]:
                args = args[1:]
            if args[:2] == ["capabilities", "--json"]:
                return 0, {"schema": "capabilities/v1", "node_version": "0.6.0", "capabilities": caps}, ""
            if args[:3] == ["config", "transaction", "status"]:
                doc = config_tx.transaction_status(
                    state_dir=self.node_paths["state_dir"],
                    config_path=self.node_paths["config_path"],
                    tx_dir=self.node_paths["tx_dir"],
                )
                return 0, doc, ""
            if args[2:3] in (["confirm"], ["abort"], ["confirm-recovery"]):
                rc, doc = config_tx.finalize_transaction(
                    decision=args[2], operation_id=args[args.index("--operation-id") + 1],
                    restart_runner=lambda _: (True, ""), health_runner=lambda _: (health_ok, ""), **self.node_paths)
                return rc, doc, ""
            if args[:3] == ["config", "transaction", "apply"]:
                idx = args.index("--spec-json")
                spec_doc = json.loads(args[idx + 1])

                def _rst(_p):
                    restarts[0] += 1
                    return True, ""

                rc, doc = config_tx.apply_transaction(
                    spec=spec_doc,
                    state_dir=self.node_paths["state_dir"],
                    config_path=self.node_paths["config_path"],
                    binary_path=self.node_paths["binary_path"],
                    lib_dir=self.node_paths["lib_dir"],
                    accounting_db=self.node_paths["accounting_db"],
                    tx_dir=self.node_paths["tx_dir"],
                    root=self.node_paths["root"],
                    check_runner=lambda _p: (check_ok, "mock check fail" if not check_ok else ""),
                    restart_runner=_rst,
                    watchdog=lambda operation, seconds: True,
                    health_runner=lambda _p: (health_ok, "mock health fail" if not health_ok else ""),
                )
                return rc, doc, ""
            return 1, None, f"unsupported command: {remote_cmd}"

        return _dispatch, calls, restarts

    # ------------------------------------------------------------------
    # AC-6.0-01 & AC-6.0-06: Migration, Rollback & Secret-Free Schema
    # ------------------------------------------------------------------

    def test_ac60_01_06_workspace_migration_export_and_rollback(self) -> None:
        pre_manifest = fleet._WS.load_workspace_manifest()
        pre_fleet_bytes = fleet.fleet_registry_path().read_bytes()

        # Inject migration failure -> must roll back cleanly and preserve original digest
        with mock.patch.dict(os.environ, {declarative.MIGRATE_FAIL_ENV: "verify"}):
            with self.assertRaises(RuntimeError):
                declarative.migrate_workspace_to_desired(fleet._FLEET_HOST)
        post_fail_manifest = fleet._WS.load_workspace_manifest()
        self.assertEqual(post_fail_manifest["state_digest"], pre_manifest["state_digest"])
        self.assertEqual(fleet.fleet_registry_path().read_bytes(), pre_fleet_bytes)
        self.assertNotIn("desired", fleet.load_registry())
        # Verify portable root stays strictly clean (only portable entries and optional .lock)
        non_lock = {p.name for p in self.home.iterdir() if p.name != ".lock"}
        self.assertTrue(
            non_lock <= fleet._WS.PORTABLE_WORKSPACE_ROOT_NAMES,
            f"unexpected files in portable home: {non_lock}",
        )

        # Clean migration preserves identities & accounting history
        mig = declarative.migrate_workspace_to_desired(fleet._FLEET_HOST)
        self.assertTrue(mig["ok"])
        self.assertFalse(mig["already_migrated"])
        desired = mig["desired"]
        self.assertEqual(desired["schema"], "desired-state/v2")
        self.assertEqual(desired["deployments"][0]["node_id"], self.node_id)
        self.assertEqual(desired["deployments"][0]["service"]["port"], 443)
        self.assertEqual(desired["deployments"][0]["service"]["reality_server_name"], "www.cloudflare.com")
        # Policy / egress 0.7 extension slots initialized cleanly
        self.assertIn("policies", desired)
        self.assertEqual(desired["egresses"][0]["name"], "direct")

        # Workspace export & verify remain valid with desired state included
        export_tgz = self.base / "ws-export.tgz"
        with redirect_stdout(io.StringIO()):
            fleet._WS.export_workspace(export_tgz)
            self.assertEqual(fleet.main(["workspace", "verify"]), 0)

        # Accounting row in fleet.db preserved
        conn = fleet.open_fleet_db()
        try:
            row = conn.execute("SELECT upload_bytes, download_bytes FROM daily_usage WHERE node_id = ?", (self.node_id,)).fetchone()
            self.assertEqual(tuple(row), (100, 200))
        finally:
            conn.close()

        # Validation rejects secret keys
        bad = json.loads(json.dumps(desired))
        bad["users"][0]["uuid"] = "11111111-1111-4111-8111-111111111111"
        with self.assertRaises(ValueError):
            declarative.validate_desired_state(bad)

    # ------------------------------------------------------------------
    # AC-6.0-01: 6-State Diff Engine + UNKNOWN & EXTRA Safety
    # ------------------------------------------------------------------

    def test_ac60_01_diff_six_states_and_safety(self) -> None:
        declarative.migrate_workspace_to_desired(fleet._FLEET_HOST)
        now_ts = time.time()

        # 1. MATCH
        d_match = declarative.compute_desired_diff(fleet._FLEET_HOST, now_ts=now_ts)
        self.assertEqual(d_match["summary"][declarative.STATE_MATCH], 1)
        self.assertEqual(d_match["nodes"][0]["state"], declarative.STATE_MATCH)

        # 2. DRIFT (port drift)
        declarative.set_desired_node_service(fleet._FLEET_HOST, "lax", port=8443)
        d_drift = declarative.compute_desired_diff(fleet._FLEET_HOST, now_ts=now_ts)
        self.assertEqual(d_drift["nodes"][0]["state"], declarative.STATE_DRIFT)
        declarative.set_desired_node_service(fleet._FLEET_HOST, "lax", port=443)

        # 3. MISSING (desired user not yet on node)
        declarative.set_desired_user(fleet._FLEET_HOST, "alice", enabled=True)
        d_missing = declarative.compute_desired_diff(fleet._FLEET_HOST, now_ts=now_ts)
        self.assertEqual(d_missing["nodes"][0]["state"], declarative.STATE_MISSING)
        self.assertTrue(any(c["kind"] == "add_user" and c["tag"] == "alice" for c in d_missing["nodes"][0]["changes"]))
        declarative.remove_desired_user(fleet._FLEET_HOST, "alice")

        # 4. EXTRA (unmanaged enabled user on node -> NEVER silently deleted)
        declarative.record_observed_node_config(
            fleet._FLEET_HOST,
            self.node_id,
            {
                "instance_id": self.instance_id,
                "port": 443,
                "reality_server_name": "www.cloudflare.com",
                "config_nonsecret_sha256": "sha256:" + ("a" * 64),
                "revision": "a" * 64,
                "generation": 1,
                "users": [
                    {"tag": "owner", "enabled": True},
                    {"tag": "rogue", "enabled": True},
                ],
            },
        )
        d_extra = declarative.compute_desired_diff(fleet._FLEET_HOST, now_ts=now_ts)
        self.assertEqual(d_extra["nodes"][0]["state"], declarative.STATE_EXTRA)
        self.assertEqual(d_extra["nodes"][0]["extra_warnings"], ["rogue"])
        self.assertEqual(d_extra["nodes"][0]["changes"], [])  # zero silent deletion

        d_extra_explicit = declarative.compute_desired_diff(
            fleet._FLEET_HOST, allow_remove_extra=True, now_ts=now_ts
        )
        self.assertEqual(
            d_extra_explicit["nodes"][0]["changes"],
            [{"kind": "remove_extra_user", "tag": "rogue", "enabled": False, "explicit_deletion": True}],
        )

        # 5. DEGRADED (monitor observation reports sing-box inactive / degraded)
        monitor = _load_mod("vcl_test_decl_mon", "lib/observation/monitor.py")
        m_store = monitor.Store(monitor.cache_path(fleet._FLEET_HOST))
        node_rec = fleet.require_node(fleet.load_registry(), "lax")
        m_store.record(
            node_rec,
            {
                "state": "OK",
                "snapshot": {
                    "schema": "telemetry/v1",
                    "node_id": self.node_id,
                    "instance_id": self.instance_id,
                    "observed_at": declarative._utc_now(),
                    "uptime_seconds": 100,
                    "load": {"load1": 0.1, "load5": 0.1, "load15": 0.1},
                    "memory": {"total_bytes": 1000, "used_bytes": 500},
                    "filesystem": {"mount": "/", "total_bytes": 1000, "used_bytes": 200},
                    "network": {"rx_bytes": 10, "tx_bytes": 20},
                    "sing_box": {"active": False, "connection_count": 0, "restart_count": 0, "last_restart_at": None},
                    "accountd": {"active": True, "last_poll_age_seconds": 5, "export_seq": 1, "last_event_age_seconds": 5},
                },
            },
            now_ts,
        )
        d_deg = declarative.compute_desired_diff(fleet._FLEET_HOST, now_ts=now_ts)
        self.assertEqual(d_deg["nodes"][0]["state"], declarative.STATE_DEGRADED)

        # 6. UNKNOWN (stale observation: now_ts advanced beyond TTL) -> NEVER infers EXTRA deletion!
        d_unk = declarative.compute_desired_diff(fleet._FLEET_HOST, now_ts=now_ts + 3600, allow_remove_extra=True)
        self.assertEqual(d_unk["nodes"][0]["state"], declarative.STATE_UNKNOWN)
        self.assertEqual(d_unk["nodes"][0]["changes"], [])
        self.assertTrue(d_unk["nodes"][0]["blocked"])

    # ------------------------------------------------------------------
    # AC-6.0-02: Deterministic Plan-Only, Secret-Free, NOOP Idempotence
    # ------------------------------------------------------------------

    def test_ac60_02_deterministic_plan_and_noop_idempotent(self) -> None:
        declarative.migrate_workspace_to_desired(fleet._FLEET_HOST)
        declarative.set_desired_user(fleet._FLEET_HOST, "alice", enabled=True)

        p1 = declarative.build_reconcile_plan(fleet._FLEET_HOST)
        p2 = declarative.build_reconcile_plan(fleet._FLEET_HOST)
        self.assertEqual(p1, p2)
        self.assertEqual(p1["action"], "APPLY")
        self.assertFalse(p1["noop"])
        declarative.assert_secret_free(p1)

        # NOOP when MATCH: zero SSH calls, zero file write, mtime/hash unchanged
        declarative.remove_desired_user(fleet._FLEET_HOST, "alice")
        p_noop = declarative.build_reconcile_plan(fleet._FLEET_HOST)
        self.assertTrue(p_noop["noop"])
        self.assertEqual(p_noop["action"], "NOOP")
        self.assertEqual(p_noop["changes"], [])

        dispatch, calls, restarts = self._make_ssh_dispatcher()
        rc, res = declarative.approve_plan(fleet._FLEET_HOST, p_noop["plan_id"])
        self.assertEqual(rc, 0)
        rc, applied = declarative.apply_plan(fleet._FLEET_HOST, p_noop["plan_id"], yes=True, ssh_call=dispatch, proxy_probe=self._probe)
        self.assertEqual(rc, 0)
        self.assertEqual(applied["result"]["status"], "NOOP")
        self.assertEqual(calls, [])
        self.assertEqual(restarts[0], 0)

        # Direct Node transaction NOOP preserves config.json mtime & sha256
        cfg = self.node_paths["config_path"]
        before_mtime = cfg.stat().st_mtime_ns
        before_sha = hashlib.sha256(cfg.read_bytes()).hexdigest()
        tx_rc, tx_doc = config_tx.apply_transaction(
            spec={"users": [{"tag": "owner", "enabled": True}], "port": 443, "reality_server_name": "www.cloudflare.com"},
            state_dir=self.node_paths["state_dir"],
            config_path=cfg,
            binary_path=self.node_paths["binary_path"],
            lib_dir=self.node_paths["lib_dir"],
            accounting_db=self.node_paths["accounting_db"],
            tx_dir=self.node_paths["tx_dir"],
            root=self.node_paths["root"],
            restart_runner=lambda _p: (restarts.__setitem__(0, restarts[0] + 1) or True, ""),
        )
        self.assertEqual(tx_rc, 0)
        self.assertEqual(tx_doc["status"], "NOOP")
        self.assertFalse(tx_doc["changed"])
        self.assertEqual(cfg.stat().st_mtime_ns, before_mtime)
        self.assertEqual(hashlib.sha256(cfg.read_bytes()).hexdigest(), before_sha)
        self.assertEqual(restarts[0], 0)

    # ------------------------------------------------------------------
    # AC-6.0-03: Approval, Preconditions, PLAN_STALE, Capability & Lock
    # ------------------------------------------------------------------

    def test_ac60_03_approval_plan_stale_capability_and_lock(self) -> None:
        declarative.migrate_workspace_to_desired(fleet._FLEET_HOST)
        declarative.set_desired_user(fleet._FLEET_HOST, "alice", enabled=True)
        plan = declarative.build_reconcile_plan(fleet._FLEET_HOST)

        # Cannot apply without explicit approve or --yes
        rc_unconfirmed, doc_unconfirmed = declarative.apply_plan(fleet._FLEET_HOST, plan["plan_id"], yes=False)
        self.assertEqual(rc_unconfirmed, declarative.EXIT_ERROR)
        self.assertEqual(doc_unconfirmed["code"], "CONFIRMATION_REQUIRED")

        rc_unapproved, doc_unapproved = declarative.apply_plan(fleet._FLEET_HOST, plan["plan_id"], yes=True)
        self.assertEqual(rc_unapproved, declarative.EXIT_ERROR)
        self.assertEqual(doc_unapproved["code"], "APPROVAL_REQUIRED")

        # 1. Node lacks capability -> UNSUPPORTED, zero mutation
        dispatch_unsup, calls_unsup, _ = self._make_ssh_dispatcher(capabilities=["telemetry/v1"])
        rc_app, _ = declarative.approve_plan(fleet._FLEET_HOST, plan["plan_id"])
        self.assertEqual(rc_app, 0)
        rc_u, doc_u = declarative.apply_plan(fleet._FLEET_HOST, plan["plan_id"], yes=True, ssh_call=dispatch_unsup)
        self.assertEqual(rc_u, declarative.EXIT_UNSUPPORTED)
        self.assertEqual(doc_u["result"]["status"], "UNSUPPORTED")
        self.assertFalse(any("apply" in c for c in calls_unsup))

        # 2. Node out-of-band config drift -> PLAN_STALE, zero mutation
        # Mutate live node config hash out-of-band
        cfg = self.node_paths["config_path"]
        raw_cfg = json.loads(cfg.read_text(encoding="utf-8"))
        raw_cfg["inbounds"][0]["listen_port"] = 1443
        cfg.write_text(json.dumps(raw_cfg, indent=2) + "\n", encoding="utf-8")
        dispatch_ok, calls_ok, _ = self._make_ssh_dispatcher()
        rc_stale_node, doc_stale_node = declarative.apply_plan(
            fleet._FLEET_HOST, plan["plan_id"], yes=True, ssh_call=dispatch_ok
        )
        self.assertEqual(rc_stale_node, declarative.EXIT_PLAN_STALE)
        self.assertEqual(doc_stale_node["result"]["status"], "PLAN_STALE")
        self.assertFalse(any("apply" in c for c in calls_ok))

        # 3. Workspace revision / Desired State modified after plan -> PLAN_STALE, zero SSH
        declarative.set_desired_user(fleet._FLEET_HOST, "bob", enabled=True)
        rc_stale_ws, doc_stale_ws = declarative.apply_plan(
            fleet._FLEET_HOST, plan["plan_id"], yes=True, ssh_call=dispatch_ok
        )
        self.assertEqual(rc_stale_ws, declarative.EXIT_PLAN_STALE)
        self.assertEqual(doc_stale_ws["result"]["status"], "PLAN_STALE")

        # 4. Concurrent per-node lock contention -> NODE_LOCK_BUSY
        plan2 = declarative.build_reconcile_plan(fleet._FLEET_HOST)
        rc_app2, _ = declarative.approve_plan(fleet._FLEET_HOST, plan2["plan_id"])
        self.assertEqual(rc_app2, 0)
        lock_file = declarative._locks_dir(fleet._FLEET_HOST) / f"node-{self.node_id}.lock"
        fh = lock_file.open("a+b")
        try:
            self.assertTrue(declarative._flock_exclusive(fh.fileno(), timeout=0.5))
            # Release is skipped intentionally while calling apply in-thread with short timeout
            with mock.patch.object(declarative, "_flock_exclusive", return_value=False):
                rc_busy, doc_busy = declarative.apply_plan(
                    fleet._FLEET_HOST, plan2["plan_id"], yes=True, lock_timeout=0.0
                )
            self.assertEqual(rc_busy, declarative.EXIT_BUSY)
            self.assertEqual(doc_busy["result"]["code"], "NODE_LOCK_BUSY")
        finally:
            if sys.platform == "win32":
                import msvcrt
                try:
                    msvcrt.locking(fh.fileno(), msvcrt.LK_UNLCK, 1)
                except OSError:
                    pass
            fh.close()

    # ------------------------------------------------------------------
    # AC-6.0-04: Node Transaction, LKG Rollback, Crash Recovery, PARTIAL
    # ------------------------------------------------------------------

    def test_ac60_04_node_tx_check_crash_lkg_and_partial(self) -> None:
        cfg_path = self.node_paths["config_path"]
        orig_cfg_sha = hashlib.sha256(cfg_path.read_bytes()).hexdigest()
        restarts = [0]

        # 1. Invalid schema (port out of range) -> CONFIG_INVALID, zero activation
        rc_bad, doc_bad = config_tx.apply_transaction(
            spec={"port": 70000},
            state_dir=self.node_paths["state_dir"],
            config_path=cfg_path,
            binary_path=self.node_paths["binary_path"],
            lib_dir=self.node_paths["lib_dir"],
            accounting_db=self.node_paths["accounting_db"],
            tx_dir=self.node_paths["tx_dir"],
            root=self.node_paths["root"],
            restart_runner=lambda _p: (restarts.__setitem__(0, restarts[0] + 1) or True, ""),
        )
        self.assertEqual(rc_bad, config_tx.EXIT_INVALID)
        self.assertEqual(doc_bad["code"], "CONFIG_INVALID")
        self.assertEqual(hashlib.sha256(cfg_path.read_bytes()).hexdigest(), orig_cfg_sha)
        self.assertEqual(restarts[0], 0)

        # 2. sing-box check failure -> SING_BOX_CHECK_FAILED, zero activation
        rc_chk, doc_chk = config_tx.apply_transaction(
            spec={"port": 8443},
            state_dir=self.node_paths["state_dir"],
            config_path=cfg_path,
            binary_path=self.node_paths["binary_path"],
            lib_dir=self.node_paths["lib_dir"],
            accounting_db=self.node_paths["accounting_db"],
            tx_dir=self.node_paths["tx_dir"],
            root=self.node_paths["root"],
            check_runner=lambda _p: (False, "syntax error"),
            restart_runner=lambda _p: (restarts.__setitem__(0, restarts[0] + 1) or True, ""),
        )
        self.assertEqual(rc_chk, config_tx.EXIT_INVALID)
        self.assertEqual(doc_chk["code"], "SING_BOX_CHECK_FAILED")
        self.assertEqual(hashlib.sha256(cfg_path.read_bytes()).hexdigest(), orig_cfg_sha)
        self.assertEqual(restarts[0], 0)

        # 3. Health gate failure -> Automatic LKG rollback
        rc_hg, doc_hg = config_tx.apply_transaction(
            spec={"port": 8443, "reality_server_name": "www.bing.com"},
            state_dir=self.node_paths["state_dir"],
            config_path=cfg_path,
            binary_path=self.node_paths["binary_path"],
            lib_dir=self.node_paths["lib_dir"],
            accounting_db=self.node_paths["accounting_db"],
            tx_dir=self.node_paths["tx_dir"],
            root=self.node_paths["root"],
            check_runner=lambda _p: (True, ""),
            restart_runner=lambda _p: (restarts.__setitem__(0, restarts[0] + 1) or True, ""),
            health_runner=lambda p: (p == 443, "8443 unhealthy" if p != 443 else ""),
        )
        self.assertEqual(rc_hg, config_tx.EXIT_ROLLED_BACK)
        self.assertEqual(doc_hg["status"], "ROLLED_BACK")
        self.assertTrue(doc_hg["lkg_restored"])
        self.assertEqual(hashlib.sha256(cfg_path.read_bytes()).hexdigest(), orig_cfg_sha)
        snap = verify_snap.build_snapshot(
            state_dir=self.node_paths["state_dir"],
            config_path=cfg_path,
            binary_path=self.node_paths["binary_path"],
            lib_dir=self.node_paths["lib_dir"],
            accounting_db=self.node_paths["accounting_db"],
            root=self.node_paths["root"],
        )
        self.assertEqual(snap["checks"]["configuration"]["state"], "PASS")
        self.assertEqual(snap["checks"]["identity"]["state"], "PASS")

        # 4. Mid-activation crash -> Deterministic recovery on next recover / transaction
        with mock.patch.dict(os.environ, {"VCL_TX_FAIL_STAGE": "mid_activate"}):
            with self.assertRaises(config_tx.TransactionCrashInjected):
                config_tx.apply_transaction(
                    spec={"port": 8443},
                    state_dir=self.node_paths["state_dir"],
                    config_path=cfg_path,
                    binary_path=self.node_paths["binary_path"],
                    lib_dir=self.node_paths["lib_dir"],
                    accounting_db=self.node_paths["accounting_db"],
                    tx_dir=self.node_paths["tx_dir"],
                    root=self.node_paths["root"],
                    check_runner=lambda _p: (True, ""),
                )
        self.assertTrue((self.node_paths["tx_dir"] / "active_txn.json").is_file())
        rec = config_tx.recover_if_needed(
            state_dir=self.node_paths["state_dir"],
            config_path=cfg_path,
            tx_dir=self.node_paths["tx_dir"],
            restart_runner=lambda _p: (True, ""),
            health_runner=lambda _p: (True, ""),
        )
        self.assertTrue(rec["recovered"])
        self.assertEqual(rec["restored_from"], "current")
        self.assertFalse((self.node_paths["tx_dir"] / "active_txn.json").is_file())
        snap_rec = verify_snap.build_snapshot(
            state_dir=self.node_paths["state_dir"],
            config_path=cfg_path,
            binary_path=self.node_paths["binary_path"],
            lib_dir=self.node_paths["lib_dir"],
            accounting_db=self.node_paths["accounting_db"],
            root=self.node_paths["root"],
        )
        self.assertEqual(snap_rec["checks"]["configuration"]["state"], "PASS")

        # 5. Rollback health gate also fails -> PARTIAL with recovery guidance
        rc_part, doc_part = config_tx.apply_transaction(
            spec={"port": 8443},
            state_dir=self.node_paths["state_dir"],
            config_path=cfg_path,
            binary_path=self.node_paths["binary_path"],
            lib_dir=self.node_paths["lib_dir"],
            accounting_db=self.node_paths["accounting_db"],
            tx_dir=self.node_paths["tx_dir"],
            root=self.node_paths["root"],
            check_runner=lambda _p: (True, ""),
            restart_runner=lambda _p: (True, ""),
            health_runner=lambda _p: (False, "always failing"),
        )
        self.assertEqual(rc_part, config_tx.EXIT_PARTIAL)
        self.assertEqual(doc_part["status"], "PARTIAL")
        self.assertFalse(doc_part["lkg_restored"])
        self.assertIn("recover", doc_part["recovery_guidance"])

    # ------------------------------------------------------------------
    # AC-6.0-05 & AC-6.0-06: R-03 Typed Reconfiguration & Verify + UI
    # ------------------------------------------------------------------

    def test_ac60_05_06_r03_reconfigure_end_to_end_and_cli_ui(self) -> None:
        declarative.migrate_workspace_to_desired(fleet._FLEET_HOST)
        declarative.set_desired_node_service(
            fleet._FLEET_HOST,
            "lax",
            port=8443,
            reality_server_name="www.cisco.com",
            server="edge.example.com",
        )
        with self.assertRaisesRegex(ValueError, "R-03"):
            declarative.build_reconcile_plan(fleet._FLEET_HOST)
        plan = declarative.build_reconcile_plan(fleet._FLEET_HOST, operation_type="node.reconfigure")
        self.assertEqual(plan["action"], "APPLY")
        self.assertTrue(plan["risk"]["client_refresh_required"])
        declarative.assert_secret_free(plan)

        rc_app, _ = declarative.approve_plan(fleet._FLEET_HOST, plan["plan_id"])
        self.assertEqual(rc_app, 0)

        dispatch, calls, restarts = self._make_ssh_dispatcher()
        rc_apply, done = declarative.apply_plan(fleet._FLEET_HOST, plan["plan_id"], yes=True, ssh_call=dispatch, proxy_probe=self._probe)
        self.assertEqual(rc_apply, 0)
        self.assertEqual(done["result"]["status"], "SUCCEEDED")
        self.assertTrue(done["result"]["client_refresh_required"])
        hint = done["result"]["client_refresh_hints"][self.node_id]
        self.assertEqual(hint["port"], 8443)
        self.assertEqual(hint["reality_server_name"], "www.cisco.com")
        self.assertEqual(hint["changed_fields"], ["port", "reality_server_name", "server"])
        declarative.assert_secret_free(done)

        # Verify Node artifacts + LKG generation + read-only verify/v2
        self.assertTrue((self.node_paths["tx_dir"] / "previous" / "config.json").is_file())
        self.assertTrue((self.node_paths["tx_dir"] / "current" / "config.json").is_file())
        owner_uri = (self.node_paths["state_dir"] / "owner.uri").read_text(encoding="utf-8")
        self.assertIn("11111111-1111-4111-8111-111111111111@edge.example.com:8443", owner_uri)
        self.assertIn("sni=www.cisco.com", owner_uri)

        snap = verify_snap.build_snapshot(
            state_dir=self.node_paths["state_dir"],
            config_path=self.node_paths["config_path"],
            binary_path=self.node_paths["binary_path"],
            lib_dir=self.node_paths["lib_dir"],
            accounting_db=self.node_paths["accounting_db"],
            root=self.node_paths["root"],
        )
        self.assertEqual(snap["node_id"], self.node_id)
        self.assertEqual(snap["instance_id"], self.instance_id)
        self.assertEqual(snap["checks"]["identity"]["state"], "PASS")
        self.assertEqual(snap["checks"]["configuration"]["state"], "PASS")

        # Accounting DB preserved
        conn = sqlite3.connect(str(self.node_paths["accounting_db"]))
        try:
            row = conn.execute("SELECT bytes FROM connections").fetchone()
            self.assertEqual(row[0], 12345)
        finally:
            conn.close()

        # Re-plan immediately after apply -> NOOP
        plan_after = declarative.build_reconcile_plan(fleet._FLEET_HOST)
        self.assertTrue(plan_after["noop"])
        self.assertEqual(plan_after["action"], "NOOP")

        # CLI `diff --json` & `reconcile --json` & `desired show --json`
        for argv in (["desired", "show", "--json"], ["diff", "--json"], ["reconcile", "--json"]):
            buf = io.StringIO()
            with redirect_stdout(buf):
                rc_cli = fleet.main(argv)
            self.assertEqual(rc_cli, 0)
            parsed = json.loads(buf.getvalue())
            declarative.assert_secret_free(parsed)

        # Read-only UI summary works without SSH
        ui_doc = declarative.readonly_ui_summary(fleet._FLEET_HOST)
        self.assertTrue(ui_doc["desired_active"])
        self.assertEqual(ui_doc["diff"]["summary"][declarative.STATE_MATCH], 1)

        # Journal entry recorded cleanly without secrets
        journal = fleet.read_operation_journal(limit=10)
        self.assertTrue(any(j.get("operation_id") == plan["plan_id"] and j.get("state") == "SUCCEEDED" for j in journal))


    def test_ac60_07_scoped_disable_and_metadata(self):
        host = fleet._FLEET_HOST
        second = str(uuid.uuid4())
        reg = fleet.load_registry()
        ref = fleet.allocate_node_credential_ref("tokyo", "admin")
        fleet.bind_identity_file(ref, str(self.key_file))
        fleet.add_node(reg, node_id=second, name="tokyo", ssh_host="203.0.113.11",
                       ssh_user="root", ssh_port=22, admin_credential_ref=ref)
        fleet.save_registry(None, reg)
        self.nodes = {
            "lax": self.node_paths,
            "tokyo": _create_node_fixture(self.node_paths["root"].parent / "tokyo",
                                          node_id=second, instance_id=str(uuid.uuid4())),
        }
        dispatch, calls, restarts = self._make_ssh_dispatcher()

        def route(host, node, argv, **kwargs):
            with mock.patch.object(self, "node_paths", self.nodes[node["name"]]):
                return dispatch(host, node, argv, **kwargs)

        def apply():
            plan = declarative.build_reconcile_plan(host)
            self.assertEqual(declarative.approve_plan(host, plan["plan_id"])[0], 0)
            rc, doc = declarative.apply_plan(host, plan["plan_id"], yes=True, ssh_call=route, proxy_probe=self._probe)
            self.assertEqual(rc, 0, doc.get("result", {}).get("status"))
            return plan

        def users(name):
            path = self.nodes[name]["state_dir"] / "users.json"
            return {u["tag"]: u for u in json.loads(path.read_text())["users"]}

        declarative.refresh_observed_nodes(host, ssh_call=route)
        declarative.migrate_workspace_to_desired(host)
        for tag in ("alice", "bob"):
            declarative.set_desired_user(host, tag)
        apply()
        tokyo, lax = users("tokyo"), users("lax")
        with redirect_stdout(io.StringIO()):
            self.assertEqual(fleet.main(["desired", "set-user", "alice", "--disable", "--nodes", "lax"]), 0)
        plan = declarative.build_reconcile_plan(host, save=False)
        self.assertEqual([(c["node_name"], c["kind"], c["tag"]) for c in plan["changes"]],
                         [("lax", "disable_user", "alice")])
        self.assertEqual(tokyo["alice"]["user_id"], lax["alice"]["user_id"])
        self.assertNotEqual(tokyo["alice"]["credentials"][0]["uuid"], lax["alice"]["credentials"][0]["uuid"])
        calls.clear()
        apply()
        self.assertEqual(restarts[0], 3)
        self.assertEqual(tokyo, users("tokyo"))
        self.assertEqual(lax["bob"], users("lax")["bob"])
        self.assertFalse(users("lax")["alice"]["enabled"])
        with redirect_stdout(io.StringIO()):
            self.assertEqual(fleet.main(["desired", "set-user", "alice", "--display-name", "Alice"]), 0)
        declarative.refresh_observed_nodes(host, ssh_call=route)
        self.assertTrue(declarative.build_reconcile_plan(host)["noop"])
        with self.assertRaisesRegex(ValueError, "unknown"):
            declarative.set_desired_user(host, "alice", node_names=["lax", "typo"], enabled=True)
        declarative.set_desired_user(host, "alice", enabled=False)
        with self.assertRaisesRegex(ValueError, "globally"):
            declarative.set_desired_user(host, "alice", enabled=True, node_names=["lax"])
        self.assertEqual([c["node_name"] for c in apply()["changes"]], ["tokyo"])
        declarative.remove_desired_user(host, "alice", node_names=["lax"])
        self.assertEqual(apply()["changes"][0]["kind"], "revoke_user")
        self.assertEqual(users("lax")["alice"]["credentials"][0]["status"], "revoked")
        self.assertEqual(users("tokyo")["alice"]["credentials"][0]["status"], "active")
        self.assertTrue(declarative.build_reconcile_plan(host)["noop"])

    def test_ac60_08_unsupported_intent_cannot_be_noop(self):
        host = fleet._FLEET_HOST
        declarative.migrate_workspace_to_desired(host)
        for field, value, ref, name in [
            ("policies", [{"name": "reject-download", "action": "reject"}], "policy_refs", ["reject-download"]),
            ("egresses", [{"name": "external", "type": "socks5"}], "egress_ref", "external"),
            ("policies", [], "policy_refs", ["missing"]),
            ("egresses", [], "egress_ref", "direct"),
        ]:
            desired = declarative.get_desired_state(host)
            desired[field] = value
            desired["deployments"][0][ref] = name
            if not value and ref == "egress_ref":
                desired["users"][0]["policy"] = "block"
            with self.subTest(ref=ref, name=name), self.assertRaisesRegex(ValueError, "UNSUPPORTED"):
                declarative.validate_desired_state(desired)

    def test_ac60_04_failed_recovery_preserves_marker_and_blocks_writes(self):
        paths = self.node_paths
        marker = paths["tx_dir"] / "active_txn.json"
        with mock.patch.dict(os.environ, {"VCL_TX_FAIL_STAGE": "mid_activate"}):
            with self.assertRaises(config_tx.TransactionCrashInjected):
                config_tx.apply_transaction(spec={"port": 8443, "operation_id": "interrupted"},
                                            check_runner=lambda _: (True, ""), **paths)
        args = {k: paths[k] for k in ("state_dir", "config_path", "tx_dir")}
        rec = config_tx.recover_if_needed(**args, restart_runner=lambda _: (False, "restart failed"))
        self.assertEqual(rec["state"], "PARTIAL")
        self.assertEqual(json.loads(marker.read_text())["operation_id"], "interrupted")
        rc, doc = config_tx.apply_transaction(spec={"port": 9443}, **paths,
                                              restart_runner=lambda _: (True, ""),
                                              health_runner=lambda _: (False, "unhealthy"))
        self.assertEqual(rc, config_tx.EXIT_PARTIAL)
        self.assertEqual(json.loads(marker.read_text())["operation_id"], "interrupted")
        self.assertEqual(doc["operation_id"], "interrupted")
        rec = config_tx.recover_if_needed(**args, restart_runner=lambda _: (True, ""),
                                          health_runner=lambda _: (True, ""))
        self.assertEqual(rec["state"], "RECOVERED")
        self.assertFalse(marker.exists())

    def test_ac60_03_expiry_identity_generation_and_consumption(self):
        host = fleet._FLEET_HOST
        declarative.migrate_workspace_to_desired(host)
        declarative.set_desired_user(host, "alice")
        dispatch, calls, restarts = self._make_ssh_dispatcher()
        plan = declarative.build_reconcile_plan(host)
        pid = plan["plan_id"]
        declarative.approve_plan(host, pid)
        with mock.patch.object(declarative.time, "time", return_value=time.time() + 601):
            rc, out = declarative.apply_plan(host, pid, yes=True, ssh_call=dispatch)
        self.assertEqual(rc, declarative.EXIT_PLAN_STALE)
        self.assertEqual(out["result"]["code"], "APPROVAL_EXPIRED")
        self.assertEqual(calls, [])
        declarative.approve_plan(host, pid)
        rc, out = declarative.apply_plan(host, pid, yes=True, ssh_call=dispatch)
        self.assertEqual(out["code"], "PROXY_PROBE_REQUIRED")
        self.assertEqual(restarts[0], 0)
        self.key_file.write_text("rotated-fixture", encoding="utf-8")
        rc, out = declarative.apply_plan(host, pid, yes=True, ssh_call=dispatch)
        self.assertEqual(out["result"]["code"], "CREDENTIAL_CHANGED")

        def advanced(*args, **kwargs):
            rc, doc, detail = dispatch(*args, **kwargs)
            if "current_generation" in doc:
                doc["current_generation"] += 1
            return rc, doc, detail

        pid = declarative.build_reconcile_plan(host)["plan_id"]
        declarative.approve_plan(host, pid)
        rc, _ = declarative.apply_plan(host, pid, yes=True, ssh_call=advanced, proxy_probe=self._probe)
        self.assertEqual(rc, declarative.EXIT_PLAN_STALE)
        self.assertEqual(restarts[0], 0)
        rc, doc = declarative.apply_plan(host, pid, yes=True, ssh_call=dispatch, proxy_probe=self._probe)
        self.assertEqual(rc, 0)
        self.assertEqual(doc["result"]["nodes"][self.node_id]["proxy_verification"], "CONFIRMED")
        rc, out = declarative.apply_plan(host, pid, yes=True, ssh_call=dispatch, proxy_probe=self._probe)
        self.assertNotEqual(rc, 0)
        self.assertEqual(out["code"], "APPROVAL_REQUIRED")
        self.assertEqual(restarts[0], 1)
        saved = declarative._plans_dir(host) / f"{pid}.json"
        altered = json.loads(saved.read_text())
        altered["changes"][0]["tag"] = "bob"
        saved.write_text(json.dumps(altered))
        with self.assertRaisesRegex(ValueError, "PLAN_STALE"):
            declarative.load_plan(host, pid)

    def test_ac60_04_failed_external_probe_restores_revoked_credentials(self):
        host = fleet._FLEET_HOST
        dispatch, calls, _ = self._make_ssh_dispatcher()
        declarative.migrate_workspace_to_desired(host)
        declarative.set_desired_user(host, "alice")

        def execute(probe):
            pid = declarative.build_reconcile_plan(host)["plan_id"]
            declarative.approve_plan(host, pid)
            return declarative.apply_plan(host, pid, yes=True, ssh_call=dispatch, proxy_probe=probe)

        self.assertEqual(execute(self._probe)[0], 0)
        users = self.node_paths["state_dir"] / "users.json"
        before = users.read_bytes()
        declarative.remove_desired_user(host, "alice")
        calls.clear()
        outcomes = iter([{"success": False, "reason": "HTTP_FAILED"}, {"success": True, "reason": "OK"}])
        rc, doc = execute(lambda *a, **kw: next(outcomes))
        self.assertEqual(rc, declarative.EXIT_ROLLED_BACK)
        self.assertEqual(doc["result"]["status"], "ROLLED_BACK")
        self.assertTrue(any("abort" in call for call in calls))
        self.assertEqual(users.read_bytes(), before)
        # A verified rollback can be planned again with fresh, independent approval.
        retried = declarative.build_reconcile_plan(host)
        self.assertNotEqual(doc["plan_id"], retried["plan_id"])
        self.assertFalse(retried["approval"]["approved"])
        self.assertEqual(execute(self._probe)[0], 0)

    def test_ac60_04_controller_recovers_lost_confirmation_without_replay(self):
        host = fleet._FLEET_HOST
        dispatch, calls, restarts = self._make_ssh_dispatcher()

        def lost_reply(host, node, argv, **kwargs):
            result = dispatch(host, node, argv, **kwargs)
            if "confirm" in argv:
                raise TimeoutError("fixture: reply lost after commit")
            return result

        declarative.migrate_workspace_to_desired(host)
        declarative.set_desired_user(host, "alice")
        plan = declarative.build_reconcile_plan(host)
        declarative.approve_plan(host, plan["plan_id"])
        rc, done = declarative.apply_plan(host, plan["plan_id"], yes=True, ssh_call=lost_reply,
                                          proxy_probe=self._probe)
        self.assertEqual(rc, 0)
        self.assertEqual(done["result"]["status"], "SUCCEEDED")
        self.assertEqual(restarts[0], 1)
        self.assertEqual(sum("apply" in argv for argv in calls), 1)
        self.assertEqual(calls[-1][3], "status")
        self.assertTrue(declarative.build_reconcile_plan(host)["noop"])

    def test_ac60_01_legacy_and_missing_observations_refuse_writes(self):
        host = fleet._FLEET_HOST
        path = fleet.fleet_registry_path()
        before = path.read_bytes()
        dispatch, calls, restarts = self._make_ssh_dispatcher()

        def old(host, node, argv, **kwargs):
            rc, doc, detail = dispatch(host, node, argv, **kwargs)
            if "capabilities" in argv:
                doc["node_version"] = "0.5.5"
            return rc, doc, detail

        refreshed = declarative.refresh_observed_nodes(host, ssh_call=old)
        self.assertEqual(refreshed["nodes"][0]["code"], "UNSUPPORTED")
        with self.assertRaisesRegex(RuntimeError, "fresh compatible"):
            declarative.migrate_workspace_to_desired(host)
        self.assertEqual(path.read_bytes(), before)
        self.assertEqual(restarts[0], 0)
        self.assertEqual(len(calls), 1)
        declarative.refresh_observed_nodes(host, ssh_call=dispatch)
        declarative.migrate_workspace_to_desired(host)
        with self.assertRaisesRegex(ValueError, "overwrite"):
            declarative.migrate_workspace_to_desired(host, force=True)
        manifest = self.home / "workspace.json"
        original = json.loads(manifest.read_text())
        self.assertEqual(original["schema_version"], 2)
        original["schema_version"] = 1
        manifest.write_text(json.dumps(original))
        with self.assertRaises(SystemExit), mock.patch.object(fleet, "ssh_run") as ssh:
            fleet.main(["desired", "set-user", "alice"])
        ssh.assert_not_called()

    def test_ac60_01_imperative_paths_refuse_first_generation_and_missing_capabilities(self):
        node = fleet.require_node(fleet.load_registry(), "lax")
        for version, caps in (("0.5.5", ["declarative-apply/v1"]), ("0.6.0", ["telemetry/v1"])):
            commands = []

            def respond(*args, **kwargs):
                argv = args[3]
                commands.append(argv)
                self.assertIn(argv[1], ("identity", "capabilities"))
                data = ({"vincula_version": version, "node_id": self.node_id, "instance_id": self.instance_id}
                        if argv[1] == "identity" else
                        {"schema": "capabilities/v1", "node_version": version, "capabilities": caps})
                return subprocess.CompletedProcess(argv, 0, json.dumps(data), "")

            with mock.patch.object(fleet, "ssh_run", side_effect=respond):
                state, _, message = fleet.ssh_remote_json(node, ["vcl", "user", "rotate", "alice", "--json"])
            self.assertEqual(state, "FAIL")
            self.assertIn("UNSUPPORTED", message)
            self.assertEqual(len(commands), 1 if version == "0.5.5" else 2)

    def test_ac60_04_watchdog_and_lost_confirm(self):
        paths = self.node_paths
        marker = paths["tx_dir"] / "active_txn.json"
        config = paths["config_path"]
        before = config.read_bytes()
        checks = dict(check_runner=lambda _: (True, ""), restart_runner=lambda _: (True, ""),
                      health_runner=lambda _: (True, ""))
        spec = {"operation_id": "attempt1", "port": 8443, "confirmation_timeout": 120}
        rc, out = config_tx.apply_transaction(spec=spec, watchdog=lambda *_: False, **checks, **paths)
        self.assertEqual(out["code"], "WATCHDOG_UNAVAILABLE")
        self.assertFalse(marker.exists())
        self.assertEqual(config.read_bytes(), before)
        arm = mock.Mock(return_value=True)
        rc, out = config_tx.apply_transaction(spec=spec, watchdog=arm, **checks, **paths)
        self.assertEqual(out["status"], "AWAITING_CONFIRMATION")
        arm.assert_called_once_with("attempt1", 120)
        self.assertTrue(marker.exists())
        self.assertNotEqual(config.read_bytes(), before)
        verify = {k: checks[k] for k in ("restart_runner", "health_runner")}
        rc, _ = config_tx.finalize_transaction(operation_id="other", decision="expire", **verify, **paths)
        self.assertEqual(rc, config_tx.EXIT_PLAN_STALE)
        with mock.patch.object(config_tx.time, "monotonic", return_value=time.monotonic() + 130):
            rc, doc = config_tx.finalize_transaction(operation_id="attempt1", decision="expire", **verify, **paths)
        self.assertEqual(rc, config_tx.EXIT_PARTIAL)
        self.assertEqual(doc["code"], "RECOVERY_PROBE_REQUIRED")
        self.assertEqual(config.read_bytes(), before)
        self.assertTrue(marker.exists())
        dispatch, calls, _ = self._make_ssh_dispatcher()
        host = fleet._FLEET_HOST
        node = fleet.require_node(fleet.load_registry(), "lax")
        rc, _, _ = declarative.verify_recovery(host, node, "attempt1",
                                                lambda *a, **kw: {"success": False}, caller=dispatch)
        self.assertEqual(rc, config_tx.EXIT_PARTIAL)
        self.assertTrue(marker.exists())
        self.assertFalse(any("confirm-recovery" in call for call in calls))
        rc, doc, _ = declarative.verify_recovery(host, node, "attempt1", self._probe, caller=dispatch)
        self.assertEqual(rc, config_tx.EXIT_ROLLED_BACK)
        self.assertEqual(doc["proxy_verification"], "CONFIRMED")
        self.assertFalse(marker.exists())
        spec["operation_id"] = "attempt2"
        config_tx.apply_transaction(spec=spec, watchdog=arm, **checks, **paths)
        rc, first = config_tx.finalize_transaction(operation_id="attempt2", decision="confirm", **verify, **paths)
        self.assertEqual(rc, 0)
        rc, second = config_tx.finalize_transaction(operation_id="attempt2", decision="confirm", **verify, **paths)
        self.assertEqual(first, second)
        self.assertEqual(second["generation"], 2)

    def test_ac60_04_guard_and_commit_crashes(self):
        paths = self.node_paths
        guard = {k: paths[k] for k in ("state_dir", "config_path", "tx_dir")}
        for where, expected in (("mid_activate", 443), ("before_commit", 443), ("after_commit", 8443)):
            with self.subTest(where=where):
                with mock.patch.dict(os.environ, {"VCL_TX_FAIL_STAGE": where}):
                    with self.assertRaises(config_tx.TransactionCrashInjected):
                        config_tx.apply_transaction(spec={"port": 8443}, check_runner=lambda _: (True, ""),
                                                    restart_runner=lambda _: (True, ""), health_runner=lambda _: (True, ""),
                                                    **paths)
                if where != "after_commit":
                    with self.assertRaisesRegex(ValueError, "incomplete"):
                        config_tx.guard_start(**guard)
                with mock.patch.object(config_tx, "_boot_id", return_value="different-boot"):
                    config_tx.guard_start(**guard)
                self.assertEqual(config_tx.transaction_status(**guard)["port"], expected)
                self.assertTrue((paths["tx_dir"] / "active_txn.json").exists())
                result = config_tx.recover_if_needed(**guard, restart_runner=lambda _: (True, ""),
                                                     health_runner=lambda _: (True, ""))
                self.assertEqual(result["state"], "RECOVERED")

    @unittest.skipUnless(sys.platform == "linux", "Linux installer integration")
    def test_ac60_09_installer_and_transactions_share_identity_and_sni(self):
        # Use the production shell renderers, including the accounting routes.
        # Deliberately keep the advertised VPS address different from the SNI.
        script = r"""
source ./vincula.sh
target=$(select_reality_host)
mkdir -p "$1"
owner=11111111-1111-4111-8111-111111111111
private=mock_private_key
public=mock_public_key
sid=abcd1234
render_state "$1/state.json" 203.0.113.10 443 "$target" "$owner" "$private" "$public" "$sid" \
  2026-08-12T00:00:00Z amd64 false false 0 0 /var/lib/sing-box /usr/sbin/nologin "$2" test "$3"
render_users "$1/users.json" "$owner" 2026-08-12T00:00:00Z "" "" "$2"
render_settings "$1/config.toml" 203.0.113.10 443 "$target" amd64 9090 test-secret 90 90 "$2" test
render_sing_box_config_from_registry "$1/config.json" "$1/users.json" "$private" "$sid" \
  443 "$target" 0.0.0.0 9090 test-secret true
render_vless_uri "$owner" 203.0.113.10 443 "$target" "$public" "$sid" > "$1/owner.uri"
printf '%s\n' "$VINCULA_VERSION" > "$1/VERSION"
"""
        for selected in (None, "aws.amazon.com", "www.cisco.com", "www.cloudflare.com"):
            expected = selected or "www.apple.com"
            with self.subTest(host=expected):
                env = os.environ.copy()
                env.pop("VCL_REALITY_HOST", None)
                if selected:
                    env["VCL_REALITY_HOST"] = selected
                dest = self.base / expected
                subprocess.run(["bash", "-c", script, "test", str(dest), self.node_id, self.instance_id],
                               cwd=ROOT, env=env, check=True, capture_output=True)
                args = dict(state_dir=dest, config_path=dest / "config.json", tx_dir=dest / "tx")
                status = config_tx.transaction_status(**args)
                self.assertEqual(status["reality_server_name"], expected)
                before = (dest / "owner.uri").read_bytes()
                self.assertIn(f"@203.0.113.10:443?".encode(), before)
                self.assertIn(f"&sni={expected}&".encode(), before)
                restart = mock.Mock(return_value=(True, ""))
                runners = dict(check_runner=lambda _: (True, ""), restart_runner=restart,
                               health_runner=lambda _: (True, ""))
                rc, doc = config_tx.apply_transaction(spec={"port": 443}, **args, **runners)
                self.assertEqual((rc, doc["status"]), (0, "NOOP"))
                restart.assert_not_called()
                uid = str(uuid.uuid4())
                with mock.patch.dict(os.environ, {"VCL_REALITY_HOST": "different.example"}):
                    rc, doc = config_tx.apply_transaction(
                        spec={"users": [{"tag": "owner", "enabled": True},
                                        {"tag": "alice", "user_id": uid, "enabled": True}]},
                        **args, **runners)
                self.assertEqual((rc, doc["status"]), (0, "SUCCEEDED"))
                self.assertEqual(before, (dest / "owner.uri").read_bytes())
                tls = json.loads((dest / "config.json").read_text())["inbounds"][0]["tls"]
                self.assertEqual((tls["server_name"], tls["reality"]["handshake"]["server"]), (expected, expected))
                self.assertEqual((dest / "config.json").stat().st_mode & 0o777, 0o640)

    @unittest.skipUnless(sys.platform == "linux", "Linux registry and flock integration")
    def test_ac60_03_cli_rotation_invalidates_approval_and_preserves_account(self):
        host = fleet._FLEET_HOST
        dispatch, calls, restarts = self._make_ssh_dispatcher()
        declarative.migrate_workspace_to_desired(host)
        declarative.set_desired_user(host, "alice")
        initial = declarative.build_reconcile_plan(host)
        declarative.approve_plan(host, initial["plan_id"])
        rc, _ = declarative.apply_plan(host, initial["plan_id"], yes=True, ssh_call=dispatch, proxy_probe=self._probe)
        self.assertEqual(rc, 0)
        declarative.set_desired_user(host, "bob")
        pending = declarative.build_reconcile_plan(host)
        declarative.approve_plan(host, pending["plan_id"])
        state_dir = self.node_paths["state_dir"]
        users = state_dir / "users.json"
        before = json.loads(users.read_text())["users"]
        env = dict(os.environ, VCL_LOCK_FILE=str(self.base / "vcl.lock"))
        script = r"""
source ./vincula.sh
users_registry_mutate "$1/users.json" rotate alice "$2" "$3"
render_sing_box_config_from_registry "$4" "$1/users.json" \
  "$(json_quoted_field "$1/state.json" reality_private_key)" \
  "$(json_quoted_field "$1/state.json" reality_short_id)" \
  443 www.cloudflare.com 0.0.0.0 9090 "$(toml_get "$1/config.toml" clash_api_secret)" true
"""
        subprocess.run(["bash", "-c", script, "test", str(state_dir), str(uuid.uuid4()), self.node_id,
                        str(self.node_paths["config_path"])], cwd=ROOT, env=env, check=True, capture_output=True)
        after = json.loads(users.read_text())["users"]
        self.assertEqual(before[0], after[0])
        self.assertEqual(before[1]["user_id"], after[1]["user_id"])
        self.assertEqual([c["status"] for c in after[1]["credentials"]], ["revoked", "active"])
        calls.clear()
        rc, _ = declarative.apply_plan(host, pending["plan_id"], yes=True, ssh_call=dispatch, proxy_probe=self._probe)
        self.assertEqual(rc, declarative.EXIT_PLAN_STALE)
        self.assertEqual(restarts[0], 1)
        self.assertFalse(any("apply" in argv for argv in calls))

    def test_fake_ssh_fixture_and_ui_declarative_surface(self) -> None:
        fake_ssh = _load_mod("fake_ssh_decl_fixture", "tests/fixtures/fake-ssh")
        caps_doc = fake_ssh._fake_capabilities_doc()
        self.assertIn("declarative-apply/v1", caps_doc["capabilities"])
        self.assertIn("reconfigure/v1", caps_doc["capabilities"])

        with mock.patch.dict(os.environ, {"VCL_FAKE_DISABLE_DECLARATIVE": "1"}):
            caps_old = fake_ssh._fake_capabilities_doc()
            self.assertNotIn("declarative-apply/v1", caps_old["capabilities"])

        # UI GET /api/declarative read-only check on unmigrated workspace never creates declarative files
        ui_empty = declarative.readonly_ui_summary(fleet._FLEET_HOST)
        self.assertFalse(ui_empty["desired_active"])
        self.assertFalse(declarative._plans_dir(fleet._FLEET_HOST, create=False).exists())

        # Migrate + test `node reconfigure --plan --json` and `node reconfigure --apply` CLI paths
        declarative.migrate_workspace_to_desired(fleet._FLEET_HOST)
        buf = io.StringIO()
        with redirect_stdout(buf):
            rc_cli = fleet.main(
                ["node", "reconfigure", "lax", "--port", "9443", "--sni", "www.apple.com", "--json"]
            )
        self.assertEqual(rc_cli, 0)
        plan_doc = json.loads(buf.getvalue())
        self.assertEqual(plan_doc["type"], "node.reconfigure")
        self.assertEqual(plan_doc["action"], "APPLY")

        ui_active = declarative.readonly_ui_summary(fleet._FLEET_HOST)
        self.assertTrue(ui_active["desired_active"])
        self.assertTrue(any(p["plan_id"] == plan_doc["plan_id"] for p in ui_active["plans"]))


if __name__ == "__main__":
    unittest.main()
