"""Unit and integration tests for 0.6.0 M0: SSH & Observer 3-layer closed loop (F06-01 / AC-6.0-00)."""

from __future__ import annotations

import base64
import contextlib
import hashlib
import importlib.machinery
import importlib.util
import io
import json
import os
import struct
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
SCHEMA_V1 = ROOT / "schemas" / "monitor" / "v1.schema.json"
SCHEMA_V3 = ROOT / "schemas" / "monitor" / "v3.schema.json"
FAKE_SSH = ROOT / "tests" / "fixtures" / "fake-ssh"
FAKE_SCP = ROOT / "tests" / "fixtures" / "fake-scp"
FAKE_KEYSCAN = ROOT / "tests" / "fixtures" / "fake-ssh-keyscan"
FAKE_ADD = ROOT / "tests" / "fixtures" / "fake-ssh-add.py"


def _load(name: str, rel_path: str):
    spec = importlib.util.spec_from_file_location(name, ROOT / rel_path)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _ed25519_pub_line(seed_label: str = "m0-test", comment: str = "test@local") -> str:
    seed = hashlib.sha256(seed_label.encode("utf-8")).digest()
    ktype = b"ssh-ed25519"
    blob = struct.pack(">I", len(ktype)) + ktype + struct.pack(">I", len(seed)) + seed
    return f"ssh-ed25519 {base64.b64encode(blob).decode('ascii')} {comment}"


def _sample_telemetry_snapshot(node_id: str, instance_id: str) -> dict:
    from datetime import datetime, timezone

    now_iso = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    return {
        "schema": "telemetry/v1",
        "node_id": node_id,
        "instance_id": instance_id,
        "observed_at": now_iso,
        "uptime_seconds": 1200,
        "load": {"load1": 0.1, "load5": 0.1, "load15": 0.1},
        "memory": {"total_bytes": 1073741824, "used_bytes": 268435456},
        "filesystem": {"mount": "/", "total_bytes": 10737418240, "used_bytes": 2147483648},
        "network": {"rx_bytes": 4096, "tx_bytes": 8192},
        "sing_box": {"active": True, "connection_count": 2, "restart_count": 0, "last_restart_at": None},
        "accountd": {"active": True, "last_poll_age_seconds": 5, "export_seq": 10, "last_event_age_seconds": 6},
    }


class M0SshObserverTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.fleet_home = self.root / "fleet-home"
        self.xdg_cfg = self.root / "xdg"
        self.state_dir = self.root / "state"
        self.fake_state = self.root / "fake-state"
        self.env_patch = mock.patch.dict(
            os.environ,
            {
                "VCL_FLEET_HOME": str(self.fleet_home),
                "XDG_CONFIG_HOME": str(self.xdg_cfg),
                "APPDATA": str(self.xdg_cfg),
                "LOCALAPPDATA": str(self.state_dir),
                "VCL_FLEET_LOCAL_STATE": str(self.state_dir),
                "VCL_FAKE_STATE_DIR": str(self.fake_state),
                "VCL_FLEET_SSH": str(FAKE_SSH),
                "VCL_FLEET_SCP": str(FAKE_SCP),
                "VCL_FLEET_SSH_KEYSCAN": str(FAKE_KEYSCAN),
                "VCL_FLEET_SSH_ADD": str(FAKE_ADD),
            },
            clear=False,
        )
        self.env_patch.start()
        self.addCleanup(self.env_patch.stop)
        self.fleet = _load(f"m0_fleet_{id(self)}", "lib/vincula-fleet.py")
        self.access = _load(f"m0_access_{id(self)}", "lib/access.py")
        self.access.bind(self.fleet._FLEET_HOST)
        self.transport = _load(f"m0_tr_{id(self)}", "lib/ssh_transport.py")
        self.observer = _load(f"m0_obs_{id(self)}", "lib/observer.py")
        self.store_mod = _load(f"m0_store_{id(self)}", "lib/observation/store.py")
        self.provision = _load(f"m0_prov_{id(self)}", "lib/provision.py")
        self.node_upgrade = _load(f"m0_upg_{id(self)}", "lib/node_upgrade.py")

    def _init_workspace(self) -> tuple[Path, Path]:
        self.fleet.main(["workspace", "init"])
        admin_priv = self.root / "id_admin"
        obs_priv = self.root / "id_obs_ed25519"
        admin_priv.write_text("-----BEGIN OPENSSH PRIVATE KEY-----\nfake\n", encoding="utf-8")
        Path(f"{admin_priv}.pub").write_text(_ed25519_pub_line("admin"), encoding="utf-8")
        obs_priv.write_text("-----BEGIN OPENSSH PRIVATE KEY-----\nfake\n", encoding="utf-8")
        Path(f"{obs_priv}.pub").write_text(_ed25519_pub_line("observe"), encoding="utf-8")
        return admin_priv, obs_priv

    # --- Wiring 1: Observer ssh-ed25519 extraction, validation & sync ---

    def test_validate_ed25519_and_extract_sidecar_and_ssh_keygen(self) -> None:
        valid = _ed25519_pub_line("obs1")
        self.assertEqual(self.access.validate_ed25519_public_key(f"# comment\n{valid}\n"), valid)

        with self.assertRaises(ValueError) as ctx_rsa:
            self.access.validate_ed25519_public_key("ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDK9test user@host")
        self.assertIn("OBSERVE_KEY_TYPE_UNSUPPORTED", str(ctx_rsa.exception))

        with self.assertRaises(ValueError) as ctx_ecdsa:
            self.access.validate_ed25519_public_key("ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTY= user@host")
        self.assertIn("OBSERVE_KEY_TYPE_UNSUPPORTED", str(ctx_ecdsa.exception))

        with self.assertRaises(ValueError) as ctx_bad:
            self.access.validate_ed25519_public_key("ssh-ed25519 not-valid-base64!")
        self.assertIn("INVALID_PUBLIC_KEY", str(ctx_bad.exception))

        # Sidecar .pub wins when present
        priv = self.root / "id_sidecar"
        priv.write_text("-----BEGIN OPENSSH PRIVATE KEY-----\nbody\n", encoding="utf-8")
        Path(f"{priv}.pub").write_text(valid + "\n", encoding="utf-8")
        self.assertEqual(self.access.extract_identity_public_key(priv), valid)

        # Sidecar-less private key falls back to ssh-keygen -y
        priv_no_pub = self.root / "id_keygen_only"
        priv_no_pub.write_text("-----BEGIN OPENSSH PRIVATE KEY-----\nbody\n", encoding="utf-8")
        with mock.patch.object(
            subprocess,
            "run",
            return_value=subprocess.CompletedProcess(["ssh-keygen"], 0, valid + "\n", ""),
        ) as run_mock:
            self.assertEqual(self.access.extract_identity_public_key(priv_no_pub), valid)
            self.assertEqual(run_mock.call_args.args[0][1:], ["-y", "-f", str(priv_no_pub)])

    def test_observe_binding_rejects_non_ed25519_and_agent_planning(self) -> None:
        self._init_workspace()
        rsa_key = self.root / "id_rsa"
        rsa_key.write_text("-----BEGIN RSA PRIVATE KEY-----\nbody\n", encoding="utf-8")
        Path(f"{rsa_key}.pub").write_text(
            "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDK9testuser1234567890testuser test",
            encoding="utf-8",
        )
        with self.assertRaises(SystemExit):
            self.access.plan_node_credential_binding({"name": "lax"}, "observe", str(rsa_key))

        # Admin still allows RSA key when not observe
        ref_admin, needs_write = self.access.plan_node_credential_binding({"name": "lax"}, "admin", str(rsa_key))
        self.assertEqual(ref_admin, "lax-admin")
        self.assertTrue(needs_write)

        # Agent planning for observe
        os.environ["VCL_FAKE_AGENT_COUNT"] = "2"
        fp = self.access.read_agent_keys()["keys"][0]["fingerprint"]
        obs_ref, obs_write = self.access.plan_node_agent_credential_binding({"name": "lax"}, "observe", fp)
        self.assertEqual(obs_ref, "lax-observe")
        self.assertTrue(obs_write)

    def test_sync_observer_and_upgrade_auto_sync(self) -> None:
        admin_priv, obs_priv = self._init_workspace()
        self.fleet.bind_identity_file("lax-admin", str(admin_priv))
        self.fleet.bind_identity_file("lax-obs", str(obs_priv))
        reg = self.fleet.load_registry()
        node = self.fleet.add_node(
            reg,
            node_id="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            name="lax",
            ssh_host="203.0.113.10",
            ssh_user="root",
            admin_credential_ref="lax-admin",
            observe_credential_ref="lax-obs",
        )
        self.fleet.save_registry(None, reg)
        self.assertEqual(node["observe_ssh_user"], "vincula-observer")

        # Prepare fake-ssh lax state dir and invoke fake-ssh / fake-scp directly
        (self.fake_state / "lax").mkdir(parents=True, exist_ok=True)
        fake_ssh_loader = importlib.machinery.SourceFileLoader(f"fake_ssh_{id(self)}", str(FAKE_SSH))
        fake_ssh_spec = importlib.util.spec_from_loader(fake_ssh_loader.name, fake_ssh_loader)
        assert fake_ssh_spec is not None and fake_ssh_spec.loader is not None
        fake_ssh_mod = importlib.util.module_from_spec(fake_ssh_spec)
        fake_ssh_spec.loader.exec_module(fake_ssh_mod)

        def inproc_ssh(host, user, port, remote_cmd, **kwargs):
            argv = self.fleet.ssh_argv(host, user, port, remote_cmd, batch=kwargs.get("batch", True), extra=kwargs.get("extra"), identity_file=kwargs.get("identity_file"))
            out, err = io.StringIO(), io.StringIO()
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                rc = fake_ssh_mod.main(argv)
            return subprocess.CompletedProcess(argv, rc, out.getvalue(), err.getvalue())

        def inproc_scp(*, port, src, dest, **kwargs):
            _host_part, rpath = dest.split(":", 1)
            target_file = self.fake_state / "lax" / Path(rpath).name
            target_file.parent.mkdir(parents=True, exist_ok=True)
            target_file.write_bytes(Path(src).read_bytes())
            return subprocess.CompletedProcess(["scp", src, dest], 0, "", "")

        with mock.patch.object(self.fleet, "ssh_run", side_effect=inproc_ssh), mock.patch.object(
            self.fleet, "scp_run", side_effect=inproc_scp
        ):
            res = self.fleet.sync_node_observer(node)
            self.assertTrue(res["ok"])
            self.assertEqual(res["observe_ssh_user"], "vincula-observer")
            installed_pub = (self.fake_state / "lax" / "observer_authorized_keys").read_text(encoding="utf-8").strip()
            self.assertEqual(installed_pub, Path(f"{obs_priv}.pub").read_text(encoding="utf-8").strip())

            # CLI `access sync-observer lax --json` works cleanly
            rc = self.fleet.main(["access", "sync-observer", "lax", "--json"])
            self.assertEqual(rc, 0)

    def test_upgrade_apply_syncs_observer_key_when_bound(self) -> None:
        node = {
            "name": "lax",
            "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            "ssh_host": "203.0.113.10",
            "ssh_user": "root",
            "ssh_port": 22,
            "admin_credential_ref": "lax-admin",
            "observe_credential_ref": "lax-obs",
            "observe_ssh_user": "vincula-observer",
        }
        host_stub = mock.Mock()
        host_stub.NODE_PAYLOAD_VERSION = "0.6.0"
        host_stub.has_bound_observe_credential.return_value = True
        host_stub.sync_node_observer.return_value = {"ok": True}
        host_stub.node_identity_file_for_class.return_value = None
        host_stub.ssh_run.return_value = subprocess.CompletedProcess(["ssh"], 0, "", "")
        host_stub.observation_ssh_json.side_effect = [
            # run_upgrade_plan (admin identity)
            ("OK", {"vincula_version": "0.6.0-test", "node_id": node["node_id"], "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"}, ""),
            # post verify
            ("OK", {"ok": True}, ""),
            # post capabilities
            ("OK", {"schema": "capabilities/v1", "node_version": "0.6.0", "capabilities": ["telemetry/v1", "observer-batch/v1"]}, ""),
            # post identity
            ("OK", {"vincula_version": "0.6.0", "node_id": node["node_id"], "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"}, ""),
        ]
        prov_stub = mock.Mock()
        prov_stub.NODE_PAYLOAD_VERSION = "0.6.0"
        prov_stub._resolve_privilege_mode.return_value = "root"
        prov_stub.resolve_node_payload.return_value = {}
        prov_stub.verify_local_payload.return_value = {"sha256": "a" * 64}
        prov_stub._create_remote_stage.return_value = "/tmp/stage"
        prov_stub._remote_stage_paths.return_value = {"tar": "/tmp/stage/p.tar", "unpack": "/tmp/stage/u"}
        prov_stub.installer_remote_argv.return_value = ["bash", "/tmp/stage/u/vincula.sh"]
        host_stub.load_provision_module.return_value = prov_stub
        caps_mod = _load("m0_caps_stub", "lib/observation/capabilities.py")
        host_stub.load_observation_capabilities_module.return_value = caps_mod
        host_stub._load_ssh_transport = None
        self.node_upgrade.bind(host_stub)
        # Exercise the upgrade implementation on an isolated synthetic version pair.
        with mock.patch.dict(self.node_upgrade.UPGRADE_ALLOWLIST, {"0.6.0-test": "0.6.0"}), mock.patch.object(
            self.node_upgrade,
            "_prepare_remote",
            return_value={
                "state": "SUCCEEDED",
                "backup": {"path": "/tmp/b.tar"},
                "checkpoint": {"path": "/tmp/ckpt"},
            },
        ):
            out = self.node_upgrade.run_upgrade_apply(node, confirmed=True)
        self.assertEqual(out["state"], "SUCCESS", out)
        self.assertTrue(out["observer_synced"])
        host_stub.sync_node_observer.assert_called_once()

    # --- Wiring 2: observer-batch/v1 single-session sampling ---

    def test_observer_allowed_and_run_batch_envelope(self) -> None:
        self.assertEqual(self.observer.parse_command("vcl telemetry batch --json"), ["telemetry", "batch", "--json"])
        self.assertEqual(
            self.observer.parse_command("vcl telemetry batch --with-inspect --json"),
            ["telemetry", "batch", "--with-inspect", "--json"],
        )
        with self.assertRaises(ValueError):
            self.observer.parse_command("vcl telemetry batch --unknown --json")

        seen: list[str] = []

        def fake_exec(name: str, args: list[str], cap: int) -> dict:
            seen.append(name)
            return {"ok": True, "state": "OK", "rc": 0, "payload": {"schema": f"{name}/v1"}}

        rc, doc = self.observer.run_batch(with_inspect=False, execute=fake_exec)
        self.assertEqual(rc, 0)
        self.assertEqual(doc["schema"], "observer-batch/v1")
        self.assertFalse(doc["with_inspect"])
        self.assertEqual(seen, ["capabilities", "identity", "status", "telemetry", "audit", "users"])

        seen.clear()
        rc2, doc2 = self.observer.run_batch(with_inspect=True, execute=fake_exec)
        self.assertEqual(rc2, 0)
        self.assertTrue(doc2["with_inspect"])
        self.assertIn("inspect", doc2["sections"])

    def test_fetch_node_telemetry_uses_single_batch_ssh_call_without_legacy_retry(self) -> None:
        admin_priv, obs_priv = self._init_workspace()
        self.fleet.bind_identity_file("lax-admin", str(admin_priv))
        self.fleet.bind_identity_file("lax-obs", str(obs_priv))
        node = {
            "name": "lax",
            "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            "ssh_host": "203.0.113.10",
            "ssh_user": "root",
            "ssh_port": 22,
            "admin_credential_ref": "lax-admin",
            "observe_credential_ref": "lax-obs",
            "observe_ssh_user": "vincula-observer",
        }
        iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
        batch_doc = {
            "schema": "observer-batch/v1",
            "utc_now": "2026-11-21T00:00:00Z",
            "with_inspect": False,
            "sections": {
                "capabilities": {
                    "ok": True,
                    "state": "OK",
                    "rc": 0,
                    "payload": {
                        "schema": "capabilities/v1",
                        "node_version": "0.6.0",
                        "capabilities": ["telemetry/v1", "observer-batch/v1"],
                    },
                },
                "identity": {
                    "ok": True,
                    "state": "OK",
                    "rc": 0,
                    "payload": {"node_id": node["node_id"], "instance_id": iid},
                },
                "status": {"ok": True, "state": "OK", "rc": 0, "payload": {"ok": True}},
                "telemetry": {
                    "ok": True,
                    "state": "OK",
                    "rc": 0,
                    "payload": _sample_telemetry_snapshot(node["node_id"], iid),
                },
            },
        }
        ssh_calls: list[tuple] = []

        def fake_batch_ssh(host, user, port, remote_cmd, **kwargs):
            ssh_calls.append((user, tuple(remote_cmd)))
            return subprocess.CompletedProcess(remote_cmd, 0, json.dumps(batch_doc), "")

        with mock.patch.object(self.fleet, "ssh_run", side_effect=fake_batch_ssh):
            res = self.fleet.fetch_node_telemetry(node)
        self.assertEqual(res["state"], "OK", res)
        self.assertEqual(len(ssh_calls), 1)
        self.assertEqual(ssh_calls[0][0], "vincula-observer")
        self.assertEqual(ssh_calls[0][1], ("vcl", "telemetry", "batch", "--json"))

        # Fail closed on AUTH_FAILED/TIMEOUT without second SSH call
        ssh_calls.clear()

        def fake_auth_fail(host, user, port, remote_cmd, **kwargs):
            ssh_calls.append(tuple(remote_cmd))
            return subprocess.CompletedProcess(remote_cmd, 255, "", "Permission denied (publickey).\n")

        with mock.patch.object(self.fleet, "ssh_run", side_effect=fake_auth_fail):
            fail_res = self.fleet.fetch_node_telemetry(node)
        self.assertEqual(fail_res["state"], "AUTH_FAILED")
        self.assertEqual(len(ssh_calls), 1)

        # Unknown legacy versions cannot authorize a fallback.
        ssh_calls.clear()
        legacy_responses = {
            ("vcl", "telemetry", "batch", "--json"): (127, "", "Unknown command: batch"),
            ("vcl", "capabilities", "--json"): (0, json.dumps({"schema": "capabilities/v1", "node_version": "0.6.0", "capabilities": ["telemetry/v1"]}), ""),
            ("vcl", "telemetry", "snapshot", "--json"): (0, json.dumps(_sample_telemetry_snapshot(node["node_id"], iid)), ""),
            ("vcl", "identity", "--json"): (0, json.dumps({"node_id": node["node_id"], "instance_id": iid}), ""),
        }

        def fake_legacy_ssh(host, user, port, remote_cmd, **kwargs):
            ssh_calls.append(tuple(remote_cmd))
            rc, out, err = legacy_responses[tuple(remote_cmd)]
            return subprocess.CompletedProcess(remote_cmd, rc, out, err)

        with mock.patch.object(self.fleet, "ssh_run", side_effect=fake_legacy_ssh):
            leg_res = self.fleet.fetch_node_telemetry(node)
        self.assertEqual(leg_res["state"], "UNSUPPORTED", leg_res)
        self.assertEqual(len(ssh_calls), 1)

    # --- Wiring 3: POSIX ControlMaster/ControlPersist & zero root fallback ---

    def test_posix_mux_options_isolation_length_invalidation_and_retry(self) -> None:
        with mock.patch.object(os, "name", "posix"):
            self.assertTrue(self.access.ssh_mux_enabled())
            with mock.patch.dict(os.environ, {"VCL_SSH_MUX": "0"}, clear=False):
                self.assertFalse(self.access.ssh_mux_enabled())

        short_ctl = self.root / "ctl"
        short_ctl.mkdir(parents=True, exist_ok=True)
        with mock.patch.object(self.access, "ssh_mux_enabled", return_value=True), mock.patch.dict(
            os.environ, {"VCL_SSH_CONTROL_DIR": str(short_ctl)}, clear=False
        ):
            opts_obs = self.access.ssh_mux_options(
                "203.0.113.10",
                "vincula-observer",
                22,
                credential_class="observe",
                identity_file="/k/obs",
            )
            opts_adm = self.access.ssh_mux_options(
                "203.0.113.10",
                "root",
                22,
                credential_class="admin",
                identity_file="/k/adm",
            )
            self.assertIn("ControlMaster=auto", opts_obs)
            self.assertIn("ControlPersist=60", opts_obs)
            sock_obs = next(o.split("=", 1)[1] for o in opts_obs if o.startswith("ControlPath="))
            sock_adm = next(o.split("=", 1)[1] for o in opts_adm if o.startswith("ControlPath="))
            self.assertNotEqual(sock_obs, sock_adm)
            self.assertLess(len(sock_obs.encode("utf-8")), 104)

            # Invalidation removes c-*.sock files
            dummy_sock = short_ctl / "c-0123456789abcdef01234567.sock"
            dummy_sock.write_text("", encoding="utf-8")
            removed = self.access.invalidate_control_sockets()
            self.assertGreaterEqual(removed, 1)
            self.assertFalse(dummy_sock.exists())

            # Retry once with use_mux=False when control socket fails
            calls: list[list[str]] = []

            def fake_exec(argv, **kwargs):
                calls.append(list(argv))
                if len(calls) == 1:
                    return subprocess.CompletedProcess(argv, 255, "", "Control socket connect(/tmp/x.sock): No such file or directory")
                return subprocess.CompletedProcess(argv, 0, '{"ok":true}', "")

            with mock.patch.object(self.access, "_ssh_exec_argv", side_effect=fake_exec):
                proc = self.access.ssh_run(
                    "203.0.113.10",
                    "vincula-observer",
                    22,
                    ["vcl", "status", "--json"],
                    credential_class="observe",
                )
            self.assertEqual(proc.returncode, 0)
            self.assertEqual(len(calls), 2)
            self.assertTrue(any("ControlMaster=auto" in a for a in calls[0]))
            self.assertFalse(any("ControlMaster=auto" in a for a in calls[1]))

    def test_observe_ssh_user_zero_root_fallback_and_sync_probe_routing(self) -> None:
        self._init_workspace()
        for bad_user in (None, "", "root"):
            node = {
                "name": "lax",
                "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
                "ssh_host": "203.0.113.10",
                "ssh_user": "root",
                "ssh_port": 22,
                "admin_credential_ref": "lax-admin",
                "observe_credential_ref": "lax-obs",
            }
            if bad_user is not None:
                node["observe_ssh_user"] = bad_user
            facts: dict = {}
            called: list[str] = []
            st, pl, _detail = self.transport.ssh_remote_json_for_class(
                node=node,
                remote_cmd=["vcl", "capabilities", "--json"],
                credential_class="observe",
                ssh_run=lambda *a, **k: called.append("ran") or subprocess.CompletedProcess([], 0, "{}", ""),
                identity_for_class=lambda n, c: "/tmp/k",
                failure_detail=lambda p: p.stderr or "",
                facts=facts,
            )
            self.assertEqual(st, "ERROR")
            self.assertIsNone(pl)
            self.assertEqual(called, [])
            self.assertEqual(facts["phase"], "credential")
            self.assertEqual(facts["code"], "CREDENTIAL_UNBOUND")
            self.assertEqual(facts["credential_state"], "OBSERVE_USER_UNCONFIGURED")

        # sync_full_one_node routes read-only probes (identity/status) to observe
        seen_cmds: list[tuple[str, tuple[str, ...]]] = []

        def mock_ssh_remote_json(n, cmd, **kwargs):
            cls = kwargs.get("credential_class", "admin")
            seen_cmds.append((cls, tuple(cmd)))
            if cmd[:2] == ["vcl", "identity"]:
                return "OK", {"node_id": n["node_id"], "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", "vincula_version": "0.6.0", "utc_now": "2026-11-21T00:00:00Z"}, ""
            if cmd[:2] == ["vcl", "status"]:
                return "OK", {"ok": True, "proxy": {"ok": True}, "accounting": {"ok": True}}, ""
            if cmd[:2] == ["vcl", "user"]:
                return "OK", {"users": []}, ""
            if cmd[:2] == ["vcl", "audit"]:
                return "OK", {"events": [], "cursor": 0, "has_more": False, "db_state": "OK", "node_id": n["node_id"], "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"}, ""
            return "OK", {}, ""

        conn = self.fleet.open_fleet_db()
        self.addCleanup(conn.close)
        with mock.patch.object(self.fleet, "ssh_remote_json", side_effect=mock_ssh_remote_json), mock.patch.object(
            self.fleet,
            "catch_up_audit_pages",
            return_value={
                "status": "OK",
                "last_event_id": 0,
                "cursor": 0,
                "inserted": 0,
                "updated": 0,
                "ignored": 0,
                "skipped_unlabeled": 0,
                "pages": 0,
                "more_pending": False,
                "error": None,
                "error_code": None,
                "error_phase": None,
                "retryable": False,
            },
        ), mock.patch.object(
            self.fleet, "_list_users_on_node", return_value=([], None)
        ):
            self.fleet.sync_full_one_node(
                conn,
                {"name": "lax", "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", "enabled": True, "status": "active", "ssh_host": "203.0.113.10", "ssh_user": "root", "ssh_port": 22},
                now_iso="2026-11-21T00:00:00Z",
            )
        id_status_classes = [cls for cls, cmd in seen_cmds if cmd[:2] in (("vcl", "identity"), ("vcl", "status"))]
        self.assertEqual(len(id_status_classes), 3)
        self.assertTrue(all(cls == "observe" for cls in id_status_classes), seen_cmds)

    # --- Wiring 4: TIMEOUT preservation, observation_failure persistence & accountd timeout ---

    def test_timeout_state_failure_persistence_and_accountd_timeout(self) -> None:
        node = {
            "name": "lax",
            "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
            "ssh_host": "203.0.113.10",
            "ssh_user": "root",
            "ssh_port": 22,
            "observe_ssh_user": "vincula-observer",
        }
        facts: dict = {}
        st, pl, _ = self.transport.ssh_remote_json_for_class(
            node=node,
            remote_cmd=["vcl", "telemetry", "batch", "--json"],
            credential_class="observe",
            ssh_run=lambda *a, **k: subprocess.CompletedProcess([], 255, "", "ssh timed out after 15s"),
            identity_for_class=lambda n, c: None,
            failure_detail=lambda p: p.stderr or "",
            facts=facts,
        )
        self.assertEqual(st, "TIMEOUT")
        self.assertIsNone(pl)
        self.assertEqual(facts["phase"], "batch")
        self.assertEqual(facts["code"], "TIMEOUT")

        # observation_failure persisted cleanly without leaking into public monitor/v1
        store = self.store_mod.Store(self.root / "observation.db")
        now = 1790438400.0
        rec = store.record(
            node,
            {
                "state": "TIMEOUT",
                "phase": "batch",
                "reason": "TIMEOUT",
            },
            now,
        )
        self.assertEqual(rec["observation_failure"], {"phase": "batch", "code": "TIMEOUT"})
        pub = store.read([node], now, include_audit=False)
        self.assertNotIn("observation_failure", pub["nodes"][0])
        schema_test = _load("m0_mon_schema", "tests/test_monitor_schema.py")
        schema_test.validate(pub)
        aud = store.read([node], now, include_audit=True)
        self.assertEqual(aud["nodes"][0]["observation_failure"], {"phase": "batch", "code": "TIMEOUT"})

        # VCL_ACCOUNTD_HEALTH_TIMEOUT validation & forwarding
        with mock.patch.dict(os.environ, {"VCL_ACCOUNTD_HEALTH_TIMEOUT": "120"}, clear=False):
            argv = self.provision.installer_remote_argv(
                "/tmp/vincula.sh",
                privilege_mode="sudo",
                vcl_server=None,
            )
            self.assertEqual(
                argv,
                ["sudo", "-n", "env", "VCL_ACCOUNTD_HEALTH_TIMEOUT=120", "bash", "/tmp/vincula.sh"],
            )
        with mock.patch.dict(os.environ, {"VCL_ACCOUNTD_HEALTH_TIMEOUT": "0"}, clear=False):
            with self.assertRaises(ValueError):
                self.provision.accountd_health_timeout_env()
        with mock.patch.dict(os.environ, {"VCL_ACCOUNTD_HEALTH_TIMEOUT": "abc"}, clear=False):
            with self.assertRaises(ValueError):
                self.provision.accountd_health_timeout_env()

    def test_lifecycle_cli_observe_flags_and_clear(self) -> None:
        admin_priv, obs_priv = self._init_workspace()
        self.fleet.bind_identity_file("lax-admin", str(admin_priv))
        rc = self.fleet.main(
            [
                "node",
                "add",
                "lax",
                "--host",
                "203.0.113.10",
                "--offline",
                "--node-id",
                "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
                "--admin-credential-ref",
                "lax-admin",
                "--observe-identity-file",
                str(obs_priv),
                "--observe-user",
                "vincula-observer",
            ]
        )
        self.assertEqual(rc, 0)
        node = self.fleet.require_node(self.fleet.load_registry(), "lax")
        self.assertEqual(node["admin_credential_ref"], "lax-admin")
        self.assertEqual(node["observe_credential_ref"], "lax-observe")
        self.assertEqual(node["observe_ssh_user"], "vincula-observer")

        rc2 = self.fleet.main(["node", "set", "lax", "--clear-observe-credential-ref"])
        self.assertEqual(rc2, 0)
        node2 = self.fleet.require_node(self.fleet.load_registry(), "lax")
        self.assertNotIn("observe_credential_ref", node2)
        self.assertNotIn("observe_ssh_user", node2)


if __name__ == "__main__":
    unittest.main()
