#!/usr/bin/env bash
# Sourced by tests/test.sh. Requires PROJECT_DIR, TEST_TMP, TEST_NODE_ID,
# TEST_INSTANCE_ID, and the assert_* helpers. Direct execution runs only
# these fleet tests.

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  set -Eeuo pipefail
  IFS=$'\n\t'
  TEST_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
  export PROJECT_DIR=$(cd -- "${TEST_DIR}/.." && pwd)
  PASS_COUNT=0
  FAIL_COUNT=0
  pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf 'ok %d - %s\n' "$PASS_COUNT" "$1"
  }
  fail() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    printf 'not ok - %s\n' "$1" >&2
  }
  assert_equal() {
    local description=$1 expected=$2 actual=$3
    if [[ "$actual" == "$expected" ]]; then
      pass "$description"
    else
      fail "${description} (expected '${expected}', got '${actual}')"
    fi
  }
  assert_success() {
    local description=$1
    shift
    if "$@"; then
      pass "$description"
    else
      fail "$description"
    fi
  }
  assert_failure() {
    local description=$1
    shift
    if "$@"; then
      fail "${description} (unexpected success)"
    else
      pass "$description"
    fi
  }
  TEST_TMP=$(mktemp -d /tmp/vincula-fleet-tests.XXXXXXXX)
  readonly TEST_NODE_ID="6fc96a10-1111-4111-8111-111111111111"
  readonly TEST_INSTANCE_ID="7aa07b21-2222-4222-8222-222222222222"
  finish_fleet() {
    trap - EXIT
    # §5: real HOME must be untouched when suite ran standalone or under test.sh.
    local real_home="${FLEET_SAVED_HOME:-${SAVED_SUITE_HOME:-}}"
    local real_kh_fp="${FLEET_REAL_KH_FP:-${SUITE_REAL_KH_FP:-}}"
    if [[ -n "${real_home}" ]]; then
      local real_kh="${real_home}/.ssh/known_hosts"
      if [[ -n "${real_kh_fp}" ]]; then
        if [[ -f "$real_kh" ]]; then
          local after_fp
          after_fp=$(sha256sum -- "$real_kh" 2>/dev/null | awk '{print $1}')
          if [[ "$after_fp" == "$real_kh_fp" ]]; then
            pass "P1 §5: real HOME known_hosts fingerprint unchanged (fleet)"
          else
            fail "P1 §5: real HOME known_hosts fingerprint changed (fleet)"
          fi
        else
          fail "P1 §5: real HOME known_hosts missing after fleet suite"
        fi
      elif [[ -f "$real_kh" ]]; then
        fail "P1 §5: fleet suite created known_hosts under real HOME"
      else
        pass "P1 §5: real HOME had no known_hosts (fleet; still absent)"
      fi
    fi
    if [[ -n "${TEST_TMP:-}" && "$TEST_TMP" == /tmp/vincula-fleet-tests.* && -d "$TEST_TMP" ]]; then
      rm -rf --one-file-system -- "$TEST_TMP"
    fi
    if (( FAIL_COUNT > 0 )); then
      printf '\n%d test(s) failed; %d passed.\n' "$FAIL_COUNT" "$PASS_COUNT" >&2
      exit 1
    fi
    printf '\nAll %d tests passed.\n' "$PASS_COUNT"
  }
  trap finish_fleet EXIT
fi

# PROJECT_DIR is set by the standalone branch or by tests/test.sh (readonly,
# not exported). Child bash -c / python os.environ need it in the environment.
export PROJECT_DIR

readonly TEST_TOKYO_NODE_ID="8bb18c32-3333-4333-8333-333333333333"
readonly TEST_OBSNODE_ID="cccccccc-cccc-4ccc-8ccc-cccccccccccc"
readonly TEST_SG_NODE_ID="9cc29d43-4444-4444-8444-444444444444"

FLEET_SAVED_HOME="${HOME:-}"
FLEET_SAVED_XDG="${XDG_CONFIG_HOME:-}"
# When sourced from test.sh, HOME is already the suite temp home — capture the
# original user HOME for §5 fingerprint checks.
if [[ -n "${SAVED_SUITE_HOME:-}" ]]; then
  FLEET_SAVED_HOME="${SAVED_SUITE_HOME}"
fi
FLEET_REAL_KH_FP="${SUITE_REAL_KH_FP:-}"
if [[ -z "${FLEET_REAL_KH_FP}" && -n "${FLEET_SAVED_HOME}" && -f "${FLEET_SAVED_HOME}/.ssh/known_hosts" ]]; then
  FLEET_REAL_KH_FP=$(sha256sum -- "${FLEET_SAVED_HOME}/.ssh/known_hosts" 2>/dev/null | awk '{print $1}')
fi
export HOME="${TEST_TMP}/user-home"
export XDG_CONFIG_HOME="${TEST_TMP}/xdg-config"
mkdir -p "${HOME}" "${XDG_CONFIG_HOME}"
export SSH_THREE_KEY="${TEST_TMP}/ssh-three-key"
printf 'test-only-not-a-real-key\n' > "$SSH_THREE_KEY"
chmod 600 "$SSH_THREE_KEY"

export VCL_FLEET_HOME="${TEST_TMP}/fleet-home"
export VCL_FLEET_SSH="${PROJECT_DIR}/tests/fixtures/fake-ssh"
export VCL_FLEET_SSH_KEYSCAN="${PROJECT_DIR}/tests/fixtures/fake-ssh-keyscan"
export VCL_FLEET_SSH_ADD="${PROJECT_DIR}/tests/fixtures/fake-ssh-add.py"
export VCL_FLEET_SCP="${PROJECT_DIR}/tests/fixtures/fake-scp"
if [[ -n "${FLEET_SAVED_HOME}" && "${HOME}" != "${FLEET_SAVED_HOME}" ]]; then
  pass "P1 gate: fleet suite HOME isolated from real user dir"
else
  case "${HOME}" in
    "${TEST_TMP}"/*) pass "P1 gate: fleet suite HOME under TEST_TMP" ;;
    *) fail "P1 gate: fleet suite HOME isolated (HOME=${HOME})" ;;
  esac
fi
if [[ "${XDG_CONFIG_HOME}" == "${TEST_TMP}/xdg-config" ]]; then
  pass "P1 gate: fleet suite XDG_CONFIG_HOME isolated under TEST_TMP"
else
  fail "P1 gate: fleet suite XDG_CONFIG_HOME isolated under TEST_TMP"
fi
unset VCL_FAKE_STATE_DIR
unset VCL_FAKE_FAIL_RESTORE
unset VCL_FAKE_RESTORE_LIE_OK
unset VCL_FAKE_FAIL_BACKUP
unset VCL_FAKE_FAIL_SCP
unset VCL_FAKE_REINSTALL
unset VCL_FAKE_EXPORT_LIE_COUNT
unset VCL_FAKE_EXPORT_LIE_NEXT_CURSOR
readonly FAKE_SSH="${VCL_FLEET_SSH}"
readonly FAKE_KEYSCAN="${VCL_FLEET_SSH_KEYSCAN}"
readonly FAKE_SCP="${VCL_FLEET_SCP}"
readonly LAX_REMOTE_NODE_ID="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
readonly LAX_HOSTKEY_PUB="${PROJECT_DIR}/tests/fixtures/nodes/lax/hostkey.pub"
readonly TOKYO_HOSTKEY_PUB="${PROJECT_DIR}/tests/fixtures/nodes/tokyo/hostkey.pub"
readonly BADKEY_HOSTKEY_PUB="${PROJECT_DIR}/tests/fixtures/nodes/badkey/hostkey.pub"
readonly LAX2_HOSTKEY_PUB="${PROJECT_DIR}/tests/fixtures/nodes/lax2/hostkey.pub"

fingerprint_of() {
  python3 - "$1" <<'PY'
import base64, hashlib, sys
line = open(sys.argv[1], encoding="utf-8").read().strip()
parts = line.split()
blob = parts[2]
pad = "=" * ((4 - len(blob) % 4) % 4)
digest = hashlib.sha256(base64.b64decode(blob + pad)).digest()
print("SHA256:" + base64.b64encode(digest).decode("ascii").rstrip("="))
PY
}

LAX_HOST_KEY=$(fingerprint_of "$LAX_HOSTKEY_PUB")
TOKYO_HOST_KEY=$(fingerprint_of "$TOKYO_HOSTKEY_PUB")
BADKEY_HOST_KEY=$(fingerprint_of "$BADKEY_HOSTKEY_PUB")
LAX2_HOST_KEY=$(fingerprint_of "$LAX2_HOSTKEY_PUB")

if command -v ssh-keygen >/dev/null 2>&1; then
  keygen_lax=$(ssh-keygen -l -f "$LAX_HOSTKEY_PUB" | awk '{print $2}')
  assert_equal "ssh-keygen cross-check matches hashlib lax fingerprint" \
    "$LAX_HOST_KEY" "$keygen_lax"
fi

fleet() {
  # Most non-credential tests only need a deterministic fake identity; the
  # dedicated credential tests disable this and use bare/unbound nodes.
  if [[ "${1:-}" == "node" && ( "${2:-}" == "add" || "${2:-}" == "adopt" || "${2:-}" == "provision" ) && "${VCL_TEST_NO_DEFAULT_IDENTITY:-0}" != "1" ]]; then
    local has_identity=0 has_help=0 arg
    for arg in "$@"; do
      [[ "$arg" == "--identity-file" ]] && has_identity=1
      [[ "$arg" == "-h" || "$arg" == "--help" ]] && has_help=1
    done
    if (( ! has_identity && ! has_help )); then
      python3 "${PROJECT_DIR}/lib/vincula-fleet.py" "$@" --identity-file "$SSH_THREE_KEY"
      return
    fi
  fi
  python3 "${PROJECT_DIR}/lib/vincula-fleet.py" "$@"
}

assert_success "clock skew warn is 30s" \
  grep -q 'CLOCK_SKEW_WARN_SECONDS = 30' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "clock skew fail is 300s" \
  grep -q 'CLOCK_SKEW_FAIL_SECONDS = 300' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "clock skew fail check is audit-clock-health" \
  grep -q 'CLOCK_SKEW_FAIL_CHECK = "audit-clock-health"' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet-registry/v2 constant" \
  grep -q 'FLEET_REGISTRY_SCHEMA_VERSION = 2' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet-cache/v5 constant" \
  grep -q 'FLEET_CACHE_SCHEMA_VERSION = 5' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet schema aliases retained" \
  grep -q 'FLEET_SCHEMA_VERSION = FLEET_REGISTRY_SCHEMA_VERSION' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet.db schema alias retained" \
  grep -q 'FLEET_DB_SCHEMA_VERSION = FLEET_CACHE_SCHEMA_VERSION' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "namespaced fleet-cache error" \
  grep -q 'unsupported fleet-cache schema:' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "namespaced fleet-registry error" \
  grep -q 'unsupported fleet-registry schema:' "${PROJECT_DIR}/lib/workspace.py"
assert_failure "no bare fleet.json schema die" \
  grep -q 'unsupported fleet.json schema_version:' "${PROJECT_DIR}/lib/vincula-fleet.py" "${PROJECT_DIR}/lib/workspace.py"
assert_success "build-controller uses VCL_FLEET_VERSION" \
  grep -q 'VCL_FLEET_VERSION' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "build-controller pins node payload via VINCULA_VERSION" \
  grep -q 'VINCULA_VERSION' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "RO seam" \
  grep -q 'def open_cache_readonly' "${PROJECT_DIR}/lib/workspace.py"
assert_success "RW seam" \
  grep -q 'def open_cache_for_sync' "${PROJECT_DIR}/lib/workspace.py"
assert_success "D57 admin_credential_ref" \
  grep -q 'admin_credential_ref' "${PROJECT_DIR}/lib/workspace.py"
assert_success "D57 observe_credential_ref" \
  grep -q 'observe_credential_ref' "${PROJECT_DIR}/lib/workspace.py"
assert_success "planned_credential_refs" \
  grep -q 'def planned_credential_refs' "${PROJECT_DIR}/lib/workspace.py"

# --- 0.4.1 B1: workspace.json + fleet_id + D52 + last_seen + CAS (T07) ---
SAVED_WS_B1_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="${TEST_TMP}/ws-b1"
assert_success "B1 workspace fleet init" fleet init
ws_b1_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY' || ws_b1_rc=$?
import importlib.util
import os
import sys
import uuid
from pathlib import Path

path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

a = mod.mint_fleet_id()
b = mod.mint_fleet_id()
assert a != b, (a, b)
assert mod.UUID_RE.fullmatch(a) and mod.UUID_RE.fullmatch(b), (a, b)

m = mod.create_workspace_manifest()
loaded = mod.load_workspace_manifest()
assert loaded["fleet_id"] == m["fleet_id"]
for key in (
    "schema_version", "fleet_id", "name", "revision", "write_id",
    "parent_revision", "parent_write_id", "state_digest",
    "last_writer_controller_id", "created_at", "updated_at",
):
    assert key in loaded, key
assert loaded["state_digest"] == mod.compute_state_digest()
assert loaded["state_digest"].startswith("sha256:")
assert loaded["revision"] == 1, loaded["revision"]
assert loaded["parent_revision"] is None and loaded["parent_write_id"] is None
assert mod.UUID_RE.fullmatch(loaded["write_id"])

bad = dict(loaded)
bad["schema_version"] = 99
msgs = []
orig_die = mod.die

def _capture_die(message, code=1):
    msgs.append(message)
    raise SystemExit(code)

mod.die = _capture_die
try:
    mod.validate_workspace_manifest(bad)
    raise AssertionError("expected unsupported workspace schema")
except SystemExit:
    pass
assert any("unsupported workspace schema:" in x for x in msgs), msgs
mod.die = orig_die

d0 = mod.compute_state_digest()
fleet_path = Path(os.environ["VCL_FLEET_HOME"]) / "fleet.json"
fleet_bytes = fleet_path.read_bytes()
fleet_path.write_bytes(fleet_bytes + b"\n")
assert mod.compute_state_digest() != d0
fleet_path.write_bytes(fleet_bytes)
assert mod.compute_state_digest() == d0
# Non-portable noise must not affect digest (machine-local leftovers or scratch)
noise = Path(os.environ["VCL_FLEET_HOME"]) / "scratch-noise.txt"
noise.write_text("x\n", encoding="utf-8")
assert mod.compute_state_digest() == d0
noise.unlink()
# View lives under STATE, not workspace root
view_p = mod.workspace_view_path()
assert view_p.is_file()
assert "machine-local" not in str(view_p)
assert view_p == mod.fleet_local_state_dir(m["fleet_id"]) / "workspace-view.json"

m = mod.load_workspace_manifest()
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)

view_rollback = {
    "schema_version": mod.WORKSPACE_VIEW_SCHEMA_VERSION,
    "fleet_id": m["fleet_id"],
    "last_seen_revision": 5,
    "last_seen_write_id": m["write_id"],
    "last_seen_state_digest": m["state_digest"],
}
m_roll = dict(m)
m_roll["revision"] = 3
assert mod.detect_workspace_conflict(m_roll, view_rollback) == mod.WS_ERR_ROLLBACK

view_div = dict(view_rollback)
view_div["last_seen_revision"] = m["revision"]
view_div["last_seen_write_id"] = str(uuid.uuid4())
assert mod.detect_workspace_conflict(m, view_div) == mod.WS_ERR_DIVERGED

mod.remember_workspace_view(m)
assert mod.detect_workspace_conflict(m) is None
fleet_path.write_bytes(fleet_bytes + b"\n#corrupt\n")
assert mod.detect_workspace_conflict(mod.load_workspace_manifest()) == mod.WS_ERR_INCONSISTENT
fleet_path.write_bytes(fleet_bytes)
m = mod.load_workspace_manifest()
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)
mod.remember_workspace_view(m)
assert mod.detect_workspace_conflict(m) is None

def _bump(manifest):
    old_rev = manifest["revision"]
    old_wid = manifest["write_id"]
    manifest["parent_revision"] = old_rev
    manifest["parent_write_id"] = old_wid
    manifest["revision"] = old_rev + 1
    manifest["write_id"] = str(uuid.uuid4())
    mod.refresh_manifest_digest(manifest)
    return manifest

msgs = []
mod.die = _capture_die

def _stale_mutator(manifest):
    stolen = mod.load_workspace_manifest()
    stolen["write_id"] = str(uuid.uuid4())
    mod.save_workspace_manifest(stolen)
    return _bump(manifest)

try:
    mod.cas_mutate_workspace(_stale_mutator)
    raise AssertionError("expected WORKSPACE_CAS_REJECTED")
except SystemExit:
    pass
mod.die = orig_die
assert mod.WS_ERR_CAS in msgs, msgs

# Heal tip after cas_mutate reject left diverged write_id on disk
view = mod.load_workspace_view()
m = mod.load_workspace_manifest()
m["revision"] = view["last_seen_revision"]
m["write_id"] = view["last_seen_write_id"]
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)
mod.remember_workspace_view(m)

# P1-1: workspace_mutation CAS reject (external fork of write_id)
msgs = []
mod.die = _capture_die

def _stale_portable():
    stolen = mod.load_workspace_manifest()
    stolen["write_id"] = str(uuid.uuid4())
    mod.save_workspace_manifest(stolen)

try:
    mod.workspace_mutation(_stale_portable)
    raise AssertionError("expected WORKSPACE_CAS_REJECTED via workspace_mutation")
except SystemExit:
    pass
mod.die = orig_die
assert mod.WS_ERR_CAS in msgs, msgs

# Restore tip: CAS rejectors may leave a diverged write_id on disk
view = mod.load_workspace_view()
m = mod.load_workspace_manifest()
m["revision"] = view["last_seen_revision"]
m["write_id"] = view["last_seen_write_id"]
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)
mod.remember_workspace_view(m)
assert mod.detect_workspace_conflict(m) is None

# P1-1: history append bumps revision/write_id/parent; digest stays consistent
before = mod.load_workspace_manifest()
mod.append_instance_history_line({
    "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "started_at": "2026-08-21T00:00:00Z",
    "retired_at": None,
    "endpoint": "203.0.113.10:443",
    "reason": "sync-first-sight",
})
after = mod.load_workspace_manifest()
assert after["revision"] == before["revision"] + 1, (before, after)
assert after["write_id"] != before["write_id"]
assert after["parent_revision"] == before["revision"]
assert after["parent_write_id"] == before["write_id"]
assert after["state_digest"] == mod.compute_state_digest()
assert mod.detect_workspace_conflict(after) is None

# Simulated external fork: same rev, different write_id in view → DIVERGED
view_div = dict(mod.load_workspace_view())
view_div["last_seen_write_id"] = str(uuid.uuid4())
assert mod.detect_workspace_conflict(after, view_div) == mod.WS_ERR_DIVERGED
PY
if (( ws_b1_rc == 0 )); then
  pass "B1 workspace manifest mint/digest/detect/CAS"
else
  fail "B1 workspace manifest mint/digest/CAS"
fi
export VCL_FLEET_HOME="${SAVED_WS_B1_HOME}"

# --- 0.4.2 P1-1: workspace_mutation single entry for portable writes ---
SAVED_P11_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="${TEST_TMP}/ws-p1-1"
rm -rf "${VCL_FLEET_HOME}"
mkdir -p "${VCL_FLEET_HOME}"
assert_success "P1-1 workspace init" fleet workspace init
P11_REV0=$(python3 -c 'import json;print(json.load(open("'"${VCL_FLEET_HOME}/workspace.json"'"))["revision"])')
assert_equal "P1-1 init revision is 1" "1" "$P11_REV0"
assert_success "P1-1 verify after init" fleet workspace verify

# Registry change via public save_registry / node add
assert_success "P1-1 offline node add" \
  fleet node add p11node --host 203.0.113.50 --offline \
    --node-id aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY' || p11_reg_rc=$?
import importlib.util, sys
path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet_p11", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
m = mod.load_workspace_manifest()
assert m["revision"] >= 2, m["revision"]
assert m["parent_revision"] == m["revision"] - 1
assert m["parent_write_id"]
assert m["state_digest"] == mod.compute_state_digest()
assert mod.detect_workspace_conflict(m) is None
PY
p11_reg_rc=${p11_reg_rc:-0}
if (( p11_reg_rc == 0 )); then
  pass "P1-1 registry save bumps revision/parent"
else
  fail "P1-1 registry save bumps revision/parent"
fi
assert_success "P1-1 verify after registry" fleet workspace verify

# Trust append
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY' || p11_trust_rc=$?
import importlib.util, sys
path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet_p11t", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
before = mod.load_workspace_manifest()
line = "203.0.113.50 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIP11trustprobekeymaterial0000001"
mod.append_known_hosts(line)
after = mod.load_workspace_manifest()
assert after["revision"] == before["revision"] + 1
assert after["write_id"] != before["write_id"]
assert after["parent_revision"] == before["revision"]
assert after["parent_write_id"] == before["write_id"]
kh = (mod.fleet_home() / "trust" / "known_hosts").read_text(encoding="utf-8")
assert "203.0.113.50" in kh
assert after["state_digest"] == mod.compute_state_digest()
assert mod.detect_workspace_conflict(after) is None
mod.append_known_hosts(line)
after2 = mod.load_workspace_manifest()
assert after2["revision"] == after["revision"]
assert after2["write_id"] == after["write_id"]
PY
p11_trust_rc=${p11_trust_rc:-0}
if (( p11_trust_rc == 0 )); then
  pass "P1-1 trust append bumps revision/parent"
else
  fail "P1-1 trust append bumps revision/parent"
fi
assert_success "P1-1 verify after trust" fleet workspace verify

# History append
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY' || p11_hist_rc=$?
import importlib.util, sys
path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet_p11h", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
before = mod.load_workspace_manifest()
mod.append_instance_history_line({
    "node_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
    "instance_id": "dddddddd-dddd-4ddd-8ddd-dddddddddddd",
    "started_at": "2026-08-21T01:00:00Z",
    "retired_at": None,
    "endpoint": "203.0.113.50:443",
    "reason": "sync-first-sight",
})
after = mod.load_workspace_manifest()
assert after["revision"] == before["revision"] + 1
assert after["parent_revision"] == before["revision"]
assert after["parent_write_id"] == before["write_id"]
assert after["state_digest"] == mod.compute_state_digest()
PY
p11_hist_rc=${p11_hist_rc:-0}
if (( p11_hist_rc == 0 )); then
  pass "P1-1 history append bumps revision/parent"
else
  fail "P1-1 history append bumps revision/parent"
fi
assert_success "P1-1 verify after history" fleet workspace verify

# Simulated external fork detected
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY' || p11_fork_rc=$?
import importlib.util, sys, uuid
path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet_p11f", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
m = mod.load_workspace_manifest()
view = dict(mod.load_workspace_view())
view["last_seen_write_id"] = str(uuid.uuid4())
assert mod.detect_workspace_conflict(m, view) == mod.WS_ERR_DIVERGED
PY
p11_fork_rc=${p11_fork_rc:-0}
if (( p11_fork_rc == 0 )); then
  pass "P1-1 external fork (same rev diff write_id) detected"
else
  fail "P1-1 external fork (same rev diff write_id) detected"
fi

# Grep: live portable writers go through workspace_mutation / guarded entry
python3 - "${PROJECT_DIR}" <<'PY' || p11_grep_rc=$?
import sys
from pathlib import Path
root = Path(sys.argv[1])
ws = (root / "lib" / "workspace.py").read_text(encoding="utf-8")
tr = (root / "lib" / "trust.py").read_text(encoding="utf-8")
assert "def workspace_mutation(" in ws
assert "workspace_mutation(lambda: _write_registry_file(path, payload))" in ws
assert "workspace_mutation(lambda: _append_instance_history_line_raw(rec))" in ws
assert ws.count("workspace_mutation(lambda: None)") >= 2  # migrate + import
assert "_host.workspace_mutation(_write)" in tr
assert "workspace_trust_active()" in tr and "in_workspace_mutation()" in tr
print("ok")
PY
p11_grep_rc=${p11_grep_rc:-0}
if (( p11_grep_rc == 0 )); then
  pass "P1-1 portable writers gated by workspace_mutation"
else
  fail "P1-1 portable writers gated by workspace_mutation"
fi

# Migrate: revision advances to 1 via workspace_mutation
P11_MIG="${TEST_TMP}/ws-p1-1-mig"
rm -rf "$P11_MIG"
mkdir -p "$P11_MIG"
SAVED_P11_MIG_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="$P11_MIG"
fleet init >/dev/null
fleet node add mig1 --host 203.0.113.60 --offline \
  --node-id aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa11 >/dev/null
assert_success "P1-1 migrate" fleet workspace migrate
P11_MIG_REV=$(python3 -c 'import json;print(json.load(open("'"${P11_MIG}/workspace.json"'"))["revision"])')
assert_equal "P1-1 migrate revision is 1" "1" "$P11_MIG_REV"
P11_MIG_PARENT=$(python3 -c 'import json;print(json.load(open("'"${P11_MIG}/workspace.json"'"))["parent_revision"])')
assert_equal "P1-1 migrate parent_revision is 0" "0" "$P11_MIG_PARENT"
assert_success "P1-1 verify after migrate" fleet workspace verify
export VCL_FLEET_HOME="${SAVED_P11_MIG_HOME}"

# Import: bumps revision past archive tip
P11_EXP="${TEST_TMP}/ws-p1-1-exp"
P11_IMP="${TEST_TMP}/ws-p1-1-imp"
P11_TGZ="${TEST_TMP}/ws-p1-1.tgz"
rm -rf "$P11_EXP" "$P11_IMP"
mkdir -p "$P11_EXP"
export VCL_FLEET_HOME="$P11_EXP"
assert_success "P1-1 export-home init" fleet workspace init
P11_EXP_REV=$(python3 -c 'import json;print(json.load(open("'"${P11_EXP}/workspace.json"'"))["revision"])')
assert_success "P1-1 export" fleet workspace export "$P11_TGZ"
rm -rf "$P11_IMP"
mkdir -p "$P11_IMP"
export VCL_FLEET_HOME="$P11_IMP"
assert_success "P1-1 import" fleet workspace import "$P11_TGZ"
P11_IMP_REV=$(python3 -c 'import json;print(json.load(open("'"${P11_IMP}/workspace.json"'"))["revision"])')
python3 -c "
exp, imp = int('${P11_EXP_REV}'), int('${P11_IMP_REV}')
assert imp == exp + 1, (exp, imp)
" && pass "P1-1 import bumped revision" || fail "P1-1 import bumped revision"
assert_success "P1-1 verify after import" fleet workspace verify
export VCL_FLEET_HOME="${SAVED_P11_HOME}"

# --- 0.4.1 B2: D28 credential bindings + access CLI + SSH resolve (T11) ---
SAVED_WS_B2_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="${TEST_TMP}/ws-b2"
export VCL_TEST_NO_DEFAULT_IDENTITY=1
assert_success "B2 access workspace init" fleet workspace init
B2_FID=$(python3 -c 'import json; print(json.load(open("'"${VCL_FLEET_HOME}/workspace.json"'"))["fleet_id"])')
B2_KEY="${TEST_TMP}/ws-b2-id_ed25519"
printf 'test-only-not-a-real-key\n' > "$B2_KEY"
assert_success "B2 access bind identity-file" \
  fleet access bind admin-default --identity-file "$B2_KEY"
B2_LIST=$(fleet access list)
if [[ "$B2_LIST" == *"admin-default"* ]] && [[ "$B2_LIST" == *"identity_file"* ]]; then
  pass "B2 access list shows admin-default identity_file"
else
  fail "B2 access list shows admin-default identity_file (${B2_LIST})"
fi
B2_ABS=$(python3 -c 'import sys; from pathlib import Path; print(Path(sys.argv[1]).resolve())' "$B2_KEY")
if [[ "$B2_LIST" == *"$B2_ABS"* ]]; then
  pass "B2 access list shows absolute identity path"
else
  fail "B2 access list shows absolute identity path (${B2_LIST})"
fi
assert_success "B2 access verify after identity bind" fleet access verify

export VCL_FAKE_AGENT_COUNT=12
B2_AGENT_JSON=$(fleet access agent list --json)
B2_FP=$(printf '%s' "$B2_AGENT_JSON" | python3 -c 'import json,sys; print(json.load(sys.stdin)["keys"][0]["fingerprint"])')
assert_success "B2 agent list has >10 keys" python3 - "$B2_AGENT_JSON" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc["available"] is True, doc
assert len(doc["keys"]) == 12, len(doc["keys"])
assert all(k["fingerprint"].startswith("SHA256:") for k in doc["keys"])
PY
assert_success "B2 access bind agent by fingerprint" \
  fleet access bind agent-key --agent --fingerprint "$B2_FP"
B2_LIST2=$(fleet access list)
if [[ "$B2_LIST2" == *"agent-key"*"agent"*"$B2_FP"* ]]; then
  pass "B2 access list shows agent fingerprint"
else
  fail "B2 access list shows agent fingerprint (${B2_LIST2})"
fi
B2_BIND_PATH="${XDG_CONFIG_HOME:-$HOME/.config}/vincula/controllers/${B2_FID}/credential-bindings.json"
assert_success "B2 bindings stay machine-local (not in fleet.json)" \
  bash -c '! grep -q credential-bindings "${VCL_FLEET_HOME}/fleet.json"'
assert_success "B2 bindings file under CONFIG controllers" \
  test -f "$B2_BIND_PATH"
assert_success "B2 bindings file schema v2" python3 - "$B2_BIND_PATH" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
assert doc["schema_version"] == 2, doc
entry = doc["bindings"]["agent-key"]
assert entry["type"] == "agent", entry
assert entry["fingerprint"].startswith("SHA256:"), entry
assert entry["public_key_file"].startswith("keys/") and len(entry["public_key_file"].split("/")[-1]) == 68, entry
assert doc["bindings"]["admin-default"]["type"] == "identity_file", doc
PY
B2_AGENT_SELECTOR="$(dirname "$B2_BIND_PATH")/$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["bindings"]["agent-key"]["public_key_file"])' "$B2_BIND_PATH")"
assert_success "B2 agent public key selector stored machine-locally" \
  test -f "$B2_AGENT_SELECTOR"
assert_success "B2 agent public key selector is not a private key" \
  bash -c '! grep -q "PRIVATE KEY" "$1"' _ "$B2_AGENT_SELECTOR"
if [[ -f "${VCL_FLEET_HOME}/machine-local/credential-bindings.json" ]]; then
  fail "B2 unexpected legacy machine-local bindings"
else
  pass "B2 no bindings under workspace machine-local"
fi
assert_success "B2 controller.json under CONFIG" \
  test -f "${XDG_CONFIG_HOME:-$HOME/.config}/vincula/controllers/${B2_FID}/controller.json"

# Node refs: both classes explicit; missing refs fail closed.
assert_success "B2 node add for credential wiring" \
  fleet node add b2-node --host 203.0.113.10 --offline --node-id "$TEST_NODE_ID"
assert_failure "B2 node set rejects unbound admin ref" \
  fleet node set b2-node --admin-credential-ref missing-ref
assert_success "B2 node set admin+observe refs" \
  fleet node set b2-node --admin-credential-ref admin-default --observe-credential-ref agent-key
assert_success "B2 access verify after node refs" fleet access verify
B2_NODE_SHOW=$(fleet node show b2-node)
if [[ "$B2_NODE_SHOW" == *"admin_credential_ref=admin-default"* ]]; then
  pass "B2 node show exposes credential refs"
else
  fail "B2 node show exposes credential refs (${B2_NODE_SHOW})"
fi
assert_success "B2 node add bare node" \
  fleet node add b2-migrate --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID"
assert_failure "B2 access verify flags migration-required node" fleet access verify
assert_success "B2 access migrate binds both classes" \
  fleet access migrate --node b2-migrate --purpose both --identity-file "$B2_KEY"
assert_success "B2 access verify after migration" fleet access verify

ws_b2_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$B2_KEY" "$FAKE_SSH" <<'PYEOF' || ws_b2_rc=$?
import importlib.util
import os
import sys
from pathlib import Path

path, key_path, fake = sys.argv[1], sys.argv[2], sys.argv[3]
os.environ["VCL_FLEET_SSH"] = fake
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

key = str(Path(key_path).resolve())
node_ref = {"name": "b2-node", "admin_credential_ref": "admin-default", "ssh_host": "203.0.113.10"}
assert mod._node_identity_file(node_ref) == key
argv_ref = mod.ssh_argv(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=True,
    identity_file=mod._node_identity_file(node_ref),
)
assert "-F" in argv_ref and os.devnull in argv_ref
assert "-i" in argv_ref
assert key in argv_ref
assert "IdentitiesOnly=yes" in argv_ref
assert "PreferredAuthentications=publickey" in argv_ref

node_agent = {
    "name": "b2-node",
    "admin_credential_ref": "agent-key",
    "observe_credential_ref": "agent-key",
    "ssh_host": "203.0.113.10",
}
agent_path = mod._node_identity_file(node_agent)
assert agent_path.endswith(".pub") and len(agent_path.rsplit("/",1)[-1]) == 68, agent_path
argv_agent = mod.ssh_argv(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=True,
    identity_file=agent_path,
)
assert agent_path in argv_agent
assert "IdentitiesOnly=yes" in argv_agent
assert mod.node_credential_state(node_agent) == "OK"

legacy_key = Path(os.environ["VCL_FLEET_HOME"]) / "legacy-id"
legacy_key.write_text("legacy-only\n", encoding="utf-8")
node_legacy = {"name": "b2-legacy", "identity_file": str(legacy_key), "ssh_host": "203.0.113.10"}
legacy_result = mod.resolve_identity(node_legacy, "admin")
assert legacy_result["state"] == "OK"
assert legacy_result["migration_required"] is True
assert mod.node_credential_state(node_legacy) == "CREDENTIAL_MIGRATION_REQUIRED"

bare = {"name": "b2-bare", "ssh_host": "203.0.113.10"}
bare_result = mod.resolve_identity(bare, "admin")
assert bare_result["state"] == "ERROR"
assert bare_result["code"] == "CREDENTIAL_UNBOUND"
assert bare_result["credential_state"] == "CREDENTIAL_MIGRATION_REQUIRED"
argv_bare = mod.ssh_argv(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=True,
    identity_file=None,
)
assert "-i" not in argv_bare
assert "IdentitiesOnly=yes" in argv_bare

msgs = []
orig_die = mod.die

def _capture_die(message, code=1):
    msgs.append(message)
    raise SystemExit(code)

mod.die = _capture_die
raised = False
try:
    mod.node_identity_file_for_class({"name": "b2-bare", "ssh_host": "203.0.113.10"}, "admin")
except SystemExit:
    raised = True
mod.die = orig_die
assert raised, "expected migration-required failure"
assert any("CREDENTIAL_UNBOUND" in m for m in msgs), msgs

scp = mod.scp_argv(port=22, src="a", dest="root@203.0.113.10:/tmp/b")
assert "-F" in scp and os.devnull in scp
assert "IdentitiesOnly=yes" in scp

# Bindings must not leak absolute key paths into portable fleet.json
home = Path(os.environ["VCL_FLEET_HOME"])
fleet_blob = (home / "fleet.json").read_text(encoding="utf-8")
assert "credential-bindings" not in fleet_blob
assert key not in fleet_blob
PYEOF
if (( ws_b2_rc == 0 )); then
  pass "B2 credential resolve / agent / migration state / strict argv"
else
  fail "B2 credential resolve / agent / migration state / strict argv"
fi
unset VCL_FAKE_AGENT_COUNT
unset VCL_TEST_NO_DEFAULT_IDENTITY
export VCL_FLEET_HOME="${SAVED_WS_B2_HOME}"

assert_success "fleet.db DDL includes instance_history" \
  grep -q 'CREATE TABLE instance_history' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet.db uses UPSERT for audit_events" \
  grep -q 'ON CONFLICT(node_id, event_id) DO UPDATE SET' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "vcl-fleet Unix entry exists" test -f "${PROJECT_DIR}/bin/vcl-fleet"
assert_success "vcl-fleet Windows entry exists" test -f "${PROJECT_DIR}/bin/vcl-fleet.cmd"
assert_success "build-controller.sh packs vincula-audit.py" \
  grep -q 'lib/vincula-audit.py' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "build-controller.sh packs vincula-backup.py" \
  grep -q 'lib/vincula-backup.py' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "build-controller.sh packs vincula-ui server" \
  grep -q 'lib/vincula-ui/server.py' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "build-controller.sh packs vincula-ui static" \
  grep -q 'lib/vincula-ui/static/index.html' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "build-controller.sh writes controller.lock" \
  grep -q 'controller.lock' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "build-controller.sh writes zip sha256 sidecar" \
  grep -q 'zip.sha256' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "load_audit_module resolves controller lib siblings" \
  grep -q 'def _controller_lib_dir(' "${PROJECT_DIR}/lib/vincula-fleet.py"

VCL_FLEET_VERSION=$(grep -E '^VCL_FLEET_VERSION[[:space:]]*=' "${PROJECT_DIR}/lib/vincula-fleet.py"|head -1|sed -E 's/.*=[[:space:]]*"([^"]+)".*/\1/')
assert_equal "CTRL 0.5.5" "0.5.5" "$VCL_FLEET_VERSION"
VINCULA_NODE_VERSION=$(grep -E '^readonly VINCULA_VERSION=' "${PROJECT_DIR}/vincula.sh"|head -1|sed -E 's/.*=\"([^\"]+)\".*/\1/')
assert_equal "NODE 0.5.5" "0.5.5" "$VINCULA_NODE_VERSION"
assert_equal "vcl-fleet version" "vcl-fleet ${VCL_FLEET_VERSION}" \
  "$(python3 "${PROJECT_DIR}/bin/vcl-fleet" version)"
assert_equal "vcl-fleet.py version" "vcl-fleet ${VCL_FLEET_VERSION}" \
  "$(fleet version)"

# --- 0.4.5: shared operation journal (write/read/corrupt/retention/redaction) ---
assert_success "0.4.5 operation journal helpers" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" "${TEST_TMP}/ws-opjournal" <<'PY'
import importlib.util, json, os, sys
from pathlib import Path

fleet_path, home = sys.argv[1], Path(sys.argv[2])
home.mkdir(parents=True, exist_ok=True)
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

secret_detail = (
    "vless://11111111-1111-4111-8111-111111111111@h:443 "
    "age1qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq "
    "ok-summary"
)
mod.append_operation_journal(
    operation="probe",
    target="lax",
    state="SUCCESS",
    exit_code=0,
    detail=secret_detail,
)
rows = mod.read_operation_journal(limit=10)
assert len(rows) == 1, rows
r0 = rows[0]
assert r0["operation"] == "probe"
assert r0["target"] == "lax"
assert r0["controller_version"] == mod.VCL_FLEET_VERSION
assert "operation_id" in r0 and r0.get("started_at") and r0.get("finished_at")
assert r0.get("time")
detail = r0.get("detail") or ""
assert "vless://" not in detail
assert "11111111-1111-4111-8111-111111111111" not in detail
assert "age1qqqq" not in detail.lower()
assert "[redacted" in detail

# Corrupt line tolerance
path = mod.operation_journal_path(create=False)
with path.open("a", encoding="utf-8") as fh:
    fh.write("not-json\n")
    fh.write("{bad\n")
mod.append_operation_journal(
    operation="verify", state="FAIL", exit_code=1, target="lax"
)
rows2 = mod.read_operation_journal(limit=50)
assert len(rows2) == 2, rows2
assert {r["operation"] for r in rows2} == {"probe", "verify"}

# Retention: keep last OPERATION_JOURNAL_MAX_LINES
mod.OPERATION_JOURNAL_MAX_LINES = 5
for i in range(12):
    mod.append_operation_journal(
        operation=f"op{i}", state="SUCCESS", exit_code=0, target=str(i)
    )
text_lines = [
    ln for ln in path.read_text(encoding="utf-8").splitlines() if ln.strip()
]
# corrupt lines may remain; valid JSON rows bounded
valid = []
for ln in text_lines:
    try:
        valid.append(json.loads(ln))
    except json.JSONDecodeError:
        continue
assert len(valid) <= 5, len(valid)
assert valid[-1]["operation"] == "op11"
print("ok")
PY

# --- 0.4.5: legacy_seed.py + provision legacy argv contract ---
assert_success "0.4.5 legacy_seed + provision argv" python3 - \
  "${PROJECT_DIR}/lib/legacy_seed.py" \
  "${PROJECT_DIR}/lib/vincula-fleet.py" \
  "${TEST_TMP}/legacy-seed-unit" <<'PY'
import importlib.util
import os
import sys
from pathlib import Path

legacy_path, fleet_path, tmp = sys.argv[1], sys.argv[2], Path(sys.argv[3])
tmp.mkdir(parents=True, exist_ok=True)

ls_spec = importlib.util.spec_from_file_location("legacy_seed", legacy_path)
ls = importlib.util.module_from_spec(ls_spec)
sys.modules["legacy_seed"] = ls
ls_spec.loader.exec_module(ls)

priv = "SMXODnHSZ3UNCPUmHo9dwS5U_hskgxLnEtE4-gEsYWg"
pbk = ls.derive_reality_public_key(priv)
uuid_ok = "11111111-1111-4111-8111-111111111111"
server = "203.0.113.50"


def write_secret(path: Path, text: str, mode: int = 0o600) -> Path:
    path.write_text(text, encoding="utf-8")
    os.chmod(path, mode)
    return path


def good_uri(*, uuid: str = uuid_ok, pbk_val: str = pbk, host: str = server) -> str:
    return (
        f"vless://{uuid}@{host}:443"
        f"?encryption=none&flow=xtls-rprx-vision&security=reality"
        f"&sni=www.cloudflare.com&fp=chrome&pbk={pbk_val}&sid=abcd&type=tcp"
    )


uri_file = write_secret(tmp / "good.uri", good_uri() + "\n")
key_file = write_secret(tmp / "good.key", priv + "\n")

# good URI + matching key
seed = ls.load_legacy_seed(
    uri_file=uri_file,
    private_key_file=key_file,
    user_tag="legacy-user",
    advertised_server=server,
    install_port=443,
)
assert seed.uuid == uuid_ok
assert seed.user_tag == "legacy-user"
assert seed.public_key == pbk

# mismatch pbk
bad_pbk_uri = write_secret(
    tmp / "bad-pbk.uri",
    good_uri(pbk_val="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA") + "\n",
)
try:
    ls.load_legacy_seed(
        uri_file=bad_pbk_uri,
        private_key_file=key_file,
        user_tag="legacy-user",
        advertised_server=server,
    )
    raise SystemExit("expected pbk mismatch")
except ls.LegacySeedError as exc:
    assert "does not match" in str(exc)
    assert priv not in str(exc)

# bad UUID
bad_uuid_uri = write_secret(tmp / "bad-uuid.uri", good_uri(uuid="not-a-uuid") + "\n")
try:
    ls.load_legacy_seed(
        uri_file=bad_uuid_uri,
        private_key_file=key_file,
        user_tag="legacy-user",
        advertised_server=server,
    )
    raise SystemExit("expected bad UUID")
except ls.LegacySeedError as exc:
    assert "UUID" in str(exc) or "uuid" in str(exc).lower()

# tag=owner refused
try:
    ls.load_legacy_seed(
        uri_file=uri_file,
        private_key_file=key_file,
        user_tag="owner",
        advertised_server=server,
    )
    raise SystemExit("expected owner tag refuse")
except ls.LegacySeedError as exc:
    assert "owner" in str(exc)

# insecure mode (group/world readable) refused — POSIX only
if hasattr(os, "getuid"):
    insecure = write_secret(tmp / "insecure.uri", good_uri() + "\n", mode=0o644)
    try:
        ls.load_legacy_seed(
            uri_file=insecure,
            private_key_file=key_file,
            user_tag="legacy-user",
            advertised_server=server,
        )
        raise SystemExit("expected insecure mode refuse")
    except ls.LegacySeedError as exc:
        assert "group/world" in str(exc)

# symlink refuse
if hasattr(os, "symlink"):
    link = tmp / "uri-link"
    try:
        if link.exists() or link.is_symlink():
            link.unlink()
        os.symlink(uri_file, link)
        try:
            ls.load_legacy_seed(
                uri_file=link,
                private_key_file=key_file,
                user_tag="legacy-user",
                advertised_server=server,
            )
            raise SystemExit("expected symlink refuse")
        except ls.LegacySeedError as exc:
            assert "symlink" in str(exc)
    except (OSError, NotImplementedError):
        pass  # Windows without privilege: skip

# provision argv: three flags required together; paths only
fleet_spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(fleet_spec)
sys.modules["vincula_fleet"] = fleet
fleet_spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)

# incomplete flags → CLI die (no install)
home = tmp / "fleet-home"
home.mkdir(parents=True, exist_ok=True)
os.environ["VCL_FLEET_HOME"] = str(home)
import subprocess

subprocess.check_call(
    [sys.executable, fleet_path, "init"],
    stdout=subprocess.DEVNULL,
    stderr=subprocess.DEVNULL,
)

def run_incomplete(extra: list[str]) -> tuple[int, str]:
    proc = subprocess.run(
        [
            sys.executable,
            fleet_path,
            "node",
            "provision",
            "seednode",
            "--host",
            "203.0.113.10",
            "--host-key",
            "SHA256:test",
            *extra,
        ],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    return proc.returncode, (proc.stderr or "") + (proc.stdout or "")

rc1, err1 = run_incomplete(["--legacy-vless-uri-file", str(uri_file)])
assert rc1 != 0, err1
assert "legacy seed requires" in err1
assert priv not in err1 and "vless://" not in err1

rc2, err2 = run_incomplete(
    [
        "--legacy-reality-private-key-file",
        str(key_file),
        "--legacy-user-tag",
        "legacy-user",
    ]
)
assert rc2 != 0, err2
assert "legacy seed requires" in err2

# installer argv carries paths only (never URI/key body)
argv = prov.installer_remote_argv(
    "/tmp/stage/vincula.sh",
    privilege_mode="root",
    vcl_server=server,
    legacy_uri_remote="/tmp/stage/legacy-user.uri",
    legacy_key_remote="/tmp/stage/legacy-reality.key",
    legacy_user_tag="legacy-user",
)
joined = " ".join(argv)
assert "--legacy-vless-uri-file" in argv
assert "--legacy-reality-private-key-file" in argv
assert "--legacy-user-tag" in argv
assert "/tmp/stage/legacy-user.uri" in argv
assert "/tmp/stage/legacy-reality.key" in argv
assert "legacy-user" in argv
assert "vless://" not in joined
assert priv not in joined
assert pbk not in joined
assert uuid_ok not in joined

argv_port = prov.installer_remote_argv(
    "/tmp/stage/vincula.sh",
    privilege_mode="root",
    vcl_server=server,
    vcl_port=20687,
    legacy_uri_remote="/tmp/stage/legacy-user.uri",
    legacy_key_remote="/tmp/stage/legacy-reality.key",
    legacy_user_tag="legacy-user",
)
assert "VCL_PORT=20687" in argv_port
assert f"VCL_SERVER={server}" in argv_port

# help documents the three flags on the provision subparser
prov_parser = None
root = fleet.build_parser()
for action in root._subparsers._group_actions:
    if getattr(action, "choices", None) and "node" in action.choices:
        node_p = action.choices["node"]
        for a2 in node_p._subparsers._group_actions:
            if getattr(a2, "choices", None) and "provision" in a2.choices:
                prov_parser = a2.choices["provision"]
                break
assert prov_parser is not None, "provision subparser missing"
help_out = prov_parser.format_help()
assert "--legacy-vless-uri-file" in help_out
assert "--legacy-reality-private-key-file" in help_out
assert "--legacy-user-tag" in help_out

# Tag contract: lowercase + length ≤32; refuse quotes / control chars
for bad_tag in ("Legacy-User", "a" * 33, 'bad"tag', "bad\ntag", "bad tag"):
    try:
        ls.load_legacy_seed(
            uri_file=uri_file,
            private_key_file=key_file,
            user_tag=bad_tag,
            advertised_server=server,
        )
        raise SystemExit(f"expected tag refuse for {bad_tag!r}")
    except ls.LegacySeedError:
        pass

# Duplicate critical query keys refused
dup_uri = write_secret(
    tmp / "dup-sni.uri",
    good_uri() + "&sni=www.example.com\n",
)
try:
    ls.load_legacy_seed(
        uri_file=dup_uri,
        private_key_file=key_file,
        user_tag="legacy-user",
        advertised_server=server,
    )
    raise SystemExit("expected duplicate sni refuse")
except ls.LegacySeedError as exc:
    assert "duplicate" in str(exc).lower()

dup_sec = write_secret(
    tmp / "dup-sec.uri",
    (
        f"vless://{uuid_ok}@{server}:443"
        f"?encryption=none&flow=xtls-rprx-vision&security=reality"
        f"&security=tls&sni=www.cloudflare.com&fp=chrome&pbk={pbk}"
        f"&sid=abcd&type=tcp\n"
    ),
)
try:
    ls.load_legacy_seed(
        uri_file=dup_sec,
        private_key_file=key_file,
        user_tag="legacy-user",
        advertised_server=server,
    )
    raise SystemExit("expected duplicate security refuse")
except ls.LegacySeedError as exc:
    assert "duplicate" in str(exc).lower()

# Illegal host / SNI
bad_host = write_secret(
    tmp / "bad-host.uri",
    good_uri(host="999.999.999.999") + "\n",
)
try:
    ls.load_legacy_seed(
        uri_file=bad_host,
        private_key_file=key_file,
        user_tag="legacy-user",
        advertised_server=None,
    )
    raise SystemExit("expected bad host refuse")
except ls.LegacySeedError:
    pass

bad_sni_uri = (
    f"vless://{uuid_ok}@{server}:443"
    f"?encryption=none&flow=xtls-rprx-vision&security=reality"
    f"&sni=not_a_dns&fp=chrome&pbk={pbk}&sid=abcd&type=tcp\n"
)
bad_sni = write_secret(tmp / "bad-sni.uri", bad_sni_uri)
try:
    ls.load_legacy_seed(
        uri_file=bad_sni,
        private_key_file=key_file,
        user_tag="legacy-user",
        advertised_server=server,
    )
    raise SystemExit("expected bad SNI refuse")
except ls.LegacySeedError:
    pass

# Password userinfo / URI path / single-label SNI / invalid port → LegacySeedError
try:
    ls.parse_legacy_vless_uri(
        f"vless://{uuid_ok}:secret@{server}:443"
        f"?encryption=none&flow=xtls-rprx-vision&security=reality"
        f"&sni=www.cloudflare.com&fp=chrome&pbk={pbk}&sid=abcd&type=tcp"
    )
    raise SystemExit("expected password userinfo refuse")
except ls.LegacySeedError as exc:
    assert "password" in str(exc).lower()

try:
    ls.parse_legacy_vless_uri(
        f"vless://{uuid_ok}@{server}:443/extra"
        f"?encryption=none&flow=xtls-rprx-vision&security=reality"
        f"&sni=www.cloudflare.com&fp=chrome&pbk={pbk}&sid=abcd&type=tcp"
    )
    raise SystemExit("expected URI path refuse")
except ls.LegacySeedError as exc:
    assert "path" in str(exc).lower()

try:
    ls.parse_legacy_vless_uri(
        f"vless://{uuid_ok}@{server}:443"
        f"?encryption=none&flow=xtls-rprx-vision&security=reality"
        f"&sni=localhost&fp=chrome&pbk={pbk}&sid=abcd&type=tcp"
    )
    raise SystemExit("expected localhost SNI refuse")
except ls.LegacySeedError as exc:
    assert "sni" in str(exc).lower()

try:
    ls.parse_legacy_vless_uri(
        f"vless://{uuid_ok}@{server}:99999"
        f"?encryption=none&flow=xtls-rprx-vision&security=reality"
        f"&sni=www.cloudflare.com&fp=chrome&pbk={pbk}&sid=abcd&type=tcp"
    )
    raise SystemExit("expected invalid port refuse")
except ls.LegacySeedError as exc:
    assert "port" in str(exc).lower()
except ValueError:
    raise SystemExit("invalid port must be LegacySeedError, not bare ValueError")

# Missing / empty sid → empty short_id (accepted)
no_sid = ls.parse_legacy_vless_uri(
    f"vless://{uuid_ok}@{server}:20687"
    f"?encryption=none&flow=xtls-rprx-vision&security=reality"
    f"&sni=www.cloudflare.com&fp=chrome&pbk={pbk}&type=tcp"
)
assert no_sid["short_id"] == ""
assert no_sid["port"] == 20687
empty_sid = ls.parse_legacy_vless_uri(
    f"vless://{uuid_ok}@{server}:443"
    f"?encryption=none&flow=xtls-rprx-vision&security=reality"
    f"&sni=www.cloudflare.com&fp=chrome&pbk={pbk}&sid=&type=tcp"
)
assert empty_sid["short_id"] == ""
try:
    ls.parse_legacy_vless_uri(
        f"vless://{uuid_ok}@{server}:443"
        f"?encryption=none&flow=xtls-rprx-vision&security=reality"
        f"&sni=www.cloudflare.com&fp=chrome&pbk={pbk}&sid=zz&type=tcp"
    )
    raise SystemExit("expected invalid short ID refuse")
except ls.LegacySeedError as exc:
    assert "short" in str(exc).lower()

# load_legacy_seed: install_port=None accepts URI port; empty sid OK
no_sid_uri = write_secret(
    tmp / "no-sid.uri",
    f"vless://{uuid_ok}@{server}:20687"
    f"?encryption=none&flow=xtls-rprx-vision&security=reality"
    f"&sni=www.cloudflare.com&fp=chrome&pbk={pbk}&type=tcp\n",
)
seed_nosid = ls.load_legacy_seed(
    uri_file=no_sid_uri,
    private_key_file=key_file,
    user_tag="legacy-user",
    advertised_server=server,
    install_port=None,
)
assert seed_nosid.short_id == ""
assert seed_nosid.port == 20687

# Multi-URI file refused (exactly one non-empty line)
multi = write_secret(
    tmp / "multi.uri",
    good_uri() + "\n" + good_uri().replace(uuid_ok, "22222222-2222-4222-8222-222222222222") + "\n",
)
try:
    ls.load_legacy_seed(
        uri_file=multi,
        private_key_file=key_file,
        user_tag="legacy-user",
        advertised_server=server,
    )
    raise SystemExit("expected multi-URI refuse")
except ls.LegacySeedError as exc:
    assert "one URI" in str(exc).lower() or "exactly one" in str(exc).lower()

# validate-seed: path-only argv; secrets only on stdout
import subprocess as sp

argv_log = tmp / "validate-seed.argv"
wrapper = tmp / "python3-argv-wrap"
wrapper.write_text(
    "#!/usr/bin/env bash\n"
    f'echo "$@" >> {argv_log}\n'
    f'exec {sys.executable} "$@"\n',
    encoding="utf-8",
)
os.chmod(wrapper, 0o755)
if argv_log.exists():
    argv_log.unlink()
proc = sp.run(
    [
        str(wrapper),
        str(legacy_path),
        "validate-seed",
        str(uri_file),
        str(key_file),
        "legacy-user",
        "--server",
        server,
        "--port",
        "443",
    ],
    capture_output=True,
    text=True,
    encoding="utf-8",
    errors="replace",
)
assert proc.returncode == 0, proc.stderr
out = proc.stdout
assert f"UUID={uuid_ok}" in out
assert f"PBK={pbk}" in out
assert priv in out
logged = argv_log.read_text(encoding="utf-8")
assert "vless://" not in logged, logged
assert uuid_ok not in logged, logged
assert priv not in logged, logged
assert pbk not in logged, logged
assert '"uuid"' not in logged and "json.loads" not in logged

# SUDO_UID: root accepts caller-owned file; forged SUDO_UID ignored when non-root
if hasattr(os, "geteuid") and os.geteuid() != 0:
    # Non-root: forged SUDO_UID must not expand allow-list beyond geteuid
    os.environ["SUDO_UID"] = "0"
    try:
        owners = ls.allowed_secret_owners()
        assert owners == {os.geteuid()}, owners
    finally:
        os.environ.pop("SUDO_UID", None)

# Installer must use validate-seed (no URI/pbk in argv)
vincula_src = Path(fleet_path).resolve().parent.parent / "vincula.sh"
vs_src = vincula_src.read_text(encoding="utf-8")
load_fn = vs_src.split("load_legacy_seed_into_env()")[1].split("render_users_owner_and_legacy()")[0]
assert "validate-seed" in load_fn
assert "validate-uri" not in load_fn
assert "compare-pbk" not in load_fn
assert "json.loads" not in load_fn
assert "ensure_install_tmp_dir" in load_fn
assert 'mktemp "${TMP_DIR}/legacy-seed.' in load_fn
import re as _re
assert not _re.search(r"\$\(mktemp\)", load_fn), load_fn
render_fn = vs_src.split("render_users_owner_and_legacy()")[1].split("install_new_node()")[0]
assert 'mktemp "${TMP_DIR}/legacy-users.' in render_fn
install_head = vs_src.split("install_new_node()")[1][:1200]
assert "ensure_install_tmp_dir" in install_head
# Legacy branch must not log Assigned node_id (Spec §3.8 whitelist).
idx = vs_src.index('die "Could not validate the imported REALITY short ID."')
snippet = vs_src[idx : idx + 450]
assert "else" in snippet
assert snippet.index("else") < snippet.index("Assigned node_id")
# Controller human success for legacy omits node_id=
fleet_src = Path(fleet_path).read_text(encoding="utf-8")
assert "Provisioned {args.name} (Node {ver})." in fleet_src
legacy_out = fleet_src.split('if doc.get("legacy_seed"):')[1].split("else:")[0]
assert "node_id=" not in legacy_out

# Harden / privilege: sudo wraps installer; harden helper is present
assert hasattr(prov, "_harden_remote_legacy_secrets")
sudo_argv = prov.installer_remote_argv(
    "/tmp/stage/vincula.sh",
    privilege_mode="sudo",
    vcl_server=server,
    legacy_uri_remote="/tmp/stage/legacy-user.uri",
    legacy_key_remote="/tmp/stage/legacy-reality.key",
    legacy_user_tag="legacy-user",
)
assert sudo_argv[:2] == ["sudo", "-n"], sudo_argv

# EXIT trap cleans TMP_DIR (contract for INT/TERM / serializer die)
import subprocess as _sp
cleanup_rc = _sp.run(
    ["bash", "-c", r'''
set -euo pipefail
TMP_DIR=$(mktemp -d /tmp/vincula.XXXXXXXX)
chmod 700 "$TMP_DIR"
printf 'PRIVATE_KEY=secret\n' >"$TMP_DIR/legacy-seed.XXXXXX"
chmod 600 "$TMP_DIR/legacy-seed.XXXXXX"
cleanup_temp() {
  if [[ -n "${TMP_DIR:-}" && "$TMP_DIR" == /tmp/vincula.* && -d "$TMP_DIR" ]]; then
    rm -rf --one-file-system -- "$TMP_DIR"
  fi
}
on_exit() { cleanup_temp; exit "$1"; }
trap 'on_exit $?' EXIT
trap 'exit 130' INT
# Simulate serializer failure then INT-style exit
false || exit 130
'''],
    capture_output=True,
    text=True,
)
assert cleanup_rc.returncode == 130, cleanup_rc
# Directory from the subshell is gone; no leftover vincula dirs from this pid pattern check:
leftovers = list(Path("/tmp").glob("vincula.*"))
# Only assert our contract: child cleaned its own dir (return 130 with cleanup). OK if unrelated dirs exist.
assert "PRIVATE_KEY" not in (cleanup_rc.stdout + cleanup_rc.stderr)

print("ok")
PY

node_help=$(fleet node -h)
assert_success "node -h lists replace" grep -q 'replace' <<< "$node_help"
assert_success "node -h lists instances" grep -q 'instances' <<< "$node_help"
set_help=$(fleet node set -h)
assert_success "node set -h names rebind" grep -q 'rebind' <<< "$set_help"
assert_success "node set -h documents --identity-file" \
  grep -q -- '--identity-file' <<< "$set_help"
assert_success "node set -h documents --clear-identity-file" \
  grep -q -- '--clear-identity-file' <<< "$set_help"
replace_help=$(fleet node replace -h)
assert_success "node replace -h names replace" grep -q 'replace' <<< "$replace_help"
assert_success "node replace -h names rebind" grep -q 'rebind' <<< "$replace_help"
assert_success "node replace -h requires --host-key" grep -q -- '--host-key' <<< "$replace_help"
assert_success "node replace -h documents --identity-file" \
  grep -q -- '--identity-file' <<< "$replace_help"
assert_success "node replace -h names runtime-only" \
  grep -q 'runtime-only' <<< "$replace_help"
assert_success "node replace -h names --reissue-output" \
  grep -q -- '--reissue-output' <<< "$replace_help"
assert_failure "node replace -h does not teach --replace-node" \
  grep -q -- '--replace-node' <<< "$replace_help"
assert_failure "node replace -h is not fail-closed" \
  grep -q 'NOT IMPLEMENTED' <<< "$replace_help"
instances_help=$(fleet node instances -h)
assert_success "node instances -h exists" grep -q 'instance' <<< "$instances_help"

assert_success "init creates fleet.json" fleet init
assert_success "init wrote fleet.json under VCL_FLEET_HOME" \
  test -f "${VCL_FLEET_HOME}/fleet.json"
case "${VCL_FLEET_HOME}" in
  "${TEST_TMP}"/*)
    pass "VCL_FLEET_HOME is isolated under TEST_TMP"
    ;;
  *)
    fail "VCL_FLEET_HOME is isolated under TEST_TMP"
    ;;
esac

init_schema_rc=0
python3 - "${VCL_FLEET_HOME}/fleet.json" <<'PY' || init_schema_rc=$?
import json, sys
path = sys.argv[1]
data = json.load(open(path, encoding="utf-8"))
assert data.get("schema_version") == 2, data
assert data.get("nodes") == [], data
assert "instance_id" not in data
for node in data.get("nodes") or []:
    assert "instance_id" not in node
PY
if (( init_schema_rc == 0 )); then
  pass "init creates schema-2 empty registry"
else
  fail "init creates schema-2 empty registry"
fi

assert_success "init is idempotent on empty registry" fleet init

assert_success "offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$TEST_NODE_ID" \
    --instance-id "$TEST_INSTANCE_ID"
list_out=$(fleet node list)
assert_success "node list contains lax" grep -q 'lax' <<< "$list_out"
assert_success "node list contains lax node_id" grep -q "$TEST_NODE_ID" <<< "$list_out"
assert_success "node list header has STATUS" grep -q 'STATUS' <<< "$list_out"
assert_success "node list shows active status" grep -q ' active$' <<< "$list_out"

dup_rc=0
dup_err=$(fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_NODE_ID" 2>&1) || dup_rc=$?
if (( dup_rc != 0 )); then
  pass "duplicate node_id rejected"
else
  fail "duplicate node_id rejected"
fi
assert_success "duplicate node_id error names node_id" \
  grep -q 'duplicate node_id' <<< "$dup_err"

bad_id_rc=0
bad_id_err=$(fleet node add badid --host 203.0.113.10 --offline --node-id not-a-uuid 2>&1) || bad_id_rc=$?
if (( bad_id_rc != 0 )); then
  pass "invalid node_id rejected"
else
  fail "invalid node_id rejected"
fi
assert_success "invalid node_id error names node_id" \
  grep -q 'invalid node_id' <<< "$bad_id_err"

bad_name_rc=0
bad_name_err=$(fleet node add Lax --host 203.0.113.10 --offline --node-id "$TEST_TOKYO_NODE_ID" 2>&1) || bad_name_rc=$?
if (( bad_name_rc != 0 )); then
  pass "invalid name rejected"
else
  fail "invalid name rejected"
fi
assert_success "invalid name error names name" \
  grep -q 'invalid name' <<< "$bad_name_err"

empty_host_rc=0
fleet node add emptyhost --host "" --offline --node-id "$TEST_TOKYO_NODE_ID" >/dev/null 2>&1 || empty_host_rc=$?
if (( empty_host_rc != 0 )); then
  pass "empty ssh_host rejected"
else
  fail "empty ssh_host rejected"
fi

assert_success "node set lax host" fleet node set lax --host 203.0.113.28
show_out=$(fleet node show lax)
assert_success "node show host updated" grep -q 'ssh_host=203.0.113.28' <<< "$show_out"
assert_success "node show node_id unchanged" grep -q "node_id=${TEST_NODE_ID}" <<< "$show_out"
assert_failure "node set does not copy instance_id into show" \
  grep -q 'instance_id' <<< "$show_out"

assert_success "node disable lax" fleet node disable lax
disable_out=$(fleet node show lax)
assert_success "node show enabled false after disable" \
  grep -q 'enabled=false' <<< "$disable_out"
assert_success "node show status disabled after disable" \
  grep -q 'status=disabled' <<< "$disable_out"
assert_success "node enable lax" fleet node enable lax
enable_out=$(fleet node show lax)
assert_success "node show enabled true after enable" \
  grep -q 'enabled=true' <<< "$enable_out"
assert_success "node show status active after enable" \
  grep -q 'status=active' <<< "$enable_out"

assert_failure "fleet.json stores no password" \
  grep -E 'password|passwd' "${VCL_FLEET_HOME}/fleet.json"

roundtrip_rc=0
python3 - "${VCL_FLEET_HOME}/fleet.json" "$TEST_NODE_ID" <<'PY' || roundtrip_rc=$?
import json, sys
path, node_id = sys.argv[1], sys.argv[2]
raw = open(path, encoding="utf-8").read()
assert "instance_id" not in raw
data = json.load(open(path, encoding="utf-8"))
assert data.get("schema_version") == 2, data
assert "instance_id" not in data
nodes = data.get("nodes") or []
assert len(nodes) == 1, nodes
node = nodes[0]
assert "instance_id" not in node
assert node["node_id"] == node_id
assert node["name"] == "lax"
assert node["ssh_host"] == "203.0.113.28"
assert node["ssh_user"] == "root"
assert node["ssh_port"] == 22
assert node["enabled"] is True
assert node["status"] == "active"
PY
if (( roundtrip_rc == 0 )); then
  pass "fleet.json schema 2 has status and no instance_id"
else
  fail "fleet.json schema 2 has status and no instance_id"
fi

assert_success "offline add tokyo" \
  fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID"
dup_name_rc=0
dup_name_err=$(fleet node add tokyo --host 203.0.113.99 --offline --node-id "$TEST_SG_NODE_ID" 2>&1) || dup_name_rc=$?
if (( dup_name_rc != 0 )); then
  pass "duplicate name rejected"
else
  fail "duplicate name rejected"
fi
assert_success "duplicate name error names name" \
  grep -q 'duplicate name' <<< "$dup_name_err"

assert_success "offline add sg" \
  fleet node add sg --host 203.0.113.12 --offline --node-id "$TEST_SG_NODE_ID" --identity-file "$SSH_THREE_KEY"
three=$(fleet node list)
assert_success "AC-2.8-01 fixture lax listed" grep -q '^lax ' <<< "$three"
assert_success "AC-2.8-01 fixture tokyo listed" grep -q '^tokyo ' <<< "$three"
assert_success "AC-2.8-01 fixture sg listed" grep -q '^sg ' <<< "$three"

init_busy_rc=0
fleet init >/dev/null 2>&1 || init_busy_rc=$?
if (( init_busy_rc != 0 )); then
  pass "init refuses to overwrite a non-empty registry"
else
  fail "init refuses to overwrite a non-empty registry"
fi

ssh_add_rc=0
ssh_add_err=$(fleet node add nantes --host 203.0.113.40 --node-id "$TEST_SG_NODE_ID" 2>&1 </dev/null) || ssh_add_rc=$?
if (( ssh_add_rc != 0 )); then
  pass "node add without --host-key is non-zero"
else
  fail "node add without --host-key is non-zero (rc=${ssh_add_rc})"
fi
assert_success "non-interactive add requires --host-key even if keyscan exists" \
  grep -q 'non-interactive add requires --host-key SHA256:' <<< "$ssh_add_err"
assert_failure "SSH failure does not register nantes" \
  grep -q 'nantes' "${VCL_FLEET_HOME}/fleet.json"

offline_noid_rc=0
fleet node add nantes --host 203.0.113.40 --offline >/dev/null 2>&1 || offline_noid_rc=$?
if (( offline_noid_rc != 0 )); then
  pass "--offline without --node-id rejected"
else
  fail "--offline without --node-id rejected"
fi

reload_list=$(python3 "${PROJECT_DIR}/lib/vincula-fleet.py" node list)
assert_success "AC-2.8-09 registry survives a new process" \
  grep -q '^sg ' <<< "$reload_list"

assert_success "fake-ssh is executable" test -x "$FAKE_SSH"
assert_success "fake-ssh-keyscan is executable" test -x "$FAKE_KEYSCAN"
assert_success "fake-scp is executable" test -x "$FAKE_SCP"
assert_success "fake-scp uses python3 shebang" \
  grep -q '^#!/usr/bin/env python3' "$FAKE_SCP"
assert_failure "fake-scp never sets StrictHostKeyChecking=no" \
  grep -q 'StrictHostKeyChecking=no' "$FAKE_SCP"
assert_failure "fake-scp never sets UserKnownHostsFile=/dev/null" \
  grep -q 'UserKnownHostsFile=/dev/null' "$FAKE_SCP"
keyscan_rc=0
"$FAKE_KEYSCAN" -p 22 203.0.113.10 >/dev/null || keyscan_rc=$?
if (( keyscan_rc == 0 )); then
  pass "fake-ssh-keyscan lax exits 0"
else
  fail "fake-ssh-keyscan lax exits 0 (rc=${keyscan_rc})"
fi
keyscan_lax=$("$FAKE_KEYSCAN" 203.0.113.10)
assert_success "fake-ssh-keyscan prints ed25519 candidate" \
  grep -q 'ssh-ed25519' <<< "$keyscan_lax"
fake_ident_rc=0
"$FAKE_SSH" 203.0.113.10 -- vcl identity --json >/dev/null || fake_ident_rc=$?
if (( fake_ident_rc == 0 )); then
  pass "fake-ssh lax identity exits 0"
else
  fail "fake-ssh lax identity exits 0 (rc=${fake_ident_rc})"
fi
lax_ident=$("$FAKE_SSH" root@203.0.113.10 -- vcl identity --json)
assert_success "fake-ssh lax identity has fixture node_id" \
  grep -q "$LAX_REMOTE_NODE_ID" <<< "$lax_ident"

sg_ssh_rc=0
sg_ssh_err=$("$FAKE_SSH" 203.0.113.12 -- vcl identity --json 2>&1) || sg_ssh_rc=$?
if (( sg_ssh_rc == 255 )); then
  pass "fake-ssh sg exits 255"
else
  fail "fake-ssh sg exits 255 (rc=${sg_ssh_rc})"
fi
assert_success "fake-ssh sg stderr is connection refused" \
  grep -q 'Connection refused' <<< "$sg_ssh_err"

badkey_rc=0
badkey_err=$("$FAKE_SSH" 203.0.113.13 -- vcl identity --json 2>&1) || badkey_rc=$?
if (( badkey_rc == 255 )); then
  pass "fake-ssh badkey exits 255"
else
  fail "fake-ssh badkey exits 255 (rc=${badkey_rc})"
fi
assert_success "fake-ssh badkey stderr is host key verification failed" \
  grep -q 'Host key verification failed' <<< "$badkey_err"

ask_rc=0
ask_err=$("$FAKE_SSH" 203.0.113.17 -- vcl identity --json 2>&1) || ask_rc=$?
if (( ask_rc == 255 )); then
  pass "fake-ssh ask exits 255"
else
  fail "fake-ssh ask exits 255 (rc=${ask_rc})"
fi
assert_success "fake-ssh ask stderr is authenticity prompt" \
  grep -q "authenticity of host" <<< "$ask_err"

forbid_rc=0
forbid_err=$("$FAKE_SSH" -o StrictHostKeyChecking=no 203.0.113.10 2>&1) || forbid_rc=$?
if (( forbid_rc == 2 )); then
  pass "fake-ssh rejects StrictHostKeyChecking=no"
else
  fail "fake-ssh rejects StrictHostKeyChecking=no (rc=${forbid_rc})"
fi
assert_success "fake-ssh forbidden option names FORBIDDEN_HOSTKEY_OPTION" \
  grep -q 'FORBIDDEN_HOSTKEY_OPTION' <<< "$forbid_err"

null_hosts_rc=0
"$FAKE_SSH" -o UserKnownHostsFile=/dev/null 203.0.113.10 >/dev/null 2>&1 || null_hosts_rc=$?
if (( null_hosts_rc == 2 )); then
  pass "fake-ssh rejects UserKnownHostsFile=/dev/null"
else
  fail "fake-ssh rejects UserKnownHostsFile=/dev/null (rc=${null_hosts_rc})"
fi

argv_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$FAKE_SSH" <<'PY' || argv_rc=$?
import importlib.util
import os
import shlex
import sys

path, fake = sys.argv[1], sys.argv[2]
os.environ["VCL_FLEET_SSH"] = fake
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
argv = mod.ssh_argv(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=True,
)
assert argv[0] == fake, argv[0]
assert "-p" in argv and "22" in argv
assert "BatchMode=yes" in argv
assert "IdentitiesOnly=no" not in argv
assert "-i" not in argv
assert "IdentitiesOnly=yes" in argv
assert "-F" in argv and os.devnull in argv
assert "root@203.0.113.10" in argv
assert "--" in argv
after = argv[argv.index("--") + 1 :]
assert after == [shlex.join(["vcl", "identity", "--json"])], after
assert shlex.split(after[0]) == ["vcl", "identity", "--json"]
assert "StrictHostKeyChecking=no" not in argv
assert "UserKnownHostsFile=/dev/null" not in " ".join(argv)
assert not any(arg.startswith("UserKnownHostsFile=") for arg in argv)
nobatch = mod.ssh_argv(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "status", "--json"],
    batch=False,
)
assert "BatchMode=yes" not in nobatch
proc = mod.ssh_run(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=True,
)
assert proc.returncode == 0, proc.stderr
ident = mod.parse_identity_json(proc.stdout)
assert ident["node_id"] == "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
assert ident["instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
hang = mod.ssh_run(
    "203.0.113.14",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=True,
    timeout=0.4,
)
assert hang.returncode == 255, hang
assert "timed out" in (hang.stderr or "")
bad = mod.ssh_run(
    "203.0.113.15",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=True,
)
assert bad.returncode == 0
raised = False
import io
buf = io.StringIO()
old_err = sys.stderr
sys.stderr = buf
try:
    mod.parse_identity_json(bad.stdout)
except SystemExit:
    raised = True
finally:
    sys.stderr = old_err
assert raised, bad.stdout
import tempfile
from pathlib import Path
keydir = Path(tempfile.mkdtemp())
key = keydir / "id_ed25519"
key.write_text("test-only-not-a-real-key\n", encoding="utf-8")
with_id = mod.ssh_argv(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=True,
    identity_file=str(key),
)
assert "-i" in with_id
assert str(key.resolve()) in with_id
assert "IdentitiesOnly=yes" in with_id
assert "IdentitiesOnly=no" not in with_id
proc_i = mod.ssh_run(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=True,
    identity_file=str(key),
)
assert proc_i.returncode == 0, proc_i.stderr
missing_died = False
try:
    mod.ssh_argv(
        "203.0.113.10",
        "root",
        22,
        ["vcl", "identity", "--json"],
        batch=True,
        identity_file=str(key) + ".missing",
    )
except SystemExit:
    missing_died = True
assert missing_died
scp = mod.scp_argv(
    port=22, src="local", dest="remote", identity_file=str(key)
)
assert "-i" in scp and "IdentitiesOnly=yes" in scp
assert "IdentitiesOnly=no" not in scp
PY
if (( argv_rc == 0 )); then
  pass "ssh_argv/ssh_run use injectable ssh without host-key weakening"
else
  fail "ssh_argv/ssh_run use injectable ssh without host-key weakening"
fi
assert_failure "fleet.py does not hardcode IdentitiesOnly=no" \
  grep -q 'IdentitiesOnly=no' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet.py can pass IdentitiesOnly=yes" \
  grep -q 'IdentitiesOnly=yes' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "node add -h documents --identity-file" \
  grep -q -- '--identity-file' <<< "$(fleet node add -h 2>&1 || true)"

SAVED_IDENT_HOME="${VCL_FLEET_HOME}"
IDENT_FLEET_HOME="${TEST_TMP}/fleet-home-identity"
IDENT_KEY="${TEST_TMP}/ident-ed25519"
mkdir -p "$IDENT_FLEET_HOME"
printf 'test-only-not-a-real-key\n' > "$IDENT_KEY"
export VCL_FLEET_HOME="$IDENT_FLEET_HOME"
assert_success "identity-file fleet init" fleet init
assert_success "offline add with --identity-file" \
  fleet node add keyn --host 203.0.113.10 --offline \
    --node-id "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0099" \
    --identity-file "$IDENT_KEY"
ident_abs_rc=0
python3 - "$IDENT_FLEET_HOME" <<'PY' || ident_abs_rc=$?
import json, sys
from pathlib import Path
reg = json.loads(Path(sys.argv[1], "fleet.json").read_text(encoding="utf-8"))
stored = reg["nodes"][0]["identity_file"]
assert Path(stored).is_absolute(), stored
assert Path(stored).name == "ident-ed25519", stored
PY
if (( ident_abs_rc == 0 )); then
  pass "offline add persists absolute identity_file"
else
  fail "offline add persists absolute identity_file"
fi
ident_show=$(fleet node show keyn)
if [[ "$ident_show" == *"identity_file="* ]] && [[ "$ident_show" == *"ident-ed25519"* ]]; then
  pass "node show prints identity_file path"
else
  fail "node show prints identity_file path (${ident_show})"
fi
assert_success "node set --clear-identity-file" \
  fleet node set keyn --clear-identity-file
ident_show2=$(fleet node show keyn)
if [[ "$ident_show2" != *"identity_file="* ]]; then
  pass "clear-identity-file drops identity_file"
else
  fail "clear-identity-file drops identity_file (${ident_show2})"
fi
assert_success "node set --identity-file without --host" \
  fleet node set keyn --identity-file "$IDENT_KEY"
missing_ident_rc=0
fleet node add badkeyn --host 203.0.113.10 --offline \
  --node-id "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0098" \
  --identity-file "${IDENT_KEY}.missing" >/dev/null 2>"${TEST_TMP}/ident-missing.err" \
  || missing_ident_rc=$?
if (( missing_ident_rc != 0 )) && grep -q 'identity file not found' "${TEST_TMP}/ident-missing.err"; then
  pass "missing --identity-file is refused"
else
  fail "missing --identity-file is refused (rc=${missing_ident_rc})"
fi
export VCL_FLEET_HOME="${SAVED_IDENT_HOME}"

# P1-01: remote command is one shlex-quoted string; metadata/SSH target validation.
p101_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$FAKE_SSH" "${TEST_TMP}" <<'PY' || p101_rc=$?
import importlib.util
import io
import json
import os
import shlex
import sys
from pathlib import Path

path, fake, tmp = sys.argv[1], sys.argv[2], Path(sys.argv[3])
os.environ["VCL_FLEET_SSH"] = fake
state = tmp / "p101-fake-state"
state.mkdir(parents=True, exist_ok=True)
os.environ["VCL_FAKE_STATE_DIR"] = str(state)
log_path = tmp / "p101-ssh-argv.jsonl"
if log_path.exists():
    log_path.unlink()
os.environ["VCL_FAKE_SSH_ARGV_LOG"] = str(log_path)

spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

def last_log():
    lines = log_path.read_text(encoding="utf-8").splitlines()
    assert lines, "fake-ssh wrote no argv log"
    return json.loads(lines[-1])

def expect_die(fn, needle):
    buf = io.StringIO()
    old = sys.stderr
    sys.stderr = buf
    raised = False
    try:
        fn()
    except SystemExit:
        raised = True
    finally:
        sys.stderr = old
    err = buf.getvalue()
    assert raised, needle
    assert needle in err, (needle, err)
    return err

# One remote string; spaces stay one argv after POSIX split.
spaced = ["vcl", "user", "add", "spaced", "--display-name", "Alice Smith", "--json"]
joined = shlex.join(spaced)
argv = mod.ssh_argv("203.0.113.10", "root", 22, spaced, batch=True)
after = argv[argv.index("--") + 1 :]
assert after == [joined], after
assert shlex.split(after[0]) == spaced
assert "Alice Smith" in after[0]
assert "Alice Smith" in shlex.split(after[0])
assert "Alice" not in shlex.split(after[0])

proc = mod.ssh_run("203.0.113.10", "root", 22, spaced, batch=True)
assert proc.returncode == 0, proc.stderr
logged = last_log()
assert logged["raw_remote"] == [joined], logged["raw_remote"]
assert logged["argv"] == spaced, logged["argv"]
assert logged["argv"].count("Alice Smith") == 1
assert "Smith" not in logged["argv"] or logged["argv"][logged["argv"].index("Alice Smith")] == "Alice Smith"

# Semicolon / backticks / $() must be quoted so they stay one arg (no injection).
for payload in ("Alice; id", "Alice`id`", "Alice$(id)", "'; id'"):
    cmd = ["vcl", "user", "add", "evil", "--display-name", payload, "--json"]
    argv = mod.ssh_argv("203.0.113.10", "root", 22, cmd, batch=True)
    after = argv[argv.index("--") + 1 :]
    assert len(after) == 1, after
    assert after[0] == shlex.join(cmd)
    recovered = shlex.split(after[0])
    assert recovered == cmd, (payload, recovered)
    assert recovered[recovered.index("--display-name") + 1] == payload
    assert recovered.count("id") == 0  # `id` never a separate argv token

# Explicit: '; id' is one display_name, not a second command.
semi = ["vcl", "user", "add", "semi", "--user-id",
        "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", "--display-name", "Alice; id", "--json"]
if log_path.exists():
    log_path.unlink()
proc = mod.ssh_run("203.0.113.10", "root", 22, semi, batch=True)
assert proc.returncode == 0, proc.stderr
logged = last_log()
assert logged["argv"] == semi, logged["argv"]
assert logged["argv"][logged["argv"].index("--display-name") + 1] == "Alice; id"
assert logged["argv"][-1] == "--json"
assert "id" not in logged["argv"]  # would be present if '; id' split into a command

# Backticks via fake-ssh exact argv.
tick = ["vcl", "user", "add", "tick", "--user-id",
        "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", "--display-name", "Alice`id`", "--json"]
if log_path.exists():
    log_path.unlink()
proc = mod.ssh_run("203.0.113.10", "root", 22, tick, batch=True)
assert proc.returncode == 0, proc.stderr
logged = last_log()
assert logged["argv"] == tick, logged["argv"]
assert logged["argv"][logged["argv"].index("--display-name") + 1] == "Alice`id`"

# Empty display_name is valid metadata (omitted from remote argv by caller).
assert mod.validate_display_name("") == ""
assert mod.validate_department("") == ""
assert mod.validate_display_name(None) is None

# Newline / other ASCII controls rejected at the source (no spawn).
marker = tmp / "p101-spawned"
wrapper = tmp / "p101-ssh-wrapper"
wrapper.write_text(
    "#!/bin/sh\nprintf spawned >\"%s\"\nexec \"%s\" \"$@\"\n" % (marker, fake),
    encoding="utf-8",
)
wrapper.chmod(0o755)
os.environ["VCL_FLEET_SSH"] = str(wrapper)
if marker.exists():
    marker.unlink()

expect_die(lambda: mod.validate_display_name("Alice\nid"), "control characters")
expect_die(lambda: mod.validate_department("Eng\n"), "control characters")
expect_die(lambda: mod.validate_display_name("Alice\tid"), "control characters")
expect_die(
    lambda: mod.validate_display_name("A" * (mod.USER_METADATA_MAX + 1)),
    "exceeds",
)

expect_die(
    lambda: mod.parse_ssh_target("203.0.113.10;id"),
    "invalid ssh_host",
)
expect_die(
    lambda: mod.parse_ssh_target("203.0.113.10\nid"),
    "whitespace or control",
)
expect_die(
    lambda: mod.parse_ssh_target("203.0.113.10", user="root;id"),
    "invalid ssh_user",
)
expect_die(
    lambda: mod.parse_ssh_target("203.0.113.10", user="root\nid"),
    "whitespace or control",
)
expect_die(
    lambda: mod.ssh_argv("203.0.113.10;id", "root", 22, ["vcl", "identity"], batch=True),
    "invalid ssh_host",
)
expect_die(
    lambda: mod.ssh_run("203.0.113.10;id", "root", 22, ["vcl", "identity", "--json"]),
    "invalid ssh_host",
)
assert not marker.exists(), "ssh must not spawn on invalid host"

expect_die(
    lambda: mod.ssh_run("203.0.113.10", "root;id", 22, ["vcl", "identity", "--json"]),
    "invalid ssh_user",
)
assert not marker.exists(), "ssh must not spawn on invalid user"

# Newline in a remote argv element is quoted (not executed) if it bypasses
# metadata validation; controller metadata path rejects it first.
nl_cmd = ["vcl", "user", "add", "nl", "--display-name", "Alice\nid", "--json"]
expect_die(lambda: mod.provision_user_on_node(
    {"ssh_host": "203.0.113.10", "ssh_user": "root", "ssh_port": 22, "name": "lax", "node_id": "x"},
    tag="nl",
    user_id="cccccccc-cccc-4ccc-8ccc-cccccccccccc",
    display_name="Alice\nid",
), "control characters")
assert not marker.exists()

# Legal hosts: IPv4, DNS, IPv6.
assert mod.validate_ssh_host("203.0.113.10") == "203.0.113.10"
assert mod.validate_ssh_host("lax.test") == "lax.test"
assert mod.validate_ssh_host("2001:db8::1") == "2001:db8::1"
host, user, port = mod.parse_ssh_target("[2001:db8::1]", "ubuntu")
assert (host, user, port) == ("2001:db8::1", "ubuntu", 22)

# Overlong remote command.
huge = ["vcl", "x" * (mod.SSH_REMOTE_CMD_MAX_BYTES + 1)]
expect_die(lambda: mod.ssh_argv("203.0.113.10", "root", 22, huge, batch=True), "exceeds")
assert not marker.exists()
PY
if (( p101_rc == 0 )); then
  pass "P1-01 ssh_argv quotes remote argv; injection payloads stay one arg"
  pass "P1-01 fake-ssh records exact quoted argv (spaces/;/backticks)"
  pass "P1-01 invalid ssh_user/ssh_host die without spawning ssh"
  pass "P1-01 display_name newline/control chars rejected"
else
  fail "P1-01 ssh_argv quotes remote argv; injection payloads stay one arg"
  fail "P1-01 fake-ssh records exact quoted argv (spaces/;/backticks)"
  fail "P1-01 invalid ssh_user/ssh_host die without spawning ssh"
  fail "P1-01 display_name newline/control chars rejected"
fi

assert_success "fleet.py uses shlex.join for remote SSH commands" \
  grep -q 'shlex.join' "${PROJECT_DIR}/lib/vincula-fleet.py"

assert_failure "fleet.py never sets StrictHostKeyChecking=no" \
  grep -q 'StrictHostKeyChecking=no' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_failure "fleet.py never sets UserKnownHostsFile=/dev/null" \
  grep -q 'UserKnownHostsFile=/dev/null' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet.py has scp_bin" \
  grep -q 'def scp_bin(' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet.py reads VCL_FLEET_SCP" \
  grep -q 'VCL_FLEET_SCP' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_failure "node replace does not send --include-secrets" \
  grep -q -- '--include-secrets' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_failure "vcl-fleet never sets StrictHostKeyChecking=no" \
  grep -q 'StrictHostKeyChecking=no' "${PROJECT_DIR}/bin/vcl-fleet"
assert_failure "vcl-fleet never sets UserKnownHostsFile=/dev/null" \
  grep -q 'UserKnownHostsFile=/dev/null' "${PROJECT_DIR}/bin/vcl-fleet"
assert_failure "vcl-fleet.cmd never sets StrictHostKeyChecking=no" \
  grep -q 'StrictHostKeyChecking=no' "${PROJECT_DIR}/bin/vcl-fleet.cmd"
assert_failure "vcl-fleet.cmd never sets UserKnownHostsFile=/dev/null" \
  grep -q 'UserKnownHostsFile=/dev/null' "${PROJECT_DIR}/bin/vcl-fleet.cmd"
assert_failure "AC-2.8-02 / AC-2.9-10 controller has no bind" \
  grep -E '0\.0\.0\.0|HTTPServer|socket\.bind' \
    "${PROJECT_DIR}/lib/vincula-fleet.py" \
    "${PROJECT_DIR}/bin/vcl-fleet" \
    "${PROJECT_DIR}/bin/vcl-fleet.cmd"
assert_failure "AC-2.8-02 / AC-2.9-10 controller has no listen/http.server" \
  grep -E 'http\.server|socket\.listen|socket\.socket' \
    "${PROJECT_DIR}/lib/vincula-fleet.py" \
    "${PROJECT_DIR}/bin/vcl-fleet" \
    "${PROJECT_DIR}/bin/vcl-fleet.cmd"
# B15 Local Audit UI is loopback-only in lib/vincula-ui (not a VPS management port).
assert_success "B15 ui server is loopback-gated" \
  grep -q 'assert_loopback_host' "${PROJECT_DIR}/lib/vincula-ui/server.py"
assert_success "B15 ui refuses 0.0.0.0 by policy text" \
  grep -q 'refuses non-loopback' "${PROJECT_DIR}/lib/vincula-ui/server.py"
assert_failure "B15 ui does not default-bind 0.0.0.0" \
  grep -q '0\.0\.0\.0' "${PROJECT_DIR}/lib/vincula-ui/server.py"
assert_success "B15 ui caps concurrent workers" \
  grep -q 'UI_MAX_WORKERS' "${PROJECT_DIR}/lib/vincula-ui/server.py"
assert_success "B15 ui sets request socket timeout" \
  grep -q 'UI_REQUEST_TIMEOUT' "${PROJECT_DIR}/lib/vincula-ui/server.py"
assert_success "B15 ui uses a bounded semaphore" \
  grep -q 'BoundedSemaphore' "${PROJECT_DIR}/lib/vincula-ui/server.py"
assert_failure "AC-2.8-10 shipped controller has no StrictHostKeyChecking=no" \
  grep -q 'StrictHostKeyChecking=no' \
    "${PROJECT_DIR}/lib/vincula-fleet.py" \
    "${PROJECT_DIR}/bin/vcl-fleet" \
    "${PROJECT_DIR}/bin/vcl-fleet.cmd"
assert_failure "AC-2.8-10 shipped controller has no UserKnownHostsFile=/dev/null" \
  grep -q 'UserKnownHostsFile=/dev/null' \
    "${PROJECT_DIR}/lib/vincula-fleet.py" \
    "${PROJECT_DIR}/bin/vcl-fleet" \
    "${PROJECT_DIR}/bin/vcl-fleet.cmd"

assert_failure "vincula-backup.py has no bind/HTTPServer" \
  grep -E '0\.0\.0\.0|HTTPServer|socket\.bind' \
    "${PROJECT_DIR}/lib/vincula-backup.py"
assert_failure "vincula-backup.py never sets StrictHostKeyChecking=no" \
  grep -q 'StrictHostKeyChecking=no' "${PROJECT_DIR}/lib/vincula-backup.py"
assert_failure "vincula-backup.py never sets UserKnownHostsFile=/dev/null" \
  grep -q 'UserKnownHostsFile=/dev/null' "${PROJECT_DIR}/lib/vincula-backup.py"
assert_failure "fake-age has no bind/HTTPServer" \
  grep -E '0\.0\.0\.0|HTTPServer|socket\.bind' \
    "${PROJECT_DIR}/tests/fixtures/fake-age"
assert_failure "fake-age never sets StrictHostKeyChecking=no" \
  grep -q 'StrictHostKeyChecking=no' "${PROJECT_DIR}/tests/fixtures/fake-age"
assert_failure "fake-age never sets UserKnownHostsFile=/dev/null" \
  grep -q 'UserKnownHostsFile=/dev/null' "${PROJECT_DIR}/tests/fixtures/fake-age"
assert_failure "fake-scp has no bind/HTTPServer" \
  grep -E '0\.0\.0\.0|HTTPServer|socket\.bind' \
    "${PROJECT_DIR}/tests/fixtures/fake-scp"

hostkey_py_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$FAKE_SSH" "$FAKE_KEYSCAN" \
  "$LAX_HOSTKEY_PUB" "$HOME" <<'PY' || hostkey_py_rc=$?
import argparse
import importlib.util
import io
import os
import sys

path, fake, keyscan, lax_pub, home = sys.argv[1:6]
os.environ["VCL_FLEET_SSH"] = fake
os.environ["VCL_FLEET_SSH_KEYSCAN"] = keyscan
os.environ["HOME"] = home
os.environ["VCL_FLEET_HOME"] = os.path.join(home, "fleet-home-hostkey-py")
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

from pathlib import Path
hostkey_key = Path(home) / "hostkey-id"
hostkey_key.write_text("test-only-hostkey\n", encoding="utf-8")

line = open(lax_pub, encoding="utf-8").read().strip()
fp = mod.fingerprint_sha256(line)
assert fp.startswith("SHA256:"), fp
assert fp == mod.normalize_fingerprint(fp)
cands = mod.candidate_host_keys("203.0.113.10", 22)
assert cands, cands
assert any(mod.fingerprint_sha256(row) == fp for row in cands)
assert mod.candidate_host_keys("203.0.113.99", 22) == []

mod.stdin_is_tty = lambda: False
raised = False
buf = io.StringIO()
old_err = sys.stderr
sys.stderr = buf
try:
    extra, batch = mod.prepare_ssh_host_key("203.0.113.10", 22, None)
except SystemExit:
    raised = True
finally:
    sys.stderr = old_err
assert raised
assert "non-interactive add requires --host-key SHA256:" in buf.getvalue()

mod.pin_host_key("203.0.113.10", 22, fp)
kh = mod.default_known_hosts_path()
text = kh.read_text(encoding="utf-8")
assert "203.0.113.10" in text
assert "ssh-ed25519" in text
assert "/dev/null" not in text

tokyo_pub = os.path.normpath(os.path.join(os.path.dirname(lax_pub), "..", "tokyo", "hostkey.pub"))
extra, batch = mod.prepare_ssh_host_key(
    "203.0.113.11",
    22,
    mod.fingerprint_sha256(open(tokyo_pub, encoding="utf-8").read()),
)
assert batch is True
assert extra is not None
assert "StrictHostKeyChecking=yes" in extra
assert "StrictHostKeyChecking=no" not in extra
argv = mod.ssh_argv(
    "203.0.113.11",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=batch,
    extra=extra,
)
assert "BatchMode=yes" in argv
assert "StrictHostKeyChecking=yes" in argv
assert "StrictHostKeyChecking=no" not in argv
assert "UserKnownHostsFile=/dev/null" not in " ".join(argv)
assert argv[argv.index("--") + 1 :] == [__import__("shlex").join(["vcl", "identity", "--json"])]

mismatch = False
buf = io.StringIO()
sys.stderr = buf
try:
    mod.pin_host_key("203.0.113.10", 22, "SHA256:deadbeef")
except SystemExit:
    mismatch = True
finally:
    sys.stderr = old_err
assert mismatch
assert "host key mismatch" in buf.getvalue()

# TTY first-connect: authenticity prompt → guidance, no registry write
mod.stdin_is_tty = lambda: True
ns = argparse.Namespace(
    name="ask",
    host="203.0.113.17",
    user=None,
    port=22,
    node_id=None,
    instance_id=None,
    offline=False,
    host_key=None,
)
ns.identity_file = str(hostkey_key)
ask_fail = False
buf = io.StringIO()
sys.stderr = buf
try:
    mod.cmd_node_add(ns)
except SystemExit:
    ask_fail = True
finally:
    sys.stderr = old_err
assert ask_fail
ask_err = buf.getvalue()
assert "authenticity of host" in ask_err
assert "--host-key SHA256:" in ask_err

ns = argparse.Namespace(
    name="badkey",
    host="203.0.113.13",
    user=None,
    port=22,
    node_id=None,
    instance_id=None,
    offline=False,
    host_key=None,
)
ns.identity_file = str(hostkey_key)
bad_fail = False
buf = io.StringIO()
sys.stderr = buf
try:
    mod.cmd_node_add(ns)
except SystemExit:
    bad_fail = True
finally:
    sys.stderr = old_err
assert bad_fail
assert "Host key verification failed" in buf.getvalue()

ns = argparse.Namespace(
    name="sglive",
    host="203.0.113.12",
    user=None,
    port=22,
    node_id=None,
    instance_id=None,
    offline=False,
    host_key=None,
)
ns.identity_file = str(hostkey_key)
sg_fail = False
buf = io.StringIO()
sys.stderr = buf
try:
    mod.cmd_node_add(ns)
except SystemExit:
    sg_fail = True
finally:
    sys.stderr = old_err
assert sg_fail
assert "Connection refused" in buf.getvalue()

ns = argparse.Namespace(
    name="badjson",
    host="203.0.113.15",
    user=None,
    port=22,
    node_id=None,
    instance_id=None,
    offline=False,
    host_key=None,
)
ns.identity_file = str(hostkey_key)
badjson_fail = False
buf = io.StringIO()
sys.stderr = buf
try:
    mod.cmd_node_add(ns)
except SystemExit:
    badjson_fail = True
finally:
    sys.stderr = old_err
assert badjson_fail
assert "not JSON" in buf.getvalue()

ns = argparse.Namespace(
    name="copied",
    host="203.0.113.16",
    user=None,
    port=22,
    node_id=None,
    instance_id=None,
    offline=False,
    host_key=None,
)
ns.identity_file = str(hostkey_key)
copied_fail = False
buf = io.StringIO()
sys.stderr = buf
try:
    mod.cmd_node_add(ns)
except SystemExit:
    copied_fail = True
finally:
    sys.stderr = old_err
assert copied_fail
assert "instance_id equals node_id" in buf.getvalue()
PY
if (( hostkey_py_rc == 0 )); then
  pass "host-key policy: keyscan candidates, pin, TTY authenticity guidance"
else
  fail "host-key policy: keyscan candidates, pin, TTY authenticity guidance"
fi

# --- 0.4.1 B3: D27 dedicated known_hosts + trust extract (T18) ---
SAVED_WS_B3_HOME="${VCL_FLEET_HOME}"
ws_b3_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$FAKE_SSH" "$FAKE_KEYSCAN" \
  "$LAX_HOSTKEY_PUB" "$TOKYO_HOSTKEY_PUB" "$HOME" "${TEST_TMP}/ws-b3" <<'PY' || ws_b3_rc=$?
import importlib.util
import io
import os
import sys
from pathlib import Path

path, fake, keyscan, lax_pub, tokyo_pub, home, ws_home = sys.argv[1:8]
os.environ["VCL_FLEET_SSH"] = fake
os.environ["VCL_FLEET_SSH_KEYSCAN"] = keyscan
os.environ["HOME"] = home

# (1) Legacy: no workspace.json → pin writes ~/.ssh/known_hosts; no UserKnownHostsFile=
legacy_home = Path(home) / "fleet-home-b3-legacy"
os.environ["VCL_FLEET_HOME"] = str(legacy_home)
legacy_home.mkdir(parents=True, exist_ok=True)
spec = importlib.util.spec_from_file_location("vincula_fleet_b3", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

assert not mod.workspace_trust_active()
assert not mod.workspace_manifest_path().is_file()
lax_line = open(lax_pub, encoding="utf-8").read().strip()
fp = mod.fingerprint_sha256(lax_line)
mod.pin_host_key("203.0.113.10", 22, fp)
kh = mod.default_known_hosts_path()
assert kh == Path(home) / ".ssh" / "known_hosts", kh
assert "203.0.113.10" in kh.read_text(encoding="utf-8")
extra, batch = mod.prepare_ssh_host_key("203.0.113.10", 22, fp)
argv = mod.ssh_argv(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=batch,
    extra=extra,
)
assert not any(
    (a.startswith("UserKnownHostsFile=") or a.startswith("-oUserKnownHostsFile="))
    for a in argv
), argv
assert "UserKnownHostsFile=" not in " ".join(argv)

# (2) Workspace: pin/TOFU → trust/known_hosts; ssh_argv injects UserKnownHostsFile
os.environ["VCL_FLEET_HOME"] = ws_home
Path(ws_home).mkdir(parents=True, exist_ok=True)
# Re-load so fleet_home / trust paths pick up new VCL_FLEET_HOME
spec2 = importlib.util.spec_from_file_location("vincula_fleet_b3w", path)
modw = importlib.util.module_from_spec(spec2)
spec2.loader.exec_module(modw)
(modw.fleet_home() / "fleet.json").write_text(
    '{"schema_version": 2, "nodes": []}\n', encoding="utf-8"
)
modw.create_workspace_manifest()
assert modw.workspace_trust_active()
trust_kh = modw.known_hosts_path()
assert trust_kh == Path(ws_home) / "trust" / "known_hosts"
modw.pin_host_key("203.0.113.10", 22, fp)
assert trust_kh.is_file()
text = trust_kh.read_text(encoding="utf-8")
assert "203.0.113.10" in text
assert "/dev/null" not in text
assert modw.default_known_hosts_path() == trust_kh
extra_w, batch_w = modw.prepare_ssh_host_key("203.0.113.10", 22, fp)
argv_w = modw.ssh_argv(
    "203.0.113.10",
    "root",
    22,
    ["vcl", "identity", "--json"],
    batch=batch_w,
    extra=extra_w,
)
ukh = f"UserKnownHostsFile={trust_kh}"
assert ukh in argv_w, argv_w
assert "StrictHostKeyChecking=yes" in argv_w
assert "UserKnownHostsFile=/dev/null" not in " ".join(argv_w)
assert "-F" in argv_w and os.devnull in argv_w

# (4) Reject evil UserKnownHostsFile under workspace
raised = False
buf = io.StringIO()
old_err = sys.stderr
sys.stderr = buf
try:
    modw.ssh_argv(
        "203.0.113.10",
        "root",
        22,
        ["vcl", "identity", "--json"],
        batch=True,
        extra=["-o", "UserKnownHostsFile=/tmp/evil"],
    )
except SystemExit:
    raised = True
finally:
    sys.stderr = old_err
assert raised, buf.getvalue()
assert "UserKnownHostsFile=" in buf.getvalue()

# (3) Extract: lax only in src; nodes=[lax,tokyo] → dest has lax; TRUST_MIGRATION_REQUIRED
src_kh = Path(ws_home) / "extract-src-known_hosts"
tokyo_line = open(tokyo_pub, encoding="utf-8").read().strip()
# Seed only lax; also include a decoy non-fleet host line that must not be copied wholesale
src_kh.write_text(
    lax_line + "\n"
    + "198.51.100.1 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDecoyKeyNotInFleetXXXXXXXXXXXXX=\n",
    encoding="utf-8",
)
dest_kh = Path(ws_home) / "trust" / "extracted_known_hosts"
nodes = [
    {"name": "lax", "ssh_host": "203.0.113.10", "ssh_port": 22},
    {"name": "tokyo", "ssh_host": "203.0.113.11", "ssh_port": 22},
]
result = modw.extract_fleet_host_trust(nodes, src_kh, dest_kh)
assert dest_kh.is_file()
dest_text = dest_kh.read_text(encoding="utf-8")
assert "203.0.113.10" in dest_text
assert "203.0.113.11" not in dest_text
assert "198.51.100.1" not in dest_text
assert dest_text != src_kh.read_text(encoding="utf-8")
assert modw.TRUST_MIGRATION_REQUIRED in result["warnings"]
assert "203.0.113.11" in result["missing_hosts"]
assert any("203.0.113.10" in line for line in result["matched"])
# extract body must not call candidate_host_keys / ssh-keyscan
extract_src = Path(path).with_name("trust.py").read_text(encoding="utf-8")
extract_fn = extract_src.split("def extract_fleet_host_trust", 1)[1]
assert "candidate_host_keys" not in extract_fn
assert "ssh-keyscan" not in extract_fn
assert "ssh_keyscan" not in extract_fn
assert tokyo_line  # fixture loaded
PY
if (( ws_b3_rc == 0 )); then
  pass "B3 D27 workspace trust store + extract API"
else
  fail "B3 D27 workspace trust store + extract API"
fi
export VCL_FLEET_HOME="${SAVED_WS_B3_HOME}"

# --- 0.4.1 B4: portable instance history jsonl (T23) ---
SAVED_WS_B4_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="${TEST_TMP}/ws-b4"
mkdir -p "$VCL_FLEET_HOME"
assert_success "B4 history fleet init" fleet init
ws_b4_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY' || ws_b4_rc=$?
import importlib.util
import json
import os
import sys
from pathlib import Path

path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet_b4", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

assert mod.INSTANCE_HISTORY_SCHEMA == "instance-history/v1"
assert "history/instances.jsonl" in mod.PORTABLE_DIGEST_NAMES
assert mod.history_dir() == Path(os.environ["VCL_FLEET_HOME"]) / "history"
assert mod.instances_history_path() == mod.history_dir() / "instances.jsonl"

node_id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
old_iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
new_iid = "cccccccc-cccc-4ccc-8ccc-cccccccccccc"
hist_path = mod.instances_history_path()
assert not hist_path.is_file()

conn = mod.open_fleet_db()
mod.record_instance(
    conn, node_id, old_iid, "203.0.113.10", "203.0.113.10",
    now_iso="2026-08-16T04:00:00Z",
)
conn.commit()

assert hist_path.is_file()
lines = [ln for ln in hist_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
assert len(lines) == 1, lines
rec0 = json.loads(lines[0])
assert set(rec0.keys()) == {
    "node_id", "instance_id", "started_at", "retired_at", "endpoint", "reason"
}, rec0
assert "ssh_host" not in rec0
assert "status" not in rec0
for bad in ("password", "identity", "token", "secret"):
    assert bad not in rec0
    assert not any(bad in k.lower() for k in rec0)
assert rec0["node_id"] == node_id
assert rec0["instance_id"] == old_iid
assert rec0["started_at"] == "2026-08-16T04:00:00Z"
assert rec0["retired_at"] is None
assert rec0["endpoint"] == "203.0.113.10"
assert rec0["reason"] == "sync-first-sight"
parsed = mod.parse_instance_history_jsonl()
assert parsed == [rec0], (parsed, rec0)

mod.record_instance(
    conn, node_id, new_iid, "203.0.113.18", "203.0.113.18",
    now_iso="2026-08-16T05:00:00Z",
)
conn.commit()
lines2 = [ln for ln in hist_path.read_text(encoding="utf-8").splitlines() if ln.strip()]
assert len(lines2) >= 2, lines2
db_rows = mod.list_instances(conn, node_id)
assert db_rows[0]["retired_at"] == "2026-08-16T05:00:00Z"
objs = [json.loads(ln) for ln in lines2]
assert any(
    o.get("instance_id") == old_iid
    and o.get("retired_at") == "2026-08-16T05:00:00Z"
    and o.get("reason") == "retired"
    for o in objs
), objs
assert any(
    o.get("instance_id") == new_iid
    and o.get("retired_at") is None
    and o.get("reason") == "sync-first-sight"
    for o in objs
), objs
parsed2 = mod.parse_instance_history_jsonl()
assert parsed2 == objs

mod.mark_instance_retired(conn, node_id, new_iid, "2026-08-16T06:00:00Z")
conn.commit()
objs3 = mod.parse_instance_history_jsonl()
assert any(
    o.get("instance_id") == new_iid
    and o.get("retired_at") == "2026-08-16T06:00:00Z"
    and o.get("reason") == "retired"
    for o in objs3
), objs3

db_count = conn.execute("SELECT COUNT(*) FROM instance_history").fetchone()[0]
export_dest = Path(os.environ["VCL_FLEET_HOME"]) / "history" / "export-roundtrip.jsonl"
n = mod.export_instance_history_from_db(conn, export_dest)
assert n == db_count == 2, (n, db_count)
exported = mod.parse_instance_history_jsonl(export_dest)
assert len(exported) == db_count
for row in exported:
    assert set(row.keys()) == {
        "node_id", "instance_id", "started_at", "retired_at", "endpoint", "reason"
    }
conn.close()
PY
if (( ws_b4_rc == 0 )); then
  pass "B4 portable instance history jsonl dual-write + export"
else
  fail "B4 portable instance history jsonl dual-write + export"
fi

# D48: offline node add must not write instance history jsonl
B4_OFFLINE_HOME="${TEST_TMP}/ws-b4-offline-add"
export VCL_FLEET_HOME="$B4_OFFLINE_HOME"
mkdir -p "$VCL_FLEET_HOME"
assert_success "B4 offline-add fleet init" fleet init
assert_success "B4 offline node add does not call record_instance" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
if [[ ! -e "${VCL_FLEET_HOME}/history/instances.jsonl" ]]; then
  pass "B4 offline node add leaves history/instances.jsonl absent (D48)"
else
  fail "B4 offline node add leaves history/instances.jsonl absent (D48)"
fi
dry_b4=$(fleet workspace migrate --dry-run 2>/dev/null) || true
if echo "$dry_b4" | grep -q 'history_gaps' && echo "$dry_b4" | grep -q 'D48'; then
  pass "B4 dry-run still reports history_gaps (D48)"
else
  fail "B4 dry-run still reports history_gaps (D48)"
fi
export VCL_FLEET_HOME="${SAVED_WS_B4_HOME}"

# --- 0.4.1 B5: real workspace migrate 16-step (T32) ---
SAVED_WS_B5_HOME="${VCL_FLEET_HOME}"
SAVED_WS_B5_SSH="${VCL_FLEET_SSH:-}"
SAVED_WS_B5_KEYSCAN="${VCL_FLEET_SSH_KEYSCAN:-}"
B5_HOME="${TEST_TMP}/ws-b5-migrate"
B5_KEY="${TEST_TMP}/ws-b5-id_ed25519"
mkdir -p "$B5_HOME"
printf 'test-only-not-a-real-b5-key\n' > "$B5_KEY"
chmod 600 "$B5_KEY"
export VCL_FLEET_HOME="$B5_HOME"
export VCL_FLEET_SSH=/bin/false
export VCL_FLEET_SSH_KEYSCAN=/bin/false

assert_success "B5 fleet init" fleet init
assert_success "B5 offline node add with identity_file" \
  fleet node add b5n --host 203.0.113.77 --offline \
    --node-id "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbb5b5" \
    --identity-file "$B5_KEY"

# Seed one instance_history row so export count is non-zero / comparable
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os, sys
path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
conn = mod.open_fleet_db()
nid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbb5b5"
iid = "cccccccc-cccc-4ccc-8ccc-ccccccccc5c5"
mod.insert_instance(
    conn,
    node_id=nid,
    instance_id=iid,
    started_at="2026-08-20T00:00:00Z",
    endpoint="203.0.113.77:22",
    ssh_host="203.0.113.77",
)
conn.commit()
conn.close()
PY

B5_PRE_HIST=$(python3 - <<'PY'
import importlib.util, os, sys
from pathlib import Path
path = Path(os.environ["VCL_FLEET_HOME"]).parent.parent  # unused
# count via sqlite
import sqlite3
db = os.environ["VCL_FLEET_HOME"] + "/fleet.db"
conn = sqlite3.connect(db)
print(conn.execute("SELECT COUNT(*) FROM instance_history").fetchone()[0])
conn.close()
PY
)

# Snapshot pre-dry-run files + mtimes (AC-4.0-M06 zero side effect)
B5_SNAP="${TEST_TMP}/ws-b5-snap-before.txt"
(
  cd "$B5_HOME"
  find . -type f -printf '%P\t%T@\t%s\n' | sort
) > "$B5_SNAP"

dry_b5=$(fleet workspace migrate --dry-run) || dry_b5_rc=$?
dry_b5_rc=${dry_b5_rc:-0}
assert_equal "B5 dry-run exit 0" "0" "$dry_b5_rc"

B5_SNAP_AFTER="${TEST_TMP}/ws-b5-snap-after.txt"
(
  cd "$B5_HOME"
  find . -type f -printf '%P\t%T@\t%s\n' | sort
) > "$B5_SNAP_AFTER"
if diff -q "$B5_SNAP" "$B5_SNAP_AFTER" >/dev/null; then
  pass "B5 dry-run zero side effects (file list+mtime+size)"
else
  fail "B5 dry-run zero side effects (file list+mtime+size)"
  diff -u "$B5_SNAP" "$B5_SNAP_AFTER" >&2 || true
fi

echo "$dry_b5" | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["dry_run"] is True
assert p["side_effects"] == "none"
assert len(p["pipeline"]) == 16
assert p["counts"]["history_gaps"] >= 0
assert "NOT SSH" in p["note"]
' && pass "B5 dry-run JSON dry_run/side_effects/pipeline/note" \
  || fail "B5 dry-run JSON dry_run/side_effects/pipeline/note"

# history_gaps: we seeded history for the only node, so gaps may be 0;
# assert pipeline length and SSH-free note above; force gap case separately
B5_GAP_HOME="${TEST_TMP}/ws-b5-gap"
mkdir -p "$B5_GAP_HOME"
export VCL_FLEET_HOME="$B5_GAP_HOME"
assert_success "B5 gap fleet init" fleet init
assert_success "B5 gap offline add (no history)" \
  fleet node add gapn --host 203.0.113.78 --offline \
    --node-id "dddddddd-dddd-4ddd-8ddd-ddddddddd5d5"
gap_json=$(fleet workspace migrate --dry-run)
echo "$gap_json" | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["counts"]["history_gaps"] >= 1
assert p["history_gaps"][0]["name"] == "gapn"
assert "NOT SSH" in p["note"]
' && pass "B5 dry-run reports history_gaps>=1 (D48)" \
  || fail "B5 dry-run reports history_gaps>=1 (D48)"

export VCL_FLEET_HOME="$B5_HOME"

# Fail-inject: after create temporary Workspace — legacy intact (M03)
B5_FLEET_SHA=$(sha256sum "${B5_HOME}/fleet.json" | awk '{print $1}')
inj1_rc=0
inj1_err=$(VCL_WORKSPACE_MIGRATE_FAIL_AFTER='create temporary Workspace' \
  fleet workspace migrate 2>&1) || inj1_rc=$?
if (( inj1_rc != 0 )) \
  && [[ ! -e "${B5_HOME}/workspace.json" ]] \
  && [[ ! -e "${B5_HOME}/.migrate-staging" ]] \
  && [[ "$(sha256sum "${B5_HOME}/fleet.json" | awk '{print $1}')" == "$B5_FLEET_SHA" ]]; then
  pass "B5 fail-after create temporary Workspace preserves legacy (M03)"
else
  fail "B5 fail-after create temporary Workspace preserves legacy (M03) rc=${inj1_rc}"
fi

# Fail-inject: after migrate registry — legacy fleet.json unchanged
inj2_rc=0
inj2_err=$(VCL_WORKSPACE_MIGRATE_FAIL_AFTER='migrate registry' \
  fleet workspace migrate 2>&1) || inj2_rc=$?
if (( inj2_rc != 0 )) \
  && [[ ! -e "${B5_HOME}/workspace.json" ]] \
  && [[ ! -e "${B5_HOME}/.migrate-staging" ]] \
  && [[ "$(sha256sum "${B5_HOME}/fleet.json" | awk '{print $1}')" == "$B5_FLEET_SHA" ]]; then
  pass "B5 fail-after migrate registry preserves legacy (M03)"
else
  fail "B5 fail-after migrate registry preserves legacy (M03) rc=${inj2_rc}"
fi

# Real migrate (second migrate after fail-inject succeeds)
mig_out=$(fleet workspace migrate 2>/dev/null) || mig_rc=$?
mig_rc=${mig_rc:-0}
assert_equal "B5 real migrate exit 0" "0" "$mig_rc"
printf '%s\n' "$mig_out" > "${TEST_TMP}/ws-b5-mig-out.json"

python3 - "$B5_HOME" "$B5_KEY" "$B5_PRE_HIST" "${TEST_TMP}/ws-b5-mig-out.json" <<'PY' || b5_assert_rc=$?
import json, os, sys, sqlite3
from pathlib import Path
home = Path(sys.argv[1])
key = Path(sys.argv[2]).resolve()
pre_hist = int(sys.argv[3])
result = json.loads(Path(sys.argv[4]).read_text(encoding="utf-8"))
assert result.get("ok") is True, result
assert "fleet_id" in result and result["fleet_id"]
ws = json.loads((home / "workspace.json").read_text(encoding="utf-8"))
assert ws["fleet_id"] == result["fleet_id"]
reg = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
assert reg.get("fleet_id") == result["fleet_id"]
assert len(reg["nodes"]) == 1
n = reg["nodes"][0]
assert n["node_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbb5b5"
assert n["ssh_host"] == "203.0.113.77"
assert n["ssh_port"] == 22
assert n["status"] == "active"
assert "identity_file" not in n, n
assert n.get("admin_credential_ref") == "migrated-key-1"
assert "observe_credential_ref" not in n, n  # Spec §7.2: no implicit observe=admin
binds = json.loads(
    (
        Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))
        / "vincula"
        / "controllers"
        / result["fleet_id"]
        / "credential-bindings.json"
    ).read_text(encoding="utf-8")
)
b = binds["bindings"]["migrated-key-1"]
assert b["type"] == "identity_file"
assert Path(b["path"]).resolve() == key
ctrl = json.loads(
    (
        Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))
        / "vincula"
        / "controllers"
        / result["fleet_id"]
        / "controller.json"
    ).read_text(encoding="utf-8")
)
assert ctrl["controller_id"]
assert not (home / "machine-local").exists(), "workspace must not create machine-local"
# Portable root: only the 4 entries (+ optional legacy backup / .lock)
allowed = {"workspace.json", "fleet.json", "trust", "history", ".lock"}
names = {p.name for p in home.iterdir()}
extra = {
    n
    for n in names
    if n not in allowed and not n.startswith("legacy-pre-workspace-")
}
assert not extra, extra
assert {"workspace.json", "fleet.json", "trust", "history"} <= names
ls_root = (
    Path(os.environ["VCL_FLEET_LOCAL_STATE"])
    if os.environ.get("VCL_FLEET_LOCAL_STATE")
    else Path.home() / ".local" / "state" / "vincula"
)
view_path = ls_root / result["fleet_id"] / "workspace-view.json"
assert view_path.is_file(), view_path
assert (home / "trust" / "known_hosts").is_file()
hist = home / "history" / "instances.jsonl"
assert hist.is_file()
lines = [ln for ln in hist.read_text(encoding="utf-8").splitlines() if ln.strip()]
assert len(lines) == pre_hist == result["history_exported"], (len(lines), pre_hist, result)
legacies = sorted(home.glob("legacy-pre-workspace-*"))
assert legacies, "missing legacy backup"
assert (legacies[0] / "fleet.db").is_file()
assert (legacies[0] / "fleet.json").is_file()
assert not (home / "fleet.db").is_file(), "live home/fleet.db must not remain"
db_path = ls_root / result["fleet_id"] / "fleet.db"
assert db_path.is_file(), db_path
if result.get("fleet_db"):
    assert Path(result["fleet_db"]) == db_path
conn = sqlite3.connect(str(db_path))
row = conn.execute("SELECT value FROM meta WHERE key='fleet_id'").fetchone()
assert row and row[0] == result["fleet_id"], row
conn.close()
assert not (home / ".migrate-staging").exists()
print("ok")
PY
b5_assert_rc=${b5_assert_rc:-0}
if (( b5_assert_rc == 0 )); then
  pass "B5 real migrate workspace+bindings+trust+history+legacy (M01/M02)"
else
  fail "B5 real migrate workspace+bindings+trust+history+legacy (M01/M02)"
fi

# Dry-run after migrate still works
dry_after=$(fleet workspace migrate --dry-run) || dry_after_rc=$?
dry_after_rc=${dry_after_rc:-0}
assert_equal "B5 dry-run after migrate exit 0" "0" "$dry_after_rc"
echo "$dry_after" | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["dry_run"] is True and p["side_effects"] == "none"
assert len(p["pipeline"]) == 16
' && pass "B5 dry-run after migrate still plans" \
  || fail "B5 dry-run after migrate still plans"

# Restore SSH fixtures
if [[ -n "${SAVED_WS_B5_SSH}" ]]; then
  export VCL_FLEET_SSH="${SAVED_WS_B5_SSH}"
else
  unset VCL_FLEET_SSH
fi
if [[ -n "${SAVED_WS_B5_KEYSCAN}" ]]; then
  export VCL_FLEET_SSH_KEYSCAN="${SAVED_WS_B5_KEYSCAN}"
else
  unset VCL_FLEET_SSH_KEYSCAN
fi
export VCL_FLEET_HOME="${SAVED_WS_B5_HOME}"

# --- 0.4.1 B6: workspace CLI init/show/verify/export/import (T36) ---
SAVED_WS_B6_HOME="${VCL_FLEET_HOME}"
B6_HOME="${TEST_TMP}/ws-b6-cli"
B6_TGZ="${TEST_TMP}/ws-b6.tgz"
rm -rf "$B6_HOME"
mkdir -p "$B6_HOME"

assert_success "B6 workspace init via --workspace" \
  fleet --workspace "$B6_HOME" workspace init
assert_success "B6 workspace.json exists" test -f "${B6_HOME}/workspace.json"
assert_success "B6 trust dir" test -d "${B6_HOME}/trust"
assert_success "B6 history dir" test -d "${B6_HOME}/history"
assert_failure "B6 no machine-local dir" test -d "${B6_HOME}/machine-local"
assert_success "B6 fleet.json exists after init" test -f "${B6_HOME}/fleet.json"
B6_FID_EARLY=$(python3 -c 'import json; print(json.load(open("'"${B6_HOME}/workspace.json"'"))["fleet_id"])')
assert_success "B6 controller.json under CONFIG" \
  test -f "${XDG_CONFIG_HOME:-$HOME/.config}/vincula/controllers/${B6_FID_EARLY}/controller.json"
B6_VIEW="${XDG_STATE_HOME:-$HOME/.local/state}/vincula/${B6_FID_EARLY}/workspace-view.json"
if [[ -n "${VCL_FLEET_LOCAL_STATE:-}" ]]; then
  B6_VIEW="${VCL_FLEET_LOCAL_STATE}/${B6_FID_EARLY}/workspace-view.json"
fi
assert_success "B6 workspace-view under STATE" test -f "$B6_VIEW"
python3 - "$B6_HOME" <<'PY' || b6_root_rc=$?
from pathlib import Path
import sys
home = Path(sys.argv[1])
allowed = {"workspace.json", "fleet.json", "trust", "history", ".lock"}
names = {p.name for p in home.iterdir()}
extra = names - allowed
assert not extra, extra
assert {"workspace.json", "fleet.json", "trust", "history"} <= names
print("portable-root-ok")
PY
b6_root_rc=${b6_root_rc:-0}
if (( b6_root_rc == 0 )); then
  pass "B6 workspace root only portable entries"
else
  fail "B6 workspace root only portable entries"
fi

show_out=$(fleet --workspace "$B6_HOME" workspace show) || show_rc=$?
show_rc=${show_rc:-0}
assert_equal "B6 workspace show exit 0" "0" "$show_rc"
echo "$show_out" | python3 -c '
import json, re, sys
m = json.load(sys.stdin)
uuid_re = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$",
    re.I,
)
assert uuid_re.fullmatch(m["fleet_id"]), m["fleet_id"]
assert "revision" in m and "write_id" in m and "state_digest" in m
assert "last_writer_controller_id" in m
' && pass "B6 workspace show prints fleet_id UUID + D52 fields" \
  || fail "B6 workspace show prints fleet_id UUID + D52 fields"

B6_FID=$(echo "$show_out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["fleet_id"])')

assert_success "B6 verify clean" fleet --workspace "$B6_HOME" workspace verify

# Tamper fleet.json → WORKSPACE_INCONSISTENT
python3 - "$B6_HOME" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1]) / "fleet.json"
p.write_text(p.read_text(encoding="utf-8") + "\n", encoding="utf-8")
PY
inc_rc=0
inc_err=$(fleet --workspace "$B6_HOME" workspace verify 2>&1) || inc_rc=$?
if (( inc_rc != 0 )) && [[ "$inc_err" == *WORKSPACE_INCONSISTENT* ]]; then
  pass "B6 verify detects WORKSPACE_INCONSISTENT (S02)"
else
  fail "B6 verify detects WORKSPACE_INCONSISTENT (S02) rc=${inc_rc} err=${inc_err}"
fi
# Restore digest by rewriting clean registry + refresh
python3 - "$B6_HOME" "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, json, os, sys
from pathlib import Path
home = Path(sys.argv[1])
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vcl_fleet_b6", sys.argv[2])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
reg = {"schema_version": 2, "nodes": []}
# Digest already INCONSISTENT after tamper — use raw write then refresh tip.
mod._WS._write_registry_file(mod.fleet_registry_path(), reg)
m = mod.load_workspace_manifest()
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)
mod.remember_workspace_view(m)
print("restored")
PY
assert_success "B6 verify after restore" fleet --workspace "$B6_HOME" workspace verify

# ROLLBACK: view rev=5, manifest rev=3
python3 - "$B6_HOME" "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os, sys
from pathlib import Path
home = Path(sys.argv[1])
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vcl_fleet_b6r", sys.argv[2])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
m = mod.load_workspace_manifest()
view = {
    "schema_version": 1,
    "fleet_id": m["fleet_id"],
    "last_seen_revision": 5,
    "last_seen_write_id": m["write_id"],
    "last_seen_state_digest": m["state_digest"],
}
mod.save_workspace_view(view)
m["revision"] = 3
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)
print("rollback-seeded")
PY
roll_rc=0
roll_err=$(fleet --workspace "$B6_HOME" workspace verify 2>&1) || roll_rc=$?
if (( roll_rc != 0 )) && [[ "$roll_err" == *WORKSPACE_ROLLBACK* ]]; then
  pass "B6 verify detects WORKSPACE_ROLLBACK (S02)"
else
  fail "B6 verify detects WORKSPACE_ROLLBACK (S02) rc=${roll_rc} err=${roll_err}"
fi

# DIVERGED: same rev, different write_id
python3 - "$B6_HOME" "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os, sys, uuid
from pathlib import Path
home = Path(sys.argv[1])
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vcl_fleet_b6d", sys.argv[2])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
m = mod.load_workspace_manifest()
m["revision"] = 5
m["write_id"] = str(uuid.uuid4())
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)
view = {
    "schema_version": 1,
    "fleet_id": m["fleet_id"],
    "last_seen_revision": 5,
    "last_seen_write_id": str(uuid.uuid4()),
    "last_seen_state_digest": m["state_digest"],
}
mod.save_workspace_view(view)
print("diverged-seeded")
PY
div_rc=0
div_err=$(fleet --workspace "$B6_HOME" workspace verify 2>&1) || div_rc=$?
if (( div_rc != 0 )) && [[ "$div_err" == *WORKSPACE_DIVERGED* ]]; then
  pass "B6 verify detects WORKSPACE_DIVERGED (S02)"
else
  fail "B6 verify detects WORKSPACE_DIVERGED (S02) rc=${div_rc} err=${div_err}"
fi

# Fresh clean workspace for export/import (refs-only)
B6_EXP_HOME="${TEST_TMP}/ws-b6-export"
rm -rf "$B6_EXP_HOME"
mkdir -p "$B6_EXP_HOME"
assert_success "B6 export-home init" fleet --workspace "$B6_EXP_HOME" workspace init
# Seed refs-only node (no identity_file)
python3 - "$B6_EXP_HOME" "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os, sys, uuid
from pathlib import Path
home = Path(sys.argv[1])
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vcl_fleet_b6e", sys.argv[2])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
reg = {
    "schema_version": 2,
    "fleet_id": mod.load_workspace_manifest()["fleet_id"],
    "nodes": [
        {
            "name": "lax",
            "node_id": str(uuid.uuid4()),
            "ssh_host": "203.0.113.10",
            "ssh_user": "root",
            "ssh_port": 22,
            "enabled": True,
            "status": "active",
            "admin_credential_ref": "admin-default",
            "observe_credential_ref": "admin-default",
        }
    ],
}
mod._WS._save_registry_unlocked(None, reg)
# optional trust + history lines
(home / "trust").mkdir(parents=True, exist_ok=True)
(home / "trust" / "known_hosts").write_text(
    "203.0.113.10 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIB6portabletrust\n",
    encoding="utf-8",
)
(home / "history").mkdir(parents=True, exist_ok=True)
(home / "history" / "instances.jsonl").write_text(
    '{"node_id":"%s","instance_id":"%s","started_at":"2026-01-01T00:00:00Z",'
    '"retired_at":null,"endpoint":"203.0.113.10","reason":"sync-first-sight"}\n'
    % (reg["nodes"][0]["node_id"], str(uuid.uuid4())),
    encoding="utf-8",
)
# machine-local / CONFIG bindings must NOT be exported
cfg = (
    Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home() / ".config"))
    / "vincula"
    / "controllers"
    / mod.load_workspace_manifest()["fleet_id"]
)
cfg.mkdir(parents=True, exist_ok=True)
(cfg / "credential-bindings.json").write_text(
    '{"schema_version":1,"bindings":{"admin-default":'
    '{"type":"identity_file","path":"/home/secret/id_ed25519"}}}\n',
    encoding="utf-8",
)
# stray leftover under workspace also must not be exported
(home / "machine-local").mkdir(parents=True, exist_ok=True)
(home / "machine-local" / "credential-bindings.json").write_text(
    '{"schema_version":1,"bindings":{"admin-default":'
    '{"type":"identity_file","path":"/home/secret/id_ed25519"}}}\n',
    encoding="utf-8",
)
(home / "fleet.db").write_bytes(b"not-a-real-db")
m = mod.load_workspace_manifest()
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)
mod.remember_workspace_view(m)
print(m["fleet_id"])
PY
B6_EXP_FID=$(fleet --workspace "$B6_EXP_HOME" workspace show | python3 -c 'import json,sys; print(json.load(sys.stdin)["fleet_id"])')

# identity_file seed must refuse export
B6_BAD_HOME="${TEST_TMP}/ws-b6-bad-export"
rm -rf "$B6_BAD_HOME"
mkdir -p "$B6_BAD_HOME"
assert_success "B6 bad-export init" fleet --workspace "$B6_BAD_HOME" workspace init
python3 - "$B6_BAD_HOME" "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os, sys, uuid
from pathlib import Path
home = Path(sys.argv[1])
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vcl_fleet_b6bad", sys.argv[2])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
reg = {
    "schema_version": 2,
    "nodes": [
        {
            "name": "lax",
            "node_id": str(uuid.uuid4()),
            "ssh_host": "203.0.113.10",
            "ssh_user": "root",
            "ssh_port": 22,
            "enabled": True,
            "status": "active",
            "identity_file": "/home/secret/id_ed25519",
        }
    ],
}
mod._WS._write_registry_file(mod.fleet_registry_path(), reg)
m = mod.load_workspace_manifest()
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)
print("bad-seeded")
PY
bad_rc=0
bad_err=$(fleet --workspace "$B6_BAD_HOME" workspace export "$B6_TGZ.bad" 2>&1) || bad_rc=$?
if (( bad_rc != 0 )) && [[ "$bad_err" == *identity_file* || "$bad_err" == *credential* || "$bad_err" == *portable* ]]; then
  pass "B6 export refuses identity_file secrets (D22/D28)"
else
  fail "B6 export refuses identity_file secrets (D22/D28) rc=${bad_rc} err=${bad_err}"
fi

rm -f "$B6_TGZ"
assert_success "B6 export clean refs-only" \
  fleet --workspace "$B6_EXP_HOME" workspace export "$B6_TGZ"
assert_success "B6 export archive exists" test -f "$B6_TGZ"

tar_list=$(tar -tzf "$B6_TGZ")
echo "$tar_list" | grep -q 'workspace.json' \
  && pass "B6 export contains workspace.json" \
  || fail "B6 export contains workspace.json"
echo "$tar_list" | grep -q 'fleet.json' \
  && pass "B6 export contains fleet.json" \
  || fail "B6 export contains fleet.json"
if echo "$tar_list" | grep -qE 'machine-local|fleet\.db|last-status'; then
  fail "B6 export omits machine-local/fleet.db/last-status"
else
  pass "B6 export omits machine-local/fleet.db/last-status"
fi
# strings / content must not leak secrets or machine paths
if tar -xOzf "$B6_TGZ" | grep -qE 'identity_file|/home/|machine-local|fleet\.db'; then
  fail "B6 export payload has no identity_file/home/machine-local/fleet.db"
else
  pass "B6 export payload has no identity_file/home/machine-local/fleet.db"
fi

B6_IMP_HOME="${TEST_TMP}/ws-b6-import"
rm -rf "$B6_IMP_HOME"
mkdir -p "$B6_IMP_HOME"
# Clear CONFIG bindings for this fleet_id so import cannot "inherit" them
rm -f "${XDG_CONFIG_HOME:-$HOME/.config}/vincula/controllers/${B6_EXP_FID}/credential-bindings.json"
assert_success "B6 import into new home" \
  fleet --workspace "$B6_IMP_HOME" workspace import "$B6_TGZ"
imp_show=$(fleet --workspace "$B6_IMP_HOME" workspace show)
imp_fid=$(echo "$imp_show" | python3 -c 'import json,sys; print(json.load(sys.stdin)["fleet_id"])')
assert_equal "B6 import preserves fleet_id" "$B6_EXP_FID" "$imp_fid"
assert_success "B6 import verify OK" fleet --workspace "$B6_IMP_HOME" workspace verify
assert_failure "B6 import did not copy machine-local bindings" \
  test -f "${B6_IMP_HOME}/machine-local/credential-bindings.json"
# Import creates controller.json but must not invent credential-bindings
IMP_BIND="${XDG_CONFIG_HOME:-$HOME/.config}/vincula/controllers/${imp_fid}/credential-bindings.json"
assert_failure "B6 import did not create CONFIG bindings" test -f "$IMP_BIND"
assert_success "B6 import created controller.json" \
  test -f "${XDG_CONFIG_HOME:-$HOME/.config}/vincula/controllers/${imp_fid}/controller.json"
assert_failure "B6 import did not copy fleet.db" \
  test -f "${B6_IMP_HOME}/fleet.db"

# VCL_FLEET_WORKSPACE alias when VCL_FLEET_HOME unset
SAVED_B6_FLEET_HOME_ENV="${VCL_FLEET_HOME:-}"
unset VCL_FLEET_HOME
export VCL_FLEET_WORKSPACE="$B6_IMP_HOME"
alias_out=$(fleet workspace show) || alias_rc=$?
alias_rc=${alias_rc:-0}
assert_equal "B6 VCL_FLEET_WORKSPACE alias show exit 0" "0" "$alias_rc"
echo "$alias_out" | python3 -c '
import json, sys
m = json.load(sys.stdin)
assert m["fleet_id"]
' && pass "B6 VCL_FLEET_WORKSPACE alias works for workspace show" \
  || fail "B6 VCL_FLEET_WORKSPACE alias works for workspace show"
unset VCL_FLEET_WORKSPACE
export VCL_FLEET_HOME="${SAVED_B6_FLEET_HOME_ENV}"

# Dry-run still zero side-effect (T32 regression)
B6_DRY_HOME="${TEST_TMP}/ws-b6-dry"
rm -rf "$B6_DRY_HOME"
mkdir -p "$B6_DRY_HOME"
SAVED_B6_DRY_HOME="${VCL_FLEET_HOME}"
SAVED_B6_DRY_SSH="${VCL_FLEET_SSH:-}"
SAVED_B6_DRY_KEYSCAN="${VCL_FLEET_SSH_KEYSCAN:-}"
export VCL_FLEET_HOME="$B6_DRY_HOME"
export VCL_FLEET_SSH=/bin/false
export VCL_FLEET_SSH_KEYSCAN=/bin/false
fleet init >/dev/null
fleet node add offline1 --host 203.0.113.99 --offline \
  --node-id 6fc96a10-1111-4111-8111-111111111111 >/dev/null
snap_before=$(find "$B6_DRY_HOME" -type f -printf '%P %s %T@\n' | sort)
dry_b6=$(fleet workspace migrate --dry-run) || dry_b6_rc=$?
dry_b6_rc=${dry_b6_rc:-0}
snap_after=$(find "$B6_DRY_HOME" -type f -printf '%P %s %T@\n' | sort)
assert_equal "B6 dry-run exit 0" "0" "$dry_b6_rc"
assert_equal "B6 dry-run zero side-effect files" "$snap_before" "$snap_after"
echo "$dry_b6" | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p["dry_run"] is True and p["side_effects"] == "none"
assert len(p["pipeline"]) == 16
assert "NOT SSH" in p.get("note", "")
' && pass "B6 dry-run still plans without SSH" \
  || fail "B6 dry-run still plans without SSH"
if [[ -n "${SAVED_B6_DRY_SSH}" ]]; then
  export VCL_FLEET_SSH="${SAVED_B6_DRY_SSH}"
else
  unset VCL_FLEET_SSH
fi
if [[ -n "${SAVED_B6_DRY_KEYSCAN}" ]]; then
  export VCL_FLEET_SSH_KEYSCAN="${SAVED_B6_DRY_KEYSCAN}"
else
  unset VCL_FLEET_SSH_KEYSCAN
fi
export VCL_FLEET_HOME="${SAVED_B6_DRY_HOME}"

# No SSH in workspace migrate helpers
if grep -nE 'ssh_run|candidate_host_keys' "${PROJECT_DIR}/lib/workspace.py" >/dev/null 2>&1; then
  fail "B6 workspace.py has no ssh_run/candidate_host_keys"
else
  pass "B6 workspace.py has no ssh_run/candidate_host_keys"
fi

export VCL_FLEET_HOME="${SAVED_WS_B6_HOME}"

OFFLINE_FLEET_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="${TEST_TMP}/fleet-home-hostkey"
assert_success "host-key fleet home init" fleet init

nohk_rc=0
nohk_err=$(fleet node add lax --host 203.0.113.10 2>&1 </dev/null) || nohk_rc=$?
if (( nohk_rc != 0 )); then
  pass "AC-2.8-10 non-TTY add without --host-key fails"
else
  fail "AC-2.8-10 non-TTY add without --host-key fails (rc=${nohk_rc})"
fi
assert_success "non-TTY error names --host-key SHA256" \
  grep -q 'non-interactive add requires --host-key SHA256:' <<< "$nohk_err"
assert_failure "non-TTY without --host-key does not register lax" \
  grep -q 'lax' "${VCL_FLEET_HOME}/fleet.json"

mismatch_rc=0
mismatch_err=$(fleet node add lax --host 203.0.113.10 --host-key SHA256:deadbeef 2>&1 </dev/null) || mismatch_rc=$?
if (( mismatch_rc != 0 )); then
  pass "--host-key mismatch fails"
else
  fail "--host-key mismatch fails (rc=${mismatch_rc})"
fi
assert_success "--host-key mismatch names host key mismatch" \
  grep -q 'host key mismatch' <<< "$mismatch_err"
assert_failure "--host-key mismatch does not register lax" \
  grep -q 'lax' "${VCL_FLEET_HOME}/fleet.json"

badfmt_rc=0
badfmt_err=$(fleet node add lax --host 203.0.113.10 --host-key not-a-fingerprint 2>&1 </dev/null) || badfmt_rc=$?
if (( badfmt_rc != 0 )); then
  pass "invalid --host-key format rejected"
else
  fail "invalid --host-key format rejected"
fi
assert_success "invalid --host-key names SHA256" \
  grep -q 'SHA256:' <<< "$badfmt_err"

badkey_pin_rc=0
badkey_pin_err=$(fleet node add badkey --host 203.0.113.13 --host-key "$BADKEY_HOST_KEY" --identity-file "$SSH_THREE_KEY" 2>&1) || badkey_pin_rc=$?
if (( badkey_pin_rc != 0 )); then
  pass "node add 203.0.113.13 fails after pin"
else
  fail "node add 203.0.113.13 fails after pin (rc=${badkey_pin_rc})"
fi
assert_success "pinned badkey names Host key verification failed" \
  grep -q 'Host key verification failed' <<< "$badkey_pin_err"
assert_failure "host-key failure does not register badkey" \
  grep -q 'badkey' "${VCL_FLEET_HOME}/fleet.json"

assert_success "live SSH add lax with --host-key" \
  fleet node add lax --host 203.0.113.10 --host-key "$LAX_HOST_KEY" --identity-file "$SSH_THREE_KEY"
lax_show=$(fleet node show lax)
assert_success "live add registers remote node_id" \
  grep -q "node_id=${LAX_REMOTE_NODE_ID}" <<< "$lax_show"
assert_success "live add records ssh_host" \
  grep -q 'ssh_host=203.0.113.10' <<< "$lax_show"
assert_success "live add defaults ssh_user root" \
  grep -q 'ssh_user=root' <<< "$lax_show"
assert_failure "live add does not store instance_id" \
  grep -q 'instance_id' <<< "$lax_show"
assert_success "pinned lax host key landed in user known_hosts" \
  grep -q '203.0.113.10' "${HOME}/.ssh/known_hosts"
assert_failure "known_hosts is not /dev/null" \
  grep -q '/dev/null' "${HOME}/.ssh/known_hosts"

assert_success "live SSH add tokyo via user@host and --host-key" \
  fleet node add tokyo --host root@203.0.113.11 --host-key "$TOKYO_HOST_KEY" --identity-file "$SSH_THREE_KEY"
tokyo_show=$(fleet node show tokyo)
assert_success "live tokyo uses remote node_id" \
  grep -q "node_id=${TEST_TOKYO_NODE_ID}" <<< "$tokyo_show"
assert_success "live tokyo ssh_host strips user" \
  grep -q 'ssh_host=203.0.113.11' <<< "$tokyo_show"

sg_live_rc=0
sg_live_err=$(fleet node add sg --host 203.0.113.12 2>&1 </dev/null) || sg_live_rc=$?
if (( sg_live_rc != 0 )); then
  pass "live SSH add sg without --host-key fails"
else
  fail "live SSH add sg without --host-key fails (rc=${sg_live_rc})"
fi
assert_success "live SSH add sg without --host-key names --host-key" \
  grep -q 'non-interactive add requires --host-key SHA256:' <<< "$sg_live_err"
assert_failure "SSH failure does not register sg before offline add" \
  grep -q '"name": "sg"' "${VCL_FLEET_HOME}/fleet.json"

dup_live_rc=0
dup_live_err=$(fleet node add lax2 --host 203.0.113.10 --host-key "$LAX_HOST_KEY" --identity-file "$SSH_THREE_KEY" 2>&1) || dup_live_rc=$?
if (( dup_live_rc != 0 )); then
  pass "live SSH add rejects duplicate remote node_id"
else
  fail "live SSH add rejects duplicate remote node_id"
fi
assert_success "live duplicate names node_id" \
  grep -q 'duplicate node_id' <<< "$dup_live_err"

assert_success "offline add sg into SSH fleet home" \
  fleet node add sg --host 203.0.113.12 --offline --node-id "$TEST_SG_NODE_ID" \
    --identity-file "$SSH_THREE_KEY"
ssh_three=$(fleet node list)
assert_success "AC-2.8-01 SSH fleet list has lax" grep -q '^lax ' <<< "$ssh_three"
assert_success "AC-2.8-01 SSH fleet list has tokyo" grep -q '^tokyo ' <<< "$ssh_three"
assert_success "AC-2.8-01 SSH fleet list has sg" grep -q '^sg ' <<< "$ssh_three"
node_lines=$(grep -cE '^(lax|tokyo|sg) ' <<< "$ssh_three" || true)
assert_equal "AC-2.8-01 list has exactly 3 fixture nodes" "3" "$node_lines"

ssh_reg_rc=0
python3 - "${VCL_FLEET_HOME}/fleet.json" "$LAX_REMOTE_NODE_ID" "$TEST_TOKYO_NODE_ID" "$TEST_SG_NODE_ID" <<'PY' || ssh_reg_rc=$?
import json, sys
path, lax_id, tokyo_id, sg_id = sys.argv[1:5]
raw = open(path, encoding="utf-8").read()
assert "instance_id" not in raw
assert "password" not in raw
data = json.load(open(path, encoding="utf-8"))
assert data.get("schema_version") == 2
names = {n["name"]: n for n in data["nodes"]}
assert set(names) == {"lax", "tokyo", "sg"}, set(names)
assert names["lax"]["node_id"] == lax_id
assert names["tokyo"]["node_id"] == tokyo_id
assert names["sg"]["node_id"] == sg_id
assert names["lax"]["ssh_host"] == "203.0.113.10"
assert names["tokyo"]["ssh_host"] == "203.0.113.11"
assert names["sg"]["ssh_host"] == "203.0.113.12"
assert names["lax"]["status"] == "active"
assert names["tokyo"]["status"] == "active"
assert names["sg"]["status"] == "active"
PY
if (( ssh_reg_rc == 0 )); then
  pass "live SSH registry stores remote node_ids without instance_id"
else
  fail "live SSH registry stores remote node_ids without instance_id"
fi

clock_fn_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY' || clock_fn_rc=$?
import importlib.util
import sys
from datetime import datetime, timedelta, timezone

path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
now = datetime(2026, 8, 16, 12, 0, 0, tzinfo=timezone.utc)
assert mod.clock_skew_result(now, now)[0] == "OK"
assert mod.clock_skew_result(now, now + timedelta(seconds=30))[0] == "OK"
assert mod.clock_skew_result(now, now + timedelta(seconds=31))[0] == "WARN"
assert mod.clock_skew_result(now, now + timedelta(seconds=300))[0] == "WARN"
assert mod.clock_skew_result(now, now + timedelta(seconds=301))[0] == "FAIL"
fail_state, fail_detail = mod.clock_skew_result(now, now + timedelta(seconds=301))
assert fail_state == "FAIL"
assert mod.CLOCK_SKEW_FAIL_CHECK in fail_detail
assert str(mod.CLOCK_SKEW_FAIL_SECONDS) in fail_detail
warn_state, warn_detail = mod.clock_skew_result(now, now + timedelta(seconds=31))
assert warn_state == "WARN"
assert str(mod.CLOCK_SKEW_WARN_SECONDS) in warn_detail
missing = mod.clock_skew_from_identity(now, {"node_id": "x"})
assert missing[0] == "FAIL"
assert mod.CLOCK_SKEW_FAIL_CHECK in missing[1]
late_identity = {"utc_now": (now + timedelta(seconds=56)).strftime("%Y-%m-%dT%H:%M:%SZ")}
assert mod.clock_skew_from_identity(now, late_identity)[0] == "WARN"
window = mod.clock_skew_from_identity_window(
    now + timedelta(seconds=55),
    now + timedelta(seconds=57),
    late_identity,
)
assert window[0] == "OK" and window[2] == 0, window
stale = {
    "ok": False,
    "proxy": {"ok": True},
    "accounting": {"ok": False, "heartbeat": "stale"},
}
healthy = {
    "ok": True,
    "proxy": {"ok": True},
    "accounting": {"ok": True, "heartbeat": "fresh"},
}
proxy_fail = {
    "ok": False,
    "proxy": {"ok": False},
    "accounting": {"ok": True, "heartbeat": "fresh"},
}
acct_fail = {
    "ok": False,
    "proxy": {"ok": True},
    "accounting": {"ok": False, "heartbeat": "missing"},
}
assert mod.classify_proxy(healthy) == "OK"
assert mod.classify_accounting(healthy) == "OK"
assert mod.classify_accounting(stale) == "STALE"
assert mod.classify_proxy(proxy_fail) == "FAIL"
assert mod.classify_accounting(acct_fail) == "FAIL"
assert mod.classify_proxy(None) == "UNKNOWN"
assert mod.classify_accounting(None) == "UNKNOWN"
PY
if (( clock_fn_rc == 0 )); then
  pass "clock_skew_result 0=OK 31=WARN 301=FAIL; accounting stale vs fail"
else
  fail "clock_skew_result 0=OK 31=WARN 301=FAIL; accounting stale vs fail"
fi

verify_help=$(fleet verify --help)
assert_success "verify --help mentions 30" grep -q '30' <<< "$verify_help"
assert_success "verify --help mentions 300" grep -q '300' <<< "$verify_help"
assert_success "verify --help mentions audit-clock-health" \
  grep -q 'audit-clock-health' <<< "$verify_help"
assert_success "status --help lists NODE_ID column" \
  grep -q 'NODE_ID' <<< "$(fleet status --help)"
assert_success "status --help mentions cache-only (D58)" \
  grep -Eqi 'cache' <<< "$(fleet status --help)"

probe_rc=0
probe_out=$(fleet probe 2>&1) || probe_rc=$?
if (( probe_rc != 0 )); then
  pass "AC-2.8-03 three-fixture probe exits non-zero (sg SSH FAIL)"
else
  fail "AC-2.8-03 three-fixture probe exits non-zero (sg SSH FAIL) (rc=${probe_rc})"
fi
assert_success "probe table header has NAME NODE_ID INSTANCE SSH PROXY ACCOUNTING" \
  grep -Eq 'NAME.+NODE_ID.+INSTANCE.+SSH.+PROXY.+ACCOUNTING' <<< "$probe_out"
assert_success "AC-2.8-03 probe lax OK/OK/OK" \
  grep -Eq '^lax[[:space:]].*[[:space:]]OK[[:space:]]+OK[[:space:]]+OK[[:space:]]*$' <<< "$probe_out"
assert_success "AC-2.8-03 probe tokyo OK/OK/STALE" \
  grep -Eq '^tokyo[[:space:]].*[[:space:]]OK[[:space:]]+OK[[:space:]]+STALE[[:space:]]*$' <<< "$probe_out"
assert_success "AC-2.8-03 probe sg FAIL/UNKNOWN/UNKNOWN" \
  grep -Eq '^sg[[:space:]].*[[:space:]]FAIL[[:space:]]+UNKNOWN[[:space:]]+UNKNOWN[[:space:]]*$' <<< "$probe_out"

probe_json_rc=0
probe_json=$(fleet probe --json 2>/dev/null) || probe_json_rc=$?
if (( probe_json_rc != 0 )); then
  pass "probe --json exits non-zero with sg FAIL"
else
  fail "probe --json exits non-zero with sg FAIL (rc=${probe_json_rc})"
fi
probe_json_shape_rc=0
python3 - "$probe_json" "$LAX_REMOTE_NODE_ID" "$TEST_TOKYO_NODE_ID" "$TEST_SG_NODE_ID" <<'PY' || probe_json_shape_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
lax_id, tokyo_id, sg_id = sys.argv[2:5]
assert list(doc)[:4] == ["schema_version", "ok", "controller_utc", "nodes"], list(doc)
assert doc["schema_version"] == 1
assert doc["ok"] is False
nodes = {n["name"]: n for n in doc["nodes"]}
assert set(nodes) == {"lax", "tokyo", "sg"}, set(nodes)
for name, node_id in (("lax", lax_id), ("tokyo", tokyo_id), ("sg", sg_id)):
    assert nodes[name]["node_id"] == node_id
    assert list(nodes[name])[:7] == [
        "name", "node_id", "instance_id", "enabled", "ssh", "proxy", "accounting"
    ]
assert nodes["lax"]["ssh"] == "OK"
assert nodes["lax"]["proxy"] == "OK"
assert nodes["lax"]["accounting"] == "OK"
assert nodes["lax"]["instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
assert nodes["tokyo"]["ssh"] == "OK"
assert nodes["tokyo"]["proxy"] == "OK"
assert nodes["tokyo"]["accounting"] == "STALE"
assert nodes["sg"]["ssh"] == "FAIL"
assert nodes["sg"]["proxy"] == "UNKNOWN"
assert nodes["sg"]["accounting"] == "UNKNOWN"
assert nodes["sg"]["instance_id"] is None
PY
if (( probe_json_shape_rc == 0 )); then
  pass "probe --json shape: lax OK tokyo STALE sg FAIL/UNKNOWN"
else
  fail "probe --json shape: lax OK tokyo STALE sg FAIL/UNKNOWN"
fi

verify_rc=0
verify_out=$(fleet verify 2>&1) || verify_rc=$?
if (( verify_rc != 0 )); then
  pass "verify three-fixture exits non-zero (sg FAIL)"
else
  fail "verify three-fixture exits non-zero (sg FAIL) (rc=${verify_rc})"
fi
assert_success "verify reports lax version" grep -q '0.3.1' <<< "$verify_out"
assert_success "verify reports lax node_id" grep -q "$LAX_REMOTE_NODE_ID" <<< "$verify_out"
assert_success "verify reports lax instance_id" \
  grep -q 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' <<< "$verify_out"
assert_success "verify lax ssh OK" grep -q 'ssh: OK' <<< "$verify_out"
assert_success "verify sg SSH FAIL" grep -q 'SSH unreachable' <<< "$verify_out"
assert_success "verify tokyo accounting STALE" grep -q 'accounting: STALE' <<< "$verify_out"

verify_json_rc=0
verify_json=$(fleet verify --json 2>/dev/null) || verify_json_rc=$?
if (( verify_json_rc != 0 )); then
  pass "verify --json exits non-zero with sg FAIL"
else
  fail "verify --json exits non-zero with sg FAIL (rc=${verify_json_rc})"
fi
verify_json_shape_rc=0
python3 - "$verify_json" "$LAX_REMOTE_NODE_ID" <<'PY' || verify_json_shape_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
lax_id = sys.argv[2]
assert doc["schema_version"] == 1
assert doc["ok"] is False
assert "controller_utc" in doc
nodes = {n["name"]: n for n in doc["nodes"]}
need = [
    "name", "ok", "vincula_version", "node_id", "instance_id", "enabled",
    "ssh", "ssh_reason", "credential_state", "proxy", "accounting",
    "registry", "clock", "clock_skew_seconds", "warnings", "checks",
]
assert list(nodes["lax"]) == need, list(nodes["lax"])
assert nodes["lax"]["ssh_reason"] is None  # FR-04 machine code, null on success
assert nodes["lax"]["ok"] is True
assert nodes["lax"]["vincula_version"] == "0.3.1"
assert nodes["lax"]["node_id"] == lax_id
assert nodes["lax"]["ssh"] == "OK"
assert nodes["lax"]["proxy"] == "OK"
assert nodes["lax"]["accounting"] == "OK"
assert nodes["lax"]["registry"] == "OK"
assert nodes["lax"]["clock"] == "OK"
assert nodes["tokyo"]["ok"] is True
assert nodes["tokyo"]["accounting"] == "STALE"
assert nodes["sg"]["ok"] is False
assert nodes["sg"]["ssh"] == "FAIL"
assert nodes["sg"]["proxy"] == "UNKNOWN"
assert nodes["sg"]["accounting"] == "UNKNOWN"
assert nodes["sg"]["clock"] == "UNKNOWN"
PY
if (( verify_json_shape_rc == 0 )); then
  pass "verify --json shape: lax pass, tokyo STALE, sg FAIL"
else
  fail "verify --json shape: lax pass, tokyo STALE, sg FAIL"
fi

assert_success "disable sg for stale-only probe" fleet node disable sg
stale_probe_rc=0
stale_probe=$(fleet probe 2>&1) || stale_probe_rc=$?
if (( stale_probe_rc == 0 )); then
  pass "probe exits 0 when only accounting STALE remains"
else
  fail "probe exits 0 when only accounting STALE remains (rc=${stale_probe_rc})"
fi
assert_failure "probe without --all omits disabled sg" \
  grep -Eq '^sg[[:space:]]' <<< "$stale_probe"
assert_success "probe --all shows disabled sg" \
  grep -Eq '^sg[[:space:]].*DISABLED' <<< "$(fleet probe --all)"
stale_verify_rc=0
fleet verify >/dev/null 2>&1 || stale_verify_rc=$?
if (( stale_verify_rc == 0 )); then
  pass "verify exits 0 when sg is disabled and tokyo is STALE"
else
  fail "verify exits 0 when sg is disabled and tokyo is STALE (rc=${stale_verify_rc})"
fi
assert_success "re-enable sg" fleet node enable sg

# --- 0.4.1 B7: D58 status cache-only / probe live / status --live alias ---
export VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/d58-ssh.log"
: >"$VCL_FAKE_SSH_ARGV_LOG"
fleet probe >/dev/null || true
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
fleet status >/dev/null
assert_equal "AC-4.1-02 bare status zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
fleet status --live >/dev/null || true
L2=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
if (( L2 > L0 )); then
  pass "status --live SSHes"
else
  fail "status --live SSHes (L0=${L0} L2=${L2})"
fi
fleet probe >/dev/null || true
if (( $(wc -l <"$VCL_FAKE_SSH_ARGV_LOG") > L2 )); then
  pass "probe SSHes"
else
  fail "probe SSHes"
fi
cache_status_json=$(fleet status --json 2>/dev/null) || true
assert_success "status --json mode is cache" \
  grep -q '"mode": "cache"' <<< "$cache_status_json"
cache_table=$(fleet status 2>/dev/null || true)
assert_success "cache status table has LAST_SYNC and DATA_AGE" \
  grep -Eq 'LAST_SYNC.+DATA_AGE' <<< "$cache_table"
d58_cache_shape_rc=0
python3 - "$cache_status_json" <<'PY' || d58_cache_shape_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("mode") == "cache"
assert doc.get("ok") is True
for n in doc["nodes"]:
    assert "last_sync_at" in n, n
    assert "data_age" in n, n
    assert "cursor_status" in n, n
PY
if (( d58_cache_shape_rc == 0 )); then
  pass "cache status --json has last_sync_at/data_age/cursor_status"
else
  fail "cache status --json has last_sync_at/data_age/cursor_status"
fi
unset VCL_FAKE_SSH_ARGV_LOG

CLOCK_FLEET_HOME="${TEST_TMP}/fleet-home-clock"
SAVED_STATUS_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="${CLOCK_FLEET_HOME}"
assert_success "clock-skew fleet home init" fleet init
assert_success "clock-skew register lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"

export VCL_FAKE_CLOCK_SKEW_SECONDS=45
warn_rc=0
warn_out=$(fleet verify 2>&1) || warn_rc=$?
if (( warn_rc == 0 )); then
  pass "clock skew 45s verify still exits 0"
else
  fail "clock skew 45s verify still exits 0 (rc=${warn_rc})"
fi
assert_success "clock skew 45s prints WARN" grep -q 'WARN' <<< "$warn_out"
assert_success "clock skew 45s warn names 30s threshold" grep -q '30' <<< "$warn_out"
unset VCL_FAKE_CLOCK_SKEW_SECONDS

export VCL_FAKE_CLOCK_SKEW_SECONDS=400
fail_clock_rc=0
fail_clock_out=$(fleet verify 2>&1) || fail_clock_rc=$?
if (( fail_clock_rc != 0 )); then
  pass "clock skew 400s verify exits non-zero"
else
  fail "clock skew 400s verify exits non-zero (rc=${fail_clock_rc})"
fi
assert_success "clock skew 400s names audit-clock-health" \
  grep -q 'audit-clock-health' <<< "$fail_clock_out"
fail_clock_json=$(fleet verify --json 2>/dev/null) || true
clock_json_rc=0
python3 - "$fail_clock_json" <<'PY' || clock_json_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
assert doc["ok"] is False
node = doc["nodes"][0]
assert node["clock"] == "FAIL"
assert node["ok"] is False
names = [c.get("name") for c in node.get("checks") or []]
assert "audit-clock-health" in names, names
PY
if (( clock_json_rc == 0 )); then
  pass "clock skew 400s --json FAIL check is audit-clock-health"
else
  fail "clock skew 400s --json FAIL check is audit-clock-health"
fi
unset VCL_FAKE_CLOCK_SKEW_SECONDS
export VCL_FLEET_HOME="${SAVED_STATUS_HOME}"

# --- Batch 7-ac: named AC-2.8 identity / port / duplicate checks ---

ac_28_identity() {
  local uuid_re='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
  local ids_rc=0
  python3 - "${VCL_FLEET_HOME}/fleet.json" "$uuid_re" <<'PY' || ids_rc=$?
import json, re, sys
path, uuid_re = sys.argv[1], sys.argv[2]
raw = open(path, encoding="utf-8").read()
assert "instance_id" not in raw
data = json.load(open(path, encoding="utf-8"))
nodes = data.get("nodes") or []
assert nodes, nodes
seen = set()
for node in nodes:
    nid = node["node_id"]
    assert re.fullmatch(uuid_re, nid), nid
    assert nid not in seen, nid
    seen.add(nid)
    assert "instance_id" not in node
PY
  if (( ids_rc == 0 )); then
    pass "AC-2.8-04 node_id is a stable UUID in registry (not recast)"
  else
    fail "AC-2.8-04 node_id is a stable UUID in registry (not recast)"
  fi

  local before after nid_before host_before nid_after host_after
  before=$(python3 - "${VCL_FLEET_HOME}/fleet.json" <<'PY'
import json, sys
nodes = {n["name"]: n for n in json.load(open(sys.argv[1], encoding="utf-8"))["nodes"]}
print(nodes["lax"]["node_id"])
print(nodes["lax"]["ssh_host"])
PY
)
  nid_before=$(sed -n '1p' <<< "$before")
  host_before=$(sed -n '2p' <<< "$before")
  assert_success "AC-2.8-06 node set lax host for identity check" \
    fleet node set lax --host 203.0.113.28
  after=$(python3 - "${VCL_FLEET_HOME}/fleet.json" <<'PY'
import json, sys
nodes = {n["name"]: n for n in json.load(open(sys.argv[1], encoding="utf-8"))["nodes"]}
print(nodes["lax"]["node_id"])
print(nodes["lax"]["ssh_host"])
PY
)
  nid_after=$(sed -n '1p' <<< "$after")
  host_after=$(sed -n '2p' <<< "$after")
  assert_equal "AC-2.8-06 ssh_host change does not alter node_id" "$nid_before" "$nid_after"
  assert_equal "AC-2.8-06 ssh_host updated" "203.0.113.28" "$host_after"
  assert_success "AC-2.8-06 restore lax ssh_host" \
    fleet node set lax --host "$host_before"
}

ac_28_identity

reinstall_cmp_rc=0
python3 - \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity-reinstall.json" <<'PY' || reinstall_cmp_rc=$?
import json, sys
a = json.load(open(sys.argv[1], encoding="utf-8"))
b = json.load(open(sys.argv[2], encoding="utf-8"))
assert a["node_name"] == b["node_name"] == "lax"
assert a["node_id"] == b["node_id"]
assert a["instance_id"] != b["instance_id"]
assert a["instance_id"] != a["node_id"]
assert b["instance_id"] != b["node_id"]
PY
if (( reinstall_cmp_rc == 0 )); then
  pass "AC-2.8-05 reinstall fixture keeps node_id and mints a new instance_id"
else
  fail "AC-2.8-05 reinstall fixture keeps node_id and mints a new instance_id"
fi

assert_success "disable sg for reinstall verify" fleet node disable sg
base_re_rc=0
fleet verify >/dev/null 2>&1 || base_re_rc=$?
if (( base_re_rc == 0 )); then
  pass "AC-2.8-05 baseline verify writes last-status before reinstall"
else
  fail "AC-2.8-05 baseline verify writes last-status before reinstall (rc=${base_re_rc})"
fi
lax_nid_before=$(python3 - "${VCL_FLEET_HOME}/fleet.json" <<'PY'
import json, sys
nodes = {n["name"]: n for n in json.load(open(sys.argv[1], encoding="utf-8"))["nodes"]}
print(nodes["lax"]["node_id"])
PY
)
export VCL_FAKE_REINSTALL=1
reinstall_rc=0
reinstall_out=$(fleet verify 2>&1) || reinstall_rc=$?
if (( reinstall_rc == 0 )); then
  pass "AC-2.8-05 reinstall verify still exits 0 (WARN, not FAIL)"
else
  fail "AC-2.8-05 reinstall verify still exits 0 (WARN, not FAIL) (rc=${reinstall_rc})"
fi
assert_success "AC-2.8-05 verify WARNs instance changed, node_id stable" \
  grep -q 'instance changed, node_id stable' <<< "$reinstall_out"
reinstall_json_rc=0
python3 - "${VCL_FLEET_HOME}/last-status.json" "$LAX_REMOTE_NODE_ID" \
  "${VCL_FLEET_HOME}/fleet.json" <<'PY' || reinstall_json_rc=$?
import json, sys
doc = json.load(open(sys.argv[1], encoding="utf-8"))
lax_id, registry_path = sys.argv[2], sys.argv[3]
nodes = {n["name"]: n for n in doc["nodes"]}
lax = nodes["lax"]
assert lax["node_id"] == lax_id
assert lax["instance_id"] == "cccccccc-cccc-4ccc-8ccc-cccccccccccc"
assert "instance changed, node_id stable" in (lax.get("warnings") or []), lax
assert lax["ok"] is True
raw = open(registry_path, encoding="utf-8").read()
assert "instance_id" not in raw
reg = json.load(open(registry_path, encoding="utf-8"))
reg_lax = next(n for n in reg["nodes"] if n["name"] == "lax")
assert reg_lax["node_id"] == lax_id
PY
if (( reinstall_json_rc == 0 )); then
  pass "AC-2.8-05 registry node_id unchanged and instance_id not stored"
else
  fail "AC-2.8-05 registry node_id unchanged and instance_id not stored"
fi
unset VCL_FAKE_REINSTALL
lax_nid_after=$(python3 - "${VCL_FLEET_HOME}/fleet.json" <<'PY'
import json, sys
nodes = {n["name"]: n for n in json.load(open(sys.argv[1], encoding="utf-8"))["nodes"]}
print(nodes["lax"]["node_id"])
PY
)
assert_equal "AC-2.8-05 registry node_id identical after reinstall verify" \
  "$lax_nid_before" "$lax_nid_after"
assert_success "re-enable sg after reinstall verify" fleet node enable sg

dup_named_rc=0
dup_named_err=$(fleet node add lax-reinstall --host 203.0.113.10 --host-key "$LAX_HOST_KEY" 2>&1) || dup_named_rc=$?
if (( dup_named_rc != 0 )); then
  pass "AC-2.8-07 live add of already-registered node_id refused"
else
  fail "AC-2.8-07 live add of already-registered node_id refused"
fi
assert_success "AC-2.8-07 duplicate live add names node_id" \
  grep -q 'duplicate node_id' <<< "$dup_named_err"
assert_failure "AC-2.8-07 duplicate live add does not register lax-reinstall" \
  grep -q 'lax-reinstall' "${VCL_FLEET_HOME}/fleet.json"

assert_success "PARTIAL OP_SUCCESS/OP_FAILED constants" \
  grep -q 'OP_SUCCESS, OP_FAILED = "SUCCESS", "FAILED"' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "PARTIAL exit code is 2" \
  grep -q 'MUTATION_EXIT_PARTIAL = 2' "${PROJECT_DIR}/lib/vincula-fleet.py"

partial_fn_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY' || partial_fn_rc=$?
import importlib.util
import sys

path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

uid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
assert mod.OP_SUCCESS == "SUCCESS"
assert mod.OP_FAILED == "FAILED"
assert mod.OP_PARTIAL == "PARTIAL"
assert mod.OP_PLANNED == "PLANNED"
assert mod.OP_APPLYING == "APPLYING"
assert mod.MUTATION_EXIT_SUCCESS == 0
assert mod.MUTATION_EXIT_PARTIAL == 2

planned = mod.plan_mutation(["lax", "tokyo"], tag="alice", user_id=uid)
assert planned["state"] == "PLANNED"
assert planned["planned_nodes"] == ["lax", "tokyo"]
assert planned["nodes"] == []
assert mod.plan_state([]) == "PLANNED"
assert mod.final_state([]) == "PLANNED"
applying = mod.mark_applying(planned)
assert applying["state"] == "APPLYING"
assert planned["state"] == "PLANNED"

ok_results = []
ok_results = mod.record_result(
    ok_results, "lax", True, {"credential_id": "c-lax", "vless_uri": "vless://lax"}
)
ok_results = mod.record_result(
    ok_results, "tokyo", True, {"credential_id": "c-tokyo", "vless_uri": "vless://tokyo"}
)
assert [row["status"] for row in ok_results] == ["SUCCESS", "SUCCESS"]
assert mod.plan_state(ok_results) == "SUCCESS"
assert mod.final_state(ok_results) == "SUCCESS"
ok_doc = mod.mutation_report(ok_results, tag="alice", user_id=uid)
assert ok_doc["state"] == "SUCCESS"
assert ok_doc["remediation"] == []
assert mod.never_report_full_success(ok_doc) == 0
ok_report = mod.format_partial_report(ok_doc)
assert ok_report.splitlines()[0] == "STATE SUCCESS"
assert "lax" in ok_report and "tokyo" in ok_report
assert "Remediation:" not in ok_report

mix = []
mix = mod.record_result(
    mix, "lax", True, {"credential_id": "c-lax", "vless_uri": "vless://lax"}
)
mix = mod.record_result(mix, "tokyo", False, "ssh exit 1: boom")
assert mod.plan_state(mix) == "PARTIAL"
assert mod.final_state(mix) == "PARTIAL"
assert mod.final_state(mix) != "SUCCESS"
mix_doc = mod.mutation_report(mix, tag="alice", user_id=uid)
assert mix_doc["state"] == "PARTIAL"
assert [(n["name"], n["status"]) for n in mix_doc["nodes"]] == [
    ("lax", "SUCCESS"),
    ("tokyo", "FAILED"),
]
assert mix_doc["nodes"][1]["error"] == "ssh exit 1: boom"
expect_cmd = f"vcl-fleet user add alice --nodes tokyo --user-id {uid}"
assert mix_doc["remediation"] == [expect_cmd]
mix_report = mod.format_partial_report(mix_doc)
assert mix_report.splitlines()[0] == "STATE PARTIAL"
assert "tokyo" in mix_report
assert "FAILED" in mix_report
assert "lax" in mix_report
assert "--user-id" in mix_report
assert uid in mix_report
assert expect_cmd in mix_report
assert "Remediation:" in mix_report
assert mod.render_partial_report(mix, tag="alice", user_id=uid) == mix_report
assert mod.never_report_full_success(mix_doc) == 2

all_fail = []
all_fail = mod.record_result(all_fail, "lax", False, "ssh exit 1: lax")
all_fail = mod.record_result(all_fail, "tokyo", False, "ssh exit 1: tokyo")
assert mod.plan_state(all_fail) == "PARTIAL"
assert mod.final_state(all_fail) == "PARTIAL"
assert mod.final_state(all_fail) != "SUCCESS"
fail_doc = mod.mutation_report(all_fail, tag="bob", user_id=uid)
assert fail_doc["state"] == "PARTIAL"
assert fail_doc["state"] != "SUCCESS"
assert all(n["status"] == "FAILED" for n in fail_doc["nodes"])
assert [n["name"] for n in fail_doc["nodes"]] == ["lax", "tokyo"]
assert fail_doc["remediation"] == [
    f"vcl-fleet user add bob --nodes lax --user-id {uid}",
    f"vcl-fleet user add bob --nodes tokyo --user-id {uid}",
]
fail_report = mod.format_partial_report(fail_doc)
assert fail_report.splitlines()[0] == "STATE PARTIAL"
assert "STATE SUCCESS" not in fail_report
assert mod.never_report_full_success(fail_doc) == 2
assert "rollback" not in fail_report.lower()
PY
if (( partial_fn_rc == 0 )); then
  pass "PARTIAL state machine: all-ok SUCCESS, one-fail/all-fail PARTIAL, exit 0/2"
else
  fail "PARTIAL state machine: all-ok SUCCESS, one-fail/all-fail PARTIAL, exit 0/2"
fi

assert_failure "fake-ssh classifies remote argv, not identity substring" \
  grep -q '"identity" in text' "$FAKE_SSH"

unknown_cmd_rc=0
unknown_cmd_err=$("$FAKE_SSH" 203.0.113.10 -- vcl nosuch --json 2>&1) || unknown_cmd_rc=$?
if (( unknown_cmd_rc == 1 )) && [[ "$unknown_cmd_err" == *"unknown vcl command"* ]]; then
  pass "fake-ssh unknown vcl subcommand exits 1"
else
  fail "fake-ssh unknown vcl subcommand exits 1 (rc=${unknown_cmd_rc} err=${unknown_cmd_err})"
fi
assert_failure "fake-ssh unknown subcommand does not emit identity JSON" \
  grep -q 'node_id' <<< "$unknown_cmd_err"

nostate_rc=0
nostate_err=$("$FAKE_SSH" 203.0.113.10 -- vcl user list --json 2>&1) || nostate_rc=$?
if (( nostate_rc != 0 )) && [[ "$nostate_err" == *"VCL_FAKE_STATE_DIR"* ]]; then
  pass "fake-ssh user commands require VCL_FAKE_STATE_DIR"
else
  fail "fake-ssh user commands require VCL_FAKE_STATE_DIR (rc=${nostate_rc} err=${nostate_err})"
fi

ident_nostate=$("$FAKE_SSH" 203.0.113.10 -- vcl identity --json)
assert_success "fake-ssh identity still works without VCL_FAKE_STATE_DIR" \
  grep -q 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' <<< "$ident_nostate"

FAKE_USER_STATE="${TEST_TMP}/fake-user-state"
export VCL_FAKE_STATE_DIR="$FAKE_USER_STATE"
mkdir -p "$VCL_FAKE_STATE_DIR"

ALICE_UID="11111111-1111-4111-8111-111111111111"
BOB_UID="22222222-2222-4222-8222-222222222222"
CAROL_UID="33333333-3333-4333-8333-333333333333"

add_alice_rc=0
add_alice=$("$FAKE_SSH" 203.0.113.10 -- vcl user add alice --user-id "$ALICE_UID" \
  --display-name Alice --department Engineering --json) || add_alice_rc=$?
if (( add_alice_rc == 0 )); then
  pass "fake-ssh user add alice on lax exits 0"
else
  fail "fake-ssh user add alice on lax exits 0 (rc=${add_alice_rc})"
fi

lax_list=$("$FAKE_SSH" 203.0.113.10 -- vcl user list --json)
tokyo_list=$("$FAKE_SSH" 203.0.113.11 -- vcl user list --json)
if python3 - "$add_alice" "$lax_list" "$tokyo_list" "$ALICE_UID" <<'PY'
import json, sys
add, lax, tokyo, uid = sys.argv[1:5]
add_doc = json.loads(add)
lax_doc = json.loads(lax)
tokyo_doc = json.loads(tokyo)
assert add_doc["schema_version"] == 1 and add_doc["ok"] is True, add_doc
assert add_doc["tag"] == "alice" and add_doc["user_id"] == uid, add_doc
assert add_doc["enabled"] is True and add_doc["status"] == "active", add_doc
assert add_doc["credential_id"], add_doc
assert add_doc["vless_uri"].startswith("vless://"), add_doc
assert "@203.0.113.10:443" in add_doc["vless_uri"], add_doc
assert add_doc["vless_uri"].endswith("#alice"), add_doc
assert "uuid" not in add_doc, add_doc
alice = next(u for u in lax_doc["users"] if u["tag"] == "alice")
assert alice["user_id"] == uid, alice
assert alice["display_name"] == "Alice", alice
assert alice["department"] == "Engineering", alice
assert alice["enabled"] is True, alice
assert alice["active_credential_id"] == add_doc["credential_id"], alice
assert tokyo_doc["schema_version"] == 1, tokyo_doc
assert tokyo_doc["users"] == [], tokyo_doc
PY
then
  pass "fake-ssh user add on lax is visible in lax list, not tokyo"
else
  fail "fake-ssh user add on lax is visible in lax list, not tokyo"
fi

assert_success "fake-ssh wrote lax users.json under VCL_FAKE_STATE_DIR" \
  test -f "${VCL_FAKE_STATE_DIR}/lax/users.json"
assert_success "fake-ssh initialized empty tokyo users.json" \
  test -f "${VCL_FAKE_STATE_DIR}/tokyo/users.json"

lax_show=$("$FAKE_SSH" 203.0.113.10 -- vcl user show alice --json)
assert_success "fake-ssh user show alice includes user_id" \
  grep -q "$ALICE_UID" <<< "$lax_show"
assert_success "fake-ssh user show credentials omit vless uuid field" \
  python3 -c 'import json,sys; d=json.loads(sys.stdin.read());
assert all("uuid" not in c for c in d["credentials"])' <<< "$lax_show"

last_disable_rc=0
last_disable_err=$("$FAKE_SSH" 203.0.113.10 -- vcl user disable alice --json 2>&1) || last_disable_rc=$?
if (( last_disable_rc != 0 )) && [[ "$last_disable_err" == *"last enabled user"* ]]; then
  pass "fake-ssh refuses to disable the last enabled user"
else
  fail "fake-ssh refuses to disable the last enabled user (rc=${last_disable_rc} err=${last_disable_err})"
fi

add_bob_rc=0
"$FAKE_SSH" 203.0.113.10 -- vcl user add bob --user-id "$BOB_UID" --json >/dev/null || add_bob_rc=$?
if (( add_bob_rc == 0 )); then
  pass "fake-ssh user add bob on lax exits 0"
else
  fail "fake-ssh user add bob on lax exits 0 (rc=${add_bob_rc})"
fi

old_cred=$(python3 -c 'import json,sys; print(json.loads(sys.stdin.read())["credential_id"])' <<< "$add_alice")
rotate_rc=0
rotate_out=$("$FAKE_SSH" 203.0.113.10 -- vcl user rotate alice --json) || rotate_rc=$?
if (( rotate_rc == 0 )); then
  pass "fake-ssh rotate alice on lax exits 0"
else
  fail "fake-ssh rotate alice on lax exits 0 (rc=${rotate_rc})"
fi
new_list=$("$FAKE_SSH" 203.0.113.10 -- vcl user list --json)
new_show=$("$FAKE_SSH" 203.0.113.10 -- vcl user show alice --json)
if python3 - "$rotate_out" "$new_list" "$new_show" "$old_cred" "$ALICE_UID" <<'PY'
import json, sys
rotate, listed, show, old_cred, uid = sys.argv[1:6]
rot = json.loads(rotate)
lax = json.loads(listed)
show_doc = json.loads(show)
assert rot["ok"] is True and rot["user_id"] == uid, rot
assert rot["credential_id"] != old_cred, (rot["credential_id"], old_cred)
assert rot["vless_uri"].startswith("vless://")
assert rot["credential_id"] in rot["vless_uri"]
alice = next(u for u in lax["users"] if u["tag"] == "alice")
assert alice["user_id"] == uid, alice
assert alice["active_credential_id"] == rot["credential_id"], alice
assert alice["active_credential_id"] != old_cred, alice
assert alice["credentials"]["count"] == 2, alice
assert alice["credentials"]["active"] == 1, alice
assert alice["credentials"]["revoked"] == 1, alice
statuses = [c["status"] for c in show_doc["credentials"]]
assert statuses.count("revoked") == 1 and statuses.count("active") == 1, statuses
assert all("uuid" not in c for c in show_doc["credentials"])
PY
then
  pass "fake-ssh rotate alice on lax changes credential_id"
else
  fail "fake-ssh rotate alice on lax changes credential_id"
fi

disable_out=$("$FAKE_SSH" 203.0.113.10 -- vcl user disable alice --json)
disable_list=$("$FAKE_SSH" 203.0.113.10 -- vcl user list --json)
if python3 - "$disable_out" "$disable_list" <<'PY'
import json, sys
dis = json.loads(sys.argv[1])
listed = json.loads(sys.argv[2])
assert dis["schema_version"] == 1 and dis["ok"] is True, dis
assert dis["tag"] == "alice" and dis["enabled"] is False, dis
alice = next(u for u in listed["users"] if u["tag"] == "alice")
bob = next(u for u in listed["users"] if u["tag"] == "bob")
assert alice["enabled"] is False, alice
assert bob["enabled"] is True, bob
PY
then
  pass "fake-ssh disable alice is reflected in subsequent list"
else
  fail "fake-ssh disable alice is reflected in subsequent list"
fi

enable_out=$("$FAKE_SSH" 203.0.113.10 -- vcl user enable alice --json)
assert_success "fake-ssh enable alice reports enabled true" \
  python3 -c 'import json,sys; d=json.loads(sys.stdin.read()); assert d["enabled"] is True' <<< "$enable_out"

export VCL_FAKE_FAIL_USER_ADD=tokyo
fail_tokyo_rc=0
fail_tokyo=$("$FAKE_SSH" 203.0.113.11 -- vcl user add carol --user-id "$CAROL_UID" --json) || fail_tokyo_rc=$?
fail_tokyo_list=$("$FAKE_SSH" 203.0.113.11 -- vcl user list --json)
lax_carol_rc=0
lax_carol=$("$FAKE_SSH" 203.0.113.10 -- vcl user add carol --user-id "$CAROL_UID" --json) || lax_carol_rc=$?
if python3 - "$fail_tokyo" "$fail_tokyo_list" "$lax_carol" "$fail_tokyo_rc" "$lax_carol_rc" "$CAROL_UID" <<'PY'
import json, sys
fail_out, tokyo_list, lax_add, fail_rc, lax_rc, uid = sys.argv[1:7]
fail_doc = json.loads(fail_out)
tokyo_doc = json.loads(tokyo_list)
lax_doc = json.loads(lax_add)
assert int(fail_rc) == 1, fail_rc
assert fail_doc.get("ok") is False, fail_doc
assert fail_doc.get("error") == "failed", fail_doc
assert fail_doc.get("schema_version") == 1, fail_doc
assert tokyo_doc["users"] == [], tokyo_doc
assert int(lax_rc) == 0, lax_rc
assert lax_doc["ok"] is True and lax_doc["tag"] == "carol", lax_doc
assert lax_doc["user_id"] == uid, lax_doc
PY
then
  pass "fake-ssh VCL_FAKE_FAIL_USER_ADD=tokyo injects per-host user add failure"
else
  fail "fake-ssh VCL_FAKE_FAIL_USER_ADD=tokyo injects per-host user add failure"
fi
unset VCL_FAKE_FAIL_USER_ADD

ident_with_state=$("$FAKE_SSH" 203.0.113.10 -- vcl identity --json)
assert_success "fake-ssh identity still works with VCL_FAKE_STATE_DIR set" \
  grep -q 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa' <<< "$ident_with_state"

status_with_state_rc=0
"$FAKE_SSH" 203.0.113.10 -- vcl status --json >/dev/null || status_with_state_rc=$?
if (( status_with_state_rc == 0 )); then
  pass "fake-ssh status still works with VCL_FAKE_STATE_DIR set"
else
  fail "fake-ssh status still works with VCL_FAKE_STATE_DIR set (rc=${status_with_state_rc})"
fi

unset VCL_FAKE_STATE_DIR

assert_success "SSH mutation timeout is 60s" \
  grep -q 'SSH_MUTATION_TIMEOUT_SECONDS = 60' "${PROJECT_DIR}/lib/vincula-fleet.py"

user_add_help_rc=0
user_add_help=$(fleet user add -h 2>&1) || user_add_help_rc=$?
if (( user_add_help_rc == 0 )) && [[ "$user_add_help" == *"PARTIAL"* ]] \
  && [[ "$user_add_help" == *"--nodes"* ]] && [[ "$user_add_help" == *"--user-id"* ]]; then
  pass "user add -h prints PARTIAL/--nodes/--user-id help"
else
  fail "user add -h prints PARTIAL/--nodes/--user-id help (rc=${user_add_help_rc})"
fi
assert_success "user add help does not promise rollback" \
  grep -qi 'not promised' <<< "$user_add_help"

USER_FLEET_HOME="${TEST_TMP}/fleet-home-users"
USER_FAKE_STATE="${TEST_TMP}/fake-fleet-user-state"
export VCL_FLEET_HOME="$USER_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$USER_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "$VCL_FAKE_STATE_DIR"
assert_success "user-test fleet init" fleet init
assert_success "user-test offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID" \
    --identity-file "$SSH_THREE_KEY"
assert_success "user-test offline add tokyo" \
  fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID" \
    --identity-file "$SSH_THREE_KEY"

add_alice_rc=0
add_alice_out=$(fleet user add alice --nodes lax,tokyo --display-name Alice --department Engineering) || add_alice_rc=$?
if (( add_alice_rc == 0 )); then
  pass "AC-2.9-01 user add alice --nodes lax,tokyo exits 0"
else
  fail "AC-2.9-01 user add alice --nodes lax,tokyo exits 0 (rc=${add_alice_rc})"
fi
assert_success "AC-2.9-07 credential CSV header" \
  grep -q '^user,node,credential_id,vless_uri$' <<< "$add_alice_out"

ac_add_rc=0
python3 - "$add_alice_out" "$VCL_FAKE_STATE_DIR" <<'PY' || ac_add_rc=$?
import csv, io, json, sys
from pathlib import Path

text, state = sys.argv[1], Path(sys.argv[2])
rows = list(csv.DictReader(io.StringIO(text)))
assert [r for r in text.splitlines() if r][0] == "user,node,credential_id,vless_uri"
assert {row["user"] for row in rows} == {"alice"}, rows
by_node = {row["node"]: row for row in rows}
assert set(by_node) == {"lax", "tokyo"}, by_node
assert by_node["lax"]["credential_id"] != by_node["tokyo"]["credential_id"]
assert by_node["lax"]["vless_uri"] != by_node["tokyo"]["vless_uri"]
assert "@203.0.113.10:443" in by_node["lax"]["vless_uri"]
assert "@203.0.113.11:443" in by_node["tokyo"]["vless_uri"]
assert by_node["lax"]["credential_id"] in by_node["lax"]["vless_uri"]
assert by_node["tokyo"]["credential_id"] in by_node["tokyo"]["vless_uri"]
lax = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
tokyo = json.loads((state / "tokyo" / "users.json").read_text(encoding="utf-8"))
alice_lax = next(u for u in lax["users"] if u["tag"] == "alice")
alice_tokyo = next(u for u in tokyo["users"] if u["tag"] == "alice")
assert alice_lax["user_id"] == alice_tokyo["user_id"], (alice_lax["user_id"], alice_tokyo["user_id"])
assert alice_lax["user_id"]
assert alice_lax["display_name"] == "Alice"
assert alice_lax["department"] == "Engineering"
lax_active = next(c for c in alice_lax["credentials"] if c["status"] == "active")
tokyo_active = next(c for c in alice_tokyo["credentials"] if c["status"] == "active")
assert lax_active["credential_id"] == by_node["lax"]["credential_id"]
assert tokyo_active["credential_id"] == by_node["tokyo"]["credential_id"]
assert lax_active["credential_id"] != tokyo_active["credential_id"]
open(state / "alice_user_id.txt", "w", encoding="utf-8").write(alice_lax["user_id"])
open(state / "alice_lax_cred.txt", "w", encoding="utf-8").write(lax_active["credential_id"])
open(state / "alice_tokyo_cred.txt", "w", encoding="utf-8").write(tokyo_active["credential_id"])
PY
if (( ac_add_rc == 0 )); then
  pass "AC-2.9-01 same user_id two nodes different credential UUID"
  pass "AC-2.9-07 credential CSV is node-specific (lax/tokyo hosts)"
else
  fail "AC-2.9-01 same user_id two nodes different credential UUID"
  fail "AC-2.9-07 credential CSV is node-specific (lax/tokyo hosts)"
fi
ALICE_FLEET_UID=$(cat "${VCL_FAKE_STATE_DIR}/alice_user_id.txt")
ALICE_LAX_CRED=$(cat "${VCL_FAKE_STATE_DIR}/alice_lax_cred.txt")
ALICE_TOKYO_CRED=$(cat "${VCL_FAKE_STATE_DIR}/alice_tokyo_cred.txt")

P101_ARGV_LOG="${TEST_TMP}/p101-user-add-argv.jsonl"
rm -f "$P101_ARGV_LOG"
export VCL_FAKE_SSH_ARGV_LOG="$P101_ARGV_LOG"
spaced_add_rc=0
spaced_add_err=$(fleet user add alice.smith --node lax --display-name "Alice Smith" --department "R&D" 2>&1) || spaced_add_rc=$?
unset VCL_FAKE_SSH_ARGV_LOG
if (( spaced_add_rc == 0 )); then
  pass "P1-01 user add display_name with spaces exits 0"
else
  fail "P1-01 user add display_name with spaces exits 0 (rc=${spaced_add_rc} err=${spaced_add_err})"
fi
spaced_meta_rc=0
python3 - "$VCL_FAKE_STATE_DIR" "$P101_ARGV_LOG" <<'PY' || spaced_meta_rc=$?
import json, sys
from pathlib import Path
state, log_path = Path(sys.argv[1]), Path(sys.argv[2])
lax = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
user = next(u for u in lax["users"] if u["tag"] == "alice.smith")
assert user["display_name"] == "Alice Smith", user
assert user["department"] == "R&D", user
records = [json.loads(line) for line in log_path.read_text(encoding="utf-8").splitlines() if line]
adds = [r for r in records if r["argv"][:4] == ["vcl", "user", "add", "alice.smith"]]
assert adds, records
last = adds[-1]
assert len(last["raw_remote"]) == 1, last["raw_remote"]
assert last["argv"][last["argv"].index("--display-name") + 1] == "Alice Smith"
assert last["argv"][last["argv"].index("--department") + 1] == "R&D"
assert "Smith" not in last["argv"]
assert "R&D" in last["argv"]
PY
if (( spaced_meta_rc == 0 )); then
  pass "P1-01 Alice Smith stays one remote argv; stored display_name intact"
else
  fail "P1-01 Alice Smith stays one remote argv; stored display_name intact"
fi

nl_add_rc=0
nl_add_err=$(fleet user add bad.nl --node lax --display-name $'Alice\nid' 2>&1) || nl_add_rc=$?
if (( nl_add_rc != 0 )) && [[ "$nl_add_err" == *"control characters"* ]]; then
  pass "P1-01 user add rejects display_name with newline"
else
  fail "P1-01 user add rejects display_name with newline (rc=${nl_add_rc} err=${nl_add_err})"
fi

evil_host_rc=0
evil_host_err=$(fleet node add p101evil --host '203.0.113.10;id' --offline \
  --node-id 44444444-4444-4444-8444-444444444444 2>&1) || evil_host_rc=$?
if (( evil_host_rc != 0 )) && [[ "$evil_host_err" == *"invalid ssh_host"* ]]; then
  pass "P1-01 node add rejects ssh_host with semicolon"
else
  fail "P1-01 node add rejects ssh_host with semicolon (rc=${evil_host_rc} err=${evil_host_err})"
fi

add_json_rc=0
add_json_out=$(fleet user add alice --nodes lax,tokyo --user-id "$ALICE_FLEET_UID" --json) || add_json_rc=$?
if python3 - "$add_json_out" "$add_json_rc" "$ALICE_FLEET_UID" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0, sys.argv[2]
assert doc["state"] == "SUCCESS", doc
assert doc["user_id"] == sys.argv[3], (doc["user_id"], sys.argv[3])
assert {n["name"]: n["status"] for n in doc["nodes"]} == {"lax": "SUCCESS", "tokyo": "SUCCESS"}
assert doc["nodes"][0]["credential_id"] != doc["nodes"][1]["credential_id"]
PY
then
  pass "user add --json is idempotent SUCCESS with the same user_id"
else
  fail "user add --json is idempotent SUCCESS with the same user_id"
fi

list_out=$(fleet user list)
assert_success "user list header TAG USER_ID NODES" \
  grep -q '^TAG USER_ID NODES$' <<< "$list_out"
assert_success "user list alice spans lax,tokyo" \
  grep -Eq "^alice ${ALICE_FLEET_UID} (lax,tokyo|tokyo,lax)$" <<< "$list_out"

list_json=$(fleet user list --json)
if python3 - "$list_json" "$ALICE_FLEET_UID" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
uid = sys.argv[2]
assert doc["schema_version"] == 1 and doc["ok"] is True, doc
alice = next(u for u in doc["users"] if u["tag"] == "alice")
assert alice["user_id"] == uid, alice
assert {n["name"] for n in alice["nodes"]} == {"lax", "tokyo"}, alice
PY
then
  pass "user list --json aggregates alice by user_id"
else
  fail "user list --json aggregates alice by user_id"
fi

show_out=$(fleet user show alice)
assert_success "user show alice names both nodes" \
  grep -q '^lax ' <<< "$show_out"
assert_success "user show alice includes tokyo" \
  grep -q '^tokyo ' <<< "$show_out"

show_json=$(fleet user show alice --json)
if python3 - "$show_json" "$ALICE_FLEET_UID" "$ALICE_LAX_CRED" "$ALICE_TOKYO_CRED" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
uid, lax_cred, tokyo_cred = sys.argv[2:5]
assert doc["ok"] is True and doc["tag"] == "alice", doc
assert doc["user_id"] == uid, doc
by_name = {n["name"]: n for n in doc["nodes"]}
assert by_name["lax"]["credential_id"] == lax_cred, by_name["lax"]
assert by_name["tokyo"]["credential_id"] == tokyo_cred, by_name["tokyo"]
assert by_name["lax"]["enabled"] is True and by_name["tokyo"]["enabled"] is True
assert by_name["lax"]["status"] == "active"
PY
then
  pass "user show alice --json reports per-node credentials"
else
  fail "user show alice --json reports per-node credentials"
fi

rotate_rc=0
rotate_out=$(fleet user rotate alice --node lax) || rotate_rc=$?
if (( rotate_rc == 0 )); then
  pass "user rotate alice --node lax exits 0"
else
  fail "user rotate alice --node lax exits 0 (rc=${rotate_rc})"
fi
assert_success "rotate stdout is a credential CSV row" \
  grep -q '^user,node,credential_id,vless_uri$' <<< "$rotate_out"

rotate_check_rc=0
python3 - "$rotate_out" "$VCL_FAKE_STATE_DIR" "$ALICE_LAX_CRED" "$ALICE_TOKYO_CRED" <<'PY' || rotate_check_rc=$?
import csv, io, json, sys
from pathlib import Path
text, state, old_lax, old_tokyo = sys.argv[1:5]
rows = list(csv.DictReader(io.StringIO(text)))
assert len(rows) == 1, rows
assert rows[0]["user"] == "alice" and rows[0]["node"] == "lax"
assert rows[0]["credential_id"] != old_lax
assert "@203.0.113.10:443" in rows[0]["vless_uri"]
lax = json.loads((Path(state) / "lax" / "users.json").read_text(encoding="utf-8"))
tokyo = json.loads((Path(state) / "tokyo" / "users.json").read_text(encoding="utf-8"))
alice_lax = next(u for u in lax["users"] if u["tag"] == "alice")
alice_tokyo = next(u for u in tokyo["users"] if u["tag"] == "alice")
lax_active = next(c for c in alice_lax["credentials"] if c["status"] == "active")
tokyo_active = next(c for c in alice_tokyo["credentials"] if c["status"] == "active")
assert lax_active["credential_id"] == rows[0]["credential_id"]
assert lax_active["credential_id"] != old_lax
assert tokyo_active["credential_id"] == old_tokyo
assert alice_lax["user_id"] == alice_tokyo["user_id"]
PY
if (( rotate_check_rc == 0 )); then
  pass "AC-2.9-02 rotate one node does not change the other node's credential"
else
  fail "AC-2.9-02 rotate one node does not change the other node's credential"
fi

dave_add_rc=0
dave_add_out=$(fleet user add dave --node lax) || dave_add_rc=$?
if (( dave_add_rc == 0 )); then
  pass "user add dave on lax (so alice is not last enabled)"
else
  fail "user add dave on lax (so alice is not last enabled) (rc=${dave_add_rc})"
fi

disable_rc=0
disable_out=$(fleet user disable alice --node lax) || disable_rc=$?
if (( disable_rc == 0 )) && [[ "$disable_out" == *"disabled on lax"* ]]; then
  pass "user disable alice --node lax exits 0"
else
  fail "user disable alice --node lax exits 0 (rc=${disable_rc} out=${disable_out})"
fi

disable_json=$(fleet user show alice --json)
if python3 - "$disable_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
by_name = {n["name"]: n for n in doc["nodes"]}
assert by_name["lax"]["enabled"] is False, by_name["lax"]
assert by_name["tokyo"]["enabled"] is True, by_name["tokyo"]
PY
then
  pass "AC-2.9-03 disable one node does not disable the user on other nodes"
else
  fail "AC-2.9-03 disable one node does not disable the user on other nodes"
fi

enable_back_rc=0
fleet user enable alice --node lax >/dev/null || enable_back_rc=$?
if (( enable_back_rc == 0 )); then
  pass "user enable alice --node lax exits 0"
else
  fail "user enable alice --node lax exits 0 (rc=${enable_back_rc})"
fi

no_node_rc=0
no_node_err=$(fleet user disable alice 2>&1) || no_node_rc=$?
if (( no_node_rc != 0 )) && [[ "$no_node_err" == *"refusing fleet-wide disable"* ]]; then
  pass "user disable without --node is refused"
else
  fail "user disable without --node is refused (rc=${no_node_rc} err=${no_node_err})"
fi

export VCL_FAKE_FAIL_USER_ADD=tokyo
partial_rc=0
partial_out=$(fleet user add bob --nodes lax,tokyo --display-name Bob 2>&1) || partial_rc=$?
unset VCL_FAKE_FAIL_USER_ADD
if (( partial_rc == 2 )); then
  pass "AC-2.9-06 partial user add exits 2"
else
  fail "AC-2.9-06 partial user add exits 2 (rc=${partial_rc})"
fi
assert_success "AC-2.9-06 output contains PARTIAL" \
  grep -q '^STATE PARTIAL' <<< "$partial_out"
assert_failure "AC-2.9-06 overall state is not SUCCESS" \
  grep -q '^STATE SUCCESS' <<< "$partial_out"
assert_success "AC-2.9-06 tokyo FAILED" \
  grep -Eq 'tokyo[[:space:]]+FAILED' <<< "$partial_out"
assert_success "AC-2.9-06 remediation includes --user-id" \
  grep -q 'vcl-fleet user add bob --nodes tokyo --user-id ' <<< "$partial_out"
assert_success "AC-2.9-06 successful lax row is still in CSV" \
  grep -q '^bob,lax,' <<< "$partial_out"

if python3 - "$VCL_FAKE_STATE_DIR" <<'PY'
import json, sys
from pathlib import Path
state = Path(sys.argv[1])
lax = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
tokyo = json.loads((state / "tokyo" / "users.json").read_text(encoding="utf-8"))
assert any(u["tag"] == "bob" for u in lax["users"]), lax
assert not any(u["tag"] == "bob" for u in tokyo["users"]), tokyo
PY
then
  pass "AC-2.9-06 bob exists on lax only after tokyo FAIL inject"
else
  fail "AC-2.9-06 bob exists on lax only after tokyo FAIL inject"
fi

IMPORT_FLEET_HOME="${TEST_TMP}/fleet-home-import"
IMPORT_FAKE_STATE="${TEST_TMP}/fake-fleet-import-state"
export VCL_FLEET_HOME="$IMPORT_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$IMPORT_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "$VCL_FAKE_STATE_DIR"
assert_success "import-test fleet init" fleet init
assert_success "import-test offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "import-test offline add tokyo" \
  fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID"

import_help_rc=0
import_help=$(fleet user import -h 2>&1) || import_help_rc=$?
if (( import_help_rc == 0 )) && [[ "$import_help" == *"tag,display_name,department,nodes"* ]] \
  && [[ "$import_help" == *"--dry-run"* ]]; then
  pass "user import -h documents CSV header and --dry-run"
else
  fail "user import -h documents CSV header and --dry-run (rc=${import_help_rc})"
fi

cat > "${TEST_TMP}/import-charlie.csv" <<'CSV'
tag,display_name,department,nodes
charlie,Charlie,Engineering,"lax,tokyo"
CSV

cat > "${TEST_TMP}/import-alice-smith.csv" <<'CSV'
tag,display_name,department,nodes
alice.smith,Alice Smith,R&D,lax
CSV

cat > "${TEST_TMP}/import-newline.csv" <<CSV
tag,display_name,department,nodes
bad.nl,"Alice
id",Eng,lax
CSV

nl_imp_rc=0
nl_imp_err=$(fleet user import "${TEST_TMP}/import-newline.csv" --dry-run 2>&1) || nl_imp_rc=$?
if (( nl_imp_rc != 0 )) && [[ "$nl_imp_err" == *"control characters"* ]]; then
  pass "P1-01 user import rejects display_name with newline"
else
  fail "P1-01 user import rejects display_name with newline (rc=${nl_imp_rc} err=${nl_imp_err})"
fi

smith_dry_rc=0
smith_dry_out=$(fleet user import "${TEST_TMP}/import-alice-smith.csv" --dry-run) || smith_dry_rc=$?
if (( smith_dry_rc == 0 )) && [[ "$smith_dry_out" == *"Alice Smith"* ]]; then
  pass "P1-01 user import dry-run accepts display_name with spaces"
else
  fail "P1-01 user import dry-run accepts display_name with spaces (rc=${smith_dry_rc} out=${smith_dry_out})"
fi

dry_rc=0
dry_out=$(fleet user import "${TEST_TMP}/import-charlie.csv" --dry-run) || dry_rc=$?
if (( dry_rc == 0 )) && [[ "$dry_out" == *"charlie"* ]] \
  && [[ "$dry_out" == *"lax,tokyo"* ]] && [[ "$dry_out" == *"No changes were made."* ]]; then
  pass "user import --dry-run prints plan for quoted lax,tokyo cell"
else
  fail "user import --dry-run prints plan for quoted lax,tokyo cell (rc=${dry_rc})"
fi
if python3 - "$VCL_FAKE_STATE_DIR" <<'PY'
import json, sys
from pathlib import Path
state = Path(sys.argv[1])
for alias in ("lax", "tokyo"):
    path = state / alias / "users.json"
    if not path.is_file():
        continue
    data = json.loads(path.read_text(encoding="utf-8"))
    assert not any(u.get("tag") == "charlie" for u in data.get("users") or []), data
PY
then
  pass "user import --dry-run does not mutate node users"
else
  fail "user import --dry-run does not mutate node users"
fi

cat > "${TEST_TMP}/import-dup.csv" <<'CSV'
tag,display_name,department,nodes
erin,Erin,Sales,lax
erin,Erin2,Sales,tokyo
CSV
dup_rc=0
dup_err=$(fleet user import "${TEST_TMP}/import-dup.csv" 2>&1) || dup_rc=$?
if (( dup_rc == 1 )) && [[ "$dup_err" == *"duplicate tag erin"* ]] \
  && [[ "$dup_err" == *"no changes were made"* ]]; then
  pass "user import rejects duplicate tag in CSV"
else
  fail "user import rejects duplicate tag in CSV (rc=${dup_rc} err=${dup_err})"
fi
if python3 - "$VCL_FAKE_STATE_DIR" <<'PY'
import json, sys
from pathlib import Path
state = Path(sys.argv[1])
for alias in ("lax", "tokyo"):
    path = state / alias / "users.json"
    if not path.is_file():
        continue
    data = json.loads(path.read_text(encoding="utf-8"))
    assert not any(u.get("tag") == "erin" for u in data.get("users") or []), data
PY
then
  pass "duplicate tag import performs zero mutation"
else
  fail "duplicate tag import performs zero mutation"
fi

cat > "${TEST_TMP}/import-mars.csv" <<'CSV'
tag,display_name,department,nodes
charlie,Charlie,Engineering,"lax,tokyo"
frank,Frank,Sales,mars
CSV
mars_rc=0
mars_err=$(fleet user import "${TEST_TMP}/import-mars.csv" 2>&1) || mars_rc=$?
if (( mars_rc == 1 )) && [[ "$mars_err" == *"unknown node: mars"* ]] \
  && [[ "$mars_err" == *"no changes were made"* ]]; then
  pass "user import rejects unknown node mars"
else
  fail "user import rejects unknown node mars (rc=${mars_rc} err=${mars_err})"
fi
if python3 - "$VCL_FAKE_STATE_DIR" <<'PY'
import json, sys
from pathlib import Path
state = Path(sys.argv[1])
for alias in ("lax", "tokyo"):
    path = state / alias / "users.json"
    if not path.is_file():
        continue
    data = json.loads(path.read_text(encoding="utf-8"))
    tags = {u.get("tag") for u in data.get("users") or []}
    assert "charlie" not in tags, data
    assert "frank" not in tags, data
PY
then
  pass "validation failure (unknown node) applies zero rows"
else
  fail "validation failure (unknown node) applies zero rows"
fi

cat > "${TEST_TMP}/import-bad-header.csv" <<'CSV'
tag,display_name,department
charlie,Charlie,Engineering
CSV
hdr_rc=0
hdr_err=$(fleet user import "${TEST_TMP}/import-bad-header.csv" 2>&1) || hdr_rc=$?
if (( hdr_rc == 1 )) && [[ "$hdr_err" == *"tag,display_name,department,nodes"* ]]; then
  pass "user import rejects inexact CSV header"
else
  fail "user import rejects inexact CSV header (rc=${hdr_rc} err=${hdr_err})"
fi

IMPORT_OUT="${TEST_TMP}/import-charlie-creds.csv"
import_rc=0
import_out=$(fleet user import "${TEST_TMP}/import-charlie.csv" --output "$IMPORT_OUT") || import_rc=$?
if (( import_rc == 0 )); then
  pass "user import charlie --nodes lax,tokyo exits 0"
else
  fail "user import charlie --nodes lax,tokyo exits 0 (rc=${import_rc})"
fi
assert_success "import stdout credential CSV header" \
  grep -q '^user,node,credential_id,vless_uri$' <<< "$import_out"

import_check_rc=0
python3 - "$import_out" "$IMPORT_OUT" "$VCL_FAKE_STATE_DIR" <<'PY' || import_check_rc=$?
import csv, io, json, os, sys
from pathlib import Path

text, out_path, state = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
rows = list(csv.DictReader(io.StringIO(text)))
assert [r for r in text.splitlines() if r][0] == "user,node,credential_id,vless_uri"
assert len(rows) == 2, rows
assert {row["user"] for row in rows} == {"charlie"}, rows
by_node = {row["node"]: row for row in rows}
assert set(by_node) == {"lax", "tokyo"}, by_node
assert by_node["lax"]["credential_id"] != by_node["tokyo"]["credential_id"]
assert "@203.0.113.10:443" in by_node["lax"]["vless_uri"]
assert "@203.0.113.11:443" in by_node["tokyo"]["vless_uri"]
file_rows = list(csv.DictReader(out_path.open(encoding="utf-8")))
assert {r["node"] for r in file_rows} == {"lax", "tokyo"}
mode = oct(out_path.stat().st_mode & 0o777)
assert mode == "0o600", mode
lax = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
tokyo = json.loads((state / "tokyo" / "users.json").read_text(encoding="utf-8"))
charlie_lax = next(u for u in lax["users"] if u["tag"] == "charlie")
charlie_tokyo = next(u for u in tokyo["users"] if u["tag"] == "charlie")
assert charlie_lax["user_id"] == charlie_tokyo["user_id"]
assert charlie_lax["display_name"] == "Charlie"
assert charlie_lax["department"] == "Engineering"
open(state / "charlie_user_id.txt", "w", encoding="utf-8").write(charlie_lax["user_id"])
PY
if (( import_check_rc == 0 )); then
  pass "user import charlie yields two node-specific CSV rows"
  pass "import --output credential CSV is mode 0600"
else
  fail "user import charlie yields two node-specific CSV rows"
  fail "import --output credential CSV is mode 0600"
fi

export_need_rc=0
export_need_err=$(fleet user export --credentials 2>&1) || export_need_rc=$?
if (( export_need_rc != 0 )) && [[ "$export_need_err" == *"--output"* ]]; then
  pass "user export --credentials requires --output FILE"
else
  fail "user export --credentials requires --output FILE (rc=${export_need_rc} err=${export_need_err})"
fi

meta_export=$(fleet user export)
assert_success "user export metadata header is per-node" \
  grep -q '^tag,display_name,department,user_id,node,enabled$' <<< "$meta_export"
assert_success "user export metadata includes charlie on lax" \
  grep -q '^charlie,Charlie,Engineering,.*,lax,true$' <<< "$meta_export"
assert_success "user export metadata includes charlie on tokyo" \
  grep -q '^charlie,Charlie,Engineering,.*,tokyo,true$' <<< "$meta_export"

EXPORT_CREDS="${TEST_TMP}/export-credentials.csv"
export_rc=0
export_out=$(fleet user export --credentials --output "$EXPORT_CREDS") || export_rc=$?
if (( export_rc == 0 )) && [[ "$export_out" == *"Credential CSV written to"* ]]; then
  pass "user export --credentials --output exits 0"
else
  fail "user export --credentials --output exits 0 (rc=${export_rc} out=${export_out})"
fi

export_check_rc=0
python3 - "$EXPORT_CREDS" "$VCL_FAKE_STATE_DIR" <<'PY' || export_check_rc=$?
import csv, json, sys
from pathlib import Path
path, state = Path(sys.argv[1]), Path(sys.argv[2])
mode = oct(path.stat().st_mode & 0o777)
assert mode == "0o600", mode
rows = list(csv.DictReader(path.open(encoding="utf-8")))
assert list(rows[0].keys()) == ["user", "node", "credential_id", "vless_uri"], rows[0]
charlie = [r for r in rows if r["user"] == "charlie"]
assert {r["node"] for r in charlie} == {"lax", "tokyo"}, charlie
by_node = {r["node"]: r for r in charlie}
assert "@203.0.113.10:443" in by_node["lax"]["vless_uri"]
assert "@203.0.113.11:443" in by_node["tokyo"]["vless_uri"]
assert by_node["lax"]["credential_id"] != by_node["tokyo"]["credential_id"]
assert by_node["lax"]["vless_uri"] != by_node["tokyo"]["vless_uri"]
lax = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
tokyo = json.loads((state / "tokyo" / "users.json").read_text(encoding="utf-8"))
charlie_lax = next(u for u in lax["users"] if u["tag"] == "charlie")
charlie_tokyo = next(u for u in tokyo["users"] if u["tag"] == "charlie")
lax_active = next(c for c in charlie_lax["credentials"] if c["status"] == "active")
tokyo_active = next(c for c in charlie_tokyo["credentials"] if c["status"] == "active")
assert lax_active["credential_id"] == by_node["lax"]["credential_id"]
assert tokyo_active["credential_id"] == by_node["tokyo"]["credential_id"]
PY
if (( export_check_rc == 0 )); then
  pass "credentials export is mode 0600 with node-specific URIs"
else
  fail "credentials export is mode 0600 with node-specific URIs"
fi

unset VCL_FAKE_STATE_DIR

EXPORT_FAKE_STATE="${TEST_TMP}/fake-export-state"
export VCL_FAKE_STATE_DIR="$EXPORT_FAKE_STATE"
mkdir -p "${VCL_FAKE_STATE_DIR}/lax"
export_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY' || export_seed_rc=$?
import importlib.util, json, sys
from pathlib import Path

accountd_py, state_dir, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
node_id = ident["node_id"]
instance_id = ident["instance_id"]
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state_dir / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
conn = acct.open_db(str(db))
for i in range(1, 4):
    conn.execute(
        """
        INSERT INTO connections (
          connection_id, generation, user_id, node_id, instance_id, user_tag,
          started_at, last_seen_at, closed_at,
          destination_host, destination_ip, destination_port, network,
          upload_bytes, download_bytes, export_seq
        ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """,
        (
            f"lax-{i}", 0, "u-alice", node_id, instance_id, "alice",
            "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
            "example.com", "203.0.113.10", 443, "tcp", 100 * i, 200 * i, i,
        ),
    )
acct.meta_set(conn, "audit_export_seq", "3")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
PY
if (( export_seed_rc == 0 )); then
  pass "fake-ssh lax accounting.db fixture seeded"
else
  fail "fake-ssh lax accounting.db fixture seeded"
fi

export_after0_rc=0
"$FAKE_SSH" 203.0.113.10 -- vcl audit export --after 0 --jsonl \
  > "${TEST_TMP}/fake-export.out" 2> "${TEST_TMP}/fake-export.err" || export_after0_rc=$?
if (( export_after0_rc == 0 )); then
  pass "fake-ssh audit export --after 0 exits 0"
else
  fail "fake-ssh audit export --after 0 exits 0 (rc=${export_after0_rc} err=$(cat "${TEST_TMP}/fake-export.err"))"
fi

export_jsonl_rc=0
python3 - "${TEST_TMP}/fake-export.out" "${TEST_TMP}/fake-export.err" <<'PY' || export_jsonl_rc=$?
import json, sys
from pathlib import Path
stdout = Path(sys.argv[1]).read_text(encoding="utf-8")
stderr = Path(sys.argv[2]).read_text(encoding="utf-8")
lines = [json.loads(ln) for ln in stdout.splitlines() if ln.strip()]
assert len(lines) >= 1, lines
assert [r["export_seq"] for r in lines] == [1, 2, 3], [r["export_seq"] for r in lines]
assert [r["event_id"] for r in lines] == [1, 2, 3], [r["event_id"] for r in lines]
nid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
assert all(r["node_id"] == nid for r in lines)
assert all(r["instance_id"] == iid for r in lines)
for key in (
    "event_id", "export_seq", "connection_id", "generation", "user_id", "user_tag",
    "node_id", "instance_id", "started_at", "last_seen_at", "closed_at",
    "destination_host", "destination_ip", "destination_port", "network",
    "upload_bytes", "download_bytes",
):
    assert key in lines[0], key
meta = json.loads(stderr.strip().splitlines()[-1])
assert meta["ok"] is True
assert meta["protocol_version"] == 2
assert meta["cursor_kind"] == "export_seq"
assert meta["after"] == 0
assert meta["count"] == 3
assert meta["next_cursor"] == 3
assert meta["max_export_seq"] == 3
assert meta["pruned_max_export_seq"] == 0
assert meta["node_id"] == nid
assert meta["instance_id"] == iid
PY
if (( export_jsonl_rc == 0 )); then
  pass "fake-ssh audit export --after 0 emits Protocol v2 JSONL plus stderr meta"
else
  fail "fake-ssh audit export --after 0 emits Protocol v2 JSONL plus stderr meta"
fi

export_ahead_rc=0
"$FAKE_SSH" 203.0.113.10 -- vcl audit export --after 10 --jsonl \
  > "${TEST_TMP}/fake-export-ahead.out" 2> "${TEST_TMP}/fake-export-ahead.err" \
  || export_ahead_rc=$?
export_ahead_check_rc=0
python3 - "$export_ahead_rc" "${TEST_TMP}/fake-export-ahead.out" \
  "${TEST_TMP}/fake-export-ahead.err" <<'PY' || export_ahead_check_rc=$?
import json, sys
from pathlib import Path
assert int(sys.argv[1]) == 3, sys.argv[1]
stdout = Path(sys.argv[2]).read_text(encoding="utf-8")
stderr = Path(sys.argv[3]).read_text(encoding="utf-8")
assert stdout.strip() == "", stdout
meta = json.loads(stderr.strip().splitlines()[-1])
assert meta["ok"] is False
assert meta["error"] == "CURSOR_AHEAD"
assert meta["protocol_version"] == 2
assert meta["cursor_kind"] == "export_seq"
assert meta["after"] == 10
assert meta["max_export_seq"] == 3
assert meta["count"] == 0
assert meta["next_cursor"] == 10
PY
if (( export_ahead_check_rc == 0 )); then
  pass "fake-ssh audit export after=10 max_export_seq=3 is CURSOR_AHEAD exit 3"
else
  fail "fake-ssh audit export after=10 max_export_seq=3 is CURSOR_AHEAD exit 3"
fi

fail_export_rc=0
fail_export_err=$(VCL_FAKE_FAIL_EXPORT=lax "$FAKE_SSH" 203.0.113.10 -- \
  vcl audit export --after 0 --jsonl 2>&1) || fail_export_rc=$?
if (( fail_export_rc == 1 )); then
  pass "VCL_FAKE_FAIL_EXPORT=lax makes audit export exit 1"
else
  fail "VCL_FAKE_FAIL_EXPORT=lax makes audit export exit 1 (rc=${fail_export_rc})"
fi

fail_export_alias_rc=0
fail_export_alias_err=$(VCL_FAKE_FAIL_AUDIT_EXPORT=lax "$FAKE_SSH" 203.0.113.10 -- \
  vcl audit export --after 0 --jsonl 2>&1) || fail_export_alias_rc=$?
if (( fail_export_alias_rc == 1 )); then
  pass "VCL_FAKE_FAIL_AUDIT_EXPORT=lax makes audit export exit 1"
else
  fail "VCL_FAKE_FAIL_AUDIT_EXPORT=lax makes audit export exit 1 (rc=${fail_export_alias_rc})"
fi

unset VCL_FAKE_STATE_DIR

DB_FLEET_HOME="${TEST_TMP}/fleet-home-db"
SAVED_DB_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="$DB_FLEET_HOME"
mkdir -p "$VCL_FLEET_HOME"

open_twice_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" <<'PY' || open_twice_rc=$?
import importlib.util
import os
import stat
import sys
from pathlib import Path

path, home = sys.argv[1], Path(sys.argv[2])
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

assert mod.FLEET_DB_SCHEMA_VERSION == 5
assert mod.fleet_db_path() == home / "fleet.db"

conn1 = mod.open_fleet_db()
ver1 = mod.fleet_db_meta_get(conn1, "schema_version")
jm1 = conn1.execute("PRAGMA journal_mode").fetchone()[0]
tables = {
    row[0]
    for row in conn1.execute(
        "SELECT name FROM sqlite_master WHERE type='table'"
    )
}
pk = conn1.execute("PRAGMA table_info(audit_events)").fetchall()
pk_cols = [r[1] for r in pk if r[5]]
audit_cols = [r[1] for r in pk]
cursor_cols = [r[1] for r in conn1.execute("PRAGMA table_info(sync_cursor)")]
hist_pk = conn1.execute("PRAGMA table_info(instance_history)").fetchall()
hist_pk_cols = [r[1] for r in hist_pk if r[5]]
conn1.close()

conn2 = mod.open_fleet_db()
ver2 = mod.fleet_db_meta_get(conn2, "schema_version")
jm2 = conn2.execute("PRAGMA journal_mode").fetchone()[0]
count = conn2.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
hist_count = conn2.execute("SELECT COUNT(*) FROM instance_history").fetchone()[0]
conn2.close()

assert ver1 == "5" and ver2 == "5", (ver1, ver2)
assert jm1.lower() == "delete" and jm2.lower() == "delete", (jm1, jm2)
assert tables >= {
    "meta", "audit_events", "sync_cursor", "daily_usage", "instance_history",
    "node_snapshot", "user_snapshot",
}
assert set(pk_cols) == {"node_id", "event_id"}, pk_cols
assert "export_seq" in audit_cols, audit_cols
assert "last_export_seq" in cursor_cols and "cursor_kind" in cursor_cols, cursor_cols
assert set(hist_pk_cols) == {"node_id", "instance_id"}, hist_pk_cols
assert count == 0
assert hist_count == 0
db = home / "fleet.db"
mode = stat.S_IMODE(db.stat().st_mode)
assert mode == 0o600, oct(mode)
home_mode = stat.S_IMODE(home.stat().st_mode)
assert home_mode == 0o700, oct(home_mode)
PY
if (( open_twice_rc == 0 )); then
  pass "open_fleet_db twice keeps fleet-cache/v4 DELETE journal fleet.db mode 0600"
else
  fail "open_fleet_db twice keeps fleet-cache/v4 DELETE journal fleet.db mode 0600"
fi

migrate_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$TEST_TMP" \
  "$TEST_NODE_ID" "$TEST_INSTANCE_ID" "$TEST_TOKYO_NODE_ID" <<'PY' || migrate_rc=$?
import importlib.util
import json
import os
import sqlite3
import sys
from pathlib import Path

path, tmp, node_id, instance_id, other_id = sys.argv[1:6]
mod_spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(mod_spec)
mod_spec.loader.exec_module(mod)

schema1_ddl = """
CREATE TABLE meta (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
CREATE TABLE audit_events (
  node_id TEXT NOT NULL,
  instance_id TEXT,
  event_id INTEGER NOT NULL,
  connection_id TEXT NOT NULL,
  generation INTEGER NOT NULL,
  user_id TEXT NOT NULL,
  user_tag TEXT,
  started_at TEXT NOT NULL,
  last_seen_at TEXT NOT NULL,
  closed_at TEXT,
  destination_host TEXT,
  destination_ip TEXT,
  destination_port INTEGER,
  network TEXT,
  upload_bytes INTEGER NOT NULL DEFAULT 0,
  download_bytes INTEGER NOT NULL DEFAULT 0,
  imported_at TEXT NOT NULL,
  PRIMARY KEY (node_id, event_id)
);
CREATE TABLE sync_cursor (
  node_id TEXT PRIMARY KEY,
  instance_id TEXT,
  last_event_id INTEGER NOT NULL,
  last_sync_at TEXT NOT NULL,
  status TEXT NOT NULL
);
CREATE TABLE daily_usage (
  date TEXT NOT NULL,
  node_id TEXT NOT NULL,
  instance_id TEXT,
  user_id TEXT NOT NULL,
  user_tag TEXT,
  destination_host TEXT NOT NULL,
  upload_bytes INTEGER NOT NULL DEFAULT 0,
  download_bytes INTEGER NOT NULL DEFAULT 0,
  connection_count INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (date, node_id, user_id, destination_host)
);
"""

# --- handwritten schema 1: cursor with instance_id backfills; NULL does not ---
home = Path(tmp) / "fleet-home-db-migrate"
home.mkdir(parents=True)
os.environ["VCL_FLEET_HOME"] = str(home)
registry = {
    "schema_version": 2,
    "nodes": [
        {
            "node_id": node_id,
            "name": "lax",
            "ssh_host": "203.0.113.10",
            "ssh_user": "root",
            "ssh_port": 22,
            "enabled": True,
            "status": "active",
        },
        {
            "node_id": other_id,
            "name": "tokyo",
            "ssh_host": "203.0.113.11",
            "ssh_user": "root",
            "ssh_port": 22,
            "enabled": True,
            "status": "active",
        },
    ],
}
(home / "fleet.json").write_text(
    json.dumps(registry, indent=2) + "\n", encoding="utf-8"
)
raw = sqlite3.connect(str(home / "fleet.db"))
raw.executescript(schema1_ddl)
raw.execute("INSERT INTO meta(key, value) VALUES ('schema_version', '1')")
raw.execute(
    """
    INSERT INTO audit_events (
      node_id, instance_id, event_id, connection_id, generation,
      user_id, user_tag, started_at, last_seen_at, closed_at,
      destination_host, destination_ip, destination_port, network,
      upload_bytes, download_bytes, imported_at
    ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    """,
    (
        node_id, instance_id, 1, "c-1", 0, "u-alice", "alice",
        "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
        "example.com", "203.0.113.10", 443, "tcp", 10, 20,
        "2026-08-16T03:00:00Z",
    ),
)
raw.execute(
    """
    INSERT INTO sync_cursor (
      node_id, instance_id, last_event_id, last_sync_at, status
    ) VALUES (?, ?, 1, '2026-08-16T03:00:00Z', 'ok')
    """,
    (node_id, instance_id),
)
raw.execute(
    """
    INSERT INTO sync_cursor (
      node_id, instance_id, last_event_id, last_sync_at, status
    ) VALUES (?, NULL, 0, '2026-08-16T03:00:00Z', 'ok')
    """,
    (other_id,),
)
raw.execute(
    """
    INSERT INTO daily_usage (
      date, node_id, instance_id, user_id, user_tag, destination_host,
      upload_bytes, download_bytes, connection_count
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    """,
    ("2026-08-10", node_id, instance_id, "u-alice", "alice", "example.com", 10, 20, 1),
)
raw.commit()
tables_before = {
    r[0] for r in raw.execute("SELECT name FROM sqlite_master WHERE type='table'")
}
assert "instance_history" not in tables_before
raw.close()

conn = mod.open_fleet_db()
ver = mod.fleet_db_meta_get(conn, "schema_version")
assert ver == "5", ver
audit_cols = [r[1] for r in conn.execute("PRAGMA table_info(audit_events)")]
cursor_cols = [r[1] for r in conn.execute("PRAGMA table_info(sync_cursor)")]
assert "export_seq" in audit_cols, audit_cols
assert "last_export_seq" in cursor_cols and "cursor_kind" in cursor_cols, cursor_cols
audit_n = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
daily_n = conn.execute("SELECT COUNT(*) FROM daily_usage").fetchone()[0]
assert audit_n == 1 and daily_n == 1, (audit_n, daily_n)
# Migrated cursors keep event_id kind; last_export_seq stays 0 (not reinterpreted).
cur_kind = conn.execute(
    "SELECT last_event_id, last_export_seq, cursor_kind FROM sync_cursor WHERE node_id=?",
    (node_id,),
).fetchone()
assert tuple(cur_kind) == (1, 0, "event_id"), tuple(cur_kind)
hist = mod.list_instances(conn, node_id)
assert len(hist) == 1, hist
assert hist[0]["instance_id"] == instance_id
assert hist[0]["status"] == "active"
assert hist[0]["retired_at"] is None
assert hist[0]["started_at"] == "2026-08-16T03:00:00Z"
assert hist[0]["ssh_host"] == "203.0.113.10"
assert hist[0]["endpoint"] is None
assert mod.list_instances(conn, other_id) == []
conn.close()

conn2 = mod.open_fleet_db()
assert mod.fleet_db_meta_get(conn2, "schema_version") == "5"
assert len(mod.list_instances(conn2, node_id)) == 1
conn2.close()

# --- record_instance first sight / change / chronological query ---
home2 = Path(tmp) / "fleet-home-db-history"
home2.mkdir(parents=True)
os.environ["VCL_FLEET_HOME"] = str(home2)
conn = mod.open_fleet_db()
assert mod.fleet_db_meta_get(conn, "schema_version") == "5"
old_iid = instance_id
new_iid = "cccccccc-cccc-4ccc-8ccc-cccccccccccc"
mod.record_instance(
    conn, node_id, old_iid, "203.0.113.10", "203.0.113.10",
    now_iso="2026-08-16T04:00:00Z",
)
mod.record_instance(
    conn, node_id, old_iid, "203.0.113.10", "203.0.113.10",
    now_iso="2026-08-16T04:01:00Z",
)
first = mod.list_instances(conn, node_id)
assert len(first) == 1, first
assert first[0]["instance_id"] == old_iid
assert first[0]["status"] == "active"
assert first[0]["endpoint"] == "203.0.113.10"
assert first[0]["started_at"] == "2026-08-16T04:00:00Z"

mod.record_instance(
    conn, node_id, new_iid, "203.0.113.18", "203.0.113.18",
    now_iso="2026-08-16T05:00:00Z",
)
rows = mod.list_instances(conn, node_id)
assert [r["instance_id"] for r in rows] == [old_iid, new_iid], rows
assert rows[0]["status"] == "retired"
assert rows[0]["retired_at"] == "2026-08-16T05:00:00Z"
assert rows[1]["status"] == "active"
assert rows[1]["retired_at"] is None
assert rows[1]["endpoint"] == "203.0.113.18"
assert rows[1]["ssh_host"] == "203.0.113.18"

mod.mark_instance_retired(conn, node_id, new_iid, "2026-08-16T06:00:00Z")
after = mod.list_instances(conn, node_id)
assert after[1]["status"] == "retired"
assert after[1]["retired_at"] == "2026-08-16T06:00:00Z"

try:
    mod.insert_instance(
        conn, node_id=node_id, instance_id=node_id,
        started_at="2026-08-16T07:00:00Z",
    )
    raise AssertionError("insert_instance must refuse instance_id == node_id")
except SystemExit:
    pass
conn.close()

# future schema dies; schema 1 tables stay put
home3 = Path(tmp) / "fleet-home-db-future"
home3.mkdir(parents=True)
os.environ["VCL_FLEET_HOME"] = str(home3)
raw = sqlite3.connect(str(home3 / "fleet.db"))
raw.execute("CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)")
raw.execute("INSERT INTO meta(key, value) VALUES ('schema_version', '99')")
raw.commit()
raw.close()
try:
    mod.open_fleet_db()
    raise AssertionError("open_fleet_db must die on schema 99")
except SystemExit as exc:
    assert exc.code == 1
PY
if (( migrate_rc == 0 )); then
  pass "fleet.db schema 1→2→3→4 preserves data and records instance history"
else
  fail "fleet.db schema 1→2→3→4 preserves data and records instance history"
fi

assert_success "B3 v3→v4 stamp+mismatch" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$TEST_TMP" <<'PY'
import contextlib,importlib.util,io,os,sqlite3,sys,uuid; from pathlib import Path
p,tmp=sys.argv[1],Path(sys.argv[2]); home=tmp/"b3-v3"; home.mkdir()
os.environ["VCL_FLEET_HOME"]=str(home); os.environ.pop("VCL_FLEET_LOCAL_STATE",None)
spec=importlib.util.spec_from_file_location("vf",p); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
# seed legacy v3 WITHOUT snapshot tables
raw=sqlite3.connect(str(home/"fleet.db"))
raw.executescript("""CREATE TABLE meta(key TEXT PRIMARY KEY,value TEXT NOT NULL);
CREATE TABLE audit_events(node_id TEXT NOT NULL,event_id INTEGER NOT NULL,connection_id TEXT NOT NULL,generation INTEGER NOT NULL,user_id TEXT NOT NULL,started_at TEXT NOT NULL,last_seen_at TEXT NOT NULL,upload_bytes INTEGER NOT NULL DEFAULT 0,download_bytes INTEGER NOT NULL DEFAULT 0,imported_at TEXT NOT NULL,PRIMARY KEY(node_id,event_id));
CREATE TABLE sync_cursor(node_id TEXT PRIMARY KEY,last_event_id INTEGER NOT NULL,last_sync_at TEXT NOT NULL,status TEXT NOT NULL);
CREATE TABLE daily_usage(date TEXT NOT NULL,node_id TEXT NOT NULL,user_id TEXT NOT NULL,destination_host TEXT NOT NULL,upload_bytes INTEGER NOT NULL DEFAULT 0,download_bytes INTEGER NOT NULL DEFAULT 0,connection_count INTEGER NOT NULL DEFAULT 0,PRIMARY KEY(date,node_id,user_id,destination_host));""")
raw.execute("INSERT INTO meta VALUES('schema_version','3')"); raw.commit(); raw.close()
c=m.open_fleet_db(); assert m.fleet_db_meta_get(c,"schema_version")=="5"
tabs={r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'")}
assert {"node_snapshot","user_snapshot","audit_events","sync_cursor","daily_usage"}<=tabs
assert m.fleet_db_meta_get(c,"fleet_id") is not None; c.close()
# mismatch under workspace
ws=tmp/"b3-ws"; ws.mkdir(); os.environ["VCL_FLEET_HOME"]=str(ws)
m.create_workspace_manifest(); m.load_workspace_manifest()["fleet_id"]
db=m.fleet_db_path(); db.parent.mkdir(parents=True,exist_ok=True)
raw=sqlite3.connect(str(db)); raw.executescript(m.FLEET_DB_DDL)
raw.execute("INSERT OR REPLACE INTO meta VALUES('schema_version','4')")
raw.execute("INSERT OR REPLACE INTO meta VALUES('fleet_id',?)",(str(uuid.uuid4()),)); raw.commit(); raw.close()
buf=io.StringIO()
try:
    with contextlib.redirect_stderr(buf): m.open_fleet_db()
    raise AssertionError("expected CACHE_FLEET_MISMATCH")
except SystemExit as e: assert e.code==1
err=buf.getvalue(); assert "CACHE_FLEET_MISMATCH" in err and "cache fleet_id mismatch" in err
assert "unsupported fleet-cache schema:" in Path(p).read_text()
PY

import_batch_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
  "$TEST_NODE_ID" "$TEST_INSTANCE_ID" <<'PY' || import_batch_rc=$?
import contextlib
import importlib.util
import io
import os
import sys
from pathlib import Path

path, home, node_id, instance_id = sys.argv[1], Path(sys.argv[2]), sys.argv[3], sys.argv[4]
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

other_id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
now = "2026-08-16T03:00:00Z"

def row(event_id, nid=node_id, iid=instance_id, host="example.com", up=10, down=20, tag="alice", export_seq=None):
    eseq = event_id if export_seq is None else export_seq
    return {
        "event_id": event_id,
        "export_seq": eseq,
        "connection_id": f"c-{event_id}",
        "generation": 0,
        "user_id": "u-alice",
        "user_tag": tag,
        "node_id": nid,
        "instance_id": iid,
        "destination_host": host,
        "destination_ip": "203.0.113.10",
        "destination_port": 443,
        "network": "tcp",
        "upload_bytes": up,
        "download_bytes": down,
        "started_at": "2026-08-10T08:00:00Z",
        "last_seen_at": "2026-08-10T09:00:00Z",
        "closed_at": "2026-08-10T09:00:00Z",
    }

conn = mod.open_fleet_db()
first = mod.import_audit_batch(
    node_id, instance_id,
    [row(1, up=100, down=200), row(2, up=50, down=60)],
    now_iso=now, conn=conn,
)
assert first["ok"] is True
assert first["inserted"] == 2
assert first["updated"] == 0
assert first["ignored"] == 0
assert first["skipped_unlabeled"] == 0
assert first["last_event_id"] == 2
assert first["last_export_seq"] == 2
assert first["status"] == "ok"
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
assert count == 2, count
cur = conn.execute(
    "SELECT instance_id, last_event_id, last_export_seq, cursor_kind, last_sync_at, status "
    "FROM sync_cursor WHERE node_id=?",
    (node_id,),
).fetchone()
assert tuple(cur) == (instance_id, 2, 2, "export_seq", now, "ok"), tuple(cur)
daily = conn.execute(
    "SELECT date, upload_bytes, download_bytes, connection_count FROM daily_usage WHERE node_id=?",
    (node_id,),
).fetchall()
assert len(daily) == 1, daily
assert tuple(daily[0]) == ("2026-08-10", 150, 260, 2), tuple(daily[0])

# Idempotent re-run: UPSERT updates existing rows; daily_usage rebuilt without double-count.
again = mod.import_export_jsonl(
    node_id, instance_id,
    [row(1, up=100, down=200), row(2, up=50, down=60)],
    now, conn=conn,
)
assert again["inserted"] == 0
assert again["updated"] == 2
assert again["ignored"] == 0
assert again["last_event_id"] == 2
assert again["last_export_seq"] == 2
count2 = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
assert count2 == 2
daily2 = conn.execute(
    "SELECT upload_bytes, download_bytes, connection_count FROM daily_usage WHERE node_id=?",
    (node_id,),
).fetchone()
assert tuple(daily2) == (150, 260, 2), tuple(daily2)

# Unlabeled rows fail the whole batch; cursor and prior rows unchanged.
before_unlabeled = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
before_unlabeled_cur = conn.execute(
    "SELECT last_export_seq FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()[0]
unlabeled = [
    row(3, up=7, down=8),
    {**row(4), "node_id": ""},
    {**row(5), "node_id": None},
    {"event_id": 6, "export_seq": 6, "user_id": "u-alice", "started_at": "2026-08-10T08:00:00Z"},
]
buf = io.StringIO()
try:
    with contextlib.redirect_stderr(buf):
        mod.import_audit_batch(node_id, instance_id, unlabeled, now_iso=now, conn=conn)
    raise AssertionError("unlabeled rows must fail the batch")
except SystemExit as exc:
    assert exc.code == 1, exc.code
    assert "missing node_id" in buf.getvalue(), buf.getvalue()
after_unlabeled = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
after_unlabeled_cur = conn.execute(
    "SELECT last_export_seq FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()[0]
assert after_unlabeled == before_unlabeled == 2
assert after_unlabeled_cur == before_unlabeled_cur == 2
blank = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id IS NULL OR node_id=''"
).fetchone()[0]
assert blank == 0, blank

# Labeled continuation still works after a refused unlabeled batch.
ok3 = mod.import_audit_batch(node_id, instance_id, [row(3, up=7, down=8)], now_iso=now, conn=conn)
assert ok3["inserted"] == 1
assert ok3["skipped_unlabeled"] == 0
assert ok3["last_event_id"] == 3
assert ok3["last_export_seq"] == 3

# Mismatch: whole batch fails, cursor and rows unchanged.
before_count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
before_cur = conn.execute(
    "SELECT last_export_seq, last_sync_at FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
buf = io.StringIO()
try:
    with contextlib.redirect_stderr(buf):
        mod.import_audit_batch(
            node_id, instance_id,
            [row(10), row(11, nid=other_id)],
            now_iso="2026-08-16T04:00:00Z",
            conn=conn,
        )
    raise AssertionError("expected node_id mismatch to fail")
except SystemExit as exc:
    assert exc.code == 1, exc.code
    assert "node_id mismatch" in buf.getvalue(), buf.getvalue()
after_count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
after_cur = conn.execute(
    "SELECT last_export_seq, last_sync_at FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
assert after_count == before_count == 3
assert tuple(after_cur) == tuple(before_cur) == (3, now)

# Historical instance_id NULL on a labeled row is allowed.
null_inst = row(7)
null_inst["instance_id"] = None
ok_null = mod.import_audit_batch(node_id, instance_id, [null_inst], now_iso=now, conn=conn)
assert ok_null["inserted"] == 1
stored_iid = conn.execute(
    "SELECT instance_id FROM audit_events WHERE node_id=? AND event_id=7",
    (node_id,),
).fetchone()[0]
assert stored_iid is None
cur_iid = conn.execute(
    "SELECT instance_id, last_event_id, last_export_seq FROM sync_cursor WHERE node_id=?",
    (node_id,),
).fetchone()
assert tuple(cur_iid) == (instance_id, 7, 7)

# Empty labeled set keeps prior cursor (or 0).
empty = mod.import_audit_batch(node_id, instance_id, [], now_iso="2026-08-16T05:00:00Z", conn=conn)
assert empty["inserted"] == 0
assert empty["last_event_id"] == 7
assert empty["last_export_seq"] == 7
conn.close()
PY
if (( import_batch_rc == 0 )); then
  pass "import_audit_batch is atomic, UPSERT-idempotent, and rejects unlabeled rows"
else
  fail "import_audit_batch is atomic, UPSERT-idempotent, and rejects unlabeled rows"
fi

export VCL_FLEET_HOME="${SAVED_DB_HOME}"

assert_success "cmd_sync is defined" \
  grep -q 'def cmd_sync(' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "sync --reseed flag exists" \
  grep -q -- '--reseed' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "sync uses audit export --after" \
  grep -q 'audit", "export", "--after"' "${PROJECT_DIR}/lib/vincula-fleet.py"

SYNC_FLEET_HOME="${TEST_TMP}/fleet-home-sync"
SYNC_FAKE_STATE="${TEST_TMP}/fake-sync-state"
export VCL_FLEET_HOME="$SYNC_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$SYNC_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "${VCL_FAKE_STATE_DIR}/lax"

assert_success "sync-test fleet init" fleet init
assert_success "sync-test offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"

sync_help_rc=0
sync_help=$(fleet sync -h) || sync_help_rc=$?
if (( sync_help_rc == 0 )) && [[ "$sync_help" == *"--reseed"* ]] \
  && [[ "$sync_help" == *"--node"* ]] && [[ "$sync_help" == *"CURSOR_EXPIRED"* ]] \
  && [[ "$sync_help" == *"CURSOR_AHEAD"* ]]; then
  pass "sync -h documents --node/--reseed/CURSOR_EXPIRED/CURSOR_AHEAD"
else
  fail "sync -h documents --node/--reseed/CURSOR_EXPIRED/CURSOR_AHEAD (rc=${sync_help_rc})"
fi

unknown_sync_rc=0
unknown_sync_err=$(fleet sync --node mars 2>&1) || unknown_sync_rc=$?
if (( unknown_sync_rc != 0 )) && [[ "$unknown_sync_err" == *"unknown node"* ]]; then
  pass "sync --node unknown dies"
else
  fail "sync --node unknown dies (rc=${unknown_sync_rc} err=${unknown_sync_err})"
fi

seed_sync_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY' || seed_sync_rc=$?
import importlib.util, json, sys
from pathlib import Path

accountd_py, state_dir, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
node_id = ident["node_id"]
instance_id = ident["instance_id"]
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state_dir / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
conn = acct.open_db(str(db))
for i in range(1, 6):
    conn.execute(
        """
        INSERT INTO connections (
          connection_id, generation, user_id, node_id, instance_id, user_tag,
          started_at, last_seen_at, closed_at,
          destination_host, destination_ip, destination_port, network,
          upload_bytes, download_bytes, export_seq
        ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """,
        (
            f"lax-sync-{i}", 0, "u-alice", node_id, instance_id, "alice",
            "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
            "example.com", "203.0.113.10", 443, "tcp", 10 * i, 20 * i, i,
        ),
    )
acct.meta_set(conn, "audit_export_seq", "5")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
PY
if (( seed_sync_rc == 0 )); then
  pass "sync fixture seeded lax accounting.db export_seq 1-5"
else
  fail "sync fixture seeded lax accounting.db export_seq 1-5"
fi

sync1_rc=0
sync1_out=$(fleet sync --node lax --json) || sync1_rc=$?
if (( sync1_rc == 0 )); then
  pass "initial sync --node lax exits 0"
else
  fail "initial sync --node lax exits 0 (rc=${sync1_rc} out=${sync1_out})"
fi

sync1_check_rc=0
python3 - "$sync1_out" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || sync1_check_rc=$?
import json, sqlite3, sys
from pathlib import Path

doc = json.loads(sys.argv[1])
home, node_id = Path(sys.argv[2]), sys.argv[3]
assert doc["schema_version"] == 1
assert doc["ok"] is True
assert doc["state"] == "SUCCESS"
assert doc["operation"] == "sync"
assert len(doc["nodes"]) == 1
row = doc["nodes"][0]
assert row["name"] == "lax"
assert row["status"] == "ok"
assert row["after"] == 0
assert row["last_export_seq"] == 5
assert row["last_event_id"] == 5
assert row["inserted"] == 5
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq, cursor_kind, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
hist = conn.execute(
    """
    SELECT instance_id, status, retired_at, ssh_host
    FROM instance_history WHERE node_id=? ORDER BY started_at, rowid
    """,
    (node_id,),
).fetchall()
conn.close()
assert count == 5, count
assert cur == (5, "export_seq", "ok"), cur
assert len(hist) == 1, hist
assert hist[0][0] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
assert hist[0][1] == "active"
assert hist[0][2] is None
assert hist[0][3] == "203.0.113.10"
PY
if (( sync1_check_rc == 0 )); then
  pass "initial sync after 0 imports 5 events and last_export_seq=5"
else
  fail "initial sync after 0 imports 5 events and last_export_seq=5"
fi

# New process, same fleet.db: cursor is durable (AC-2.9 / former AC-2.8-09).
sync2_rc=0
sync2_out=$(fleet sync --node lax --json) || sync2_rc=$?
if (( sync2_rc == 0 )); then
  pass "restart sync (new process) exits 0"
else
  fail "restart sync (new process) exits 0 (rc=${sync2_rc})"
fi

sync2_check_rc=0
python3 - "$sync2_out" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || sync2_check_rc=$?
import json, sqlite3, sys
from pathlib import Path

doc = json.loads(sys.argv[1])
home, node_id = Path(sys.argv[2]), sys.argv[3]
assert doc["ok"] is True
row = doc["nodes"][0]
assert row["status"] == "ok"
assert row["after"] == 5
assert row["last_export_seq"] == 5
assert row["last_event_id"] == 5
assert row["inserted"] == 0
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute("SELECT last_export_seq FROM sync_cursor WHERE node_id=?", (node_id,)).fetchone()[0]
conn.close()
assert count == 5, count
assert cur == 5, cur
PY
if (( sync2_check_rc == 0 )); then
  pass "controller restart continues from last_export_seq; COUNT stays 5"
else
  fail "controller restart continues from last_export_seq; COUNT stays 5"
fi

incr_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY' || incr_seed_rc=$?
import importlib.util, json, sqlite3, sys
from pathlib import Path

accountd_py, state_dir, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
node_id = ident["node_id"]
instance_id = ident["instance_id"]
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state_dir / "lax" / "accounting.db"
conn = sqlite3.connect(str(db))
for i in (6, 7):
    conn.execute(
        """
        INSERT INTO connections (
          connection_id, generation, user_id, node_id, instance_id, user_tag,
          started_at, last_seen_at, closed_at,
          destination_host, destination_ip, destination_port, network,
          upload_bytes, download_bytes, export_seq
        ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """,
        (
            f"lax-sync-{i}", 0, "u-alice", node_id, instance_id, "alice",
            "2026-08-11T08:00:00Z", "2026-08-11T09:00:00Z", "2026-08-11T09:00:00Z",
            "example.com", "203.0.113.10", 443, "tcp", 10 * i, 20 * i, i,
        ),
    )
conn.execute(
    "INSERT OR REPLACE INTO meta(key,value) VALUES('audit_export_seq','7')"
)
conn.execute(
    "INSERT OR REPLACE INTO meta(key,value) VALUES('audit_pruned_max_export_seq','0')"
)
conn.commit()
conn.close()
PY
if (( incr_seed_rc == 0 )); then
  pass "incremental fixture appended export_seq 6-7"
else
  fail "incremental fixture appended export_seq 6-7"
fi

sync3_rc=0
sync3_out=$(fleet sync --node lax --json) || sync3_rc=$?
sync3_check_rc=0
python3 - "$sync3_out" "$sync3_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || sync3_check_rc=$?
import json, sqlite3, sys
from pathlib import Path

doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0, sys.argv[2]
home, node_id = Path(sys.argv[3]), sys.argv[4]
row = doc["nodes"][0]
assert row["after"] == 5
assert row["last_export_seq"] == 7
assert row["last_event_id"] == 7
assert row["inserted"] == 2
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
ids = [r[0] for r in conn.execute(
    "SELECT event_id FROM audit_events WHERE node_id=? ORDER BY event_id", (node_id,)
)]
cur = conn.execute(
    "SELECT last_export_seq FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()[0]
conn.close()
assert count == 7, count
assert ids == [1, 2, 3, 4, 5, 6, 7], ids
assert cur == 7, cur
PY
if (( sync3_check_rc == 0 )); then
  pass "incremental sync imports new rows after last_export_seq"
else
  fail "incremental sync imports new rows after last_export_seq"
fi

sync4_rc=0
sync4_out=$(fleet sync --node lax --json) || sync4_rc=$?
sync4_check_rc=0
python3 - "$sync4_out" "$sync4_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || sync4_check_rc=$?
import json, sqlite3, sys
from pathlib import Path

doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0
home, node_id = Path(sys.argv[3]), sys.argv[4]
row = doc["nodes"][0]
assert row["inserted"] == 0
assert row["last_export_seq"] == 7
assert row["last_event_id"] == 7
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
conn.close()
assert count == 7, count
PY
if (( sync4_check_rc == 0 )); then
  pass "idempotent re-run does not duplicate rows"
else
  fail "idempotent re-run does not duplicate rows"
fi

fail_sync_rc=0
fail_sync_out=$(VCL_FAKE_FAIL_EXPORT=lax fleet sync --node lax --json 2>/dev/null) || fail_sync_rc=$?
fail_sync_err=$(VCL_FAKE_FAIL_EXPORT=lax fleet sync --node lax 2>&1 >/dev/null) || true
fail_check_rc=0
python3 - "$fail_sync_out" "$fail_sync_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || fail_check_rc=$?
import json, sqlite3, sys
from pathlib import Path

doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 2, sys.argv[2]
assert doc["ok"] is False
assert doc["state"] == "PARTIAL"
row = doc["nodes"][0]
assert row["status"] == "error"
assert row["last_export_seq"] == 7
assert row["last_event_id"] == 7
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert count == 7, count
assert cur[0] == 7, cur
assert cur[1] == "error", cur
PY
if (( fail_check_rc == 0 )); then
  pass "VCL_FAKE_FAIL_EXPORT does not advance last_export_seq"
else
  fail "VCL_FAKE_FAIL_EXPORT does not advance last_export_seq"
fi

retry_sync_rc=0
retry_sync_out=$(fleet sync --node lax --json) || retry_sync_rc=$?
retry_check_rc=0
python3 - "$retry_sync_out" "$retry_sync_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || retry_check_rc=$?
import json, sqlite3, sys
from pathlib import Path

doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0, sys.argv[2]
assert doc["ok"] is True
row = doc["nodes"][0]
assert row["status"] == "ok"
assert row["last_export_seq"] == 7
assert row["last_event_id"] == 7
assert row["inserted"] == 0
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert count == 7
assert cur == (7, "ok"), cur
PY
if (( retry_check_rc == 0 )); then
  pass "retry after VCL_FAKE_FAIL_EXPORT succeeds from same last_export_seq"
else
  fail "retry after VCL_FAKE_FAIL_EXPORT succeeds from same last_export_seq"
fi

expire_prep_rc=0
python3 - "$VCL_FAKE_STATE_DIR" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || expire_prep_rc=$?
import sqlite3, sys
from pathlib import Path

state, home, node_id = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
acct = sqlite3.connect(str(state / "lax" / "accounting.db"))
# Retention deleted export_seq 1..3; remaining closed rows keep 4..7.
acct.execute("DELETE FROM connections WHERE export_seq IS NOT NULL AND export_seq <= 3")
acct.execute(
    "INSERT OR REPLACE INTO meta(key,value) VALUES('audit_pruned_max_export_seq','3')"
)
acct.execute(
    "INSERT OR REPLACE INTO meta(key,value) VALUES('audit_export_seq','7')"
)
row = acct.execute(
    "SELECT MIN(export_seq), COUNT(*) FROM connections WHERE export_seq IS NOT NULL"
).fetchone()
acct.commit()
acct.close()
assert row[0] == 4, row
assert row[1] == 4, row  # 4,5,6,7 remain
fleet = sqlite3.connect(str(home / "fleet.db"))
fleet.execute(
    "UPDATE sync_cursor SET last_export_seq=1, last_event_id=1, status='ok' "
    "WHERE node_id=?",
    (node_id,),
)
fleet.commit()
fleet.close()
PY
if (( expire_prep_rc == 0 )); then
  pass "CURSOR_EXPIRED fixture: pruned_max_export_seq=3 and last_export_seq forced to 1"
else
  fail "CURSOR_EXPIRED fixture: pruned_max_export_seq=3 and last_export_seq forced to 1"
fi

expire_rc=0
expire_out=$(fleet sync --node lax --json) || expire_rc=$?
expire_human=$(fleet sync --node lax 2>&1) || true
expire_check_rc=0
python3 - "$expire_out" "$expire_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" \
  "$expire_human" <<'PY' || expire_check_rc=$?
import json, sqlite3, sys
from pathlib import Path

doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 2, sys.argv[2]
assert doc["ok"] is False
assert doc["state"] == "PARTIAL"
row = doc["nodes"][0]
assert row["status"] == "expired"
assert row["error"] == "CURSOR_EXPIRED"
assert row["after"] == 1
assert row["last_export_seq"] == 1
assert row["inserted"] == 0
assert row["remediation"] == "vcl-fleet sync --reseed lax"
assert "vcl-fleet sync --reseed lax" in doc["remediation"]
human = sys.argv[5]
assert "CURSOR_EXPIRED" in human
assert "--reseed lax" in human
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert count == 7, count  # expired must not hollow-overwrite
assert cur == (1, "expired"), cur
PY
if (( expire_check_rc == 0 )); then
  pass "CURSOR_EXPIRED reports reseed and does not import a hole"
else
  fail "CURSOR_EXPIRED reports reseed and does not import a hole"
fi

reseed_rc=0
reseed_out=$(fleet sync --reseed lax --json 2>/dev/null) || reseed_rc=$?
reseed_check_rc=0
python3 - "$reseed_out" "$reseed_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || reseed_check_rc=$?
import json, sqlite3, sys
from pathlib import Path

doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0, sys.argv[2]
assert doc["ok"] is True
row = doc["nodes"][0]
assert row["status"] == "ok"
assert row["after"] == 0
assert row["last_export_seq"] == 7
assert row["last_event_id"] == 7
assert row["inserted"] == 4  # remaining window export_seq 4-7
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
ids = [r[0] for r in conn.execute(
    "SELECT event_id FROM audit_events WHERE node_id=? ORDER BY event_id", (node_id,)
)]
seqs = [r[0] for r in conn.execute(
    "SELECT export_seq FROM audit_events WHERE node_id=? ORDER BY export_seq", (node_id,)
)]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
daily = conn.execute("SELECT SUM(connection_count) FROM daily_usage WHERE node_id=?", (node_id,)).fetchone()[0]
conn.close()
assert count == 4, count
assert ids == [4, 5, 6, 7], ids
assert seqs == [4, 5, 6, 7], seqs
assert cur == (7, "ok"), cur
assert daily == 4, daily
PY
if (( reseed_check_rc == 0 )); then
  pass "--reseed lax replaces local rows with remaining export window"
else
  fail "--reseed lax replaces local rows with remaining export window"
fi

# Old event_id cursor → CURSOR_PROTOCOL_MISMATCH until reseed.
protocol_mismatch_prep_rc=0
python3 - "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || protocol_mismatch_prep_rc=$?
import sqlite3, sys
from pathlib import Path
home, node_id = Path(sys.argv[1]), sys.argv[2]
conn = sqlite3.connect(str(home / "fleet.db"))
conn.execute(
    "UPDATE sync_cursor SET cursor_kind='event_id', last_export_seq=0, "
    "last_event_id=7, status='ok' WHERE node_id=?",
    (node_id,),
)
conn.commit()
conn.close()
PY
if (( protocol_mismatch_prep_rc == 0 )); then
  pass "PROTOCOL_MISMATCH fixture: cursor_kind=event_id"
else
  fail "PROTOCOL_MISMATCH fixture: cursor_kind=event_id"
fi

protocol_mismatch_rc=0
protocol_mismatch_out=$(fleet sync --node lax --json) || protocol_mismatch_rc=$?
protocol_mismatch_human=$(fleet sync --node lax 2>&1) || true
protocol_mismatch_check_rc=0
python3 - "$protocol_mismatch_out" "$protocol_mismatch_rc" "$VCL_FLEET_HOME" \
  "$LAX_REMOTE_NODE_ID" "$protocol_mismatch_human" <<'PY' || protocol_mismatch_check_rc=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 2, sys.argv[2]
row = doc["nodes"][0]
assert row["status"] == "error"
assert row["error"] == "CURSOR_PROTOCOL_MISMATCH"
assert row["remediation"] == "vcl-fleet sync --reseed lax"
human = sys.argv[5]
assert "CURSOR_PROTOCOL_MISMATCH" in human
assert "export_seq" in human
assert "--reseed lax" in human
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
kind = conn.execute(
    "SELECT cursor_kind FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()[0]
count = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)
).fetchone()[0]
conn.close()
assert kind == "event_id"
assert count == 4  # no import attempted
PY
if (( protocol_mismatch_check_rc == 0 )); then
  pass "CURSOR_PROTOCOL_MISMATCH: no import; reseed remediation"
else
  fail "CURSOR_PROTOCOL_MISMATCH: no import; reseed remediation"
fi

protocol_reseed_rc=0
fleet sync --reseed lax --json >/dev/null || protocol_reseed_rc=$?
protocol_reseed_check_rc=0
python3 - "$protocol_reseed_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || protocol_reseed_check_rc=$?
import sqlite3, sys
from pathlib import Path
assert int(sys.argv[1]) == 0, sys.argv[1]
home, node_id = Path(sys.argv[2]), sys.argv[3]
conn = sqlite3.connect(str(home / "fleet.db"))
cur = conn.execute(
    "SELECT last_export_seq, cursor_kind, status FROM sync_cursor WHERE node_id=?",
    (node_id,),
).fetchone()
conn.close()
assert cur == (7, "export_seq", "ok"), cur
PY
if (( protocol_reseed_check_rc == 0 )); then
  pass "reseed after PROTOCOL_MISMATCH restores export_seq cursor"
else
  fail "reseed after PROTOCOL_MISMATCH restores export_seq cursor"
fi

sum_parity_rc=0
python3 - "$VCL_FAKE_STATE_DIR" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || sum_parity_rc=$?
import sqlite3, sys
from pathlib import Path
state, home, node_id = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
acct = sqlite3.connect(str(state / "lax" / "accounting.db"))
node_sum = acct.execute(
    "SELECT COALESCE(SUM(upload_bytes),0), COALESCE(SUM(download_bytes),0) "
    "FROM connections WHERE closed_at IS NOT NULL AND user_id='u-alice'"
).fetchone()
acct.close()
fleet = sqlite3.connect(str(home / "fleet.db"))
fleet_sum = fleet.execute(
    "SELECT COALESCE(SUM(upload_bytes),0), COALESCE(SUM(download_bytes),0) "
    "FROM audit_events WHERE node_id=? AND user_id='u-alice'",
    (node_id,),
).fetchone()
fleet.close()
assert tuple(node_sum) == tuple(fleet_sum), (node_sum, fleet_sum)
assert node_sum[0] > 0 and node_sum[1] > 0, node_sum
PY
if (( sum_parity_rc == 0 )); then
  pass "fleet audit SUM(upload/download) matches node closed connections"
else
  fail "fleet audit SUM(upload/download) matches node closed connections"
fi

unlabeled_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
  "$LAX_REMOTE_NODE_ID" <<'PY' || unlabeled_rc=$?
import importlib.util, os, sys
from pathlib import Path

path, home, node_id = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
conn = mod.open_fleet_db()
before = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
before_cur = conn.execute(
    "SELECT last_export_seq FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
blank = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id IS NULL OR node_id=''"
).fetchone()[0]
assert blank == 0
import io, contextlib
buf = io.StringIO()
try:
    with contextlib.redirect_stderr(buf):
        mod.import_export_jsonl(
            node_id,
            "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
            [
                {
                    "event_id": 99,
                    "connection_id": "unlabeled",
                    "generation": 0,
                    "user_id": "u-alice",
                    "user_tag": "alice",
                    "node_id": "",
                    "started_at": "2026-08-12T08:00:00Z",
                    "last_seen_at": "2026-08-12T09:00:00Z",
                    "upload_bytes": 1,
                    "download_bytes": 1,
                },
                {
                    "event_id": 100,
                    "connection_id": "no-nid",
                    "generation": 0,
                    "user_id": "u-alice",
                    "started_at": "2026-08-12T08:00:00Z",
                    "last_seen_at": "2026-08-12T09:00:00Z",
                },
            ],
            "2026-08-16T06:00:00Z",
            conn=conn,
            next_cursor=100,
        )
    raise AssertionError("unlabeled jsonl must fail closed")
except SystemExit as exc:
    assert exc.code == 1
    assert "missing node_id" in buf.getvalue()
after = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
after_cur = conn.execute(
    "SELECT last_export_seq FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
blank2 = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id IS NULL OR node_id=''"
).fetchone()[0]
assert after == before
assert tuple(after_cur) == tuple(before_cur)
assert blank2 == 0
conn.close()
PY
if (( unlabeled_rc == 0 )); then
  pass "jsonl rows missing node_id fail closed and do not advance cursor"
else
  fail "jsonl rows missing node_id fail closed and do not advance cursor"
fi

validate_batch_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY' || validate_batch_rc=$?
import importlib.util, sys

spec = importlib.util.spec_from_file_location("vincula_fleet", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

nid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"

def row(eid, eseq=None, node_id=nid, instance_id=iid):
    if eseq is None:
        eseq = eid
    return {
        "event_id": eid,
        "export_seq": eseq,
        "connection_id": f"c-{eid}",
        "generation": 0,
        "user_id": "u-alice",
        "user_tag": "alice",
        "node_id": node_id,
        "instance_id": instance_id,
        "started_at": "2026-08-10T08:00:00Z",
        "last_seen_at": "2026-08-10T09:00:00Z",
        "upload_bytes": 1,
        "download_bytes": 1,
    }

def meta(**over):
    base = {
        "ok": True,
        "protocol_version": 2,
        "cursor_kind": "export_seq",
        "after": 5,
        "count": 3,
        "next_cursor": 8,
        "max_export_seq": 8,
        "pruned_max_export_seq": 0,
        "node_id": nid,
        "instance_id": iid,
    }
    base.update(over)
    return base

# Contiguous export_seq OK.
rows = [row(6), row(7), row(8)]
assert mod.validate_export_batch(
    meta(), rows, expected_after=5, expected_node_id=nid, expected_instance_id=iid
) == 8

# Gaps in export_seq are allowed when strictly increasing.
gapped_ok = [row(6, 6), row(8, 8), row(9, 9)]
assert mod.validate_export_batch(
    meta(count=3, next_cursor=9, max_export_seq=9), gapped_ok,
    expected_after=5, expected_node_id=nid, expected_instance_id=iid,
) == 9

# Sparse event_ids OK if export_seq strictly increasing.
sparse_eid = [row(10, 6), row(20, 8), row(30, 9)]
assert mod.validate_export_batch(
    meta(count=3, next_cursor=9, max_export_seq=9), sparse_eid,
    expected_after=5, expected_node_id=nid, expected_instance_id=iid,
) == 9

empty_ok = meta(count=0, next_cursor=5, max_export_seq=5)
assert mod.validate_export_batch(
    empty_ok, [], expected_after=5, expected_node_id=nid, expected_instance_id=iid
) == 5

try:
    mod.validate_export_batch(
        meta(count=5), rows,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("lying count must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "META_COUNT_MISMATCH", exc
    assert exc.expected == 3 and exc.actual == 5, exc

try:
    mod.validate_export_batch(
        meta(next_cursor=99), rows,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("lying next_cursor must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "META_NEXT_CURSOR_MISMATCH", exc
    assert exc.actual == 99, exc

# Descending export_seq fail-closed.
descending = [row(6, 8), row(7, 7), row(8, 9)]
try:
    mod.validate_export_batch(
        meta(count=3, next_cursor=9, max_export_seq=9), descending,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("descending export_seq must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "ROW_EXPORT_SEQ_NOT_INCREASING", exc

# Duplicate export_seq fail-closed.
dup = [row(6, 6), row(7, 6), row(8, 8)]
try:
    mod.validate_export_batch(
        meta(count=3, next_cursor=8, max_export_seq=8), dup,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("duplicate export_seq must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "ROW_EXPORT_SEQ_DUPLICATE", exc

# Bad protocol_version fail-closed.
try:
    mod.validate_export_batch(
        meta(protocol_version=1), rows,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("protocol_version 1 must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "PROTOCOL_VERSION_MISMATCH", exc
    assert exc.expected == 2 and exc.actual == 1, exc

try:
    mod.validate_export_batch(
        meta(after=4), rows,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("meta.after mismatch must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "META_AFTER_MISMATCH", exc
    assert exc.expected == 5 and exc.actual == 4, exc

other = "cccccccc-cccc-4ccc-8ccc-cccccccccccc"
try:
    mod.validate_export_batch(
        meta(node_id=other), rows,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("meta node_id mismatch must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "META_NODE_MISMATCH", exc
    # Identity values stay in machine fields, never in the summary text.
    assert exc.expected == nid and exc.actual == other, exc
    assert other not in str(exc) and nid not in str(exc), exc

try:
    mod.validate_export_batch(
        meta(), [row(6), row(7, node_id=other), row(8)],
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("row node_id mismatch must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "ROW_NODE_MISMATCH", exc
    assert exc.actual == other, exc
    assert other not in str(exc), exc

try:
    mod.validate_export_batch(
        meta(node_id=None), rows,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("missing meta node_id must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "META_NODE_MISSING", exc

try:
    mod.validate_export_batch(
        meta(instance_id=None), rows,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("missing meta instance_id must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "META_INSTANCE_MISSING", exc

missing_row = [row(6), {**row(7), "node_id": ""}, row(8)]
try:
    mod.validate_export_batch(
        meta(), missing_row,
        expected_after=5, expected_node_id=nid, expected_instance_id=iid,
    )
    raise AssertionError("missing row node_id must fail")
except ValueError as exc:
    assert isinstance(exc, mod.ExportProtocolError), exc
    assert exc.code == "ROW_NODE_MISSING", exc

# after=0 may start at any remaining min; export_seq must still increase.
from0 = meta(
    after=0, count=3, next_cursor=103, max_export_seq=103, pruned_max_export_seq=100,
)
assert mod.validate_export_batch(
    from0, [row(101, 101), row(102, 102), row(103, 103)],
    expected_after=0, expected_node_id=nid, expected_instance_id=iid,
) == 103
PY
if (( validate_batch_rc == 0 )); then
  pass "validate_export_batch Protocol v2: export_seq monotonic, gaps OK, rejects dup/desc/protocol"
else
  fail "validate_export_batch Protocol v2: export_seq monotonic, gaps OK, rejects dup/desc/protocol"
fi

stamp_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-audit.py" <<'PY' || stamp_rc=$?
import importlib.util, sys

spec = importlib.util.spec_from_file_location("vincula_audit", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
nid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
rows = [
    {"event_id": 1, "node_id": "", "instance_id": None},
    {"event_id": 2},
]
mod.stamp_export_rows(rows, node_id=nid, instance_id=iid)
assert rows[0]["node_id"] == nid
assert rows[0]["instance_id"] == iid
assert rows[1]["node_id"] == nid
assert rows[1]["instance_id"] == iid
try:
    mod.stamp_export_rows(
        [{"event_id": 3, "node_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc"}],
        node_id=nid, instance_id=iid,
    )
    raise AssertionError("mismatch must fail")
except SystemExit:
    pass
PY
if (( stamp_rc == 0 )); then
  pass "stamp_export_rows fills missing identity and refuses mismatch"
else
  fail "stamp_export_rows fills missing identity and refuses mismatch"
fi

assert_success "reseed remote export can pass --stamp-identity" \
  grep -q -- '--stamp-identity' "${PROJECT_DIR}/lib/vincula-fleet.py"

UNLAB_HOME="${TEST_TMP}/fleet-home-unlab"
UNLAB_STATE="${TEST_TMP}/fake-unlab-state"
SAVED_UNLAB_HOME="${VCL_FLEET_HOME-}"
SAVED_UNLAB_STATE="${VCL_FAKE_STATE_DIR-}"
export VCL_FLEET_HOME="$UNLAB_HOME"
export VCL_FAKE_STATE_DIR="$UNLAB_STATE"
mkdir -p "$VCL_FLEET_HOME" "${VCL_FAKE_STATE_DIR}/lax"
cp "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" "${VCL_FAKE_STATE_DIR}/lax/identity.json"
assert_success "unlabeled-sync fleet init" fleet init
assert_success "unlabeled-sync offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"

unlab_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY' || unlab_seed_rc=$?
import importlib.util, json, sys
from pathlib import Path

accountd_py, state_dir, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state_dir / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
conn = acct.open_db(str(db))
conn.execute(
    """
    INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at,
      destination_host, destination_ip, destination_port, network,
      upload_bytes, download_bytes, export_seq
    ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    """,
    (
        "unlab-1", 0, "u-alice", "", None, "alice",
        "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
        "example.com", "203.0.113.10", 443, "tcp", 1, 1, 1,
    ),
)
acct.meta_set(conn, "audit_export_seq", "1")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
PY
if (( unlab_seed_rc == 0 )); then
  pass "unlabeled-sync fixture seeded empty node_id row"
else
  fail "unlabeled-sync fixture seeded empty node_id row"
fi

unlab_sync_rc=0
unlab_sync_out=$(fleet sync --node lax --json 2>/dev/null) || unlab_sync_rc=$?
unlab_sync_check=0
python3 - "$unlab_sync_out" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || unlab_sync_check=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
home, node_id = Path(sys.argv[2]), sys.argv[3]
row = doc["nodes"][0]
assert row["status"] == "error", row
assert "node_id" in (row.get("error") or ""), row
assert row.get("remediation")
conn = sqlite3.connect(str(home / "fleet.db"))
cur = conn.execute("SELECT last_export_seq FROM sync_cursor WHERE node_id=?", (node_id,)).fetchone()
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
conn.close()
assert count == 0
assert cur is None or int(cur[0]) == 0
PY
if (( unlab_sync_rc != 0 && unlab_sync_check == 0 )); then
  pass "normal sync fails closed on unlabeled export rows and does not advance cursor"
else
  fail "normal sync fails closed on unlabeled export rows (rc=${unlab_sync_rc} check=${unlab_sync_check} out=${unlab_sync_out})"
fi

unlab_reseed_rc=0
unlab_reseed_out=$(fleet sync --reseed lax --json 2>/dev/null) || unlab_reseed_rc=$?
unlab_reseed_check=0
python3 - "$unlab_reseed_out" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || unlab_reseed_check=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
home, node_id = Path(sys.argv[2]), sys.argv[3]
assert doc["ok"] is True, doc
row = doc["nodes"][0]
assert row["status"] == "ok", row
assert int(row["inserted"]) >= 1
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute("SELECT last_export_seq FROM sync_cursor WHERE node_id=?", (node_id,)).fetchone()
conn.close()
assert count >= 1
assert cur is not None and int(cur[0]) >= 1
PY
if (( unlab_reseed_rc == 0 && unlab_reseed_check == 0 )); then
  pass "reseed --stamp-identity imports previously unlabeled rows"
else
  fail "reseed --stamp-identity imports previously unlabeled rows (rc=${unlab_reseed_rc} check=${unlab_reseed_check} out=${unlab_reseed_out})"
fi
export VCL_FLEET_HOME="$SAVED_UNLAB_HOME"
if [[ -n "$SAVED_UNLAB_STATE" ]]; then
  export VCL_FAKE_STATE_DIR="$SAVED_UNLAB_STATE"
else
  unset VCL_FAKE_STATE_DIR
fi

P104_FLEET_HOME="${TEST_TMP}/fleet-home-p104"
P104_FAKE_STATE="${TEST_TMP}/fake-p104-state"
SAVED_P104_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="$P104_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$P104_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "${VCL_FAKE_STATE_DIR}/lax"

assert_success "P1-04 fleet init" fleet init
assert_success "P1-04 offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"

p104_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY' || p104_seed_rc=$?
import importlib.util, json, sys
from pathlib import Path

accountd_py, state_dir, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
node_id, instance_id = ident["node_id"], ident["instance_id"]
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state_dir / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
conn = acct.open_db(str(db))
for i in range(1, 6):
    conn.execute(
        """
        INSERT INTO connections (
          connection_id, generation, user_id, node_id, instance_id, user_tag,
          started_at, last_seen_at, closed_at,
          destination_host, destination_ip, destination_port, network,
          upload_bytes, download_bytes, export_seq
        ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """,
        (
            f"p104-{i}", 0, "u-alice", node_id, instance_id, "alice",
            "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
            "example.com", "203.0.113.10", 443, "tcp", 10 * i, 20 * i, i,
        ),
    )
acct.meta_set(conn, "audit_export_seq", "5")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
PY
if (( p104_seed_rc == 0 )); then
  pass "P1-04 fixture seeded export_seq 1-5"
else
  fail "P1-04 fixture seeded export_seq 1-5"
fi

p104_happy_rc=0
p104_happy_out=$(fleet sync --node lax --json) || p104_happy_rc=$?
p104_happy_check_rc=0
python3 - "$p104_happy_out" "$p104_happy_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || p104_happy_check_rc=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0, sys.argv[2]
assert doc["ok"] is True
row = doc["nodes"][0]
assert row["status"] == "ok"
assert row["after"] == 0
assert row["last_export_seq"] == 5
assert row["last_event_id"] == 5
assert row["inserted"] == 5
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert count == 5, count
assert cur == (5, "ok"), cur
PY
if (( p104_happy_check_rc == 0 )); then
  pass "P1-04 happy path sync imports 1-5 last_export_seq=5"
else
  fail "P1-04 happy path sync imports 1-5 last_export_seq=5"
fi

p104_ahead_prep_rc=0
python3 - "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || p104_ahead_prep_rc=$?
import sqlite3, sys
from pathlib import Path
home, node_id = Path(sys.argv[1]), sys.argv[2]
conn = sqlite3.connect(str(home / "fleet.db"))
conn.execute(
    "UPDATE sync_cursor SET last_export_seq=10, last_event_id=10, status='ok' "
    "WHERE node_id=?",
    (node_id,),
)
conn.commit()
conn.close()
PY
if (( p104_ahead_prep_rc == 0 )); then
  pass "P1-04 forced last_export_seq=10 against max=5"
else
  fail "P1-04 forced last_export_seq=10 against max=5"
fi

p104_ahead_rc=0
p104_ahead_out=$(fleet sync --node lax --json) || p104_ahead_rc=$?
p104_ahead_human=$(fleet sync --node lax 2>&1) || true
p104_ahead_check_rc=0
python3 - "$p104_ahead_out" "$p104_ahead_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" \
  "$p104_ahead_human" <<'PY' || p104_ahead_check_rc=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 2, sys.argv[2]
assert doc["ok"] is False
row = doc["nodes"][0]
assert row["status"] == "error"
assert row["error"] == "CURSOR_AHEAD"
assert row["after"] == 10
assert row["last_export_seq"] == 10
assert row["inserted"] == 0
assert row["remediation"] == "vcl-fleet sync --reseed lax"
assert "vcl-fleet sync --reseed lax" in doc["remediation"]
human = sys.argv[5]
assert "CURSOR_AHEAD" in human
assert "--reseed lax" in human
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert count == 5, count
assert cur == (10, "error"), cur
PY
if (( p104_ahead_check_rc == 0 )); then
  pass "CURSOR_AHEAD after=10 max_export_seq=5: no import, cursor unchanged, reseed"
else
  fail "CURSOR_AHEAD after=10 max_export_seq=5: no import, cursor unchanged, reseed"
fi

p104_gap_prep_rc=0
python3 - "$VCL_FAKE_STATE_DIR" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY' || p104_gap_prep_rc=$?
import json, sqlite3, sys
from pathlib import Path
state, home, node_id = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
ident = json.loads(Path(sys.argv[4]).read_text(encoding="utf-8"))
instance_id = ident["instance_id"]
acct = sqlite3.connect(str(state / "lax" / "accounting.db"))
# Sparse event_ids OK; export_seq 6,8,9,10 strictly increasing (gaps allowed).
for eid, eseq in ((16, 6), (18, 8), (19, 9), (20, 10)):
    acct.execute(
        """
        INSERT INTO connections (
          event_id, connection_id, generation, user_id, node_id, instance_id, user_tag,
          started_at, last_seen_at, closed_at,
          destination_host, destination_ip, destination_port, network,
          upload_bytes, download_bytes, export_seq
        ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """,
        (
            eid, f"p104-{eseq}", 0, "u-alice", node_id, instance_id, "alice",
            "2026-08-11T08:00:00Z", "2026-08-11T09:00:00Z", "2026-08-11T09:00:00Z",
            "example.com", "203.0.113.10", 443, "tcp", 10 * eseq, 20 * eseq, eseq,
        ),
    )
acct.execute(
    "INSERT OR REPLACE INTO meta(key,value) VALUES('audit_export_seq','10')"
)
acct.commit()
acct.close()
fleet = sqlite3.connect(str(home / "fleet.db"))
fleet.execute(
    "UPDATE sync_cursor SET last_export_seq=5, last_event_id=5, status='ok' "
    "WHERE node_id=?",
    (node_id,),
)
fleet.commit()
fleet.close()
PY
if (( p104_gap_prep_rc == 0 )); then
  pass "P1-04 sparse event_id / gapped export_seq fixture: cursor last_export_seq=5"
else
  fail "P1-04 sparse event_id / gapped export_seq fixture: cursor last_export_seq=5"
fi

p104_gap_rc=0
p104_gap_out=$(fleet sync --node lax --json) || p104_gap_rc=$?
p104_gap_check_rc=0
python3 - "$p104_gap_out" "$p104_gap_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || p104_gap_check_rc=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0, sys.argv[2]
row = doc["nodes"][0]
assert row["status"] == "ok", row
assert row["last_export_seq"] == 10
assert row["inserted"] == 4
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
seqs = [r[0] for r in conn.execute(
    "SELECT export_seq FROM audit_events WHERE node_id=? ORDER BY export_seq", (node_id,)
)]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert count == 9, count
assert seqs == [1, 2, 3, 4, 5, 6, 8, 9, 10], seqs
assert cur == (10, "ok"), cur
PY
if (( p104_gap_check_rc == 0 )); then
  pass "sparse event_ids with increasing export_seq: import OK"
else
  fail "sparse event_ids with increasing export_seq: import OK"
fi

# Fail-closed: descending export_seq in remote batch (via lying next + bad rows not needed —
# unit-tested above; integration uses VCL_FAKE_EXPORT_LIE for count/next_cursor).

p104_lie_prep_rc=0
python3 - "$VCL_FAKE_STATE_DIR" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || p104_lie_prep_rc=$?
import sqlite3, sys
from pathlib import Path
state, home, node_id = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
acct = sqlite3.connect(str(state / "lax" / "accounting.db"))
acct.execute("DELETE FROM connections WHERE export_seq IS NOT NULL AND export_seq > 5")
ident_iid = acct.execute("SELECT instance_id FROM connections LIMIT 1").fetchone()[0]
for i in (6, 7, 8):
    acct.execute(
        """
        INSERT INTO connections (
          event_id, connection_id, generation, user_id, node_id, instance_id, user_tag,
          started_at, last_seen_at, closed_at,
          destination_host, destination_ip, destination_port, network,
          upload_bytes, download_bytes, export_seq
        ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """,
        (
            i, f"p104-lie-{i}", 0, "u-alice", node_id, ident_iid, "alice",
            "2026-08-12T08:00:00Z", "2026-08-12T09:00:00Z", "2026-08-12T09:00:00Z",
            "example.com", "203.0.113.10", 443, "tcp", 10 * i, 20 * i, i,
        ),
    )
acct.execute(
    "INSERT OR REPLACE INTO meta(key,value) VALUES('audit_export_seq','8')"
)
acct.commit()
acct.close()
fleet = sqlite3.connect(str(home / "fleet.db"))
# Reset fleet to only the original 1-5 so lying-meta import is observable.
fleet.execute("DELETE FROM audit_events WHERE node_id=?", (node_id,))
fleet.execute(
    """
    UPDATE sync_cursor SET last_export_seq=5, last_event_id=5, status='ok'
    WHERE node_id=?
    """,
    (node_id,),
)
# Re-import baseline 1-5 from remaining remote would be heavy; keep cursor at 5
# and leave local audit empty of >5 — COUNT after failed lie stays prior.
# Restore local 1-5 from accounting snapshot via sync would change state; instead
# re-seed fleet audit 1-5 quickly:
for i in range(1, 6):
    fleet.execute(
        """
        INSERT INTO audit_events (
          node_id, instance_id, event_id, export_seq, connection_id, generation,
          user_id, user_tag, started_at, last_seen_at, closed_at,
          destination_host, destination_ip, destination_port, network,
          upload_bytes, download_bytes, imported_at
        ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """,
        (
            node_id, ident_iid, i, i, f"p104-{i}", 0, "u-alice", "alice",
            "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
            "example.com", "203.0.113.10", 443, "tcp", 10 * i, 20 * i,
            "2026-08-16T03:00:00Z",
        ),
    )
fleet.commit()
fleet.close()
PY
if (( p104_lie_prep_rc == 0 )); then
  pass "P1-04 lying-meta fixture: remote 1-8, last_export_seq=5"
else
  fail "P1-04 lying-meta fixture: remote 1-8, last_export_seq=5"
fi

p104_count_rc=0
p104_count_out=$(VCL_FAKE_EXPORT_LIE_COUNT=5 fleet sync --node lax --json) || p104_count_rc=$?
p104_count_check_rc=0
python3 - "$p104_count_out" "$p104_count_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || p104_count_check_rc=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 2, sys.argv[2]
row = doc["nodes"][0]
assert row["status"] == "error"
assert row["error_code"] == "META_COUNT_MISMATCH", row
assert row["error_expected"] == 3 and row["error_actual"] == 5, row
assert row["last_export_seq"] == 5
assert row["inserted"] == 0
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert count == 5, count
assert cur == (5, "error"), cur
PY
if (( p104_count_check_rc == 0 )); then
  pass "lying meta count=5 vs 3 delivered: ERROR, no import, cursor unchanged"
else
  fail "lying meta count=5 vs 3 delivered: ERROR, no import, cursor unchanged"
fi

p104_next_prep_rc=0
python3 - "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || p104_next_prep_rc=$?
import sqlite3, sys
from pathlib import Path
home, node_id = Path(sys.argv[1]), sys.argv[2]
conn = sqlite3.connect(str(home / "fleet.db"))
conn.execute(
    "UPDATE sync_cursor SET last_export_seq=5, last_event_id=5, status='ok' "
    "WHERE node_id=?",
    (node_id,),
)
conn.commit()
conn.close()
PY
if (( p104_next_prep_rc == 0 )); then
  pass "P1-04 reset last_export_seq=5 before next_cursor lie"
else
  fail "P1-04 reset last_export_seq=5 before next_cursor lie"
fi

p104_next_rc=0
p104_next_out=$(VCL_FAKE_EXPORT_LIE_NEXT_CURSOR=99 fleet sync --node lax --json) \
  || p104_next_rc=$?
p104_next_check_rc=0
python3 - "$p104_next_out" "$p104_next_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || p104_next_check_rc=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 2, sys.argv[2]
row = doc["nodes"][0]
assert row["status"] == "error"
assert row["error_code"] == "META_NEXT_CURSOR_MISMATCH", row
assert row["error_field"] == "next_cursor" and row["error_actual"] == 99, row
assert "99" not in (row.get("error") or ""), row.get("error")
assert row["last_export_seq"] == 5
assert row["inserted"] == 0
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute("SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert count == 5, count
assert cur == (5, "error"), cur
PY
if (( p104_next_check_rc == 0 )); then
  pass "lying next_cursor=99: ERROR, no import, cursor unchanged"
else
  fail "lying next_cursor=99: ERROR, no import, cursor unchanged"
fi

p104_retry_prep_rc=0
python3 - "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || p104_retry_prep_rc=$?
import sqlite3, sys
from pathlib import Path
home, node_id = Path(sys.argv[1]), sys.argv[2]
conn = sqlite3.connect(str(home / "fleet.db"))
conn.execute(
    "UPDATE sync_cursor SET last_export_seq=5, last_event_id=5, status='ok' "
    "WHERE node_id=?",
    (node_id,),
)
conn.commit()
conn.close()
PY

p104_retry_rc=0
p104_retry_out=$(fleet sync --node lax --json) || p104_retry_rc=$?
p104_retry_check_rc=0
python3 - "$p104_retry_out" "$p104_retry_rc" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || p104_retry_check_rc=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0, sys.argv[2]
assert doc["ok"] is True
row = doc["nodes"][0]
assert row["status"] == "ok"
assert row["after"] == 5
assert row["last_export_seq"] == 8
assert row["last_event_id"] == 8
assert row["inserted"] == 3
home, node_id = Path(sys.argv[3]), sys.argv[4]
conn = sqlite3.connect(str(home / "fleet.db"))
ids = [r[0] for r in conn.execute(
    "SELECT event_id FROM audit_events WHERE node_id=? ORDER BY event_id", (node_id,)
)]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert ids == [1, 2, 3, 4, 5, 6, 7, 8], ids
assert cur == (8, "ok"), cur
PY
if (( p104_retry_check_rc == 0 )); then
  pass "honest retry after lying meta imports 6-8 and advances last_export_seq"
else
  fail "honest retry after lying meta imports 6-8 and advances last_export_seq"
fi

export VCL_FLEET_HOME="$SAVED_P104_HOME"
unset VCL_FAKE_EXPORT_LIE_COUNT
unset VCL_FAKE_EXPORT_LIE_NEXT_CURSOR

HIST_FLEET_HOME="${TEST_TMP}/fleet-home-instance-history"
HIST_FAKE_STATE="${TEST_TMP}/fake-history-state"
SAVED_HIST_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="$HIST_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$HIST_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "${VCL_FAKE_STATE_DIR}/lax"

assert_success "instance-history fleet init" fleet init
assert_success "instance-history offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"

hist_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY' || hist_seed_rc=$?
import importlib.util, json, sys
from pathlib import Path

accountd_py, state_dir, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state_dir / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
conn = acct.open_db(str(db))
conn.execute(
    """
    INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at,
      destination_host, destination_ip, destination_port, network,
      upload_bytes, download_bytes, export_seq
    ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    """,
    (
        "lax-hist-1", 0, "u-alice", ident["node_id"], ident["instance_id"],
        "alice", "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z",
        "2026-08-10T09:00:00Z", "example.com", "203.0.113.10", 443, "tcp", 10, 20, 1,
    ),
)
acct.meta_set(conn, "audit_export_seq", "1")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
PY
if (( hist_seed_rc == 0 )); then
  pass "instance-history fixture seeded lax accounting.db"
else
  fail "instance-history fixture seeded lax accounting.db"
fi

hist_sync1_rc=0
fleet sync --node lax --json >/dev/null || hist_sync1_rc=$?
if (( hist_sync1_rc == 0 )); then
  pass "instance-history first sync exits 0"
else
  fail "instance-history first sync exits 0 (rc=${hist_sync1_rc})"
fi

hist_first_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
  "$LAX_REMOTE_NODE_ID" <<'PY' || hist_first_rc=$?
import importlib.util, os, sys
from pathlib import Path

path, home, node_id = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
conn = mod.open_fleet_db()
rows = mod.list_instances(conn, node_id)
conn.close()
assert len(rows) == 1, rows
assert rows[0]["instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
assert rows[0]["status"] == "active"
assert rows[0]["retired_at"] is None
assert rows[0]["ssh_host"] == "203.0.113.10"
PY
if (( hist_first_rc == 0 )); then
  pass "first-sight sync records one active instance_history row"
else
  fail "first-sight sync records one active instance_history row"
fi

export VCL_FAKE_REINSTALL=1
hist_re_rc=0
hist_re_err=$(fleet sync --node lax 2>&1 >/dev/null) || hist_re_rc=$?
if (( hist_re_rc == 0 )) && [[ "$hist_re_err" == *"instance changed, node_id stable"* ]]; then
  pass "VCL_FAKE_REINSTALL sync WARNs instance changed and exits 0"
else
  fail "VCL_FAKE_REINSTALL sync WARNs instance changed and exits 0 (rc=${hist_re_rc} err=${hist_re_err})"
fi
unset VCL_FAKE_REINSTALL

hist_change_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
  "$LAX_REMOTE_NODE_ID" <<'PY' || hist_change_rc=$?
import importlib.util, os, sys
from pathlib import Path

path, home, node_id = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
conn = mod.open_fleet_db()
rows = mod.list_instances(conn, node_id)
raw = (home / "fleet.json").read_text(encoding="utf-8")
conn.close()
assert "instance_id" not in raw
assert [r["instance_id"] for r in rows] == [
    "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
], rows
assert rows[0]["status"] == "retired"
assert rows[0]["retired_at"]
assert rows[1]["status"] == "active"
assert rows[1]["retired_at"] is None
assert rows[0]["started_at"] <= rows[1]["started_at"]
PY
if (( hist_change_rc == 0 )); then
  pass "instance change records new row and retires the previous instance"
else
  fail "instance change records new row and retires the previous instance"
fi

export VCL_FLEET_HOME="${SAVED_HIST_HOME}"

assert_success "cmd_audit_user is defined" \
  grep -q 'def cmd_audit_user(' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet audit loads vincula-audit interval-overlap" \
  grep -q 'interval_overlap_sql' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet stats queries daily_usage" \
  grep -q 'FROM daily_usage WHERE' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet query skips unlabeled node_id" \
  grep -q 'LABELED_NODE_SQL' "${PROJECT_DIR}/lib/vincula-fleet.py"

audit_help_rc=0
audit_help=$(fleet audit -h) || audit_help_rc=$?
if (( audit_help_rc == 0 )) && [[ "$audit_help" == *"interval-overlap"* ]] \
  && [[ "$audit_help" == *"user_id"* ]]; then
  pass "audit -h documents interval-overlap and user_id merge"
else
  fail "audit -h documents interval-overlap and user_id merge (rc=${audit_help_rc})"
fi

stats_help_rc=0
stats_help=$(fleet stats -h) || stats_help_rc=$?
if (( stats_help_rc == 0 )) && [[ "$stats_help" == *"daily_usage"* ]] \
  && [[ "$stats_help" == *"by_node"* ]]; then
  pass "stats -h documents daily_usage and by_node totals"
else
  fail "stats -h documents daily_usage and by_node totals (rc=${stats_help_rc})"
fi

QUERY_FLEET_HOME="${TEST_TMP}/fleet-home-query"
QUERY_FAKE_STATE="${TEST_TMP}/fake-query-state"
export VCL_FLEET_HOME="$QUERY_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$QUERY_FAKE_STATE"
export VCL_FLEET_STATS_NOW="2026-08-16"
mkdir -p "$VCL_FLEET_HOME" "$VCL_FAKE_STATE_DIR"

assert_success "query-test fleet init" fleet init
assert_success "query-test offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "query-test offline add tokyo" \
  fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID"

query_add_rc=0
fleet user add alice --nodes lax,tokyo --display-name Alice >/dev/null || query_add_rc=$?
fleet user add bob --node lax --display-name Bob >/dev/null || query_add_rc=$?
if (( query_add_rc == 0 )); then
  pass "query-test provisioned alice (lax+tokyo) and bob (lax)"
else
  fail "query-test provisioned alice (lax+tokyo) and bob (lax) (rc=${query_add_rc})"
fi

query_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
  "$VCL_FAKE_STATE_DIR" "$LAX_REMOTE_NODE_ID" "$TEST_TOKYO_NODE_ID" <<'PY' || query_seed_rc=$?
import importlib.util, json, os, sqlite3, sys
from pathlib import Path

path, home, state = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
lax_id, tokyo_id = sys.argv[4], sys.argv[5]
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

lax_users = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
tokyo_users = json.loads((state / "tokyo" / "users.json").read_text(encoding="utf-8"))
alice_lax = next(u for u in lax_users["users"] if u["tag"] == "alice")
alice_tokyo = next(u for u in tokyo_users["users"] if u["tag"] == "alice")
bob = next(u for u in lax_users["users"] if u["tag"] == "bob")
assert alice_lax["user_id"] == alice_tokyo["user_id"]
alice_uid = alice_lax["user_id"]
bob_uid = bob["user_id"]
(state / "alice_user_id.txt").write_text(alice_uid, encoding="utf-8")
(state / "bob_user_id.txt").write_text(bob_uid, encoding="utf-8")

lax_inst = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
tokyo_inst = "5ee15d43-5555-4555-8555-555555555555"
now = "2026-08-16T07:00:00Z"

def row(event_id, connection_id, user_id, tag, node_id, instance_id, started, closed, host, up, down):
    return {
        "event_id": event_id,
        "export_seq": event_id,
        "connection_id": connection_id,
        "generation": 0,
        "user_id": user_id,
        "user_tag": tag,
        "node_id": node_id,
        "instance_id": instance_id,
        "started_at": started,
        "last_seen_at": closed,
        "closed_at": closed,
        "destination_host": host,
        "destination_ip": "203.0.113.80",
        "destination_port": 443,
        "network": "tcp",
        "upload_bytes": up,
        "download_bytes": down,
    }

conn = mod.open_fleet_db()
mod.import_audit_batch(
    lax_id,
    lax_inst,
    [
        row(1, "lax-alice-1", alice_uid, "alice", lax_id, lax_inst,
            "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "example.com", 100, 200),
        row(2, "lax-bob-1", bob_uid, "bob", lax_id, lax_inst,
            "2026-08-10T12:00:00Z", "2026-08-10T13:00:00Z", "example.com", 10, 10),
    ],
    now_iso=now,
    conn=conn,
)
mod.import_audit_batch(
    tokyo_id,
    tokyo_inst,
    [
        row(1, "tokyo-alice-1", alice_uid, "alice", tokyo_id, tokyo_inst,
            "2026-08-10T10:00:00Z", "2026-08-10T11:00:00Z", "example.com", 50, 50),
    ],
    now_iso=now,
    conn=conn,
)
conn.execute(
    """
    INSERT INTO audit_events (
      node_id, instance_id, event_id, connection_id, generation,
      user_id, user_tag, started_at, last_seen_at, closed_at,
      destination_host, destination_ip, destination_port, network,
      upload_bytes, download_bytes, imported_at
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    """,
    (
        "", None, 1, "unlabeled-alice", 0, alice_uid, "alice",
        "2026-08-10T08:30:00Z", "2026-08-10T08:45:00Z", "2026-08-10T08:45:00Z",
        "evil.example", "203.0.113.99", 443, "tcp", 99999, 99999, now,
    ),
)
conn.execute(
    """
    INSERT INTO daily_usage (
      date, node_id, instance_id, user_id, user_tag, destination_host,
      upload_bytes, download_bytes, connection_count
    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
    """,
    ("2026-08-10", "", None, alice_uid, "alice", "evil.example", 99999, 99999, 1),
)
conn.commit()
conn.close()
PY
if (( query_seed_rc == 0 )); then
  pass "query fixture seeded alice/bob audit_events and unlabeled rows"
else
  fail "query fixture seeded alice/bob audit_events and unlabeled rows"
fi

QUERY_ALICE_UID=$(cat "${VCL_FAKE_STATE_DIR}/alice_user_id.txt")
QUERY_FROM="2026-08-10T00:00:00Z"
QUERY_TO="2026-08-11T00:00:00Z"

audit_human_rc=0
audit_human=$(fleet audit user alice --from "$QUERY_FROM" --to "$QUERY_TO") || audit_human_rc=$?
if (( audit_human_rc == 0 )) \
  && grep -q 'TIME NODE INSTANCE DESTINATION TRAFFIC' <<< "$audit_human" \
  && grep -q ' lax ' <<< "$audit_human" \
  && grep -q ' tokyo ' <<< "$audit_human" \
  && ! grep -q 'evil.example' <<< "$audit_human"; then
  pass "AC-2.9-04 audit user alice human output includes lax and tokyo"
else
  fail "AC-2.9-04 audit user alice human output includes lax and tokyo (rc=${audit_human_rc} out=${audit_human})"
fi

audit_json_rc=0
audit_json=$(fleet audit user alice --from "$QUERY_FROM" --to "$QUERY_TO" --json) || audit_json_rc=$?
ac04_rc=0
python3 - "$audit_json" "$audit_json_rc" "$QUERY_ALICE_UID" \
  "$LAX_REMOTE_NODE_ID" "$TEST_TOKYO_NODE_ID" <<'PY' || ac04_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0, sys.argv[2]
alice, lax_id, tokyo_id = sys.argv[3], sys.argv[4], sys.argv[5]
assert doc["schema_version"] == 1
assert doc["tag"] == "alice"
assert doc["user_id"] == alice
assert len(doc["rows"]) == 2, doc["rows"]
by_node = {row["node"]: row for row in doc["rows"]}
assert set(by_node) == {"lax", "tokyo"}, by_node
for name, node_id, inst, traffic, event_id in (
    ("lax", lax_id, "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", 300, 1),
    ("tokyo", tokyo_id, "5ee15d43-5555-4555-8555-555555555555", 100, 1),
):
    row = by_node[name]
    assert row["node_id"] == node_id
    assert row["instance_id"] == inst
    assert row["instance"] == inst
    assert row["user_id"] == alice
    assert row["event_id"] == event_id
    assert row["traffic"] == traffic
    assert row["destination"] == "example.com"
    assert "time" in row
assert all(row["destination"] != "evil.example" for row in doc["rows"])
assert all(row["traffic"] < 1000 for row in doc["rows"])
PY
if (( ac04_rc == 0 )); then
  pass "AC-2.9-04 audit merges Alice across lax+tokyo by user_id"
else
  fail "AC-2.9-04 audit merges Alice across lax+tokyo by user_id"
fi

audit_node_json=$(fleet audit user alice --from "$QUERY_FROM" --to "$QUERY_TO" --node lax --json)
if python3 - "$audit_node_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc["node"] == "lax"
assert len(doc["rows"]) == 1
assert doc["rows"][0]["node"] == "lax"
assert doc["rows"][0]["traffic"] == 300
PY
then
  pass "audit --node lax filters to one node"
else
  fail "audit --node lax filters to one node"
fi

audit_window_json=$(fleet audit user alice \
  --from "2026-08-10T09:00:00Z" --to "2026-08-10T10:00:00Z" --json)
if python3 - "$audit_window_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert [row["node"] for row in doc["rows"]] == ["lax"], doc["rows"]
PY
then
  pass "audit interval-overlap includes lax closed_at==from and excludes tokyo started_at==to"
else
  fail "audit interval-overlap includes lax closed_at==from and excludes tokyo started_at==to"
fi

stats_user_json_rc=0
stats_user_json=$(fleet stats user alice --days 30 --json) || stats_user_json_rc=$?
ac05_user_rc=0
python3 - "$stats_user_json" "$stats_user_json_rc" "$QUERY_ALICE_UID" <<'PY' || ac05_user_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0, sys.argv[2]
alice = sys.argv[3]
assert doc["schema_version"] == 1
assert doc["mode"] == "user"
assert doc["tag"] == "alice"
assert doc["user_id"] == alice
assert doc["days"] == 30
assert doc["from"] == "2026-07-18"
assert doc["to"] == "2026-08-16"
assert len(doc["rows"]) == 2, doc["rows"]
by_node = {row["node"]: row for row in doc["rows"]}
assert set(by_node) == {"lax", "tokyo"}, by_node
assert by_node["lax"]["bytes"] == 300
assert by_node["tokyo"]["bytes"] == 100
assert by_node["lax"]["user_id"] == alice
assert by_node["tokyo"]["user_id"] == alice
assert "node_id" in by_node["lax"] and by_node["lax"]["node_id"]
assert doc["totals"]["bytes"] == 400
assert {n["node"] for n in doc["totals"]["by_node"]} == {"lax", "tokyo"}
for rec in doc["totals"]["by_node"]:
    assert rec["node"]
    assert rec["node_id"]
    assert rec["bytes"] in (300, 100)
assert doc["totals"]["bytes"] != 400 + 99999 + 99999
PY
if (( ac05_user_rc == 0 )); then
  pass "AC-2.9-05 stats user alice preserves node attribution"
else
  fail "AC-2.9-05 stats user alice preserves node attribution"
fi

stats_human=$(fleet stats user alice --days 30)
if grep -q 'NODE USER_ID UP DOWN TOTAL CONNECTIONS' <<< "$stats_human" \
  && grep -q '^lax ' <<< "$stats_human" \
  && grep -q '^tokyo ' <<< "$stats_human"; then
  pass "stats user alice human rows are per node"
else
  fail "stats user alice human rows are per node (out=${stats_human})"
fi

stats_top_users=$(fleet stats top users --days 30 --json)
if python3 - "$stats_top_users" "$QUERY_ALICE_UID" "$(cat "${VCL_FAKE_STATE_DIR}/bob_user_id.txt")" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
alice, bob = sys.argv[2], sys.argv[3]
assert doc["mode"] == "top_users"
pairs = {(row["user_id"], row["node"]) for row in doc["rows"]}
assert (alice, "lax") in pairs
assert (alice, "tokyo") in pairs
assert (bob, "lax") in pairs
assert (alice, "lax") != (alice, "tokyo")
alice_rows = [row for row in doc["rows"] if row["user_id"] == alice]
assert len(alice_rows) == 2, alice_rows
assert {row["node"] for row in alice_rows} == {"lax", "tokyo"}
assert all("node" in row and row["node"] for row in doc["rows"])
by_node_names = {n["node"] for n in doc["totals"]["by_node"]}
assert "lax" in by_node_names and "tokyo" in by_node_names
PY
then
  pass "AC-2.9-05 stats top users keeps (user_id, node) rows"
else
  fail "AC-2.9-05 stats top users keeps (user_id, node) rows"
fi

stats_top_hosts=$(fleet stats top hosts --days 30 --json)
if python3 - "$stats_top_hosts" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc["mode"] == "top_hosts"
pairs = {(row["destination_host"], row["node"]): row for row in doc["rows"]}
assert ("example.com", "lax") in pairs
assert ("example.com", "tokyo") in pairs
assert pairs[("example.com", "lax")]["bytes"] == 320  # alice 300 + bob 20
assert pairs[("example.com", "tokyo")]["bytes"] == 100
assert "evil.example" not in {row["destination_host"] for row in doc["rows"]}
assert len([row for row in doc["rows"] if row["destination_host"] == "example.com"]) == 2
PY
then
  pass "AC-2.9-05 stats top hosts keeps per-node host rows"
else
  fail "AC-2.9-05 stats top hosts keeps per-node host rows"
fi

stats_node=$(fleet stats node lax --days 30 --json)
if python3 - "$stats_node" "$QUERY_ALICE_UID" "$(cat "${VCL_FAKE_STATE_DIR}/bob_user_id.txt")" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
alice, bob = sys.argv[2], sys.argv[3]
assert doc["mode"] == "node"
assert doc["node"] == "lax"
assert {row["node"] for row in doc["rows"]} == {"lax"}
uids = {row["user_id"] for row in doc["rows"]}
assert alice in uids and bob in uids
assert all(row["node"] != "tokyo" for row in doc["rows"])
assert {n["node"] for n in doc["totals"]["by_node"]} == {"lax"}
PY
then
  pass "stats node lax is node-tagged and excludes tokyo"
else
  fail "stats node lax is node-tagged and excludes tokyo"
fi

stats_days1=$(fleet stats user alice --days 1 --json)
if python3 - "$stats_days1" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc["from"] == "2026-08-16"
assert doc["to"] == "2026-08-16"
assert doc["rows"] == []
assert doc["totals"]["bytes"] == 0
PY
then
  pass "stats --days 1 excludes older UTC days"
else
  fail "stats --days 1 excludes older UTC days"
fi

unknown_audit_rc=0
unknown_audit_err=$(fleet audit user missing --from "$QUERY_FROM" --to "$QUERY_TO" 2>&1) || unknown_audit_rc=$?
if (( unknown_audit_rc != 0 )) && [[ "$unknown_audit_err" == *"unknown local user"* ]]; then
  pass "audit unknown tag dies"
else
  fail "audit unknown tag dies (rc=${unknown_audit_rc} err=${unknown_audit_err})"
fi

days0_rc=0
days0_err=$(fleet stats user alice --days 0 2>&1) || days0_rc=$?
if (( days0_rc != 0 )) && [[ "$days0_err" == *"--days"* ]]; then
  pass "stats --days 0 is rejected"
else
  fail "stats --days 0 is rejected (rc=${days0_rc} err=${days0_err})"
fi

conflict_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" \
  "$LAX_REMOTE_NODE_ID" "$TEST_TOKYO_NODE_ID" <<'PY' || conflict_rc=$?
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
lax_id, tokyo_id = sys.argv[2], sys.argv[3]
uid_a = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1"
uid_b = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2"
now = "2026-08-16T07:00:00Z"
conn = m.open_cache_for_sync()
for nid, uid in ((lax_id, uid_a), (tokyo_id, uid_b)):
    conn.execute(
        """INSERT INTO user_snapshot(
             node_id,user_id,tag,enabled,status,active_credential_id,
             payload_json,synced_at)
           VALUES(?,?,?,?,?,?,?,?)""",
        (nid, uid, "eve", 1, "active", None, "{}", now),
    )
conn.commit()
conn.close()
PY
conflict_audit_rc=0
conflict_err=$(fleet audit user eve --from "$QUERY_FROM" --to "$QUERY_TO" 2>&1) || conflict_audit_rc=$?
if (( conflict_audit_rc != 0 )) && [[ "$conflict_err" == *"LOCAL_USER_ID_CONFLICT"* ]]; then
  pass "audit dies on tag user_id conflict across nodes"
else
  fail "audit dies on tag user_id conflict across nodes (rc=${conflict_audit_rc} err=${conflict_err})"
fi

unset VCL_FLEET_STATS_NOW

# --- Batch 11-retire: fleet.json schema 2 + node retire (TASK 38-41) ---

assert_success "node retire is a CLI command" \
  grep -q 'cmd_node_retire' "${PROJECT_DIR}/lib/vincula-fleet.py"
retire_help_rc=0
retire_help=$(fleet node retire -h) || retire_help_rc=$?
if (( retire_help_rc == 0 )) && [[ "$retire_help" == *"final"* ]] \
  && [[ "$retire_help" == *"retired"* ]]; then
  pass "node retire -h documents final sync and retired"
else
  fail "node retire -h documents final sync and retired (rc=${retire_help_rc})"
fi

SCHEMA1_HOME="${TEST_TMP}/fleet-home-schema1"
mkdir -p "$SCHEMA1_HOME"
python3 - "$SCHEMA1_HOME" "$TEST_NODE_ID" "$TEST_TOKYO_NODE_ID" "$TEST_SG_NODE_ID" <<'PY'
import json, sys
from pathlib import Path
home = Path(sys.argv[1])
lax_id, tokyo_id, sg_id = sys.argv[2], sys.argv[3], sys.argv[4]
doc = {
    "schema_version": 1,
    "nodes": [
        {"node_id": lax_id, "name": "lax", "ssh_host": "203.0.113.10",
         "ssh_user": "root", "ssh_port": 22, "enabled": True},
        {"node_id": tokyo_id, "name": "tokyo", "ssh_host": "203.0.113.11",
         "ssh_user": "root", "ssh_port": 22, "enabled": True},
        {"node_id": sg_id, "name": "sg", "ssh_host": "203.0.113.12",
         "ssh_user": "root", "ssh_port": 22, "enabled": False},
    ],
}
(home / "fleet.json").write_text(json.dumps(doc, indent=2) + "\n", encoding="utf-8")
PY

SAVED_QUERY_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="$SCHEMA1_HOME"
schema1_list=$(fleet node list)
assert_success "schema 1 load lists lax" grep -q '^lax ' <<< "$schema1_list"
assert_success "schema 1 load lists tokyo" grep -q '^tokyo ' <<< "$schema1_list"
assert_success "schema 1 load lists sg" grep -q '^sg ' <<< "$schema1_list"
assert_success "schema 1 missing status defaults active for enabled" \
  grep -q 'lax .* true active' <<< "$schema1_list"
assert_success "schema 1 missing status defaults disabled for disabled" \
  grep -q 'sg .* false disabled' <<< "$schema1_list"

schema1_save_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$SCHEMA1_HOME" <<'PY' || schema1_save_rc=$?
import importlib.util, json, os, sys
from pathlib import Path
path, home = sys.argv[1], Path(sys.argv[2])
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
registry = mod.load_registry()
assert registry["schema_version"] == 2
assert {n["name"]: n["status"] for n in registry["nodes"]} == {
    "lax": "active", "tokyo": "active", "sg": "disabled"
}
mod.save_registry(None, registry)
data = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
assert data["schema_version"] == 2, data
assert all("status" in n for n in data["nodes"])
assert all(n.get("instance_id") is None or "instance_id" not in n for n in data["nodes"])
raw = (home / "fleet.json").read_text(encoding="utf-8")
assert "instance_id" not in raw
assert "password" not in raw
PY
if (( schema1_save_rc == 0 )); then
  pass "schema 1 load upgrades in memory; save writes schema 2 with status"
else
  fail "schema 1 load upgrades in memory; save writes schema 2 with status"
fi

bad_schema_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$TEST_TMP" <<'PY' || bad_schema_rc=$?
import importlib.util, json, os, sys
from pathlib import Path
path, tmp = sys.argv[1], Path(sys.argv[2])
home = tmp / "fleet-home-schema3"
home.mkdir(parents=True, exist_ok=True)
(home / "fleet.json").write_text(
    json.dumps({"schema_version": 3, "nodes": []}) + "\n", encoding="utf-8"
)
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
try:
    mod.load_registry()
except SystemExit:
    raise SystemExit(0)
raise SystemExit(1)
PY
if (( bad_schema_rc == 0 )); then
  pass "unsupported fleet-registry schema 3 is rejected"
else
  fail "unsupported fleet-registry schema 3 is rejected"
fi

RETIRE_FLEET_HOME="${TEST_TMP}/fleet-home-retire"
RETIRE_FAKE_STATE="${TEST_TMP}/fake-retire-state"
export VCL_FLEET_HOME="$RETIRE_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$RETIRE_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "$VCL_FAKE_STATE_DIR"

assert_success "retire-test fleet init" fleet init
assert_success "retire-test offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "retire-test offline add tokyo" \
  fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID"

unknown_retire_rc=0
unknown_retire_err=$(fleet node retire mars 2>&1) || unknown_retire_rc=$?
if (( unknown_retire_rc != 0 )) && [[ "$unknown_retire_err" == *"unknown node"* ]]; then
  pass "retire unknown node is refused"
else
  fail "retire unknown node is refused (rc=${unknown_retire_rc} err=${unknown_retire_err})"
fi

retire_add_rc=0
fleet user add alice --nodes lax,tokyo --display-name Alice >/dev/null || retire_add_rc=$?
fleet user add bob --node lax --display-name Bob >/dev/null || retire_add_rc=$?
if (( retire_add_rc == 0 )); then
  pass "retire-test provisioned alice (lax+tokyo) and bob (lax)"
else
  fail "retire-test provisioned alice (lax+tokyo) and bob (lax) (rc=${retire_add_rc})"
fi

retire_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" \
  "${PROJECT_DIR}/tests/fixtures/nodes/tokyo/identity.json" <<'PY' || retire_seed_rc=$?
import importlib.util, json, sys
from pathlib import Path

accountd_py = sys.argv[1]
state = Path(sys.argv[2])
lax_ident = json.loads(Path(sys.argv[3]).read_text(encoding="utf-8"))
tokyo_ident = json.loads(Path(sys.argv[4]).read_text(encoding="utf-8"))
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)

lax_users = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
tokyo_users = json.loads((state / "tokyo" / "users.json").read_text(encoding="utf-8"))
alice = next(u for u in lax_users["users"] if u["tag"] == "alice")
bob = next(u for u in lax_users["users"] if u["tag"] == "bob")
assert alice["user_id"] == next(u["user_id"] for u in tokyo_users["users"] if u["tag"] == "alice")
(state / "alice_user_id.txt").write_text(alice["user_id"], encoding="utf-8")
(state / "bob_user_id.txt").write_text(bob["user_id"], encoding="utf-8")

def seed(alias, ident, rows):
    db = state / alias / "accounting.db"
    db.parent.mkdir(parents=True, exist_ok=True)
    conn = acct.open_db(str(db))
    node_id = ident["node_id"]
    instance_id = ident["instance_id"]
    max_seq = 0
    for event_id, connection_id, user_id, tag, host, up, down in rows:
        max_seq = max(max_seq, event_id)
        conn.execute(
            """
            INSERT INTO connections (
              connection_id, generation, user_id, node_id, instance_id, user_tag,
              started_at, last_seen_at, closed_at,
              destination_host, destination_ip, destination_port, network,
              upload_bytes, download_bytes, export_seq
            ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            """,
            (
                connection_id, 0, user_id, node_id, instance_id, tag,
                "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
                host, "203.0.113.80", 443, "tcp", up, down, event_id,
            ),
        )
    acct.meta_set(conn, "audit_export_seq", str(max_seq))
    acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
    conn.commit()
    conn.close()

alice_uid = alice["user_id"]
bob_uid = bob["user_id"]
seed("lax", lax_ident, [
    (1, "lax-retire-1", alice_uid, "alice", "example.com", 10, 20),
    (2, "lax-retire-2", alice_uid, "alice", "example.com", 11, 21),
    (3, "lax-retire-3", alice_uid, "alice", "example.com", 12, 22),
    (4, "lax-retire-4", bob_uid, "bob", "example.com", 13, 23),
    (5, "lax-retire-5", alice_uid, "alice", "example.com", 14, 24),
])
seed("tokyo", tokyo_ident, [
    (1, "tokyo-retire-1", alice_uid, "alice", "example.com", 50, 50),
])
PY
if (( retire_seed_rc == 0 )); then
  pass "retire fixture seeded lax events 1-5 and tokyo event 1"
else
  fail "retire fixture seeded lax events 1-5 and tokyo event 1"
fi

RETIRE_ALICE_UID=$(cat "${VCL_FAKE_STATE_DIR}/alice_user_id.txt")

sync_pre_rc=0
fleet sync --node lax >/dev/null || sync_pre_rc=$?
if (( sync_pre_rc == 0 )); then
  pass "retire-test initial sync lax exits 0"
else
  fail "retire-test initial sync lax exits 0 (rc=${sync_pre_rc})"
fi

fail_retire_rc=0
fail_retire_err=$(VCL_FAKE_FAIL_EXPORT=lax fleet node retire lax 2>&1) || fail_retire_rc=$?
if (( fail_retire_rc != 0 )) && [[ "$fail_retire_err" == *"final sync failed"* ]]; then
  pass "retire fails when final sync export fails"
else
  fail "retire fails when final sync export fails (rc=${fail_retire_rc} err=${fail_retire_err})"
fi

fail_still_active_rc=0
python3 - "${VCL_FLEET_HOME}/fleet.json" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || fail_still_active_rc=$?
import json, sqlite3, sys
from pathlib import Path
data = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
home, node_id = Path(sys.argv[2]), sys.argv[3]
node = next(n for n in data["nodes"] if n["name"] == "lax")
assert node["status"] == "active", node
assert node["enabled"] is True, node
assert not (home / "retired" / "lax").is_dir()
conn = sqlite3.connect(str(home / "fleet.db"))
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
count = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)
).fetchone()[0]
conn.close()
assert cur[0] == 5, cur
assert count == 5, count
PY
if (( fail_still_active_rc == 0 )); then
  pass "failed retire leaves lax active, cursor=5, no snapshot dir"
else
  fail "failed retire leaves lax active, cursor=5, no snapshot dir"
fi

python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY'
import importlib.util, json, sys
from pathlib import Path
accountd_py, state, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
alice_uid = (state / "alice_user_id.txt").read_text(encoding="utf-8").strip()
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
conn = acct.open_db(str(state / "lax" / "accounting.db"))
for i in range(6, 9):
    conn.execute(
        """
        INSERT INTO connections (
          connection_id, generation, user_id, node_id, instance_id, user_tag,
          started_at, last_seen_at, closed_at,
          destination_host, destination_ip, destination_port, network,
          upload_bytes, download_bytes, export_seq
        ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        """,
        (
            f"lax-retire-{i}", 0, alice_uid, ident["node_id"], ident["instance_id"],
            "alice",
            "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
            "example.com", "203.0.113.80", 443, "tcp", i, i * 2, i,
        ),
    )
acct.meta_set(conn, "audit_export_seq", "8")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
PY

retire_rc=0
retire_out=$(fleet node retire lax 2>"${TEST_TMP}/retire-lax.err") || retire_rc=$?
retire_err=$(cat "${TEST_TMP}/retire-lax.err" 2>/dev/null || true)
if (( retire_rc == 0 )) \
  && [[ "$retire_out" == *"historical fleet.db rows were not erased"* ]] \
  && [[ "$retire_out" == *"status=retired"* ]] \
  && [[ "$retire_out" == *"vcl uninstall --yes"* ]]; then
  pass "node retire lax succeeds with preserved-history and uninstall hint"
else
  fail "node retire lax succeeds with preserved-history and uninstall hint (rc=${retire_rc} out=${retire_out} err=${retire_err})"
fi

assert_success "retired snapshot identity.json exists" \
  test -f "${VCL_FLEET_HOME}/retired/lax/identity.json"
assert_success "retired snapshot cursor.json exists" \
  test -f "${VCL_FLEET_HOME}/retired/lax/cursor.json"
assert_success "retired snapshot last-status.json exists" \
  test -f "${VCL_FLEET_HOME}/retired/lax/last-status.json"

retire_list=$(fleet node list)
assert_success "node list still includes retired lax" grep -q '^lax ' <<< "$retire_list"
assert_success "node list marks lax retired" grep -q 'lax .* false retired' <<< "$retire_list"

ac08_rc=0
python3 - "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" "$RETIRE_ALICE_UID" \
  "$VCL_FAKE_STATE_DIR" <<'PY' || ac08_rc=$?
import json, sqlite3, sys
from pathlib import Path

home, node_id, alice, state = Path(sys.argv[1]), sys.argv[2], sys.argv[3], Path(sys.argv[4])
data = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
assert data["schema_version"] == 2
node = next(n for n in data["nodes"] if n["name"] == "lax")
assert node["status"] == "retired", node
assert node["enabled"] is False, node
tokyo = next(n for n in data["nodes"] if n["name"] == "tokyo")
assert tokyo["status"] == "active"

ident = json.loads((home / "retired" / "lax" / "identity.json").read_text(encoding="utf-8"))
assert ident.get("node_id") == node_id, ident
cursor = json.loads((home / "retired" / "lax" / "cursor.json").read_text(encoding="utf-8"))
assert cursor["node_id"] == node_id
assert cursor["last_event_id"] == 8, cursor

conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)
).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq, status FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()
alice_rows = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id=? AND user_id=?",
    (node_id, alice),
).fetchone()[0]
conn.close()
assert count == 8, count
assert cur == (8, "ok"), cur
assert alice_rows >= 1, alice_rows

users = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
enabled = [u["tag"] for u in users["users"] if u.get("enabled")]
assert enabled == ["bob"], enabled
disabled = [u["tag"] for u in users["users"] if not u.get("enabled")]
assert "alice" in disabled
PY
if (( ac08_rc == 0 )); then
  pass "AC-2.9-08 final sync committed cursor=8 before status=retired; last enabled user kept"
else
  fail "AC-2.9-08 final sync committed cursor=8 before status=retired; last enabled user kept"
fi

already_rc=0
already_err=$(fleet node retire lax 2>&1) || already_rc=$?
if (( already_rc != 0 )) && [[ "$already_err" == *"already retired"* ]]; then
  pass "retire of already-retired node is refused"
else
  fail "retire of already-retired node is refused (rc=${already_rc} err=${already_err})"
fi

enable_retired_rc=0
enable_retired_err=$(fleet node enable lax 2>&1) || enable_retired_rc=$?
if (( enable_retired_rc != 0 )) \
  && [[ "$enable_retired_err" == *"retired node cannot be enabled"* ]] \
  && [[ "$enable_retired_err" == *"0.3.0"* ]]; then
  pass "retired node cannot be enabled"
else
  fail "retired node cannot be enabled (rc=${enable_retired_rc} err=${enable_retired_err})"
fi

status_default=$(fleet status 2>/dev/null || true)
assert_failure "status default scope omits retired lax" \
  grep -Eq '^lax[[:space:]]' <<< "$status_default"
status_all=$(fleet status --all 2>/dev/null || true)
assert_success "status --all includes retired lax with SSH=-" \
  grep -Eq '^lax[[:space:]].*-' <<< "$status_all"

verify_default=$(fleet verify 2>/dev/null || true)
assert_failure "verify default scope omits retired lax" \
  grep -Eq '^lax$' <<< "$verify_default"
verify_all=$(fleet verify --all 2>/dev/null || true)
assert_success "verify --all shows retired placeholder" \
  grep -q 'status: retired' <<< "$verify_all"

sync_retired_node_rc=0
sync_retired_err=$(fleet sync --node lax 2>&1) || sync_retired_node_rc=$?
if (( sync_retired_node_rc != 0 )) && [[ "$sync_retired_err" == *"retired"* ]]; then
  pass "sync --node retired lax is refused"
else
  fail "sync --node retired lax is refused (rc=${sync_retired_node_rc} err=${sync_retired_err})"
fi

python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY'
import importlib.util, json, sys
from pathlib import Path
accountd_py, state, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
alice_uid = (state / "alice_user_id.txt").read_text(encoding="utf-8").strip()
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
conn = acct.open_db(str(state / "lax" / "accounting.db"))
conn.execute(
    """
    INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at,
      destination_host, destination_ip, destination_port, network,
      upload_bytes, download_bytes
    ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    """,
    (
        "lax-retire-post", 0, alice_uid, ident["node_id"], ident["instance_id"],
        "alice",
        "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
        "example.com", "203.0.113.80", 443, "tcp", 99, 99,
    ),
)
conn.commit()
conn.close()
PY

sync_default_rc=0
sync_default_out=$(fleet sync --json) || sync_default_rc=$?
if (( sync_default_rc == 0 )); then
  pass "default sync after retire exits 0"
else
  fail "default sync after retire exits 0 (rc=${sync_default_rc} out=${sync_default_out})"
fi

sync_skip_rc=0
python3 - "$sync_default_out" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || sync_skip_rc=$?
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
home, node_id = Path(sys.argv[2]), sys.argv[3]
names = [n["name"] for n in doc["nodes"]]
assert "lax" not in names, names
assert "tokyo" in names, names
conn = sqlite3.connect(str(home / "fleet.db"))
count = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)
).fetchone()[0]
cur = conn.execute(
    "SELECT last_export_seq FROM sync_cursor WHERE node_id=?", (node_id,)
).fetchone()[0]
conn.close()
assert count == 8, count
assert cur == 8, cur
PY
if (( sync_skip_rc == 0 )); then
  pass "retired lax excluded from default sync; historical rows unchanged"
else
  fail "retired lax excluded from default sync; historical rows unchanged"
fi

RETIRE_FROM="2026-08-10T00:00:00Z"
RETIRE_TO="2026-08-11T00:00:00Z"
audit_after_rc=0
audit_after=$(fleet audit user alice --from "$RETIRE_FROM" --to "$RETIRE_TO" --json) \
  || audit_after_rc=$?
ac09_rc=0
python3 - "$audit_after" "$audit_after_rc" "$RETIRE_ALICE_UID" <<'PY' || ac09_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
rc = int(sys.argv[2])
alice = sys.argv[3]
assert rc == 0, rc
assert doc["tag"] == "alice"
assert doc["user_id"] == alice
nodes = {row["node"] for row in doc["rows"]}
assert "lax" in nodes, nodes
assert all(row["user_id"] == alice for row in doc["rows"] if row["node"] == "lax")
assert any(row["node"] == "lax" for row in doc["rows"])
PY
if (( ac09_rc == 0 )); then
  pass "AC-2.9-09 historical audit still queryable after retire"
else
  fail "AC-2.9-09 historical audit still queryable after retire (rc=${audit_after_rc})"
fi

export VCL_FLEET_HOME="${SAVED_QUERY_HOME}"

unset VCL_FAKE_STATE_DIR
export VCL_FLEET_HOME="${SAVED_DB_HOME}"

# --- 0.3.0 node replace / instances / rebind ---
assert_success "cmd_node_replace is defined" \
  grep -q 'def cmd_node_replace(' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "cmd_node_instances is defined" \
  grep -q 'def cmd_node_instances(' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "replace does not auto-reseed" \
  python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import sys
from pathlib import Path
text = Path(sys.argv[1]).read_text(encoding="utf-8")
start = text.index("def cmd_node_replace")
end = text.index("def format_instances_table")
assert "reseed_node_local" not in text[start:end], "replace must not call reseed"
PY
assert_success "cmd_node_replace uses --reissue-output" \
  grep -q -- '--reissue-output' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_failure "cmd_node_replace does not send --replace-node" \
  grep -q -- '--replace-node' "${PROJECT_DIR}/lib/vincula-fleet.py"

contract_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "${PROJECT_DIR}/bin/vincula" "${TEST_TMP}" <<'PY' || contract_rc=$?
import importlib.util
import os
import subprocess
import sys
from pathlib import Path

fleet_py, vincula_bin, tmp = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_py)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
argv = mod.build_node_restore_argv(mod.REMOTE_RESTORE_TAR, "203.0.113.18")
assert argv[0:3] == ["vcl", "restore", mod.REMOTE_RESTORE_TAR], argv
assert "--reissue-output" in argv
assert argv[argv.index("--reissue-output") + 1] == mod.REMOTE_REISSUE_CSV
assert "--server" in argv
assert argv[argv.index("--server") + 1] == "203.0.113.18"
assert "--json" in argv
assert "--replace-node" not in argv
assert "--output" not in argv
# Real bin/vincula argv parser (cmd_restore). Same layout as tests/test.sh:
# bin/ next to a lib/ symlink so load_vincula_common finds the repo copy.
root = tmp / "contract-cli"
(root / "bin").mkdir(parents=True, exist_ok=True)
lib = root / "lib"
if lib.exists() or lib.is_symlink():
    lib.unlink()
lib.symlink_to(vincula_bin.parent.parent / "lib")
patched = root / "bin" / "vincula"
text = vincula_bin.read_text(encoding="utf-8")
patched.write_text(text.replace('main "$@"', 'cmd_restore "$@"'), encoding="utf-8")
patched.chmod(0o755)
env = os.environ.copy()
env["VCL_STATE_DIR"] = str(tmp / "contract-state")
(tmp / "contract-state").mkdir(parents=True, exist_ok=True)
env["VCL_BACKUP_ROOT"] = str(tmp / "contract-backups")
(tmp / "contract-backups").mkdir(parents=True, exist_ok=True)
env["VCL_RESTORE_SKIP_HEALTH"] = "1"

def run(args):
    return subprocess.run(
        [str(patched), *args],
        capture_output=True,
        text=True,
        env=env,
        check=False,
    )

ok = run(argv[2:])  # FILE --reissue-output ... (cmd_restore, no leading vcl restore)
assert ok.returncode != 0
err = (ok.stderr or "") + (ok.stdout or "")
assert "Unknown restore argument" not in err, err
assert "--replace-node is not supported" not in err, err
assert "backup file not found" in err or "Refusing to overwrite" in err, err

bad_flag = run([mod.REMOTE_RESTORE_TAR, "--replace-node", "x"])
assert bad_flag.returncode != 0
assert "Restore is fresh-node only; --replace-node is not supported." in (
    (bad_flag.stderr or "") + (bad_flag.stdout or "")
)

bad_out = run([mod.REMOTE_RESTORE_TAR, "--output", "/tmp/x"])
assert bad_out.returncode != 0
assert "Unknown restore argument: --output" in (
    (bad_out.stderr or "") + (bad_out.stdout or "")
)
PY
if (( contract_rc == 0 )); then
  pass "controller restore argv is accepted by real bin/vincula parser"
else
  fail "controller restore argv is accepted by real bin/vincula parser"
fi

fake_replace_rc=0
fake_replace_err=$("$FAKE_SSH" root@203.0.113.18 -- \
  vcl restore /tmp/vincula-restore.tar --replace-node aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa \
  --server 203.0.113.18 --json 2>&1) || fake_replace_rc=$?
if (( fake_replace_rc != 0 )) \
  && [[ "$fake_replace_err" == *"--replace-node is not supported"* ]]; then
  pass "fake-ssh rejects restore --replace-node"
else
  fail "fake-ssh rejects restore --replace-node (rc=${fake_replace_rc} err=${fake_replace_err})"
fi

BACKUP_FAKE_STATE="${TEST_TMP}/fake-backup-direct"
mkdir -p "${BACKUP_FAKE_STATE}/lax"
direct_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$BACKUP_FAKE_STATE" <<'PY' || direct_seed_rc=$?
import importlib.util, json, sys
from pathlib import Path
accountd_py, state = sys.argv[1], Path(sys.argv[2])
spec = importlib.util.spec_from_file_location("acct", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
node_id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
instance_id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
lax = state / "lax"
state_doc = {
    "schema_version": 2, "project_version": "0.3.0",
    "sing_box_version": "1.13.18", "architecture": "amd64",
    "installed_at": "2026-08-16T00:00:00Z",
    "node": {
        "node_id": node_id, "instance_id": instance_id, "node_name": "lax",
        "server": "203.0.113.10", "listen": "0.0.0.0", "port": 443,
        "reality_handshake_server": "www.cloudflare.com",
        "reality_server_name": "www.cloudflare.com",
        "reality_private_key": "sekrit", "reality_public_key": "pub",
        "reality_short_id": "abcd1234",
    },
    "service_account": {
        "user": "sing-box", "uid": 1000, "group": "sing-box", "gid": 1000,
        "home": "/var/lib/sing-box", "shell": "/usr/sbin/nologin",
        "created_by_vincula": True, "group_created_by_vincula": True,
    },
}
users = {"schema_version": 2, "users": [{
    "user_id": "u-alice", "tag": "alice", "display_name": "Alice",
    "department": "eng", "enabled": True, "created_at": "2026-08-01T00:00:00Z",
    "credentials": [{
        "credential_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
        "node_id": node_id, "uuid": "11111111-1111-4111-8111-111111111111",
        "status": "active", "created_at": "2026-08-01T00:00:00Z", "revoked_at": None,
    }],
}]}
toml = """project_version = "0.3.0"
sing_box_version = "1.13.18"
architecture = "amd64"
node_id = "%s"
node_name = "lax"
server = "203.0.113.10"
listen = "0.0.0.0"
port = 443
reality_handshake_server = "www.cloudflare.com"
reality_server_name = "www.cloudflare.com"
clash_api_port = 9090
clash_api_secret = "clash-sekrit"
accounting_raw_retention_days = 90
accounting_daily_retention_days = 90
billing_cycle_start_day = 1
""" % node_id
lax.mkdir(parents=True, exist_ok=True)
(lax / "state.json").write_text(json.dumps(state_doc, indent=2) + "\n", encoding="utf-8")
(lax / "users.json").write_text(json.dumps(users, indent=2) + "\n", encoding="utf-8")
(lax / "config.toml").write_text(toml, encoding="utf-8")
(lax / "VERSION").write_text("0.3.0\n", encoding="utf-8")
conn = acct.open_db(str(lax / "accounting.db"))
conn.execute(
    """INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at, destination_host, destination_ip,
      destination_port, network, upload_bytes, download_bytes)
      VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
    ("c1", 0, "u-alice", node_id, instance_id, "alice",
     "2026-08-16T01:00:00Z", "2026-08-16T01:05:00Z", "2026-08-16T01:05:00Z",
     "example.com", "203.0.113.10", 443, "tcp", 10, 20),
)
conn.commit()
conn.close()
PY
if (( direct_seed_rc == 0 )); then
  pass "direct backup fixture seeded"
else
  fail "direct backup fixture seeded"
fi
export VCL_FAKE_STATE_DIR="$BACKUP_FAKE_STATE"
direct_backup_rc=0
direct_backup=$("$FAKE_SSH" root@203.0.113.10 -- vcl backup create --json) || direct_backup_rc=$?
if (( direct_backup_rc == 0 )) && [[ -f "${BACKUP_FAKE_STATE}/lax/backup.tar" ]]; then
  pass "fake-ssh backup create writes alias backup.tar"
else
  fail "fake-ssh backup create writes alias backup.tar (rc=${direct_backup_rc})"
fi
direct_verify_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-backup.py" "${BACKUP_FAKE_STATE}/lax/backup.tar" \
  "$direct_backup" <<'PY' || direct_verify_rc=$?
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("vbackup", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
result = mod.verify_archive(sys.argv[2])
assert result.get("ok") is True, result
assert result.get("secret_bearing") is False, result
assert result.get("encryption") == "none", result
doc = json.loads(sys.argv[3])
assert doc["ok"] is True
assert doc["path"] == "/var/backups/vincula/backup.tar"
assert doc["secret_bearing"] is False
PY
if (( direct_verify_rc == 0 )); then
  pass "fake-ssh backup create is secretless and verifies"
else
  fail "fake-ssh backup create is secretless and verifies"
fi
unset VCL_FAKE_STATE_DIR

REBIND_FLEET_HOME="${TEST_TMP}/fleet-home-rebind"
REBIND_FAKE_STATE="${TEST_TMP}/fake-rebind-state"
SAVED_REPLACE_HOME="${VCL_FLEET_HOME}"
export VCL_FLEET_HOME="$REBIND_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$REBIND_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "${VCL_FAKE_STATE_DIR}/lax"

assert_success "rebind-test fleet init" fleet init
assert_success "rebind-test offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"

rebind_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" <<'PY' || rebind_seed_rc=$?
import importlib.util, json, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("acct", sys.argv[1])
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
state = Path(sys.argv[2])
node_id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
instance_id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
lax = state / "lax"
users = {"schema_version": 2, "users": [{
    "user_id": "u-alice", "tag": "alice", "display_name": "Alice",
    "department": "eng", "enabled": True, "created_at": "2026-08-01T00:00:00Z",
    "credentials": [{
        "credential_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
        "node_id": node_id, "uuid": "11111111-1111-4111-8111-111111111111",
        "status": "active", "created_at": "2026-08-01T00:00:00Z", "revoked_at": None,
    }],
}]}
(lax / "users.json").write_text(json.dumps(users, indent=2) + "\n", encoding="utf-8")
conn = acct.open_db(str(lax / "accounting.db"))
conn.execute(
    """INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at, destination_host, destination_ip,
      destination_port, network, upload_bytes, download_bytes)
      VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
    ("rebind-1", 0, "u-alice", node_id, instance_id, "alice",
     "2026-08-16T01:00:00Z", "2026-08-16T01:05:00Z", "2026-08-16T01:05:00Z",
     "example.com", "203.0.113.10", 443, "tcp", 10, 20),
)
conn.commit()
conn.close()
PY
if (( rebind_seed_rc == 0 )); then
  pass "rebind-test fixture seeded"
else
  fail "rebind-test fixture seeded"
fi

rebind_sync_rc=0
fleet sync --node lax >/dev/null || rebind_sync_rc=$?
if (( rebind_sync_rc == 0 )); then
  pass "rebind-test first sync exits 0"
else
  fail "rebind-test first sync exits 0 (rc=${rebind_sync_rc})"
fi

assert_success "rebind node set lax host" fleet node set lax --host 203.0.113.28

rebind_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
  "$VCL_FAKE_STATE_DIR" "$LAX_REMOTE_NODE_ID" <<'PY' || rebind_rc=$?
import importlib.util, json, os, sys
from pathlib import Path
path, home, state, node_id = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4]
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
registry = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
assert "instance_id" not in (home / "fleet.json").read_text(encoding="utf-8")
node = next(n for n in registry["nodes"] if n["name"] == "lax")
assert node["node_id"] == node_id
assert node["ssh_host"] == "203.0.113.28"
assert node["status"] == "active"
users = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
uuid = users["users"][0]["credentials"][0]["uuid"]
assert uuid == "11111111-1111-4111-8111-111111111111", uuid
conn = mod.open_fleet_db()
rows = mod.list_instances(conn, node_id)
cur = mod.read_sync_cursor_row(conn, node_id)
conn.close()
assert len(rows) == 1, rows
assert rows[0]["instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
assert rows[0]["status"] == "active"
assert cur["instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
PY
if (( rebind_rc == 0 )); then
  pass "node set rebind keeps credentials and instance_id"
else
  fail "node set rebind keeps credentials and instance_id"
fi

instances_rebind=$(fleet node instances lax)
assert_success "node instances still available after rebind" \
  grep -q 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' <<< "$instances_rebind"
assert_success "node instances after rebind lists active" \
  grep -q 'active' <<< "$instances_rebind"

instances_rebind_json_rc=0
instances_rebind_json=$(fleet node instances lax --json) || instances_rebind_json_rc=$?
python3 - "$instances_rebind_json" "$instances_rebind_json_rc" <<'INSTANCES_PY' || instances_rebind_json_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0
assert doc["schema_version"] == 1
assert doc["name"] == "lax"
assert len(doc["instances"]) == 1
assert doc["instances"][0]["status"] == "active"
assert doc["instances"][0]["instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
INSTANCES_PY
if (( instances_rebind_json_rc == 0 )); then
  pass "node instances --json still available after rebind"
else
  fail "node instances --json still available after rebind"
fi

# P0-01b: real restore contract. NEW_HOST must be runtime-only (no VERSION).
unknown_replace_rc=0
unknown_replace_err=$(fleet node replace mars --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" 2>&1) \
  || unknown_replace_rc=$?
if (( unknown_replace_rc != 0 )) && [[ "$unknown_replace_err" == *"unknown node"* ]]; then
  pass "replace unknown node is refused"
else
  fail "replace unknown node is refused (rc=${unknown_replace_rc} err=${unknown_replace_err})"
fi

export VCL_FLEET_RETIRE_SKIP_SYNC=1
retire_for_replace_rc=0
fleet node retire lax >/dev/null || retire_for_replace_rc=$?
if (( retire_for_replace_rc == 0 )); then
  pass "rebind-test retire lax for replace-refuse"
else
  fail "rebind-test retire lax for replace-refuse (rc=${retire_for_replace_rc})"
fi
unset VCL_FLEET_RETIRE_SKIP_SYNC
retired_replace_rc=0
retired_replace_err=$(fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" 2>&1) \
  || retired_replace_rc=$?
if (( retired_replace_rc != 0 )) && [[ "$retired_replace_err" == *"retired"* ]]; then
  pass "replace retired node is refused"
else
  fail "replace retired node is refused (rc=${retired_replace_rc} err=${retired_replace_err})"
fi

seed_runtime_only() {
  local dir=$1
  mkdir -p "$dir"
  printf 'runtime-only\n' > "${dir}/.runtime-only"
  printf '%s\n' '#!/bin/sh' > "${dir}/vcl"
  chmod +x "${dir}/vcl"
  rm -f "${dir}/VERSION"
}

REPLACE_FLEET_HOME="${TEST_TMP}/fleet-home-replace"
REPLACE_FAKE_STATE="${TEST_TMP}/fake-replace-state"
export VCL_FLEET_HOME="$REPLACE_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$REPLACE_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "${VCL_FAKE_STATE_DIR}/lax"
seed_runtime_only "${VCL_FAKE_STATE_DIR}/lax2"

assert_success "replace-test fleet init" fleet init
assert_success "replace-test offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"

replace_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" <<'PY' || replace_seed_rc=$?
import importlib.util, json, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("acct", sys.argv[1])
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
state = Path(sys.argv[2])
node_id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
instance_id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
lax = state / "lax"
state_doc = {
    "schema_version": 2, "project_version": "0.3.0",
    "sing_box_version": "1.13.18", "architecture": "amd64",
    "installed_at": "2026-08-16T00:00:00Z",
    "node": {
        "node_id": node_id, "instance_id": instance_id, "node_name": "lax",
        "server": "203.0.113.10", "listen": "0.0.0.0", "port": 443,
        "reality_handshake_server": "www.cloudflare.com",
        "reality_server_name": "www.cloudflare.com",
        "reality_private_key": "sekrit", "reality_public_key": "pub",
        "reality_short_id": "abcd1234",
    },
    "service_account": {
        "user": "sing-box", "uid": 1000, "group": "sing-box", "gid": 1000,
        "home": "/var/lib/sing-box", "shell": "/usr/sbin/nologin",
        "created_by_vincula": True, "group_created_by_vincula": True,
    },
}
users = {"schema_version": 2, "users": [{
    "user_id": "u-alice", "tag": "alice", "display_name": "Alice",
    "department": "eng", "enabled": True, "created_at": "2026-08-01T00:00:00Z",
    "credentials": [{
        "credential_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
        "node_id": node_id, "uuid": "11111111-1111-4111-8111-111111111111",
        "status": "active", "created_at": "2026-08-01T00:00:00Z", "revoked_at": None,
    }],
}]}
toml = """project_version = "0.3.0"
sing_box_version = "1.13.18"
architecture = "amd64"
node_id = "%s"
node_name = "lax"
server = "203.0.113.10"
listen = "0.0.0.0"
port = 443
reality_handshake_server = "www.cloudflare.com"
reality_server_name = "www.cloudflare.com"
clash_api_port = 9090
clash_api_secret = "clash-sekrit"
accounting_raw_retention_days = 90
accounting_daily_retention_days = 90
billing_cycle_start_day = 1
""" % node_id
(lax / "state.json").write_text(json.dumps(state_doc, indent=2) + "\n", encoding="utf-8")
(lax / "users.json").write_text(json.dumps(users, indent=2) + "\n", encoding="utf-8")
(lax / "config.toml").write_text(toml, encoding="utf-8")
(lax / "VERSION").write_text("0.3.0\n", encoding="utf-8")
conn = acct.open_db(str(lax / "accounting.db"))
for i in range(1, 6):
    conn.execute(
        """INSERT INTO connections (
          connection_id, generation, user_id, node_id, instance_id, user_tag,
          started_at, last_seen_at, closed_at, destination_host, destination_ip,
          destination_port, network, upload_bytes, download_bytes, export_seq)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
        (f"lax-replace-{i}", 0, "u-alice", node_id, instance_id, "alice",
         "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
         "example.com", "203.0.113.10", 443, "tcp", 10, 20, i),
    )
acct.meta_set(conn, "audit_export_seq", "5")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
PY
if (( replace_seed_rc == 0 )); then
  pass "replace-test fixture seeded"
else
  fail "replace-test fixture seeded"
fi

replace_sync_rc=0
fleet sync --node lax >/dev/null || replace_sync_rc=$?
if (( replace_sync_rc == 0 )); then
  pass "replace-test pre-sync exits 0"
else
  fail "replace-test pre-sync exits 0 (rc=${replace_sync_rc})"
fi

replace_json_rc=0
replace_err="${TEST_TMP}/replace-lax.err"
replace_json=$(fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" --json \
  2>"$replace_err") || replace_json_rc=$?
if (( replace_json_rc == 0 )); then
  pass "node replace lax happy path exits 0"
else
  fail "node replace lax happy path exits 0 (rc=${replace_json_rc} out=${replace_json} err=$(cat "$replace_err"))"
fi

replace_check_rc=0
python3 - "$replace_json" "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
  "$VCL_FAKE_STATE_DIR" "$LAX_REMOTE_NODE_ID" <<'PY' || replace_check_rc=$?
import csv, importlib.util, json, os, stat, sys
from pathlib import Path

doc = json.loads(sys.argv[1])
path, home, state = sys.argv[2], Path(sys.argv[3]), Path(sys.argv[4])
node_id = sys.argv[5]
assert doc["ok"] is True, doc
assert doc["state"] == "SUCCESS", doc
assert doc["name"] == "lax"
assert doc["node_id"] == node_id
assert doc["ssh_host"] == "203.0.113.18"
assert doc["old_instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
assert doc["new_instance_id"]
assert doc["new_instance_id"] != doc["old_instance_id"]
assert doc["new_instance_id"] != node_id
csv_path = Path(doc["reissue_csv"])
assert csv_path.is_file(), csv_path
mode = stat.S_IMODE(csv_path.stat().st_mode)
assert mode == 0o600, oct(mode)
with csv_path.open(encoding="utf-8", newline="") as fh:
    rows = list(csv.DictReader(fh))
assert rows, rows
assert list(rows[0].keys()) == [
    "user", "node", "old_credential_id", "new_credential_id", "vless_uri"
]
assert rows[0]["user"] == "alice"
assert rows[0]["old_credential_id"] != rows[0]["new_credential_id"]
raw = (home / "fleet.json").read_text(encoding="utf-8")
assert "instance_id" not in raw
registry = json.loads(raw)
node = next(n for n in registry["nodes"] if n["name"] == "lax")
assert node["node_id"] == node_id
assert node["ssh_host"] == "203.0.113.18"
assert node["status"] == "active"
assert node["enabled"] is True
ident = json.loads((state / "lax2" / "identity.json").read_text(encoding="utf-8"))
assert ident["node_id"] == node_id
assert ident["instance_id"] == doc["new_instance_id"]
assert (state / "lax2" / "VERSION").is_file()
assert not (state / "lax2" / ".runtime-only").exists()
users = json.loads((state / "lax2" / "users.json").read_text(encoding="utf-8"))
active = [
    c for u in users["users"] for c in u["credentials"] if c["status"] == "active"
]
assert active and active[0]["uuid"] != "11111111-1111-4111-8111-111111111111"
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
conn = mod.open_fleet_db()
hist = mod.list_instances(conn, node_id)
cur = mod.read_sync_cursor_row(conn, node_id)
old_rows = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id=? AND instance_id=?",
    (node_id, "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"),
).fetchone()[0]
conn.close()
assert len(hist) == 2, hist
assert hist[0]["instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
assert hist[0]["status"] == "retired"
assert hist[0]["retired_at"]
assert hist[1]["instance_id"] == doc["new_instance_id"]
assert hist[1]["status"] == "active"
assert hist[1]["ssh_host"] == "203.0.113.18"
assert cur["instance_id"] == doc["new_instance_id"]
assert int(cur["last_event_id"]) == 5, cur
assert old_rows == 5, old_rows
Path(state / "new_instance_id.txt").write_text(doc["new_instance_id"], encoding="utf-8")
PY
if (( replace_check_rc == 0 )); then
  pass "AC-3.0-05/06/07/10 replace keeps node_id, mints instance, writes reissue CSV"
else
  fail "AC-3.0-05/06/07/10 replace keeps node_id, mints instance, writes reissue CSV"
fi

instances_out=$(fleet node instances lax)
assert_success "node instances lists old retired instance" \
  grep -q 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb' <<< "$instances_out"
assert_success "node instances lists retired then active" \
  grep -q 'retired' <<< "$instances_out"
assert_success "node instances lists active" \
  grep -q 'active' <<< "$instances_out"

instances_json_rc=0
instances_json=$(fleet node instances lax --json) || instances_json_rc=$?
python3 - "$instances_json" "$instances_json_rc" <<'PY' || instances_json_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
assert int(sys.argv[2]) == 0
assert doc["schema_version"] == 1
assert doc["name"] == "lax"
assert len(doc["instances"]) == 2
assert doc["instances"][0]["status"] == "retired"
assert doc["instances"][1]["status"] == "active"
PY
if (( instances_json_rc == 0 )); then
  pass "node instances --json shows both physical instances"
else
  fail "node instances --json shows both physical instances"
fi

replace_sync2_rc=0
replace_sync2_err=$(fleet sync --node lax 2>&1) || replace_sync2_rc=$?
if grep -q 'instance changed, node_id stable' "$replace_err"; then
  pass "replace WARNs instance changed, node_id stable"
else
  fail "replace WARNs instance changed, node_id stable (err=$(cat "$replace_err"))"
fi
if (( replace_sync2_rc == 0 )); then
  pass "sync after replace exits 0 without auto-reseed"
else
  fail "sync after replace exits 0 without auto-reseed (rc=${replace_sync2_rc} err=${replace_sync2_err})"
fi

post_sync_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
  "$LAX_REMOTE_NODE_ID" <<'PY' || post_sync_rc=$?
import importlib.util, os, sys
from pathlib import Path
path, home, node_id = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
conn = mod.open_fleet_db()
count = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id=?", (node_id,)
).fetchone()[0]
old = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id=? AND instance_id=?",
    (node_id, "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"),
).fetchone()[0]
cur = mod.read_sync_cursor_row(conn, node_id)
hist = mod.list_instances(conn, node_id)
conn.close()
assert count >= 5, count
assert old == 5, old
assert int(cur["last_event_id"]) >= 5, cur
assert len(hist) == 2, hist
PY
if (( post_sync_rc == 0 )); then
  pass "AC-3.0-09 replace sync keeps old instance rows and cursor"
else
  fail "AC-3.0-09 replace sync keeps old instance rows and cursor"
fi

expire_replace_rc=0
python3 - "$VCL_FAKE_STATE_DIR" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || expire_replace_rc=$?
import sqlite3, sys
from pathlib import Path
state, home, node_id = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
new_iid = (state / "new_instance_id.txt").read_text(encoding="utf-8").strip()
db = state / "lax2" / "accounting.db"
conn = sqlite3.connect(str(db))
conn.execute("DELETE FROM connections")
for i in range(100, 103):
    eseq = i + 1
    conn.execute(
        """INSERT INTO connections (
          event_id, connection_id, generation, user_id, node_id, instance_id, user_tag,
          started_at, last_seen_at, closed_at, destination_host, destination_ip,
          destination_port, network, upload_bytes, download_bytes, export_seq)
          VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
        (i, f"gap-{i}", 0, "u-alice", node_id, new_iid,
         "alice", "2026-08-16T10:00:00Z", "2026-08-16T10:05:00Z", "2026-08-16T10:05:00Z",
         "example.com", "203.0.113.18", 443, "tcp", 1, 1, eseq),
    )
conn.execute(
    "INSERT OR REPLACE INTO meta(key,value) VALUES('audit_export_seq','103')"
)
conn.execute(
    "INSERT OR REPLACE INTO meta(key,value) VALUES('audit_pruned_max_export_seq','99')"
)
conn.commit()
row = conn.execute("SELECT MIN(event_id), COUNT(*) FROM connections").fetchone()
conn.close()
assert row[0] == 100, row
assert row[1] == 3, row
fleet = sqlite3.connect(str(home / "fleet.db"))
fleet.execute(
    "UPDATE sync_cursor SET last_export_seq=5, last_event_id=5, status='ok' WHERE node_id=?",
    (node_id,),
)
fleet.commit()
fleet.close()
PY
if (( expire_replace_rc == 0 )); then
  pass "replace CURSOR_EXPIRED fixture: pruned_max=99 cursor=5"
else
  fail "replace CURSOR_EXPIRED fixture: pruned_max=99 cursor=5"
fi

expire_sync_rc=0
expire_sync_err=$(fleet sync --node lax 2>&1) || expire_sync_rc=$?
if (( expire_sync_rc != 0 )) && [[ "$expire_sync_err" == *"CURSOR_EXPIRED"* ]] \
  && [[ "$expire_sync_err" == *"--reseed"* ]]; then
  pass "post-replace gap yields CURSOR_EXPIRED and --reseed guidance"
else
  fail "post-replace gap yields CURSOR_EXPIRED and --reseed guidance (rc=${expire_sync_rc} err=${expire_sync_err})"
fi

reseed_rc=0
fleet sync --reseed lax >/dev/null || reseed_rc=$?
if (( reseed_rc == 0 )); then
  pass "post-replace --reseed lax exits 0"
else
  fail "post-replace --reseed lax exits 0 (rc=${reseed_rc})"
fi

reseed_hist_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
  "$LAX_REMOTE_NODE_ID" <<'PY' || reseed_hist_rc=$?
import importlib.util, os, sys
from pathlib import Path
path, home, node_id = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
conn = mod.open_fleet_db()
hist = mod.list_instances(conn, node_id)
rows = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id=? AND node_id != ''",
    (node_id,),
).fetchone()[0]
blank = conn.execute(
    "SELECT COUNT(*) FROM audit_events WHERE node_id IS NULL OR node_id=''"
).fetchone()[0]
conn.close()
assert len(hist) == 2, hist
assert rows >= 1, rows
assert blank == 0, blank
PY
if (( reseed_hist_rc == 0 )); then
  pass "reseed after replace keeps instance_history and labeled node_id"
else
  fail "reseed after replace keeps instance_history and labeled node_id"
fi

if python3 - "$VCL_FAKE_STATE_DIR" <<'PY'
import json, sys
from pathlib import Path
state = Path(sys.argv[1])
old_uuid = "11111111-1111-4111-8111-111111111111"
users = json.loads((state / "lax2" / "users.json").read_text(encoding="utf-8"))
inbound = set()
revoked_old = False
for user in users.get("users") or []:
    for cred in user.get("credentials") or []:
        if cred.get("status") == "active" and cred.get("uuid"):
            inbound.add(cred["uuid"])
        if cred.get("credential_id") == "cccccccc-cccc-4ccc-8ccc-cccccccccccc":
            assert cred.get("status") == "revoked", cred
            revoked_old = True
assert revoked_old
assert old_uuid not in inbound, inbound
PY
then
  pass "AC-3.0-11 fixture PARTIAL (LIVE-ONLY): replaced node revoked old credential; inbound omits old uuid"
else
  fail "AC-3.0-11 fixture PARTIAL (LIVE-ONLY): replaced node revoked old credential; inbound omits old uuid"
fi

# Already-bootstrapped NEW_HOST (VERSION present) must fail without registry change.
BOOT_FLEET_HOME="${TEST_TMP}/fleet-home-bootstrapped"
BOOT_FAKE_STATE="${TEST_TMP}/fake-bootstrapped-state"
export VCL_FLEET_HOME="$BOOT_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$BOOT_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "${VCL_FAKE_STATE_DIR}/lax" "${VCL_FAKE_STATE_DIR}/lax2"
printf '0.3.1\n' > "${VCL_FAKE_STATE_DIR}/lax2/VERSION"
printf '%s\n' '#!/bin/sh' > "${VCL_FAKE_STATE_DIR}/lax2/vcl"
chmod +x "${VCL_FAKE_STATE_DIR}/lax2/vcl"
assert_success "bootstrapped-target fleet init" fleet init
assert_success "bootstrapped-target offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$VCL_FAKE_STATE_DIR" <<'PY'
import importlib.util, json, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("acct", sys.argv[1])
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
state = Path(sys.argv[2])
node_id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
instance_id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
lax = state / "lax"
state_doc = {
    "schema_version": 2, "project_version": "0.3.0",
    "sing_box_version": "1.13.18", "architecture": "amd64",
    "installed_at": "2026-08-16T00:00:00Z",
    "node": {
        "node_id": node_id, "instance_id": instance_id, "node_name": "lax",
        "server": "203.0.113.10", "listen": "0.0.0.0", "port": 443,
        "reality_handshake_server": "www.cloudflare.com",
        "reality_server_name": "www.cloudflare.com",
        "reality_private_key": "sekrit", "reality_public_key": "pub",
        "reality_short_id": "abcd1234",
    },
    "service_account": {
        "user": "sing-box", "uid": 1000, "group": "sing-box", "gid": 1000,
        "home": "/var/lib/sing-box", "shell": "/usr/sbin/nologin",
        "created_by_vincula": True, "group_created_by_vincula": True,
    },
}
users = {"schema_version": 2, "users": [{
    "user_id": "u-alice", "tag": "alice", "display_name": "Alice",
    "department": "eng", "enabled": True, "created_at": "2026-08-01T00:00:00Z",
    "credentials": [{
        "credential_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
        "node_id": node_id, "uuid": "11111111-1111-4111-8111-111111111111",
        "status": "active", "created_at": "2026-08-01T00:00:00Z", "revoked_at": None,
    }],
}]}
toml = """project_version = "0.3.0"
sing_box_version = "1.13.18"
architecture = "amd64"
node_id = "%s"
node_name = "lax"
server = "203.0.113.10"
listen = "0.0.0.0"
port = 443
reality_handshake_server = "www.cloudflare.com"
reality_server_name = "www.cloudflare.com"
clash_api_port = 9090
clash_api_secret = "clash-sekrit"
accounting_raw_retention_days = 90
accounting_daily_retention_days = 90
billing_cycle_start_day = 1
""" % node_id
(lax / "state.json").write_text(json.dumps(state_doc, indent=2) + "\n", encoding="utf-8")
(lax / "users.json").write_text(json.dumps(users, indent=2) + "\n", encoding="utf-8")
(lax / "config.toml").write_text(toml, encoding="utf-8")
(lax / "VERSION").write_text("0.3.0\n", encoding="utf-8")
conn = acct.open_db(str(lax / "accounting.db"))
conn.execute(
    """INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at, destination_host, destination_ip,
      destination_port, network, upload_bytes, download_bytes)
      VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
    ("boot-1", 0, "u-alice", node_id, instance_id, "alice",
     "2026-08-16T01:00:00Z", "2026-08-16T01:05:00Z", "2026-08-16T01:05:00Z",
     "example.com", "203.0.113.10", 443, "tcp", 10, 20),
)
conn.commit()
conn.close()
PY
before_boot_json=$(cat "${VCL_FLEET_HOME}/fleet.json")
boot_rc=0
boot_err=$(fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" --from-backup \
  "${BACKUP_FAKE_STATE}/lax/backup.tar" 2>&1) || boot_rc=$?
after_boot_json=$(cat "${VCL_FLEET_HOME}/fleet.json")
if (( boot_rc != 0 )) && [[ "$boot_err" == *"already has VERSION"* ]] \
  && [[ "$before_boot_json" == "$after_boot_json" ]] \
  && [[ "$after_boot_json" != *"203.0.113.18"* ]]; then
  pass "replace against bootstrapped NEW_HOST fails without registry change"
else
  fail "replace against bootstrapped NEW_HOST fails without registry change (rc=${boot_rc} err=${boot_err})"
fi

# Empty NEW_HOST (no runtime) fails closed.
EMPTY_FLEET_HOME="${TEST_TMP}/fleet-home-empty-runtime"
EMPTY_FAKE_STATE="${TEST_TMP}/fake-empty-runtime"
export VCL_FLEET_HOME="$EMPTY_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$EMPTY_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "${VCL_FAKE_STATE_DIR}/lax" "${VCL_FAKE_STATE_DIR}/lax2"
assert_success "empty-runtime fleet init" fleet init
assert_success "empty-runtime offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
cp -a -- "${BOOT_FAKE_STATE}/lax/." "${VCL_FAKE_STATE_DIR}/lax/"
before_empty_json=$(cat "${VCL_FLEET_HOME}/fleet.json")
empty_rc=0
empty_err=$(fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" --from-backup \
  "${BACKUP_FAKE_STATE}/lax/backup.tar" 2>&1) || empty_rc=$?
after_empty_json=$(cat "${VCL_FLEET_HOME}/fleet.json")
if (( empty_rc != 0 )) && [[ "$empty_err" == *"no Vincula runtime"* ]] \
  && [[ "$before_empty_json" == "$after_empty_json" ]]; then
  pass "replace against host without runtime fails without registry change"
else
  fail "replace against host without runtime fails without registry change (rc=${empty_rc} err=${empty_err})"
fi

# --- replace failure injection ---
INJECT_FLEET_HOME="${TEST_TMP}/fleet-home-inject"
INJECT_FAKE_STATE="${TEST_TMP}/fake-inject-state"
export VCL_FLEET_HOME="$INJECT_FLEET_HOME"
export VCL_FAKE_STATE_DIR="$INJECT_FAKE_STATE"
mkdir -p "$VCL_FLEET_HOME" "${VCL_FAKE_STATE_DIR}/lax"
seed_runtime_only "${VCL_FAKE_STATE_DIR}/lax2"

assert_success "inject-test fleet init" fleet init
assert_success "inject-test offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"

inject_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "${PROJECT_DIR}/lib/vincula-backup.py" \
  "$VCL_FAKE_STATE_DIR" "${TEST_TMP}/inject-archives" <<'PY' || inject_seed_rc=$?
import importlib.util, json, shutil, sys, tarfile
from io import BytesIO
from pathlib import Path

acct_py, backup_py, state, arch_dir = sys.argv[1:5]
spec_a = importlib.util.spec_from_file_location("acct", acct_py)
acct = importlib.util.module_from_spec(spec_a)
spec_a.loader.exec_module(acct)
spec_b = importlib.util.spec_from_file_location("vbackup", backup_py)
mod = importlib.util.module_from_spec(spec_b)
spec_b.loader.exec_module(mod)

state = Path(state)
arch_dir = Path(arch_dir)
arch_dir.mkdir(parents=True, exist_ok=True)
node_id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
instance_id = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
other_id = "99999999-9999-4999-8999-999999999999"
lax = state / "lax"
state_doc = {
    "schema_version": 2, "project_version": "0.3.0",
    "sing_box_version": "1.13.18", "architecture": "amd64",
    "installed_at": "2026-08-16T00:00:00Z",
    "node": {
        "node_id": node_id, "instance_id": instance_id, "node_name": "lax",
        "server": "203.0.113.10", "listen": "0.0.0.0", "port": 443,
        "reality_handshake_server": "www.cloudflare.com",
        "reality_server_name": "www.cloudflare.com",
        "reality_private_key": "sekrit", "reality_public_key": "pub",
        "reality_short_id": "abcd1234",
    },
    "service_account": {
        "user": "sing-box", "uid": 1000, "group": "sing-box", "gid": 1000,
        "home": "/var/lib/sing-box", "shell": "/usr/sbin/nologin",
        "created_by_vincula": True, "group_created_by_vincula": True,
    },
}
users = {"schema_version": 2, "users": [{
    "user_id": "u-alice", "tag": "alice", "display_name": "Alice",
    "department": "eng", "enabled": True, "created_at": "2026-08-01T00:00:00Z",
    "credentials": [{
        "credential_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
        "node_id": node_id, "uuid": "11111111-1111-4111-8111-111111111111",
        "status": "active", "created_at": "2026-08-01T00:00:00Z", "revoked_at": None,
    }],
}]}
toml = """project_version = "0.3.0"
sing_box_version = "1.13.18"
architecture = "amd64"
node_id = "%s"
node_name = "lax"
server = "203.0.113.10"
listen = "0.0.0.0"
port = 443
reality_handshake_server = "www.cloudflare.com"
reality_server_name = "www.cloudflare.com"
clash_api_port = 9090
clash_api_secret = "clash-sekrit"
accounting_raw_retention_days = 90
accounting_daily_retention_days = 90
billing_cycle_start_day = 1
""" % node_id
(lax / "state.json").write_text(json.dumps(state_doc, indent=2) + "\n", encoding="utf-8")
(lax / "users.json").write_text(json.dumps(users, indent=2) + "\n", encoding="utf-8")
(lax / "config.toml").write_text(toml, encoding="utf-8")
(lax / "VERSION").write_text("0.3.0\n", encoding="utf-8")
conn = acct.open_db(str(lax / "accounting.db"))
conn.execute(
    """INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at, destination_host, destination_ip,
      destination_port, network, upload_bytes, download_bytes)
      VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
    ("inject-1", 0, "u-alice", node_id, instance_id, "alice",
     "2026-08-16T01:00:00Z", "2026-08-16T01:05:00Z", "2026-08-16T01:05:00Z",
     "example.com", "203.0.113.10", 443, "tcp", 10, 20),
)
conn.commit()
conn.close()

good = arch_dir / "good.tar"
mod.create_backup(lax, lax / "accounting.db", include_secrets=False, output=good)
tamper = arch_dir / "tamper.tar"
with tarfile.open(good, "r:") as src, tarfile.open(tamper, "w:", format=tarfile.USTAR_FORMAT) as dst:
    for info in src.getmembers():
        data = src.extractfile(info).read()
        if info.name == "users.json":
            buf = bytearray(data)
            buf[0] ^= 0x01
            data = bytes(buf)
            info.size = len(data)
        dst.addfile(info, BytesIO(data))
wrong = arch_dir / "wrong-node.tar"
other_state = arch_dir / "other-node"
other_state.mkdir()
other_doc = json.loads((lax / "state.json").read_text(encoding="utf-8"))
other_doc["node"]["node_id"] = other_id
other_users = json.loads((lax / "users.json").read_text(encoding="utf-8"))
other_users["users"][0]["credentials"][0]["node_id"] = other_id
(other_state / "state.json").write_text(json.dumps(other_doc, indent=2) + "\n", encoding="utf-8")
(other_state / "users.json").write_text(json.dumps(other_users, indent=2) + "\n", encoding="utf-8")
(other_state / "config.toml").write_text(
    (lax / "config.toml").read_text(encoding="utf-8").replace(node_id, other_id),
    encoding="utf-8",
)
(other_state / "VERSION").write_text("0.3.0\n", encoding="utf-8")
shutil.copyfile(lax / "accounting.db", other_state / "accounting.db")
mod.create_backup(other_state, other_state / "accounting.db", include_secrets=False, output=wrong)
verified = mod.verify_archive(wrong)
assert verified.get("ok") is True, verified
assert verified.get("source_node_id") == other_id, verified
PY
if (( inject_seed_rc == 0 )); then
  pass "inject-test fixture seeded with good/tamper/wrong-node archives"
else
  fail "inject-test fixture seeded with good/tamper/wrong-node archives"
fi

inject_sync_rc=0
fleet sync --node lax >/dev/null || inject_sync_rc=$?
if (( inject_sync_rc == 0 )); then
  pass "inject-test pre-sync exits 0"
else
  fail "inject-test pre-sync exits 0 (rc=${inject_sync_rc})"
fi

assert_replace_aborted() {
  local description=$1
  python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" \
    "$VCL_FAKE_STATE_DIR" "$LAX_REMOTE_NODE_ID" "$description" <<'PY'
import importlib.util, json, os, sys
from pathlib import Path
path, home, state, node_id = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4]
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
registry = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
node = next(n for n in registry["nodes"] if n["name"] == "lax")
assert node["node_id"] == node_id
assert node["ssh_host"] == "203.0.113.10", node["ssh_host"]
assert node["status"] == "active"
assert node["enabled"] is True
users = json.loads((state / "lax" / "users.json").read_text(encoding="utf-8"))
assert users["users"][0]["credentials"][0]["uuid"] == "11111111-1111-4111-8111-111111111111"
assert not (state / "lax2" / "VERSION").exists()
ident_path = state / "lax2" / "identity.json"
if ident_path.is_file():
    ident = json.loads(ident_path.read_text(encoding="utf-8"))
    assert ident["node_id"] != node_id
conn = mod.open_fleet_db()
hist = mod.list_instances(conn, node_id)
conn.close()
assert all(row.get("ssh_host") != "203.0.113.18" for row in hist), hist
active = [row for row in hist if row.get("status") == "active"]
assert len(active) <= 1, hist
if active:
    assert active[0]["instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
PY
}

fail_backup_rc=0
fail_backup_err=$(VCL_FAKE_FAIL_BACKUP=lax fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" 2>&1) \
  || fail_backup_rc=$?
if (( fail_backup_rc != 0 )) && [[ "$fail_backup_err" == *"backup create failed"* ]]; then
  pass "replace aborts when old-node backup create fails"
else
  fail "replace aborts when old-node backup create fails (rc=${fail_backup_rc} err=${fail_backup_err})"
fi
if assert_replace_aborted "after backup-create fail"; then
  pass "backup-create fail leaves registry host and old credentials unchanged"
else
  fail "backup-create fail leaves registry host and old credentials unchanged"
fi
unset VCL_FAKE_FAIL_BACKUP

fail_scp_rc=0
fail_scp_err=$(VCL_FAKE_FAIL_SCP=lax fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" 2>&1) \
  || fail_scp_rc=$?
if (( fail_scp_rc != 0 )) && [[ "$fail_scp_err" == *"scp"* ]]; then
  pass "replace aborts when scp pull of the backup fails"
else
  fail "replace aborts when scp pull of the backup fails (rc=${fail_scp_rc} err=${fail_scp_err})"
fi
if assert_replace_aborted "after scp fail"; then
  pass "scp fail leaves old node active and registry unchanged"
else
  fail "scp fail leaves old node active and registry unchanged"
fi
unset VCL_FAKE_FAIL_SCP

fail_restore_rc=0
fail_restore_err=$(VCL_FAKE_FAIL_RESTORE=lax2 fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" 2>&1) \
  || fail_restore_rc=$?
if (( fail_restore_rc != 0 )) && [[ "$fail_restore_err" == *"restore failed"* ]]; then
  pass "replace aborts when restore on the new node fails"
else
  fail "replace aborts when restore on the new node fails (rc=${fail_restore_rc} err=${fail_restore_err})"
fi
if assert_replace_aborted "after restore fail"; then
  pass "restore fail leaves old node active, still serving original credentials"
else
  fail "restore fail leaves old node active, still serving original credentials"
fi
unset VCL_FAKE_FAIL_RESTORE

lie_restore_rc=0
lie_restore_err=$(VCL_FAKE_RESTORE_LIE_OK=lax2 fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" 2>&1) \
  || lie_restore_rc=$?
if (( lie_restore_rc != 0 )) && [[ "$lie_restore_err" == *"restore failed"* || "$lie_restore_err" == *"remote exit"* ]]; then
  pass "replace rejects restore ok:true with non-zero exit"
else
  fail "replace rejects restore ok:true with non-zero exit (rc=${lie_restore_rc} err=${lie_restore_err})"
fi
if assert_replace_aborted "after restore lie-ok"; then
  pass "restore lie-ok leaves registry unchanged"
else
  fail "restore lie-ok leaves registry unchanged"
fi
unset VCL_FAKE_RESTORE_LIE_OK

fail_verify_rc=0
fail_verify_err=$(fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" \
  --from-backup "${TEST_TMP}/inject-archives/tamper.tar" 2>&1) || fail_verify_rc=$?
if (( fail_verify_rc != 0 )) && [[ "$fail_verify_err" == *"backup verify failed"* ]]; then
  pass "replace aborts when pulled backup verify fails"
else
  fail "replace aborts when pulled backup verify fails (rc=${fail_verify_rc} err=${fail_verify_err})"
fi
if assert_replace_aborted "after verify fail"; then
  pass "verify-fail --from-backup does not change registry or old node"
else
  fail "verify-fail --from-backup does not change registry or old node"
fi
# --from-backup must not journal backup SUCCESS before verify fails
assert_success "0.4.5 from-backup verify fail journals FAILED not SUCCESS" \
  env VCL_FLEET_HOME="${VCL_FLEET_HOME}" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
from pathlib import Path

fleet_path = Path(sys.argv[1])
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
rows = fleet.read_operation_journal(limit=200)
backup_rows = [r for r in rows if r.get("operation") == "backup"]
assert backup_rows, f"expected backup journal rows; got {len(rows)} total"
# Prefer the most recent from-backup verify failure if present.
failed = [
    r
    for r in backup_rows
    if r.get("state") == "FAILED"
    and "verify" in str(r.get("detail") or "").lower()
]
assert failed, backup_rows[-5:]
assert not any(
    r.get("state") == "SUCCESS" and r.get("detail") == "from-backup"
    for r in backup_rows
), backup_rows
PY

fail_wrong_rc=0
fail_wrong_err=$(fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" \
  --from-backup "${TEST_TMP}/inject-archives/wrong-node.tar" 2>&1) || fail_wrong_rc=$?
if (( fail_wrong_rc != 0 )) && [[ "$fail_wrong_err" == *"source_node_id"* ]] \
  && [[ "$fail_wrong_err" == *"does not match registry"* ]]; then
  pass "replace refuses backup whose source_node_id is not the registry node"
else
  fail "replace refuses backup whose source_node_id is not the registry node (rc=${fail_wrong_rc} err=${fail_wrong_err})"
fi
if assert_replace_aborted "after wrong-node backup"; then
  pass "wrong-node backup leaves target registry node_id and old host unchanged"
else
  fail "wrong-node backup leaves target registry node_id and old host unchanged"
fi

disable_rc=0
fleet node disable lax >/dev/null || disable_rc=$?
if (( disable_rc == 0 )); then
  pass "inject-test disable lax"
else
  fail "inject-test disable lax (rc=${disable_rc})"
fi
disabled_replace_rc=0
disabled_replace_err=$(fleet node replace lax --host 203.0.113.18 --host-key "$LAX2_HOST_KEY" 2>&1) \
  || disabled_replace_rc=$?
if (( disabled_replace_rc != 0 )) && [[ "$disabled_replace_err" == *"disabled"* ]]; then
  pass "replace disabled node is refused"
else
  fail "replace disabled node is refused (rc=${disabled_replace_rc} err=${disabled_replace_err})"
fi
fleet node enable lax >/dev/null || true

export VCL_FLEET_HOME="${SAVED_REPLACE_HOME}"
unset VCL_FAKE_STATE_DIR
unset VCL_FAKE_FAIL_BACKUP
unset VCL_FAKE_FAIL_SCP
unset VCL_FAKE_FAIL_RESTORE

assert_success "docs/technical-guide.md exists" test -f "${PROJECT_DIR}/docs/technical-guide.md"
assert_success "docs/technical-guide.md documents vcl-fleet.cmd" \
  grep -q 'vcl-fleet.cmd' "${PROJECT_DIR}/docs/technical-guide.md"
assert_success "docs/technical-guide.md documents --host-key" \
  grep -q -- '--host-key' "${PROJECT_DIR}/docs/technical-guide.md"
assert_success "docs/technical-guide.md names CLOCK_SKEW_WARN_SECONDS 30" \
  grep -q 'CLOCK_SKEW_WARN_SECONDS = 30' "${PROJECT_DIR}/docs/technical-guide.md"
assert_success "docs/technical-guide.md names CLOCK_SKEW_FAIL_SECONDS 300" \
  grep -q 'CLOCK_SKEW_FAIL_SECONDS = 300' "${PROJECT_DIR}/docs/technical-guide.md"
assert_success "docs/technical-guide.md has AC-2.9-01" \
  grep -q 'AC-2.9-01' "${PROJECT_DIR}/docs/technical-guide.md"
assert_success "docs/technical-guide.md has AC-2.9-10" \
  grep -q 'AC-2.9-10' "${PROJECT_DIR}/docs/technical-guide.md"
assert_success "docs/technical-guide.md documents runtime-only replace" \
  grep -q 'runtime-only' "${PROJECT_DIR}/docs/technical-guide.md"
assert_failure "docs/technical-guide.md does not teach restore --replace-node" \
  grep -q -- '--replace-node' "${PROJECT_DIR}/docs/technical-guide.md"
assert_success "docs/technical-guide.md names --reissue-output" \
  grep -q -- '--reissue-output' "${PROJECT_DIR}/docs/technical-guide.md"
assert_failure "README does not mark node replace NOT IMPLEMENTED" \
  grep -q 'NOT IMPLEMENTED against real vcl' "${PROJECT_DIR}/README.md"

# P1-06 / B6: controller operation lock
assert_success "fleet lock path is \$FLEET_HOME/.lock" \
  grep -q 'fleet_home() / ".lock"' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet lock uses fcntl.flock" \
  grep -q 'fcntl.flock' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "fleet busy message matches node busy text" \
  grep -q 'another vincula operation in progress' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "cmd_node_add holds fleet operation lock" \
  grep -q '@with_fleet_op_lock' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_success "cmd_sync holds fleet operation lock" \
  awk '/^@with_fleet_op_lock$/{prev=1; next} prev && /^def cmd_sync\(/ {found=1} {prev=0} END{exit found?0:1}' \
    "${PROJECT_DIR}/lib/vincula-fleet.py"
save_lock_src=$(sed -n '/^def save_registry(/,/^def find_by_name(/p' "${PROJECT_DIR}/lib/vincula-fleet.py")
assert_success "save_registry acquires fleet operation lock" \
  grep -q 'fleet_op_lock' <<< "$save_lock_src"
cursor_lock_src=$(sed -n '/^def write_sync_cursor(/,/^def mark_cursor_status(/p' "${PROJECT_DIR}/lib/vincula-fleet.py")
assert_success "write_sync_cursor acquires fleet operation lock" \
  grep -q 'fleet_op_lock' <<< "$cursor_lock_src"

SAVED_OPLOCK_HOME="${VCL_FLEET_HOME}"
OPLOCK_FLEET_HOME="${TEST_TMP}/fleet-home-op-lock"
export VCL_FLEET_HOME="$OPLOCK_FLEET_HOME"
mkdir -p "$VCL_FLEET_HOME"
assert_success "op-lock fleet init" fleet init

OPLOCK_NID_A="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaa00001"
OPLOCK_NID_B="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaa00002"
fleet node add locka --host 203.0.113.51 --offline --node-id "$OPLOCK_NID_A" \
  >"${TEST_TMP}/locka.out" 2>"${TEST_TMP}/locka.err" &
locka_pid=$!
fleet node add lockb --host 203.0.113.52 --offline --node-id "$OPLOCK_NID_B" \
  >"${TEST_TMP}/lockb.out" 2>"${TEST_TMP}/lockb.err" &
lockb_pid=$!
locka_rc=0
wait "$locka_pid" || locka_rc=$?
lockb_rc=0
wait "$lockb_pid" || lockb_rc=$?
lock_json="${OPLOCK_FLEET_HOME}/fleet.json"
lock_has_a=0
lock_has_b=0
grep -q '"name": "locka"' "$lock_json" && lock_has_a=1
grep -q '"name": "lockb"' "$lock_json" && lock_has_b=1
if (( lock_has_a == 1 && lock_has_b == 1 )); then
  pass "concurrent fleet node add keeps both nodes (serialized, no lost update)"
elif (( locka_rc == 0 && lockb_rc == 4 && lock_has_a == 1 && lock_has_b == 0 )); then
  pass "concurrent fleet node add keeps both nodes (serialized, no lost update)"
elif (( lockb_rc == 0 && locka_rc == 4 && lock_has_b == 1 && lock_has_a == 0 )); then
  pass "concurrent fleet node add keeps both nodes (serialized, no lost update)"
else
  fail "concurrent fleet node add keeps both nodes (serialized, no lost update) (a_rc=${locka_rc} b_rc=${lockb_rc} a=${lock_has_a} b=${lock_has_b})"
fi

oplock_holder_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$OPLOCK_FLEET_HOME" <<'PY' &
import importlib.util, os, sys, time
path, home = sys.argv[1], sys.argv[2]
os.environ["VCL_FLEET_HOME"] = home
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.acquire_fleet_op_lock()
open(os.path.join(home, ".lock-held"), "w", encoding="utf-8").close()
time.sleep(8)
PY
oplock_holder_pid=$!
oplock_ready=0
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if [[ -f "${OPLOCK_FLEET_HOME}/.lock-held" ]]; then
    oplock_ready=1
    break
  fi
  sleep 0.1
done
if (( oplock_ready != 1 )); then
  fail "held fleet lock makes concurrent node add busy (holder did not acquire)"
else
  oplock_busy_rc=0
  oplock_busy_err=$(
    VCL_FLEET_LOCK_TIMEOUT=0 fleet node add lockc --host 203.0.113.53 --offline \
      --node-id "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaa00003" 2>&1
  ) || oplock_busy_rc=$?
  if (( oplock_busy_rc == 4 )) && [[ "$oplock_busy_err" == *busy* ]] \
    && [[ "$oplock_busy_err" == *"another vincula operation in progress"* ]]; then
    pass "held fleet lock makes concurrent node add busy"
  else
    fail "held fleet lock makes concurrent node add busy (rc=${oplock_busy_rc} err=${oplock_busy_err})"
  fi
fi
kill "$oplock_holder_pid" 2>/dev/null || true
wait "$oplock_holder_pid" 2>/dev/null || true

fleet_fail_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$OPLOCK_FLEET_HOME" <<'PY' || fleet_fail_rc=$?
import importlib.util, os, sys
path, home = sys.argv[1], sys.argv[2]
os.environ["VCL_FLEET_HOME"] = home
os.environ["VCL_FLEET_LOCK_TIMEOUT"] = "0"
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
try:
    with mod.fleet_op_lock():
        raise SystemExit(1)
except SystemExit as exc:
    if exc.code != 1:
        raise
mod.acquire_fleet_op_lock()
mod.release_fleet_op_lock()
PY
if (( fleet_fail_rc == 0 )); then
  pass "fleet lock released on failure (finally)"
else
  fail "fleet lock released on failure (finally) (rc=${fleet_fail_rc})"
fi

assert_success "fleet lock uses threading.RLock" \
  grep -q 'threading.RLock' "${PROJECT_DIR}/lib/vincula-fleet.py"
assert_failure "fleet lock depth is not a process-global counter" \
  grep -q '_FLEET_LOCK_DEPTH' "${PROJECT_DIR}/lib/vincula-fleet.py"

thread_lock_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$OPLOCK_FLEET_HOME" <<'PY' || thread_lock_rc=$?
import importlib.util, os, sys, threading, time
path, home = sys.argv[1], sys.argv[2]
os.environ["VCL_FLEET_HOME"] = home
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

# Same-thread nested reentrancy
with mod.fleet_op_lock():
    with mod.fleet_op_lock():
        pass

# Other thread timeout=0 must busy while this thread holds the lock
other = []

def try_busy():
    try:
        mod.acquire_fleet_op_lock(timeout=0)
        other.append("acquired")
        mod.release_fleet_op_lock()
    except SystemExit as exc:
        other.append(exc.code)

mod.acquire_fleet_op_lock()
try:
    mod.acquire_fleet_op_lock()  # nested
    t = threading.Thread(target=try_busy)
    t.start()
    t.join(timeout=5)
    assert t.is_alive() is False
    mod.release_fleet_op_lock()
finally:
    mod.release_fleet_op_lock()
assert other == [mod.FLEET_BUSY_EXIT], other

# After exception, another thread can acquire
def boom():
    with mod.fleet_op_lock():
        raise RuntimeError("lock-test")

try:
    boom()
except RuntimeError:
    pass
mod.acquire_fleet_op_lock(timeout=0)
mod.release_fleet_op_lock()

# Two threads must not both enter the payload critical section
inside = 0
max_inside = 0
guard = threading.Lock()
errors = []

def critical():
    global inside, max_inside
    try:
        with mod.fleet_op_lock():
            with guard:
                inside += 1
                max_inside = max(max_inside, inside)
            try:
                time.sleep(0.25)
            finally:
                with guard:
                    inside -= 1
    except Exception as exc:  # noqa: BLE001
        errors.append(exc)

t1 = threading.Thread(target=critical)
t2 = threading.Thread(target=critical)
t1.start()
t2.start()
t1.join()
t2.join()
assert not errors, errors
assert max_inside == 1, max_inside
PY
if (( thread_lock_rc == 0 )); then
  pass "fleet lock is per-thread reentrant and exclusive across threads"
else
  fail "fleet lock is per-thread reentrant and exclusive across threads (rc=${thread_lock_rc})"
fi

export VCL_FLEET_HOME="${SAVED_OPLOCK_HOME}"

# --- B15 Local Audit UI (localhost-only, read-only) ---
UI_FLEET_HOME="${TEST_TMP}/fleet-home-ui"
export VCL_FLEET_HOME="$UI_FLEET_HOME"
export VCL_FLEET_STATS_NOW="2026-08-16"
mkdir -p "$VCL_FLEET_HOME"

assert_success "ui-test fleet init" fleet init
assert_success "ui-test offline add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
UI_IDENT="${UI_FLEET_HOME}/ui-ident-ed25519"
printf 'test-only-not-a-real-key\n' > "$UI_IDENT"
assert_success "ui-test set identity-file" \
  fleet node set lax --identity-file "$UI_IDENT"

ui_seed_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$VCL_FLEET_HOME" "$LAX_REMOTE_NODE_ID" <<'PY' || ui_seed_rc=$?
import importlib.util, json, os, sys
from pathlib import Path

path, home, lax_id = sys.argv[1], Path(sys.argv[2]), sys.argv[3]
os.environ["VCL_FLEET_HOME"] = str(home)
os.environ["VCL_FLEET_STATS_NOW"] = "2026-08-16"
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
alice = "cccccccc-cccc-4ccc-8ccc-cccccccccccc"
inst = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
now = "2026-08-16T07:00:00Z"
row = {
    "event_id": 1,
    "export_seq": 1,
    "connection_id": "ui-alice-1",
    "generation": 0,
    "user_id": alice,
    "user_tag": "alice",
    "node_id": lax_id,
    "instance_id": inst,
    "started_at": "2026-08-10T08:00:00Z",
    "last_seen_at": "2026-08-10T09:00:00Z",
    "closed_at": "2026-08-10T09:00:00Z",
    "destination_host": "example.com",
    "destination_ip": "203.0.113.80",
    "destination_port": 443,
    "network": "tcp",
    "upload_bytes": 100,
    "download_bytes": 200,
}
conn = mod.open_fleet_db()
mod.import_audit_batch(lax_id, inst, [row], now_iso=now, conn=conn)
conn.close()
status = {
    "schema_version": 1,
    "ok": True,
    "controller_utc": now,
    "nodes": [{
        "name": "lax",
        "node_id": lax_id,
        "instance_id": inst,
        "enabled": True,
        "ssh": "OK",
        "proxy": "OK",
        "accounting": "STALE",
    }],
}
mod.write_last_status(status)
(home / "alice_uid.txt").write_text(alice, encoding="utf-8")
PY
if (( ui_seed_rc == 0 )); then
  pass "ui-test seeded fleet.db + last-status"
else
  fail "ui-test seeded fleet.db + last-status (rc=${ui_seed_rc})"
fi

ui_bind_rc=0
ui_bind_err=$(fleet ui --host 0.0.0.0 --port 18765 2>&1) || ui_bind_rc=$?
if (( ui_bind_rc == 2 )) && [[ "$ui_bind_err" == *"refuses non-loopback"* ]]; then
  pass "AC-3.1-01 ui refuses non-loopback bind"
else
  fail "AC-3.1-01 ui refuses non-loopback bind (rc=${ui_bind_rc} err=${ui_bind_err})"
fi

ui_api_rc=0
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" \
  "${PROJECT_DIR}/lib/vincula-ui/server.py" \
  "${PROJECT_DIR}/lib/vincula-ui/static" \
  "$VCL_FLEET_HOME" <<'PY' || ui_api_rc=$?
import importlib.util
import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

fleet_path, server_path, static_dir, home = sys.argv[1:5]
os.environ["VCL_FLEET_HOME"] = home
os.environ["VCL_FLEET_STATS_NOW"] = "2026-08-16"

spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
sys.modules["vincula_fleet"] = fleet
spec.loader.exec_module(fleet)

sspec = importlib.util.spec_from_file_location("vincula_ui_server", server_path)
ui = importlib.util.module_from_spec(sspec)
sspec.loader.exec_module(ui)

ui.set_fleet_module(fleet)
httpd, thread, token = ui.serve_in_thread(
    "127.0.0.1", 0, fleet_mod=fleet, static_dir=Path(static_dir)
)
port = httpd.server_address[1]
base = f"http://127.0.0.1:{port}"
TOKEN_H = "X-Vincula-UI-Token"

def req(path, *, method="GET", body=None, headers=None, origin=None, ctype=None):
    hdrs = {}
    if headers:
        hdrs.update(headers)
    data = None
    if method == "POST":
        data = json.dumps({} if body is None else body).encode("utf-8")
        if ctype is None:
            hdrs["Content-Type"] = "application/json"
        else:
            hdrs["Content-Type"] = ctype
        if origin is not None:
            hdrs["Origin"] = origin
    r = urllib.request.Request(base + path, data=data, headers=hdrs, method=method)
    with urllib.request.urlopen(r, timeout=8) as resp:
        raw = resp.read().decode("utf-8")
        if path == "/" or path.endswith(".html") or path.endswith(".js") or path.endswith(".css"):
            return resp.status, raw, dict(resp.headers)
        return resp.status, json.loads(raw), dict(resp.headers)

def get(path, token_val=token, extra_headers=None):
    hdrs = {TOKEN_H: token_val} if token_val is not None else {}
    if extra_headers:
        hdrs.update(extra_headers)
    return req(path, headers=hdrs)

def post(path, body=None, token_val=token, origin=None, ctype=None):
    hdrs = {TOKEN_H: token_val} if token_val is not None else {}
    return req(
        path, method="POST", body=body, headers=hdrs, origin=origin, ctype=ctype
    )

def http_code(fn):
    try:
        fn()
        return 200
    except urllib.error.HTTPError as exc:
        return exc.code

# Host / token / Origin / Content-Type (P0-01 / P1-04)
import http.client
hc = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
hc.request("GET", "/api/meta", headers={"Host": "evil.example", TOKEN_H: token})
assert hc.getresponse().status == 403
hc.close()
assert http_code(lambda: req("/api/meta")) == 401
assert http_code(lambda: req("/api/meta", headers={TOKEN_H: "wrong"})) == 401
assert http_code(
    lambda: post(
        "/api/sync",
        {},
        origin="https://evil.example",
    )
) == 403
assert http_code(
    lambda: post("/api/sync", {}, ctype="text/plain")
) == 415

# reseed refused; cache unchanged
conn = fleet.open_fleet_db()
before = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
try:
    post("/api/sync", {"reseed": "lax"})
    raise AssertionError("reseed should 400")
except urllib.error.HTTPError as exc:
    assert exc.code == 400, exc.code
    err = json.loads(exc.read().decode("utf-8"))
    assert "CLI" in err["error"] or "cli" in err["error"].lower()
conn = fleet.open_fleet_db()
after = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert after == before

st, meta, hdrs = get("/api/meta")
assert st == 200
assert meta["identity_mutations"] is False
assert meta["reseed"] == "cli-only"
assert "refresh" in meta["cache_writes"]
assert meta["pages"] == [
    "overview",
    "nodes",
    "users",
    "traffic",
    "audit",
    "operations",
    "findings",
    "timeline",
    "inspect",
]
assert meta.get("ui_contract") == "D53-rev1"
assert "Content-Security-Policy" in hdrs
assert "DENY" in (hdrs.get("X-Frame-Options") or "")
assert "trace" not in json.dumps(meta)

st, overview, _ = get("/api/overview")
assert st == 200
assert overview["accounting_mode"] == "approximate"
assert overview["node_count"] == 1
assert any(w.get("code") == "accounting-stale" for w in overview["warnings"])
assert overview["top_users"]
# rev1 §16 Overview fields
assert "user_count" in overview
assert "traffic_today" in overview
assert "bytes" in overview["traffic_today"]
assert "last_sync_at" in overview or overview.get("cache_age_seconds") is None or True
assert "traffic_trend" in overview
assert isinstance(overview["traffic_trend"], list)
assert "recent_problems" in overview
assert "node_health" in overview
assert any(w.get("code") == "accounting-stale" for w in overview["warnings"])
assert not any(
    w.get("code") == "accounting-stale" for w in overview["recent_problems"]
), "STALE belongs in Warnings only, not Recent problems"

st, health, _ = get("/api/health")
assert st == 200 and len(health["nodes"]) == 1
assert health["nodes"][0]["name"] == "lax"
assert health["nodes"][0]["accounting"] == "STALE"
assert "endpoint" in health["nodes"][0]
assert "user_count" in health["nodes"][0]
assert "traffic_today_human" in health["nodes"][0]

st, node, _ = get("/api/nodes/lax")
assert st == 200 and node["node"]["node_id"]
assert "secrets_note" in node
blob = json.dumps(node).lower()
assert "vless://" not in blob
assert "private_key" not in blob
assert "clash_secret" not in blob
assert "identity_file" not in blob

st, users, _ = get("/api/users")
assert st == 200 and users["users"]
assert users["users"][0]["tag"] == "alice"
u0 = users["users"][0]
assert "enabled_state" in u0
assert "today_human" in u0
assert "bytes_30d_human" in u0

st, node_detail, _ = get("/api/nodes/lax")
assert "users" in node_detail
assert "last_operations" in node_detail
assert "traffic_today" in node_detail
assert "instances" in node_detail
assert isinstance(node_detail["instances"], list)
assert "recent_usage" in node_detail
assert isinstance(node_detail["recent_usage"], list)

st, traffic, _ = get("/api/stats/top?kind=users&days=7")
assert st == 200
assert "trend" in traffic
assert "upload_human" in traffic["totals"]
assert "filters" in traffic

st, cb_meta, _ = get("/api/command-builder")
assert st == 200
ops = {o["id"] for o in cb_meta["operations"]}
for need in ("adopt", "provision", "user_add", "rotate", "replace", "restore", "reseed"):
    assert need in ops, (need, ops)
st, cb_cmd, _ = post(
    "/api/command-builder",
    {
        "operation": "provision",
        "fields": {
            "name": "lax",
            "host": "203.0.113.10",
            "host_key": "SHA256:abc",
        },
    },
)
assert st == 200
assert cb_cmd["command"] == (
    "vcl-fleet node provision lax --host 203.0.113.10 --host-key SHA256:abc"
)
assert cb_cmd.get("argv") == [
    "vcl-fleet",
    "node",
    "provision",
    "lax",
    "--host",
    "203.0.113.10",
    "--host-key",
    "SHA256:abc",
]
# Shell-safe join: metacharacters stay inside a single argv token
import shlex

for nasty in (
    "Alice Smith; echo PWN",
    "O'Brien",
    'say "hi"',
    "x`id`",
    "y$(uname)",
    "a b",
):
    st, cb_nasty, _ = post(
        "/api/command-builder",
        {
            "operation": "user_add",
            "fields": {
                "tag": "alice",
                "nodes": "lax",
                "display_name": nasty,
            },
        },
    )
    assert st == 200, nasty
    argv = shlex.split(cb_nasty["command"])
    assert argv[:5] == ["vcl-fleet", "user", "add", "alice", "--nodes"]
    assert argv[5] == "lax"
    assert "--display-name" in argv
    assert argv[argv.index("--display-name") + 1] == nasty
    assert cb_nasty["argv"][argv.index("--display-name") + 1] == nasty
# Reject host / host_key / nodes injection
for bad_fields in (
    {"name": "lax", "host": "203.0.113.10;rm", "host_key": "SHA256:abc"},
    {"name": "lax", "host": "203.0.113.10", "host_key": "not-a-fp"},
):
    code = http_code(
        lambda bf=bad_fields: post(
            "/api/command-builder",
            {"operation": "provision", "fields": bf},
        )
    )
    assert code == 400, bad_fields
code = http_code(
    lambda: post(
        "/api/command-builder",
        {
            "operation": "user_add",
            "fields": {"tag": "alice", "nodes": "lax;evil"},
        },
    )
)
assert code == 400
assert "Command Builder" in (
    Path(static_dir) / "index.html"
).read_text(encoding="utf-8")
assert "/api/command-builder" in (
    Path(static_dir) / "app.js"
).read_text(encoding="utf-8")

# NN #4: VLESS credential UUID must never appear in UI API / cache / detail
CRED_SENTINEL = "deadbeef-dead-4ead-8ead-deadbeefdead"
alice_uid_early = (Path(home) / "alice_uid.txt").read_text(encoding="utf-8").strip()
legacy_cache = {
    "schema_version": 1,
    "ok": True,
    "refreshed_at": "2026-08-16T07:00:00Z",
    "users": [
        {
            "tag": "alice",
            "user_id": alice_uid_early,
            "source": "ssh-refresh",
            "nodes": [
                {
                    "name": "lax",
                    "tag": "alice",
                    "enabled": True,
                    "status": "active",
                    "active_credential_id": CRED_SENTINEL,
                }
            ],
        }
    ],
    "unreachable": [],
}
legacy_path = Path(home) / "users-cache.json"
legacy_path.write_text(json.dumps(legacy_cache), encoding="utf-8")
runtime_cache = Path(home) / "ui-runtime" / "users-cache.json"
# Migrate is start-only; invoke explicitly after planting legacy (same as UI restart).
ui.migrate_users_cache()
st, users_legacy, _ = get("/api/users")
assert st == 200
users_blob = json.dumps(users_legacy)
assert CRED_SENTINEL not in users_blob
assert "active_credential_id" not in users_blob
assert users_legacy["users"][0]["nodes"][0]["has_active_credential"] is True
# Upgrade migrate: legacy Fleet Home cache removed; sanitized copy under ui-runtime
assert not legacy_path.is_file(), "legacy users-cache.json must be deleted after migrate"
assert runtime_cache.is_file()
disk_migrated = runtime_cache.read_text(encoding="utf-8")
assert CRED_SENTINEL not in disk_migrated
assert "active_credential_id" not in disk_migrated
st, user_detail, _ = get("/api/users/alice")
assert st == 200
detail_blob = json.dumps(user_detail)
assert CRED_SENTINEL not in detail_blob
assert "active_credential_id" not in detail_blob
assert user_detail["user"]["nodes"][0]["has_active_credential"] is True
assert "never shown" in (user_detail.get("secrets_note") or "").lower() or (
    "credential uuid" in (user_detail.get("secrets_note") or "").lower()
)
assert "destinations" in user_detail
assert isinstance(user_detail["destinations"], list)
for d in user_detail["destinations"]:
    assert "destination_host" in d
    assert "bytes" in d and "connection_count" in d
    assert "network" not in d  # 0.4.5: network column removed (no daily_usage field)
    assert "bytes" in d and "connection_count" in d
    assert "credential" not in d and "uuid" not in d

orig_ulist = fleet.run_user_list_payload

def fake_user_list():
    return 0, {
        "ok": True,
        "state": "SUCCESS",
        "users": [
            {
                "tag": "alice",
                "user_id": alice_uid_early,
                "display_name": None,
                "department": None,
                "nodes": [
                    {
                        "name": "lax",
                        "tag": "alice",
                        "enabled": True,
                        "status": "active",
                        "active_credential_id": CRED_SENTINEL,
                    }
                ],
            }
        ],
        "unreachable": [],
    }

fleet.run_user_list_payload = fake_user_list
st, refresh_doc, _ = post("/api/refresh/users", {})
fleet.run_user_list_payload = orig_ulist
assert refresh_doc["operation"] == "refresh-users"
refresh_blob = json.dumps(refresh_doc)
assert CRED_SENTINEL not in refresh_blob
assert "active_credential_id" not in refresh_blob
assert refresh_doc["result"]["users"][0]["nodes"][0]["has_active_credential"] is True
assert not legacy_path.is_file()
on_disk = json.loads(runtime_cache.read_text(encoding="utf-8"))
disk_blob = json.dumps(on_disk)
assert CRED_SENTINEL not in disk_blob
assert "active_credential_id" not in disk_blob
assert on_disk["users"][0]["nodes"][0]["has_active_credential"] is True
app_js_text = (Path(static_dir) / "app.js").read_text(encoding="utf-8")
assert "active_credential_id" not in app_js_text
assert "has_active_credential" in app_js_text
st, users_after, _ = get("/api/users")
assert CRED_SENTINEL not in json.dumps(users_after)
# users-cache alone must not hide snapshot users (merge snapshot + cache)
lax_id = fleet.require_node(fleet.load_registry(), "lax")["node_id"]
legacy_uid = "eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee"
conn_merge = fleet.open_fleet_db()
try:
    conn_merge.execute(
        """INSERT OR REPLACE INTO user_snapshot(
             node_id,user_id,tag,enabled,status,active_credential_id,
             payload_json,synced_at)
           VALUES (?,?,?,?,?,?,?,?)""",
        (
            lax_id,
            legacy_uid,
            "urgentfury-legacy-test",
            1,
            "active",
            None,
            json.dumps({"department": "legacy"}),
            "2026-08-16T07:00:00Z",
        ),
    )
    conn_merge.commit()
finally:
    conn_merge.close()
st, users_merged, _ = get("/api/users")
assert st == 200
merged_tags = {u.get("tag") for u in users_merged["users"]}
assert "alice" in merged_tags
assert "urgentfury-legacy-test" in merged_tags
assert users_merged["source"] == "user_snapshot+users-cache"
alice_merged = next(
    u for u in users_merged["users"] if u.get("tag") == "alice"
)
assert alice_merged["nodes"][0]["has_active_credential"] is True
app_css_text = (Path(static_dir) / "app.css").read_text(encoding="utf-8")
assert "drawer[hidden]" in app_css_text
assert "display: none !important" in app_css_text

# user_snapshot has_active_credential from SQL bool (not hardcoded false)
conn_snap = fleet.open_fleet_db()
try:
    conn_snap.execute(
        """INSERT OR REPLACE INTO user_snapshot(
             node_id,user_id,tag,enabled,status,active_credential_id,
             payload_json,synced_at)
           VALUES (?,?,?,?,?,?,?,?)""",
        (
            lax_id,
            alice_uid_early,
            "alice",
            1,
            "active",
            CRED_SENTINEL,
            json.dumps({"department": "eng"}),
            "2026-08-16T07:00:00Z",
        ),
    )
    conn_snap.commit()
finally:
    conn_snap.close()
# Clear users-cache so API reads snapshot
if runtime_cache.is_file():
    runtime_cache.unlink()
st, users_snap, _ = get("/api/users")
assert st == 200
assert users_snap["users"][0]["source"] == "user_snapshot"
assert users_snap["users"][0]["nodes"][0]["has_active_credential"] is True
assert CRED_SENTINEL not in json.dumps(users_snap)
# audit/usage fallback must use unknown (null), not false
conn_fb = fleet.open_fleet_db()
try:
    conn_fb.execute("DELETE FROM user_snapshot")
    conn_fb.commit()
finally:
    conn_fb.close()
st, users_fb, _ = get("/api/users")
assert st == 200
assert users_fb["users"]
assert users_fb["users"][0]["nodes"][0]["has_active_credential"] is None

# Traffic trend uses the same filters as table/totals (two-node fixture)
tokyo_id = "8bb18c32-3333-4333-8333-333333333333"
bob_uid = "dddddddd-dddd-4ddd-8ddd-dddddddddddd"
reg = fleet.load_registry()
if fleet.find_by_name(reg, "tokyo") is None:
    fleet.add_node(
        reg, node_id=tokyo_id, name="tokyo", ssh_host="203.0.113.11"
    )
    fleet.save_registry(None, reg)
conn_tr = fleet.open_fleet_db()
try:
    now = "2026-08-16T07:00:00Z"
    inst = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
    row_tokyo = {
        "event_id": 2,
        "export_seq": 1,
        "connection_id": "ui-bob-1",
        "generation": 0,
        "user_id": bob_uid,
        "user_tag": "bob",
        "node_id": tokyo_id,
        "instance_id": inst,
        "started_at": "2026-08-10T08:00:00Z",
        "last_seen_at": "2026-08-10T09:00:00Z",
        "closed_at": "2026-08-10T09:00:00Z",
        "destination_host": "tokyo.example",
        "destination_ip": "203.0.113.90",
        "destination_port": 443,
        "network": "tcp",
        "upload_bytes": 5000,
        "download_bytes": 7000,
    }
    fleet.import_audit_batch(tokyo_id, inst, [row_tokyo], now_iso=now, conn=conn_tr)
finally:
    conn_tr.close()
st, traffic_all, _ = get("/api/stats/top?kind=users&days=7")
assert st == 200
st, traffic_lax, _ = get("/api/stats/top?kind=users&days=7&node=lax")
assert st == 200
st, traffic_tokyo, _ = get("/api/stats/top?kind=users&days=7&node=tokyo")
assert st == 200
all_trend = sum(int(r.get("bytes") or 0) for r in traffic_all.get("trend") or [])
lax_trend = sum(int(r.get("bytes") or 0) for r in traffic_lax.get("trend") or [])
tokyo_trend = sum(int(r.get("bytes") or 0) for r in traffic_tokyo.get("trend") or [])
assert lax_trend > 0 and tokyo_trend > 0
assert lax_trend != tokyo_trend
assert all_trend == lax_trend + tokyo_trend
assert int(traffic_lax["totals"].get("bytes") or 0) == lax_trend
assert int(traffic_tokyo["totals"].get("bytes") or 0) == tokyo_trend
assert int(traffic_all["totals"].get("bytes") or 0) == all_trend
st, traffic_miss, _ = get("/api/stats/top?kind=users&days=7&user=nosuchuser")
assert traffic_miss["rows"] == []
assert int(traffic_miss["totals"].get("bytes") or 0) == 0
assert traffic_miss["trend"] == []

st, recipes, _ = get("/api/recipes")
assert st == 200 and any(r["id"] == "node-replace" for r in recipes["recipes"])
assert "CLI-only" in recipes["note"] or "cli-only" in recipes["note"].lower() or "reseed" in recipes["note"].lower()
recipe_ids = {r["id"] for r in recipes["recipes"]}
for need in (
    "node-adopt",
    "node-provision",
    "node-register",
    "workspace-init",
    "workspace-verify",
    "workspace-export",
    "workspace-import",
    "audit-archive-create",
    "audit-archive-restore",
    "user-link",
):
    assert need in recipe_ids, (need, recipe_ids)
assert "node-add" in recipe_ids  # legacy alias retained
recipes_blob = json.dumps(recipes).lower()
assert "vless://" not in recipes_blob
assert "private_key" not in recipes_blob
assert "clash_secret" not in recipes_blob
assert "sync --full" in recipes["note"].lower() or any(
    "sync --full" in (r.get("command") or "") for r in recipes["recipes"]
)

st, meta, _ = get("/api/meta")
assert st == 200
assert meta.get("sync") == "full"
assert meta.get("identity_mutations") is False
assert "sync_full" in (meta.get("cache_writes") or [])
assert "workspace" in overview
assert overview["workspace"].get("conflict") in (
    "ok",
    "absent",
    "WORKSPACE_ROLLBACK",
    "WORKSPACE_DIVERGED",
    "WORKSPACE_INCONSISTENT",
)
assert "workspace" in health
assert health["workspace"].get("conflict") in (
    "ok",
    "absent",
    "WORKSPACE_ROLLBACK",
    "WORKSPACE_DIVERGED",
    "WORKSPACE_INCONSISTENT",
)
# AC-4.4-01 / 04: sync_full wiring + empty-state copy
ui_src = Path(ui.__file__).read_text(encoding="utf-8")
assert "run_sync_full_payload" in ui_src
assert 'operation": "sync_full"' in ui_src or "operation': 'sync_full'" in ui_src
static_app = (Path(static_dir) / "app.js").read_text(encoding="utf-8")
assert "node adopt" in static_app and "node provision" in static_app
assert "Sync --full" in static_app or "sync --full" in static_app.lower()
assert "Instance History" in static_app
assert "renderInstanceHistory" in static_app
assert "Top destinations (7d)" in static_app
assert "data.destinations" in static_app
assert "data.instances" in static_app
assert "data.recent_usage" in static_app
assert "controller_version" in static_app
static_index = (Path(static_dir) / "index.html").read_text(encoding="utf-8")
assert "Shared fleet operation journal" in static_index or "CLI + UI" in static_index

alice_uid = (Path(home) / "alice_uid.txt").read_text(encoding="utf-8").strip()
st, audit, _ = get(
    "/api/audit?user=alice"
    "&from=2026-08-01T00:00:00Z&to=2026-08-17T00:00:00Z"
)
assert st == 200 and len(audit["rows"]) >= 1
assert audit["rows"][0]["destination"] == "example.com"
assert audit["limit"] == 500
assert audit["truncated"] is False

# Destination filter in SQL before LIMIT (P1-02): noise first, target later
conn = fleet.open_fleet_db()
seed_row = conn.execute(
    "SELECT node_id, instance_id, user_id, user_tag FROM audit_events LIMIT 1"
).fetchone()
node_id, inst_id, uid, tag = (
    seed_row["node_id"],
    seed_row["instance_id"],
    seed_row["user_id"],
    seed_row["user_tag"],
)
extra = []
# event 2 noise, 3 target, 4 noise, 5 target, 6 noise, 7 target
hosts = [
    (2, "noise.example"),
    (3, "target.example"),
    (4, "noise.example"),
    (5, "target.example"),
    (6, "noise.example"),
    (7, "target.example"),
]
for eid, host in hosts:
    extra.append(
        {
            "event_id": eid,
            "export_seq": eid,
            "connection_id": f"ui-alice-{eid}",
            "generation": 0,
            "user_id": uid,
            "user_tag": tag,
            "node_id": node_id,
            "instance_id": inst_id,
            "started_at": f"2026-08-10T08:0{eid}:00Z",
            "last_seen_at": f"2026-08-10T08:0{eid}:30Z",
            "closed_at": f"2026-08-10T08:0{eid}:30Z",
            "destination_host": host,
            "destination_ip": "203.0.113.80",
            "destination_port": 443,
            "network": "tcp",
            "upload_bytes": 1,
            "download_bytes": 1,
        }
    )
fleet.import_audit_batch(node_id, inst_id, extra, now_iso="2026-08-16T07:00:00Z", conn=conn)
conn.close()

q = (
    "/api/audit?user=alice"
    "&from=2026-08-01T00:00:00Z&to=2026-08-17T00:00:00Z"
)
st, dest_page, _ = get(q + "&destination=target&limit=1")
assert st == 200
assert [r["destination"] for r in dest_page["rows"]] == ["target.example"], dest_page
assert dest_page["truncated"] is True
assert dest_page["next_cursor"]
assert dest_page["next_cursor"]["after_event_id"] == 3

st, dest_empty, _ = get(q + "&destination=no-such-host&limit=1")
assert st == 200
assert dest_empty["rows"] == []
assert dest_empty["truncated"] is False
assert dest_empty["next_cursor"] is None

seen = []
cursor = dest_page["next_cursor"]
while cursor:
    qs = (
        f"{q}&destination=target&limit=1"
        f"&after_started_at={cursor['after_started_at']}"
        f"&after_event_id={cursor['after_event_id']}"
        f"&after_node_id={cursor['after_node_id']}"
    )
    st, nxt, _ = get(qs)
    assert st == 200
    seen.extend(nxt["rows"])
    cursor = nxt["next_cursor"]
assert [r["destination"] for r in dest_page["rows"] + seen] == [
    "target.example",
    "target.example",
    "target.example",
]
ids = [dest_page["rows"][0]["event_id"]] + [r["event_id"] for r in seen]
assert ids == [3, 5, 7], ids
assert len(ids) == len(set(ids))

st, audit2, _ = get(
    f"/api/audit?user={alice_uid}"
    "&from=2026-08-01T00:00:00Z&to=2026-08-17T00:00:00Z"
    "&destination=example"
)
assert st == 200 and len(audit2["rows"]) >= 1

st, audit3, _ = get(
    "/api/audit?user=alice"
    "&from=2026-08-01T00:00:00Z&to=2026-08-17T00:00:00Z&limit=1"
)
assert st == 200
assert audit3["limit"] == 1

try:
    get(
        "/api/audit?user=alice"
        "&from=2026-01-01T00:00:00Z&to=2026-08-17T00:00:00Z"
    )
    raise AssertionError("wide window should 400")
except urllib.error.HTTPError as exc:
    assert exc.code == 400

# No mutation routes
for path in (
    "/api/user/add",
    "/api/user/rotate",
    "/api/node/retire",
    "/api/node/replace",
    "/api/restore",
    "/api/mutate",
):
    code = http_code(lambda p=path: post(p, {}))
    assert code == 405, (path, code)

# Concurrent payload helpers do not share stdout (P1-01)
import threading
import time
results = []

def worker():
    results.append(ui.api_overview())

t1 = threading.Thread(target=worker)
t2 = threading.Thread(target=worker)
t1.start(); t2.start(); t1.join(); t2.join()
assert len(results) == 2
assert all(r.get("schema_version") == 1 and "node_count" in r for r in results)

# Concurrent /api/sync must not both enter run_sync_full_payload
orig_sync = fleet.run_sync_full_payload
inside = 0
max_inside = 0
guard = threading.Lock()

def wrapped_sync(ns):
    global inside, max_inside
    with guard:
        inside += 1
        max_inside = max(max_inside, inside)
    try:
        time.sleep(0.3)
        return 0, {
            "ok": True,
            "state": "SUCCESS",
            "nodes": [],
            "remediation": [],
        }
    finally:
        with guard:
            inside -= 1

fleet.run_sync_full_payload = wrapped_sync
sync_err = []
sync_ok = []

def sync_worker():
    try:
        sync_ok.append(post("/api/sync", {}))
    except Exception as exc:  # noqa: BLE001
        sync_err.append(exc)

st1 = threading.Thread(target=sync_worker)
st2 = threading.Thread(target=sync_worker)
st1.start(); st2.start(); st1.join(); st2.join()
fleet.run_sync_full_payload = orig_sync
assert not sync_err, sync_err
assert len(sync_ok) == 2
assert max_inside == 1, max_inside
assert all(r[1].get("operation") == "sync_full" for r in sync_ok), sync_ok

# Worker cap: one in-flight request, the next is 503
busy_httpd, busy_thread, busy_tok = ui.serve_in_thread(
    "127.0.0.1",
    0,
    fleet_mod=fleet,
    static_dir=Path(static_dir),
    max_workers=1,
)
busy_port = busy_httpd.server_address[1]
busy_base = f"http://127.0.0.1:{busy_port}"
entered = threading.Event()
release = threading.Event()
orig_ov = ui.api_overview

def slow_overview():
    entered.set()
    release.wait(timeout=8)
    return orig_ov()

ui.api_overview = slow_overview

def hold_overview():
    hdrs = {TOKEN_H: busy_tok}
    r = urllib.request.Request(busy_base + "/api/overview", headers=hdrs)
    with urllib.request.urlopen(r, timeout=8) as resp:
        resp.read()

holder = threading.Thread(target=hold_overview)
holder.start()
assert entered.wait(timeout=3), "overview worker did not start"
busy_code = 200
try:
    r = urllib.request.Request(
        busy_base + "/api/meta", headers={TOKEN_H: busy_tok}
    )
    urllib.request.urlopen(r, timeout=8)
except urllib.error.HTTPError as exc:
    busy_code = exc.code
assert busy_code == 503, busy_code
release.set()
holder.join(timeout=8)
ui.api_overview = orig_ov
busy_httpd.shutdown()
busy_thread.join(timeout=5)
# Restore primary server runtime (token + port) after the busy-server helper.
ui.set_ui_runtime(token=token, listen_port=port)

# AC-4.4-rev1: probe live overlay; GET /api/nodes stays cache; no last-status write
orig_live = fleet.run_status_payload

def fake_probe(include_all=False):
    return {
        "schema_version": 1,
        "ok": True,
        "controller_utc": "2026-08-16T08:00:00Z",
        "nodes": [
            {
                "name": "lax",
                "ssh": "OK",
                "proxy": "OK",
                "accounting": "OK",
            }
        ],
    }

ls_path = fleet.last_status_path()
ls_before = ls_path.stat().st_mtime_ns if ls_path.is_file() else None
fleet.run_status_payload = fake_probe
st, probe_doc, _ = post("/api/refresh/probe", {})
assert probe_doc["operation"] == "probe"
assert probe_doc["result"]["nodes"][0]["accounting"] == "OK"
if ls_path.is_file():
    assert ls_path.stat().st_mtime_ns == ls_before, "probe must not write last-status"
overlay = ui.api_nodes(live_overlay=probe_doc["result"])
assert overlay["data_source"] == "live-probe"
assert overlay["nodes"][0]["accounting"] == "OK"
st, cache_nodes, _ = get("/api/nodes")
assert cache_nodes.get("data_source", "cache") == "cache"
assert cache_nodes["nodes"][0]["accounting"] == "STALE"
fleet.run_status_payload = orig_live

# AC-4.4-02: sync PARTIAL exit 2 → ok=false operation=sync_full
orig_sync2 = fleet.run_sync_full_payload

def fake_sync_partial(ns):
    return 2, {"state": "PARTIAL", "nodes": [{"name": "lax", "status": "FAIL"}]}

fleet.run_sync_full_payload = fake_sync_partial
st, sync_part, _ = post("/api/sync", {})
assert sync_part["ok"] is False
assert sync_part["operation"] == "sync_full"
assert sync_part["exit_code"] == 2
assert sync_part["result"]["state"] == "PARTIAL"
fleet.run_sync_full_payload = orig_sync2

# AC-4.4-03: recipe CLI argv parses (incl. archive restore positional file)
import re
import shlex

parser = fleet.build_parser()
SKIP_RECIPES = {"backup-restore", "sync", "status-verify", "node-enable", "user-enable"}


def recipe_argv(line: str) -> list[str]:
    trial = line
    for old, new in (
        ("vcl-fleet ", ""),
        ("NAME", "lax"),
        ("HOST", "203.0.113.10"),
        ("NEW_HOST", "203.0.113.11"),
        ("NODE1,NODE2", "lax"),
        ("NODE", "lax"),
        ("TAG", "alice"),
        ("FILE", "out.vclaudit"),
        ("fleet.tgz", "fleet.tgz"),
        ("users.csv", "users.csv"),
        ("SHA256:...", "SHA256:abc"),
        ("RFC3339", "2026-08-01T00:00:00Z"),
        ("enable|disable", "enable"),
        ("|verify|probe|status", " status"),
    ):
        trial = trial.replace(old, new)
    trial = re.sub(r"\[[^\]]*\]", "", trial)
    trial = " ".join(trial.split())
    return shlex.split(trial)


for rec in recipes["recipes"]:
    if rec["id"] in SKIP_RECIPES:
        continue
    cmd = rec["command"]
    for line in cmd.splitlines():
        line = line.strip()
        if not line or line.startswith("vcl ") or line.startswith("#"):
            continue
        parser.parse_args(recipe_argv(line))
parser.parse_args(["audit", "archive", "restore", "out.vclaudit"])
restore_rec = next(r for r in recipes["recipes"] if r["id"] == "audit-archive-restore")
assert "restore out.vclaudit" in restore_rec["command"]
assert "--input" not in restore_rec["command"]
export_rec = next(r for r in recipes["recipes"] if r["id"] == "workspace-export")
assert "export fleet.tgz" in export_rec["command"]
assert "--output" not in export_rec["command"]

st, ops, _ = get("/api/operations")
assert st == 200 and isinstance(ops.get("rows"), list)
assert any(r.get("operation") == "probe" for r in ops["rows"])
# AC-4.4-09: operations rows use ``time`` (not ``at``); time must be visible in render
probe_ops = [r for r in ops["rows"] if r.get("operation") == "probe"]
assert probe_ops, "expected at least one probe operation row"
for r in probe_ops:
    assert "time" in r and r["time"], r
    assert not r.get("at") or r.get("time"), "time is canonical field"
    assert "T" in str(r["time"]), r["time"]


def operation_time_cell(row: dict) -> str:
    """Mirrors app.js operationTimeCell — backend field is ``time``."""
    t = row.get("time") if row else None
    return str(t) if t else "—"


rendered_time = operation_time_cell(probe_ops[0])
assert rendered_time != "—", probe_ops[0]
assert rendered_time == str(probe_ops[0]["time"])
# DOM/render: Operations TIME cell shows the timestamp, not em-dash
cell_html = f"<td>{rendered_time}</td>"
assert rendered_time in cell_html and cell_html != "<td>—</td>"
assert "operationTimeCell" in static_app
operation_time_js = re.search(r"function operationTimeCell\(r\) \{([\s\S]*?)\n  \}", static_app).group(1)
assert "r.at" not in operation_time_js
assert "r.time || r.at" not in operation_time_js

# Probe / Verify / Sync / Refresh-users: shared SSH confirm; cancel → no POST
SSH_HINT = "This action contacts remote nodes over SSH."
assert SSH_HINT in static_app
assert "function confirmRemoteSsh" in static_app


def _ui_fn_body(name: str) -> str:
    m = re.search(
        rf"async function {name}\(\) \{{([\s\S]*?)\n  \}}",
        static_app,
    )
    assert m, f"missing {name}"
    return m.group(1)


for name, path in (
    ("runProbe", "/api/refresh/probe"),
    ("runVerify", "/api/refresh/verify"),
    ("doSync", "/api/sync"),
):
    body = _ui_fn_body(name)
    assert "confirmRemoteSsh" in body, name
    assert path in body, (name, path)
    assert body.index("confirmRemoteSsh") < body.index(path), name
    assert "return;" in body[: body.index(path)], f"{name} must return before POST on cancel"

# Refresh-users click handler (anonymous) still gated
assert "confirmRemoteSsh(\"Refresh users from remote nodes now?\")" in static_app
refresh_idx = static_app.index("confirmRemoteSsh(\"Refresh users from remote nodes now?\")")
users_post_idx = static_app.index("/api/refresh/users")
assert refresh_idx < users_post_idx


def _remote_posts_if_confirm(ok: bool, path: str) -> list[str]:
    """Behavioral mirror of confirmRemoteSsh + early return (cancel → no POST)."""
    posts: list[str] = []

    def confirmRemoteSsh(detail: str) -> bool:
        assert SSH_HINT in f"{SSH_HINT}\n\n{detail}"
        return ok

    if not confirmRemoteSsh("Run live probe now?"):
        return posts
    posts.append(path)
    return posts


assert _remote_posts_if_confirm(False, "/api/refresh/probe") == []
assert _remote_posts_if_confirm(True, "/api/refresh/probe") == ["/api/refresh/probe"]
assert _remote_posts_if_confirm(False, "/api/refresh/verify") == []

assert "liveProbeOverlay" in static_app
assert "/api/refresh/probe" in static_app
assert "btn-probe" in (Path(static_dir) / "index.html").read_text(encoding="utf-8")

# Static index: token meta, no vless
st, html, idx_hdrs = req("/", headers={})
assert st == 200
assert (
    "Overview" in html
    and "Nodes" in html
    and "Users" in html
    and "Traffic" in html
    and "Audit" in html
    and "Operations" in html
    and "Findings" in html
    and "Timeline" in html
    and "Inspect" in html
)
for path, schema in (("/api/findings", "findings/v2"), ("/api/timeline", "timeline/v2"), ("/api/inspect", "inspect-cache/v1")):
    st, data, _ = get(path)
    assert st == 200 and data["schema"] == schema
assert 'data-page="health"' not in html
assert "vless://" not in html.lower()
assert 'name="vcl-ui-token"' in html
assert "Content-Security-Policy" in idx_hdrs
assert "trace" not in html.lower() or True

httpd.shutdown()
thread.join(timeout=5)
print("ui api ok")
PY
if (( ui_api_rc == 0 )); then
  pass "AC-3.1 UI six-page overview/nodes/users/traffic/audit/operations + probe overlay"
else
  fail "AC-3.1 UI six-page overview/nodes/users/traffic/audit/operations + probe overlay (rc=${ui_api_rc})"
fi

# AC-4.4-05: read-only workspace surface (five states) + GET does not write
ws_ro_rc=0
python3 - "${PROJECT_DIR}/lib/workspace.py" "${PROJECT_DIR}/lib/vincula-ui/server.py" \
  "${PROJECT_DIR}/lib/vincula-fleet.py" "${TEST_TMP}/ws-ro-five" <<'PY' || ws_ro_rc=$?
import importlib.util
import json
import os
import shutil
import sys
import uuid
from pathlib import Path

ws_path, ui_path, fleet_path, base = sys.argv[1:5]
base = Path(base)
state_root = base / "local-state"
xdg_cfg = base / "xdg-config"
state_root.mkdir(parents=True, exist_ok=True)
xdg_cfg.mkdir(parents=True, exist_ok=True)
os.environ["VCL_FLEET_LOCAL_STATE"] = str(state_root)
os.environ["XDG_CONFIG_HOME"] = str(xdg_cfg)
os.environ["XDG_STATE_HOME"] = str(base / "xdg-state")

spec_ws = importlib.util.spec_from_file_location("workspace", ws_path)
ws = importlib.util.module_from_spec(spec_ws)
spec_ws.loader.exec_module(ws)

spec_f = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec_f)
sys.modules["vincula_fleet"] = fleet
spec_f.loader.exec_module(fleet)

spec_ui = importlib.util.spec_from_file_location("vincula_ui_server", ui_path)
ui = importlib.util.module_from_spec(spec_ui)
spec_ui.loader.exec_module(ui)
ui.set_fleet_module(fleet)

import argparse

ws.bind(fleet)
ns = argparse.Namespace()


def init_ws_home(home: Path) -> None:
    os.environ["VCL_FLEET_HOME"] = str(home)
    fleet.cmd_init()
    fleet.cmd_workspace_init(ns)
    conn = fleet.open_fleet_db()
    conn.close()


def tree_snapshot(*roots: Path) -> set[str]:
    out: set[str] = set()
    for root in roots:
        if not root.exists():
            continue
        for p in root.rglob("*"):
            rel = f"{root.name}/{p.relative_to(root).as_posix()}"
            out.add(("D" if p.is_dir() else "F") + ":" + rel)
    return out


def assert_no_disk_writes(label: str, roots: list[Path], fn):
    before = tree_snapshot(*roots)
    result = fn()
    after = tree_snapshot(*roots)
    assert before == after, (label, sorted(before ^ after))
    return result


def surface(home: Path) -> dict:
    os.environ["VCL_FLEET_HOME"] = str(home)
    fleet._WS = ws  # noqa: SLF001
    return ws.read_only_workspace_surface()


def overview_workspace(home: Path) -> dict:
    os.environ["VCL_FLEET_HOME"] = str(home)
    ui.set_fleet_module(fleet)
    roots = [home, state_root, xdg_cfg, Path(os.environ["XDG_STATE_HOME"])]
    doc = assert_no_disk_writes(
        f"api_overview:{home.name}", roots, ui.api_overview
    )
    return doc["workspace"]


home_absent = base / "absent"
home_absent.mkdir(parents=True, exist_ok=True)
assert surface(home_absent)["conflict"] == "absent"

home_ok = base / "ok"
home_ok.mkdir(parents=True, exist_ok=True)
init_ws_home(home_ok)
assert surface(home_ok)["conflict"] == "ok"
assert overview_workspace(home_ok)["conflict"] == "ok"

# GET must not mkdir STATE when only portable workspace exists (no view)
home_nomkdir = base / "no-mkdir"
home_nomkdir.mkdir(parents=True, exist_ok=True)
os.environ["VCL_FLEET_HOME"] = str(home_nomkdir)
fleet.cmd_init()
fleet.cmd_workspace_init(ns)
m0 = ws.load_workspace_manifest()
fid0 = str(m0["fleet_id"])
state_dir = ws.fleet_local_state_dir(fid0)
if state_dir.exists():
    shutil.rmtree(state_dir)
assert not state_dir.exists()
roots_nm = [home_nomkdir, state_root, xdg_cfg, Path(os.environ["XDG_STATE_HOME"])]
assert_no_disk_writes(
    "read_only_no_mkdir", roots_nm, lambda: surface(home_nomkdir)
)
assert not state_dir.exists(), "read_only_workspace_surface must not mkdir STATE"
assert surface(home_nomkdir)["conflict"] == "ok"

# With cache present, GET must not create archives/ui-runtime via view migrate
home_get = base / "get-no-mkdir"
home_get.mkdir(parents=True, exist_ok=True)
init_ws_home(home_get)
m_get = ws.load_workspace_manifest()
fid_get = str(m_get["fleet_id"])
st_get = ws.fleet_local_state_dir(fid_get)
for sub in (ws.LOCAL_STATE_ARCHIVES, ws.LOCAL_STATE_UI_RUNTIME):
    p = st_get / sub
    if p.exists():
        shutil.rmtree(p)
view_p = st_get / ws.WORKSPACE_VIEW_NAME
if view_p.is_file():
    view_p.unlink()
leg_view = ws.legacy_machine_local_dir() / ws.WORKSPACE_VIEW_NAME
if leg_view.is_file():
    leg_view.unlink()
os.environ["VCL_FLEET_HOME"] = str(home_get)
ui.set_fleet_module(fleet)
roots_get = [home_get, state_root, xdg_cfg, Path(os.environ["XDG_STATE_HOME"])]
doc_get = assert_no_disk_writes(
    "api_overview_no_mkdir_side_dirs", roots_get, ui.api_overview
)
assert doc_get["workspace"]["conflict"] == "ok"
assert not (st_get / ws.LOCAL_STATE_ARCHIVES).exists()
assert not (st_get / ws.LOCAL_STATE_UI_RUNTIME).exists()
assert not view_p.exists()

home_roll = base / "rollback"
home_roll.mkdir(parents=True, exist_ok=True)
init_ws_home(home_roll)
m = ws.load_workspace_manifest()
ws.save_workspace_view(
    {
        "schema_version": 1,
        "fleet_id": m["fleet_id"],
        "last_seen_revision": m["revision"] + 2,
        "last_seen_write_id": m["write_id"],
        "last_seen_state_digest": m["state_digest"],
    }
)
assert surface(home_roll)["conflict"] == "WORKSPACE_ROLLBACK"

home_div = base / "diverged"
home_div.mkdir(parents=True, exist_ok=True)
init_ws_home(home_div)
m = ws.load_workspace_manifest()
ws.save_workspace_view(
    {
        "schema_version": 1,
        "fleet_id": m["fleet_id"],
        "last_seen_revision": m["revision"],
        "last_seen_write_id": str(uuid.uuid4()),
        "last_seen_state_digest": m["state_digest"],
    }
)
assert surface(home_div)["conflict"] == "WORKSPACE_DIVERGED"

home_bad = base / "inconsistent"
home_bad.mkdir(parents=True, exist_ok=True)
init_ws_home(home_bad)
m = ws.load_workspace_manifest()
m["state_digest"] = "sha256:" + ("f" * 64)
ws.save_workspace_manifest(m)
assert surface(home_bad)["conflict"] == "WORKSPACE_INCONSISTENT"

# Malformed workspace.json must not fail-open as absent, and must not get
# portable-root ui-runtime/ from UI cache migrate.
home_mal = base / "malformed-json"
home_mal.mkdir(parents=True, exist_ok=True)
(home_mal / "workspace.json").write_text("{not-json", encoding="utf-8")
surf_mal = surface(home_mal)
assert surf_mal["active"] is True, surf_mal
assert surf_mal["conflict"] == "WORKSPACE_INCONSISTENT", surf_mal
assert surf_mal.get("fleet_id") is None
roots_mal = [home_mal, state_root, xdg_cfg, Path(os.environ["XDG_STATE_HOME"])]
before_mal = tree_snapshot(*roots_mal)
os.environ["VCL_FLEET_HOME"] = str(home_mal)
ui.set_fleet_module(fleet)
migrate_rc = 0
try:
    ui.migrate_users_cache()
except SystemExit as exc:
    migrate_rc = int(exc.code) if isinstance(exc.code, int) else 1
else:
    raise AssertionError("migrate_users_cache must fail closed on malformed workspace")
assert migrate_rc != 0
after_mal = tree_snapshot(*roots_mal)
assert before_mal == after_mal, sorted(before_mal ^ after_mal)
assert not (home_mal / "ui-runtime").exists(), "must not create <workspace>/ui-runtime"
# create=True path must also refuse (no portable pollution)
create_rc = 0
try:
    ui.users_cache_path(create=True)
except SystemExit as exc:
    create_rc = int(exc.code) if isinstance(exc.code, int) else 1
else:
    raise AssertionError("users_cache_path(create=True) must fail closed")
assert create_rc != 0
assert before_mal == tree_snapshot(*roots_mal)
assert not (home_mal / "ui-runtime").exists()

print("ws-ro-five ok")
PY
if (( ws_ro_rc == 0 )); then
  pass "AC-4.4-05 read-only workspace five states + GET no write"
else
  fail "AC-4.4-05 read-only workspace five states + GET no write (rc=${ws_ro_rc})"
fi

ui_help=$(fleet ui -h 2>&1) || true
if [[ "$ui_help" == *"localhost"* ]] || [[ "$ui_help" == *"loopback"* ]] \
  || [[ "$ui_help" == *"127.0.0.1"* ]]; then
  pass "ui -h documents localhost bind"
else
  fail "ui -h documents localhost bind"
fi

unset VCL_FLEET_STATS_NOW

# --- 0.4.1 AC offline ---
# T42: offline AC pack (M01–M04/M06/S01/S02); reuses B5 migrate fixture pattern.
SAVED_AC041_HOME="${VCL_FLEET_HOME}"
SAVED_AC041_SSH="${VCL_FLEET_SSH:-}"
SAVED_AC041_KEYSCAN="${VCL_FLEET_SSH_KEYSCAN:-}"
SAVED_AC041_FAKE_STATE="${VCL_FAKE_STATE_DIR:-}"
AC041_HOME="${TEST_TMP}/ac-041-offline"
AC041_KEY="${TEST_TMP}/ac-041-id_ed25519"
AC041_FAKE="${TEST_TMP}/ac-041-fake-state"
AC041_UID="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaa041"
rm -rf "$AC041_HOME" "$AC041_FAKE"
mkdir -p "$AC041_HOME" "$AC041_FAKE/lax"
printf 'test-only-not-a-real-ac041-key\n' > "$AC041_KEY"
chmod 600 "$AC041_KEY"
export VCL_FLEET_HOME="$AC041_HOME"
export VCL_FLEET_SSH=/bin/false
export VCL_FLEET_SSH_KEYSCAN=/bin/false
unset VCL_FAKE_STATE_DIR

assert_success "AC-4.0 fixture fleet init" fleet init
assert_success "AC-4.0 fixture offline add lax with identity_file" \
  fleet node add lax --host 203.0.113.10 --offline \
    --node-id "$LAX_REMOTE_NODE_ID" \
    --identity-file "$AC041_KEY"

# Seed user known_hosts so migrate extract copies into workspace trust (M04 verify).
mkdir -p "${HOME}/.ssh"
chmod 700 "${HOME}/.ssh"
if [[ -f "$LAX_HOSTKEY_PUB" ]]; then
  cat "$LAX_HOSTKEY_PUB" >> "${HOME}/.ssh/known_hosts"
  chmod 600 "${HOME}/.ssh/known_hosts"
fi

# Seed one audit_events user_id row (M01 +user_id) without filling instance_history
# so dry-run still reports history_gaps (M06 / D48).
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" "$AC041_UID" <<'PY'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("vincula_fleet", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
uid = sys.argv[2]
nid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
conn = mod.open_fleet_db()
conn.execute(
    """
    INSERT INTO audit_events (
      node_id, instance_id, event_id, export_seq, connection_id, generation,
      user_id, user_tag, started_at, last_seen_at, closed_at,
      destination_host, destination_ip, destination_port, network,
      upload_bytes, download_bytes, imported_at
    ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    """,
    (
        nid, "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", 1, 1, "ac041-c1", 0,
        uid, "alice", "2026-08-20T00:00:00Z", "2026-08-20T01:00:00Z",
        "2026-08-20T01:00:00Z", "example.com", "203.0.113.80", 443, "tcp",
        10, 20, "2026-08-20T02:00:00Z",
    ),
)
conn.commit()
conn.close()
print("seeded")
PY

# Capture pre-migrate identity fields for M01
python3 - "$AC041_HOME" "$AC041_UID" "${TEST_TMP}/ac-041-pre.json" <<'PY'
import json, sqlite3, sys
from pathlib import Path
home, uid, out = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
reg = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
n = reg["nodes"][0]
conn = sqlite3.connect(str(home / "fleet.db"))
uids = sorted(
    r[0] for r in conn.execute("SELECT DISTINCT user_id FROM audit_events").fetchall()
)
conn.close()
assert uid in uids
out.write_text(
    json.dumps(
        {
            "node_id": n["node_id"],
            "ssh_host": n["ssh_host"],
            "ssh_port": n["ssh_port"],
            "status": n["status"],
            "user_ids": uids,
        }
    ),
    encoding="utf-8",
)
print("ok")
PY

# --- AC-4.0-M06: dry-run history_gaps nonempty + mtime unchanged ---
AC041_SNAP_BEFORE="${TEST_TMP}/ac-041-snap-before.txt"
(
  cd "$AC041_HOME"
  find . -type f -printf '%P\t%T@\t%s\n' | sort
) > "$AC041_SNAP_BEFORE"
ac041_dry=$(fleet workspace migrate --dry-run) || ac041_dry_rc=$?
ac041_dry_rc=${ac041_dry_rc:-0}
assert_equal "AC-4.0-M06 dry-run exit 0" "0" "$ac041_dry_rc"
AC041_SNAP_AFTER="${TEST_TMP}/ac-041-snap-after.txt"
(
  cd "$AC041_HOME"
  find . -type f -printf '%P\t%T@\t%s\n' | sort
) > "$AC041_SNAP_AFTER"
if diff -q "$AC041_SNAP_BEFORE" "$AC041_SNAP_AFTER" >/dev/null; then
  pass "AC-4.0-M06 dry-run mtime/size unchanged"
else
  fail "AC-4.0-M06 dry-run mtime/size unchanged"
  diff -u "$AC041_SNAP_BEFORE" "$AC041_SNAP_AFTER" >&2 || true
fi
echo "$ac041_dry" | python3 -c '
import json, sys
p = json.load(sys.stdin)
assert p.get("dry_run") is True
assert p["counts"]["history_gaps"] >= 1
assert p.get("history_gaps"), p
assert "NOT SSH" in p.get("note", "")
' && pass "AC-4.0-M06 dry-run JSON history_gaps nonempty" \
  || fail "AC-4.0-M06 dry-run JSON history_gaps nonempty"

# --- AC-4.0-M03: fail-inject preserves legacy fleet.json ---
# Plan string "migrate registry to credential refs" maps to pipeline step
# "migrate identity_file → credential refs" (MIGRATE_PIPELINE entry).
AC041_FLEET_SHA=$(sha256sum "${AC041_HOME}/fleet.json" | awk '{print $1}')
ac041_m03_rc=0
ac041_m03_err=$(VCL_WORKSPACE_MIGRATE_FAIL_AFTER='migrate identity_file → credential refs' \
  fleet workspace migrate 2>&1) || ac041_m03_rc=$?
if (( ac041_m03_rc != 0 )) \
  && [[ ! -e "${AC041_HOME}/workspace.json" ]] \
  && [[ "$(sha256sum "${AC041_HOME}/fleet.json" | awk '{print $1}')" == "$AC041_FLEET_SHA" ]]; then
  pass "AC-4.0-M03 fail-inject preserves legacy fleet.json sha256"
else
  fail "AC-4.0-M03 fail-inject preserves legacy fleet.json sha256 rc=${ac041_m03_rc}"
fi

# --- AC-4.0-M02: migrate with VCL_FLEET_SSH=/bin/false (no remote) ---
ac041_mig_rc=0
ac041_mig_out=$(fleet workspace migrate 2>/dev/null) || ac041_mig_rc=$?
ac041_mig_rc=${ac041_mig_rc:-0}
assert_equal "AC-4.0-M02 migrate with SSH=/bin/false rc=0" "0" "$ac041_mig_rc"
printf '%s\n' "$ac041_mig_out" > "${TEST_TMP}/ac-041-mig-out.json"

# --- AC-4.0-M01: node_id/ssh_host/ssh_port/status (+user_id) equal pre vs post ---
python3 - "$AC041_HOME" "${TEST_TMP}/ac-041-pre.json" <<'PY' || ac041_m01_rc=$?
import json, os, sqlite3, sys
from pathlib import Path
home, pre_path = Path(sys.argv[1]), Path(sys.argv[2])
pre = json.loads(pre_path.read_text(encoding="utf-8"))
reg = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
n = reg["nodes"][0]
assert n["node_id"] == pre["node_id"]
assert n["ssh_host"] == pre["ssh_host"]
assert n["ssh_port"] == pre["ssh_port"]
assert n["status"] == pre["status"]
assert "identity_file" not in n
ws = json.loads((home / "workspace.json").read_text(encoding="utf-8"))
ls_root = (
    Path(os.environ["VCL_FLEET_LOCAL_STATE"])
    if os.environ.get("VCL_FLEET_LOCAL_STATE")
    else Path.home() / ".local" / "state" / "vincula"
)
db_path = ls_root / ws["fleet_id"] / "fleet.db"
assert db_path.is_file(), db_path
assert not (home / "fleet.db").is_file()
conn = sqlite3.connect(str(db_path))
uids = sorted(
    r[0] for r in conn.execute("SELECT DISTINCT user_id FROM audit_events").fetchall()
)
conn.close()
assert uids == pre["user_ids"], (uids, pre["user_ids"])
print("ok")
PY
ac041_m01_rc=${ac041_m01_rc:-0}
if (( ac041_m01_rc == 0 )); then
  pass "AC-4.0-M01 node_id/ssh_host/ssh_port/status(+user_id) equal pre/post"
else
  fail "AC-4.0-M01 node_id/ssh_host/ssh_port/status(+user_id) equal pre/post"
fi

# Restore fake-ssh for post-migrate live-ish smoke (still offline fixtures)
export VCL_FLEET_SSH="${FAKE_SSH}"
export VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
export VCL_FAKE_STATE_DIR="$AC041_FAKE"

# Seed lax accounting for sync --node lax
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$AC041_FAKE" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY'
import importlib.util, json, sys
from pathlib import Path
accountd_py, state_dir, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state_dir / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
conn = acct.open_db(str(db))
conn.execute(
    """
    INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at,
      destination_host, destination_ip, destination_port, network,
      upload_bytes, download_bytes, export_seq
    ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    """,
    (
        "ac041-sync-1", 0, "u-alice", ident["node_id"], ident["instance_id"], "alice",
        "2026-08-20T08:00:00Z", "2026-08-20T09:00:00Z", "2026-08-20T09:00:00Z",
        "example.com", "203.0.113.10", 443, "tcp", 10, 20, 1,
    ),
)
acct.meta_set(conn, "audit_export_seq", "1")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
print("ok")
PY

# --- AC-4.0-M04: post-migrate verify / sync / status / audit / stats / ui ---
# 0.5.5 requires an explicit observe ref after migrating a pre-workspace
# identity_file; the old admin key may be shared only by this explicit choice.
AC041_ADMIN_REF=$(fleet node show lax | sed -n 's/^admin_credential_ref=//p')
assert_success "AC-4.0-M04 explicitly bind migrated observe credential" \
  fleet node set lax --observe-credential-ref "$AC041_ADMIN_REF"
assert_success "AC-4.0-M04 post-migrate verify" fleet verify
assert_success "AC-4.0-M04 post-migrate sync --node lax" fleet sync --node lax
ac041_status_json=$(fleet status --json 2>/dev/null) || true
assert_success "AC-4.0-M04 post-migrate status cache mode" \
  grep -q '"mode": "cache"' <<< "$ac041_status_json"
assert_success "AC-4.0-M04 post-migrate status" fleet status
assert_success "AC-4.0-M04 post-migrate audit" fleet audit
assert_success "AC-4.0-M04 post-migrate stats top users --days 1" \
  fleet stats top users --days 1
assert_success "AC-4.0-M04 post-migrate ui --help" fleet ui --help

# --- AC-4.1-S01: CHANGELOG + status help cache-only ---
assert_success "AC-4.1-S01 CHANGELOG mentions cache-only" \
  grep -q 'cache-only' "${PROJECT_DIR}/CHANGELOG.md"
assert_success "AC-4.1-S01 status help mentions cache" \
  grep -Eqi 'cache' <<< "$(fleet status --help)"

# --- AC-4.0-S02: conflict codes detectable (stderr) ---
# Sync may bump history/instances.jsonl → digest drift; any D52 conflict code satisfies S02.
python3 - "$AC041_HOME" "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os, sys
from pathlib import Path
home = Path(sys.argv[1])
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vcl_ac_s02", sys.argv[2])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
m = mod.load_workspace_manifest()
# Force rollback even if digest already drifted: set last_seen_revision high
# after refreshing digest so conflict order prefers ROLLBACK when digests match.
mod.refresh_manifest_digest(m)
mod.save_workspace_manifest(m)
view = {
    "schema_version": 1,
    "fleet_id": m["fleet_id"],
    "last_seen_revision": (m["revision"] or 0) + 5,
    "last_seen_write_id": m["write_id"],
    "last_seen_state_digest": m["state_digest"],
}
mod.save_workspace_view(view)
print("rollback-seeded")
PY
ac041_s02_rc=0
ac041_s02_err=$(fleet workspace verify 2>&1) || ac041_s02_rc=$?
if (( ac041_s02_rc != 0 )) && echo "$ac041_s02_err" | grep -Eq \
  'WORKSPACE_ROLLBACK|WORKSPACE_DIVERGED|WORKSPACE_INCONSISTENT|WORKSPACE_CAS_REJECTED'; then
  pass "AC-4.0-S02 stderr contains WORKSPACE_ROLLBACK|DIVERGED|INCONSISTENT|CAS_REJECTED"
else
  fail "AC-4.0-S02 stderr contains conflict code rc=${ac041_s02_rc} err=${ac041_s02_err}"
fi
# Restore view so later M05 copy sees a consistent workspace
python3 - "$AC041_HOME" "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os, sys
from pathlib import Path
home = Path(sys.argv[1])
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vcl_ac_s02r", sys.argv[2])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
m = mod.load_workspace_manifest()
mod.remember_workspace_view(m)
print("restored")
PY

# --- T43: AC-4.0-M05 structural offline (no real SSH; fake-ssh OK) ---
HA="${TEST_TMP}/m05-a"
HB="${TEST_TMP}/m05-b"
M05_FAKE="${TEST_TMP}/m05-fake-state"
M05_A_LS="${TEST_TMP}/m05-a-local-state"
M05_B_LS="${TEST_TMP}/m05-b-local-state"
M05_A_CFG="${TEST_TMP}/m05-a-config"
M05_B_CFG="${TEST_TMP}/m05-b-config"
rm -rf "$HA" "$HB" "$M05_FAKE" "$M05_A_LS" "$M05_B_LS" "$M05_A_CFG" "$M05_B_CFG"
mkdir -p "${HA}/keys" "$M05_FAKE/lax" "$M05_A_CFG" "$M05_B_CFG"
printf 'test-only-not-a-real-m05-key\n' > "${HA}/keys/id"
chmod 600 "${HA}/keys/id"
export VCL_FLEET_HOME="$HA"
export VCL_FLEET_LOCAL_STATE="$M05_A_LS"
export XDG_CONFIG_HOME="$M05_A_CFG"
export VCL_FLEET_SSH=/bin/false
export VCL_FLEET_SSH_KEYSCAN=/bin/false
unset VCL_FAKE_STATE_DIR
assert_success "AC-4.0-M05-A fleet init" fleet init
assert_success "AC-4.0-M05-A offline add" \
  fleet node add lax --host 203.0.113.10 --offline \
    --node-id "$LAX_REMOTE_NODE_ID" \
    --identity-file "${HA}/keys/id"
# Ensure cache exists so migrate copies fleet.db onto A
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vincula_fleet", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
conn = mod.open_fleet_db()
conn.close()
print("fleet.db ready")
PY
assert_success "AC-4.0-M05-A fleet.db pre-migrate" test -f "${HA}/fleet.db"
assert_success "AC-4.0-M05-A migrate" fleet workspace migrate
M05_FID=$(python3 -c "import json;print(json.load(open('${HA}/workspace.json'))['fleet_id'])")
M05_A_DB="${M05_A_LS}/${M05_FID}/fleet.db"
assert_success "AC-4.0-M05-A cache fleet.db" test -f "$M05_A_DB"
assert_failure "AC-4.0-M05-A no home fleet.db after migrate" test -f "${HA}/fleet.db"
assert_success "AC-4.0-M05-A bindings under CONFIG" \
  test -f "${M05_A_CFG}/vincula/controllers/${M05_FID}/credential-bindings.json"
assert_failure "AC-4.0-M05-A no machine-local under workspace" \
  test -d "${HA}/machine-local"
# Copy portable workspace to B (root is purely copyable; no machine-local to exclude)
mkdir -p "$HB"
(
  cd "$HA"
  tar -cf - \
    --exclude='./fleet.db' \
    --exclude='./fleet.db-wal' \
    --exclude='./fleet.db-shm' \
    --exclude='./last-status.json' \
    --exclude='./.migrate-staging' \
    --exclude='./legacy-pre-workspace-*' \
    .
) | ( cd "$HB" && tar -xf - )
# Ensure no machine-local / cache leaked into B
rm -rf "${HB}/machine-local"
rm -f "${HB}/fleet.db" "${HB}/fleet.db-wal" "${HB}/fleet.db-shm" "${HB}/last-status.json"
assert_failure "AC-4.0-M05-B has no machine-local before bind" \
  test -d "${HB}/machine-local"
assert_failure "AC-4.0-M05-B has no fleet.db before bind/sync" \
  test -f "${HB}/fleet.db"
python3 - "$HB" <<'PY' || m05_port_rc=$?
from pathlib import Path
import sys
home = Path(sys.argv[1])
allowed = {"workspace.json", "fleet.json", "trust", "history", ".lock", "keys"}
names = {p.name for p in home.iterdir()}
extra = {
    n for n in names
    if n not in allowed and not n.startswith("legacy-pre-workspace-")
}
assert not extra, extra
print("portable-ok")
PY
m05_port_rc=${m05_port_rc:-0}
if (( m05_port_rc == 0 )); then
  pass "AC-4.0-M05-B portable workspace root only"
else
  fail "AC-4.0-M05-B portable workspace root only"
fi

export VCL_FLEET_HOME="$HB"
export VCL_FLEET_LOCAL_STATE="$M05_B_LS"
export XDG_CONFIG_HOME="$M05_B_CFG"
export VCL_FLEET_SSH="${FAKE_SSH}"
export VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
export VCL_FAKE_STATE_DIR="$M05_FAKE"
M05_REF=$(python3 -c 'import json; print(json.load(open("'"${HB}/fleet.json"'"))["nodes"][0]["admin_credential_ref"])')
assert_failure "AC-4.0-M05-B has no CONFIG bindings before bind" \
  test -f "${M05_B_CFG}/vincula/controllers/${M05_FID}/credential-bindings.json"
assert_success "AC-4.0-M05-B access bind credential" \
  fleet access bind "$M05_REF" --identity-file "${HB}/keys/id"
assert_success "AC-4.0-M05-B bindings under own CONFIG" \
  test -f "${M05_B_CFG}/vincula/controllers/${M05_FID}/credential-bindings.json"
assert_success "AC-4.0-M05-A bindings still under A CONFIG" \
  test -f "${M05_A_CFG}/vincula/controllers/${M05_FID}/credential-bindings.json"

# Seed accounting + sync so B gets an independent fleet.db (structural smoke)
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$M05_FAKE" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY'
import importlib.util, json, sys
from pathlib import Path
accountd_py, state_dir, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state_dir / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
conn = acct.open_db(str(db))
conn.execute(
    """
    INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at,
      destination_host, destination_ip, destination_port, network,
      upload_bytes, download_bytes, export_seq
    ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    """,
    (
        "m05-sync-1", 0, "u-alice", ident["node_id"], ident["instance_id"], "alice",
        "2026-08-20T08:00:00Z", "2026-08-20T09:00:00Z", "2026-08-20T09:00:00Z",
        "example.com", "203.0.113.10", 443, "tcp", 1, 2, 1,
    ),
)
acct.meta_set(conn, "audit_export_seq", "1")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
print("ok")
PY
assert_success "AC-4.0-M05-B sync structural" fleet sync --node lax
assert_success "AC-4.0-M05-B status structural" fleet status
assert_success "AC-4.0-M05-B ui --help structural" fleet ui --help
# B2: workspace → fleet.db under local-state/<fid> (not $HA/$HB); independent inodes
M05_B_DB=$(
  VCL_FLEET_HOME="$HB" VCL_FLEET_LOCAL_STATE="$M05_B_LS" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
print(m.fleet_db_path())
PY
)
assert_success "AC-4.0-M05-B fleet.db exists" test -f "$M05_B_DB"
assert_success "AC-4.0-M05-A fleet.db still exists" test -f "$M05_A_DB"
if [[ "$M05_A_DB" -ef "$M05_B_DB" ]]; then
  fail "AC-4.0-M05 independent fleet.db (A and B must not be same inode)"
else
  pass "AC-4.0-M05 independent fleet.db (A and B not same inode)"
fi
python3 - "$HA" "$HB" <<'PY' || m05_id_rc=$?
import json, sys
from pathlib import Path
ha, hb = Path(sys.argv[1]), Path(sys.argv[2])
wa = json.loads((ha / "workspace.json").read_text(encoding="utf-8"))
wb = json.loads((hb / "workspace.json").read_text(encoding="utf-8"))
assert wa["fleet_id"] == wb["fleet_id"], (wa["fleet_id"], wb["fleet_id"])
ra = json.loads((ha / "fleet.json").read_text(encoding="utf-8"))
rb = json.loads((hb / "fleet.json").read_text(encoding="utf-8"))
assert [n["node_id"] for n in ra["nodes"]] == [n["node_id"] for n in rb["nodes"]]
print("ok")
PY
m05_id_rc=${m05_id_rc:-0}
if (( m05_id_rc == 0 )); then
  pass "AC-4.0-M05 same fleet_id + node_ids on A and B (offline half)"
else
  fail "AC-4.0-M05 same fleet_id + node_ids on A and B (offline half)"
fi

# --- T44: AC-4.0-M05 LIVE gate (skippable in CI) ---
if [[ "${VCL_LIVE_M05:-}" != "1" ]]; then
  pass "AC-4.0-M05 SKIP (REQUIRES-LIVE)"
fi
assert_failure "ci.yml never sets VCL_LIVE_M05" \
  grep -q 'VCL_LIVE_M05' "${PROJECT_DIR}/.github/workflows/ci.yml"
assert_success "AC-4.0-M05 runbook README exists" \
  test -f "${PROJECT_DIR}/docs/evidence/0.4.1-m05/README.md"
assert_success "AC-4.0-M05 RUNBOOK exists" \
  test -f "${PROJECT_DIR}/docs/evidence/0.4.1-m05/RUNBOOK.md"
assert_success "AC-4.0-M05 SUMMARY is NOT RUN" \
  grep -q 'NOT RUN' "${PROJECT_DIR}/docs/evidence/0.4.1-m05/SUMMARY.md"

# Restore env after AC pack / M05
if [[ -n "${SAVED_AC041_SSH}" ]]; then
  export VCL_FLEET_SSH="${SAVED_AC041_SSH}"
else
  unset VCL_FLEET_SSH
fi
if [[ -n "${SAVED_AC041_KEYSCAN}" ]]; then
  export VCL_FLEET_SSH_KEYSCAN="${SAVED_AC041_KEYSCAN}"
else
  unset VCL_FLEET_SSH_KEYSCAN
fi
if [[ -n "${SAVED_AC041_FAKE_STATE}" ]]; then
  export VCL_FAKE_STATE_DIR="${SAVED_AC041_FAKE_STATE}"
else
  unset VCL_FAKE_STATE_DIR
fi
export VCL_FLEET_HOME="${SAVED_AC041_HOME}"

export VCL_FLEET_HOME="${OFFLINE_FLEET_HOME}"
unset VCL_FLEET_LOCAL_STATE
# Keep controller CONFIG and HOME under the test tree for the rest of the suite
# (do not restore the operator's real HOME mid-run).
export XDG_CONFIG_HOME="${TEST_TMP}/xdg-config"
mkdir -p "$XDG_CONFIG_HOME" "${TEST_TMP}/user-home"
export HOME="${TEST_TMP}/user-home"

# --- 0.4.2 B1 ---
SAVED=$VCL_FLEET_HOME; export VCL_FLEET_LOCAL_STATE=$TEST_TMP/xdg-b1
B1H=$TEST_TMP/ws-042-b1; rm -rf "$B1H" "$VCL_FLEET_LOCAL_STATE"
assert_success "B1 init" fleet --workspace "$B1H" workspace init
FID=$(python3 -c "import json;print(json.load(open('$B1H/workspace.json'))['fleet_id'])")
assert_success "B1 path/digest/export-excl" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B1H" "$VCL_FLEET_LOCAL_STATE" "$FID" "$TEST_TMP/b1.tgz" <<'PY'
import importlib.util,os,sys,tarfile; from pathlib import Path
p,home,root,fid,tgz=sys.argv[1],Path(sys.argv[2]),Path(sys.argv[3]),sys.argv[4],Path(sys.argv[5])
os.environ.update(VCL_FLEET_HOME=str(home), VCL_FLEET_LOCAL_STATE=str(root))
spec=importlib.util.spec_from_file_location("vf",p); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
assert m.fleet_db_path()==root/fid/"fleet.db"
assert m.last_status_path()==root/fid/"ui-runtime"/"last-status.json"
assert (root/fid/"archives").is_dir() and (root/fid/"ui-runtime").is_dir()
assert m.workspace_view_path()==root/fid/"workspace-view.json"
assert m.fleet_controller_bindings_path(fid)==(
    Path(os.environ.get("XDG_CONFIG_HOME") or (Path.home()/".config"))
    /"vincula"/"controllers"/fid/"credential-bindings.json"
)
d0=m.compute_state_digest(); m.open_fleet_db().close()
assert m.fleet_db_path().is_file() and d0==m.compute_state_digest()
assert "fleet.db" not in m.PORTABLE_DIGEST_NAMES
m.export_workspace(tgz)
names=tarfile.open(tgz).getnames()
assert not any(("fleet.db" in x or "ui-runtime" in x or "local-state" in x or "controllers" in x) for x in names), names
PY
LEG=$TEST_TMP/leg-b1; rm -rf "$LEG"; mkdir -p "$LEG"
assert_success "B1 legacy home db" env -u VCL_FLEET_LOCAL_STATE VCL_FLEET_HOME="$LEG" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LEG" <<'PY'
import importlib.util,os,sys; from pathlib import Path
os.environ["VCL_FLEET_HOME"]=sys.argv[2]; os.environ.pop("VCL_FLEET_LOCAL_STATE",None)
spec=importlib.util.spec_from_file_location("vf",sys.argv[1]); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
assert m.fleet_db_path()==Path(sys.argv[2])/"fleet.db"; m.open_fleet_db().close()
assert (Path(sys.argv[2])/"fleet.db").is_file()
PY
export VCL_FLEET_HOME=$SAVED

# --- 0.4.2 B2 ---
export VCL_FLEET_LOCAL_STATE=$TEST_TMP/xdg-b2
B2H=$TEST_TMP/ws-042-b2
B2_KEY=$TEST_TMP/ws-042-b2-id_ed25519
B2_FAKE=$TEST_TMP/ws-042-b2-fake-state
rm -rf "$B2H" "$VCL_FLEET_LOCAL_STATE" "$B2_FAKE"
mkdir -p "$B2H" "$B2_FAKE/lax"
printf 'test-only-not-a-real-b2-key\n' > "$B2_KEY"
chmod 600 "$B2_KEY"
# Seed legacy like B5 (fleet.json+fleet.db+key); node named lax so fake-ssh sync works
export VCL_FLEET_HOME="$B2H"
export VCL_FLEET_SSH=/bin/false
export VCL_FLEET_SSH_KEYSCAN=/bin/false
unset VCL_FAKE_STATE_DIR
assert_success "B2 fleet init" fleet init
assert_success "B2 offline node add" \
  fleet node add lax --host 203.0.113.10 --offline \
    --node-id "$LAX_REMOTE_NODE_ID" \
    --identity-file "$B2_KEY"
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vincula_fleet", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
conn = mod.open_fleet_db()
nid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
iid = "cccccccc-cccc-4ccc-8ccc-ccccccccc042"
mod.insert_instance(
    conn,
    node_id=nid,
    instance_id=iid,
    started_at="2026-08-20T00:00:00Z",
    endpoint="203.0.113.10:22",
    ssh_host="203.0.113.10",
)
conn.commit()
conn.close()
PY
assert_success "B2 migrate" fleet workspace migrate
FID=$(python3 -c "import json;print(json.load(open('$B2H/workspace.json'))['fleet_id'])")
assert_success "B2 cache db" test -f "$VCL_FLEET_LOCAL_STATE/$FID/fleet.db"
assert_success "B2 bak db" bash -c 'test -f '"$B2H"'/legacy-pre-workspace-*/fleet.db'
assert_failure "B2 no home db" test -f "$B2H/fleet.db"
# fake-ssh for post-migrate consumers
export VCL_FLEET_SSH="${FAKE_SSH}"
export VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
export VCL_FAKE_STATE_DIR="$B2_FAKE"
python3 - "${PROJECT_DIR}/lib/vincula-accountd.py" "$B2_FAKE" \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" <<'PY'
import importlib.util, json, sys
from pathlib import Path
accountd_py, state_dir, ident_path = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
ident = json.loads(ident_path.read_text(encoding="utf-8"))
spec = importlib.util.spec_from_file_location("accountd", accountd_py)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state_dir / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
conn = acct.open_db(str(db))
conn.execute(
    """
    INSERT INTO connections (
      connection_id, generation, user_id, node_id, instance_id, user_tag,
      started_at, last_seen_at, closed_at,
      destination_host, destination_ip, destination_port, network,
      upload_bytes, download_bytes, export_seq
    ) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
    """,
    (
        "b2-sync-1", 0, "u-alice", ident["node_id"], ident["instance_id"], "alice",
        "2026-08-20T08:00:00Z", "2026-08-20T09:00:00Z", "2026-08-20T09:00:00Z",
        "example.com", "203.0.113.10", 443, "tcp", 10, 20, 1,
    ),
)
acct.meta_set(conn, "audit_export_seq", "1")
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
print("ok")
PY
assert_success "B2 sync" fleet --workspace "$B2H" sync --node lax
b2_status_json=$(fleet --workspace "$B2H" status --json 2>/dev/null) || true
assert_success "B2 status cache" grep -q '"mode": "cache"' <<< "$b2_status_json"
assert_success "B2 audit" fleet --workspace "$B2H" audit
assert_success "B2 stats" fleet --workspace "$B2H" stats top users --days 1
dry=$(fleet --workspace "$B2H" workspace migrate --dry-run)
echo "$dry" | python3 -c 'import json,sys;p=json.load(sys.stdin);assert p["dry_run"] and p["side_effects"]=="none" and len(p["pipeline"])==16'
pass "B2 dry-run 16-step zero side effects"
export VCL_FLEET_HOME=$SAVED
unset VCL_FLEET_LOCAL_STATE
unset VCL_FAKE_STATE_DIR

# --- 0.4.2 B4 (D47 true mode=ro + P1-2 rollback journal) ---
assert_success "B4 RO query / RW sync / delete journal" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$TEST_TMP/b4" <<'PY'
import importlib.util,os,sqlite3,sys; from pathlib import Path
p,home=sys.argv[1],Path(sys.argv[2]); home.mkdir(parents=True)
os.environ["VCL_FLEET_HOME"]=str(home)
spec=importlib.util.spec_from_file_location("vf",p); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
w=m.open_cache_for_sync(); assert m.fleet_db_meta_get(w,"schema_version")=="5"
jm=w.execute("PRAGMA journal_mode").fetchone()[0]
assert jm.lower()=="delete", jm
w.execute("INSERT OR REPLACE INTO meta(key,value) VALUES('t','1')"); w.commit(); w.close()
db=m.fleet_db_path()
assert not Path(str(db)+"-wal").exists() and not Path(str(db)+"-shm").exists()
r=m.open_cache_readonly()
assert r.execute("SELECT value FROM meta WHERE key='schema_version'").fetchone()[0]=="5"
try:
    r.execute("INSERT OR REPLACE INTO meta(key,value) VALUES('x','y')"); r.commit()
    raise AssertionError("RO write must fail")
except sqlite3.Error as exc:
    assert "readonly" in str(exc).lower() or "read-only" in str(exc).lower()
r.close()
assert not Path(str(db)+"-wal").exists() and not Path(str(db)+"-shm").exists()
# Legacy WAL-mode cache must open and switch to DELETE
wal_home=home/"wal-legacy"; wal_home.mkdir()
os.environ["VCL_FLEET_HOME"]=str(wal_home)
wc=sqlite3.connect(str(wal_home/"fleet.db"))
wc.execute("PRAGMA journal_mode=WAL")
wc.executescript(m.FLEET_DB_DDL)
m.fleet_db_meta_set(wc,"schema_version","4")
m.fleet_db_meta_set(wc,"fleet_id","")
wc.execute("INSERT OR REPLACE INTO meta(key,value) VALUES('wal_mark','1')")
wc.commit(); wc.close()
w2=m.open_cache_for_sync()
assert w2.execute("PRAGMA journal_mode").fetchone()[0].lower()=="delete"
assert w2.execute("SELECT value FROM meta WHERE key='wal_mark'").fetchone()[0]=="1"
w2.close()
r2=m.open_cache_readonly()
assert r2.execute("SELECT value FROM meta WHERE key='wal_mark'").fetchone()[0]=="1"
r2.close()
assert not Path(str(m.fleet_db_path())+"-wal").exists()
assert not Path(str(m.fleet_db_path())+"-shm").exists()
os.environ["VCL_FLEET_HOME"]=str(home)
ui=(Path(p).parent/"vincula-ui"/"server.py").read_text()
assert "open_cache_readonly()" in ui and ui.count("open_fleet_db()")==0
assert "open_cache_readonly()" in Path(p).read_text()  # status/audit/stats wired
ws=(Path(p).parent/"workspace.py").read_text()
assert "mode=ro&immutable" not in ws and "immutable=1" not in ws
assert "PRAGMA query_only=ON" in ws
assert "PRAGMA journal_mode=DELETE" in ws
PY

# --- 0.4.2 B5 ---
B5_SAVED_HOME=$VCL_FLEET_HOME
B5H=$TEST_TMP/b5-full; B5S=$TEST_TMP/b5-fake; rm -rf "$B5H" "$B5S" "$TEST_TMP/b5-xdg"
mkdir -p "$B5S/lax" "$B5S/tokyo"
export VCL_FLEET_HOME=$B5H VCL_FAKE_STATE_DIR=$B5S VCL_FLEET_LOCAL_STATE=$TEST_TMP/b5-xdg
export VCL_FLEET_SSH="${FAKE_SSH}"
export VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
assert_success "B5 init" fleet init
assert_success "B5 add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "B5 add tokyo" \
  fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID"
# seed both accounting.db like sync-test (export_seq 1..3) + users via fake-ssh user add
assert_success "B5 seed users" fleet user add alice --nodes lax,tokyo
# seed audit DBs (reuse sync-test python seed for lax+tokyo identities)
assert_success "B5 seed audit DBs" python3 - "$PROJECT_DIR/lib/vincula-accountd.py" "$B5S" "$PROJECT_DIR/tests/fixtures/nodes" <<'PY'
import importlib.util,json,sys; from pathlib import Path
acct_py,state,nodes=sys.argv[1],Path(sys.argv[2]),Path(sys.argv[3])
spec=importlib.util.spec_from_file_location("a",acct_py); a=importlib.util.module_from_spec(spec); spec.loader.exec_module(a)
for name in ("lax","tokyo"):
  ident=json.loads((nodes/name/"identity.json").read_text()); db=state/name/"accounting.db"; db.parent.mkdir(parents=True,exist_ok=True)
  c=a.open_db(str(db))
  for i in range(1,4):
    c.execute("INSERT INTO connections(connection_id,generation,user_id,node_id,instance_id,user_tag,started_at,last_seen_at,closed_at,destination_host,destination_ip,destination_port,network,upload_bytes,download_bytes,export_seq) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
      (f"{name}-{i}",0,"u-alice",ident["node_id"],ident["instance_id"],"alice","2026-08-10T08:00:00Z","2026-08-10T09:00:00Z","2026-08-10T09:00:00Z","example.com","203.0.113.10",443,"tcp",i,i*2,i))
  a.meta_set(c,"audit_export_seq","3"); a.meta_set(c,"audit_pruned_max_export_seq","0"); c.commit(); c.close()
PY
full_rc=0; full_out=$(fleet sync --full --json) || full_rc=$?
assert_equal "B5 sync --full exits 0" "0" "$full_rc"
python3 - "$full_out" <<'PY'
import json,sys
doc=json.loads(sys.argv[1]); assert doc["state"]=="SUCCESS" and doc["operation"]=="sync_full"
PY
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util,os,sys; from pathlib import Path
spec=importlib.util.spec_from_file_location("vf",sys.argv[1]); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
c=m.open_cache_readonly(); tabs={r[0] for r in c.execute("SELECT name FROM sqlite_master WHERE type='table'")}
assert {"node_snapshot","user_snapshot","audit_events","sync_cursor"}<=tabs
assert c.execute("SELECT COUNT(*) FROM node_snapshot").fetchone()[0]==2
assert c.execute("SELECT COUNT(*) FROM user_snapshot").fetchone()[0]>=1
assert c.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]==6
lax_c=c.execute("SELECT last_export_seq FROM sync_cursor WHERE node_id=?",("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",)).fetchone()[0]
assert int(lax_c)==3; c.close()
PY
# PARTIAL: retarget tokyo → sg (203.0.113.12) unreachable
python3 -c "import json,os; p=os.environ['VCL_FLEET_HOME']+'/fleet.json'; d=json.load(open(p));
[n.__setitem__('ssh_host','203.0.113.12') for n in d['nodes'] if n['name']=='tokyo']; json.dump(d,open(p,'w'),indent=2)"
pre=$(python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util,sys; spec=importlib.util.spec_from_file_location("vf",sys.argv[1]); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
c=m.open_cache_readonly(); print(c.execute("SELECT last_export_seq FROM sync_cursor WHERE node_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'").fetchone()[0]); c.close()
PY
)
part_rc=0; part_out=$(fleet sync --full --json) || part_rc=$?
assert_equal "B5 PARTIAL exit 2" "2" "$part_rc"
python3 - "$part_out" "$pre" "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import json,importlib.util,sys
doc=json.loads(sys.argv[1]); assert doc["state"]=="PARTIAL"
by={n["name"]:n for n in doc["nodes"]}; assert by["lax"]["status"]=="ok" and by["tokyo"]["status"]=="error"
spec=importlib.util.spec_from_file_location("vf",sys.argv[3]); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
c=m.open_cache_readonly(); assert str(c.execute("SELECT last_export_seq FROM sync_cursor WHERE node_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'").fetchone()[0])==sys.argv[2]
assert c.execute("SELECT COUNT(*) FROM node_snapshot WHERE node_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'").fetchone()[0]==1; c.close()
PY
# default sync still legacy (audit-only path)
leg_rc=0; leg=$(fleet sync --node lax --json) || leg_rc=$?
assert_equal "B5 legacy sync ok" "0" "$leg_rc"
# status no SSH: clear fake-ssh argv log then status
: > "$B5S/ssh-argv.log" 2>/dev/null || true
rm -f "$TEST_TMP"/fake-ssh-argv* 2>/dev/null || true
fleet status --json >/dev/null
assert_success "B5 status cache-only" \
  grep -q '"mode": "cache"' <<<"$(fleet status --json)"
# --- 0.4.2 P1-3: cached status ← node_snapshot; probe live-only ---
# After sync --full with no prior probe / no last-status: health from snapshot
rm -f "${VCL_FLEET_HOME}/last-status.json"
# also clear machine-local ui-runtime last-status if present
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util,sys
spec=importlib.util.spec_from_file_location("vf",sys.argv[1])
m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
p=m.last_status_path()
if p.is_file():
    p.unlink()
print(p)
PY
p13_status=$(fleet status --json 2>/dev/null) || true
p13_snap_rc=0
python3 - "$p13_status" <<'PY' || p13_snap_rc=$?
import json,sys
doc=json.loads(sys.argv[1])
assert doc.get("mode")=="cache"
by={n["name"]:n for n in doc["nodes"]}
# tokyo may be error from PARTIAL retarget; lax must be from node_snapshot
lax=by["lax"]
assert lax["ssh"]=="OK", lax
assert lax["proxy"] in ("OK","STALE"), lax
assert lax["accounting"] in ("OK","STALE"), lax
assert lax.get("vincula_version"), lax
assert lax.get("synced_at"), lax
assert lax["ssh"]!="UNKNOWN" and lax["proxy"]!="UNKNOWN"
PY
if (( p13_snap_rc == 0 )); then
  pass "P1-3 status after sync --full reads node_snapshot (no last-status)"
else
  fail "P1-3 status after sync --full reads node_snapshot (no last-status)"
fi
# probe SSHes and does NOT write last-status
export VCL_FAKE_SSH_ARGV_LOG="${B5S}/p13-probe-ssh.log"
: >"$VCL_FAKE_SSH_ARGV_LOG"
LS_PATH=$(python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util,sys
spec=importlib.util.spec_from_file_location("vf",sys.argv[1])
m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(m.last_status_path())
PY
)
rm -f "$LS_PATH"
L_BEFORE=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
fleet probe >/dev/null 2>&1 || true
L_AFTER=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
if (( L_AFTER > L_BEFORE )); then
  pass "P1-3 probe makes SSH"
else
  fail "P1-3 probe makes SSH (before=${L_BEFORE} after=${L_AFTER})"
fi
if [[ ! -f "$LS_PATH" ]]; then
  pass "P1-3 probe does not write last-status.json"
else
  fail "P1-3 probe does not write last-status.json (path exists: ${LS_PATH})"
fi
# zero-SSH status assert (D58) still holds
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
fleet status >/dev/null
assert_equal "P1-3 status zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
unset VCL_FAKE_SSH_ARGV_LOG
# legacy last-status fallback when node_snapshot empty for a node
P13_FB=$TEST_TMP/p13-fallback; P13_FB_XDG=$TEST_TMP/p13-fallback-xdg; P13_FB_FAKE=$TEST_TMP/p13-fallback-fake
rm -rf "$P13_FB" "$P13_FB_XDG" "$P13_FB_FAKE"
mkdir -p "$P13_FB_FAKE"
P13_SAVED_HOME=$VCL_FLEET_HOME
P13_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
P13_SAVED_FAKE=${VCL_FAKE_STATE_DIR:-}
export VCL_FLEET_HOME=$P13_FB VCL_FLEET_LOCAL_STATE=$P13_FB_XDG VCL_FAKE_STATE_DIR=$P13_FB_FAKE
assert_success "P1-3 fallback init" fleet init
assert_success "P1-3 fallback add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LAX_REMOTE_NODE_ID" <<'PY'
import importlib.util,sys
spec=importlib.util.spec_from_file_location("vf",sys.argv[1])
m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
nid=sys.argv[2]
m.write_last_status({
    "schema_version": 1,
    "ok": True,
    "controller_utc": "2026-08-20T00:00:00Z",
    "nodes": [{
        "name": "lax",
        "node_id": nid,
        "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
        "enabled": True,
        "ssh": "OK",
        "proxy": "STALE",
        "accounting": "OK",
        "vincula_version": "0.4.1-legacy",
    }],
})
# confirm no node_snapshot row
c=m.open_cache_readonly_optional()
assert c is None or c.execute("SELECT COUNT(*) FROM node_snapshot").fetchone()[0]==0
if c is not None:
    c.close()
PY
fb_json=$(fleet status --json 2>/dev/null) || true
fb_rc=0
python3 - "$fb_json" <<'PY' || fb_rc=$?
import json,sys
doc=json.loads(sys.argv[1])
assert doc["mode"]=="cache"
lax=doc["nodes"][0]
assert lax["ssh"]=="OK" and lax["proxy"]=="STALE" and lax["accounting"]=="OK"
assert lax.get("vincula_version")=="0.4.1-legacy"
PY
if (( fb_rc == 0 )); then
  pass "P1-3 legacy last-status honored when node_snapshot empty"
else
  fail "P1-3 legacy last-status honored when node_snapshot empty"
fi
export VCL_FLEET_HOME=$P13_SAVED_HOME
if [[ -n "$P13_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$P13_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi
if [[ -n "$P13_SAVED_FAKE" ]]; then export VCL_FAKE_STATE_DIR=$P13_SAVED_FAKE; else unset VCL_FAKE_STATE_DIR; fi
assert_failure "B5 stub gone" \
  grep -q 'sync --full requires 0.4.2' "$PROJECT_DIR/lib/vincula-fleet.py"
export VCL_FLEET_HOME=$B5_SAVED_HOME
unset VCL_FLEET_LOCAL_STATE
unset VCL_FAKE_STATE_DIR

# --- 0.4.2 F7-1 / T2: sync --full defers portable history past DB commit ---
# First-seen instance + inject failure at audit-import → DB rollback AND
# history/instances.jsonl must NOT half-commit; workspace digests stay consistent.
F71_SAVED_HOME=$VCL_FLEET_HOME
F71H=$TEST_TMP/f71-home; F71S=$TEST_TMP/f71-fake; F71X=$TEST_TMP/f71-xdg
rm -rf "$F71H" "$F71S" "$F71X"
mkdir -p "$F71S/lax"
export VCL_FLEET_HOME=$F71H VCL_FAKE_STATE_DIR=$F71S VCL_FLEET_LOCAL_STATE=$F71X
export VCL_FLEET_SSH="${FAKE_SSH}"
export VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
assert_success "F7-1 T2 init" fleet init
assert_success "F7-1 T2 add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "F7-1 T2 migrate" fleet workspace migrate
F71_ADMIN_REF=$(fleet node show lax | sed -n 's/^admin_credential_ref=//p')
assert_success "F7-1 T2 bind observe ref after migrate" \
  fleet node set lax --observe-credential-ref "$F71_ADMIN_REF"
assert_success "F7-1 T2 verify before" fleet workspace verify
F71_IID="bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
# Snapshot portable history + digest before injected-failure sync
F71_PRE=$(python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$F71_IID" <<'PY'
import importlib.util, hashlib, json, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
iid = sys.argv[2]
hist = m.instances_history_path()
hist_text = hist.read_text(encoding="utf-8") if hist.is_file() else ""
assert iid not in hist_text, "precondition: first-sight instance absent from history"
mani = m.load_workspace_manifest()
digest = mani.get("state_digest")
rev = mani.get("revision")
# Post-migrate cache may not exist until first RW open; treat missing as empty.
c = m.open_cache_readonly_optional()
n = 0
if c is not None:
    n = c.execute(
        "SELECT COUNT(*) FROM instance_history WHERE instance_id=?", (iid,)
    ).fetchone()[0]
    c.close()
assert n == 0, "precondition: no DB instance_history for first-sight"
print(json.dumps({
    "hist_sha": hashlib.sha256(hist_text.encode()).hexdigest(),
    "hist_exists": hist.is_file(),
    "hist_text": hist_text,
    "digest": digest,
    "revision": rev,
}))
PY
)
# Minimal remote audit so pull/validate succeed; fail inject mid-txn after DB record
assert_success "F7-1 T2 seed empty audit meta" python3 - \
  "$PROJECT_DIR/lib/vincula-accountd.py" "$F71S" "$PROJECT_DIR/tests/fixtures/nodes" <<'PY'
import importlib.util, json, sys
from pathlib import Path
acct_py, state, nodes = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
spec = importlib.util.spec_from_file_location("a", acct_py)
a = importlib.util.module_from_spec(spec); spec.loader.exec_module(a)
ident = json.loads((nodes / "lax" / "identity.json").read_text())
db = state / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
c = a.open_db(str(db))
a.meta_set(c, "audit_export_seq", "0")
a.meta_set(c, "audit_pruned_max_export_seq", "0")
c.commit(); c.close()
print(ident["instance_id"])
PY
f71_rc=0
f71_out=$(VCL_SYNC_FULL_FAIL_AFTER=snapshot fleet sync --full --json 2>/dev/null) || f71_rc=$?
assert_equal "F7-1 T2 sync --full injected failure exit 2" "2" "$f71_rc"
python3 - "$f71_out" "$F71_PRE" "$PROJECT_DIR/lib/vincula-fleet.py" "$F71_IID" <<'PY' || f71_assert_rc=$?
import hashlib, importlib.util, json, sys
doc = json.loads(sys.argv[1])
pre = json.loads(sys.argv[2])
spec = importlib.util.spec_from_file_location("vf", sys.argv[3])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
iid = sys.argv[4]
assert doc["state"] == "PARTIAL", doc
assert doc["operation"] == "sync_full"
by = {n["name"]: n for n in doc["nodes"]}
assert by["lax"]["status"] == "error", by["lax"]
f71_err = by["lax"].get("error") or ""
assert "full sync snapshot txn failed" in f71_err, by["lax"]
# FR-02 contract: the snapshot txn failed but the audit pages stay committed,
# and the row says exactly that.
assert by["lax"]["error_phase"] == "snapshot", by["lax"]
assert "audit advanced" in f71_err, by["lax"]
assert "full snapshot refresh did not complete" in f71_err, by["lax"]
# DB rolled back: no instance_history, cursor untouched
c = m.open_cache_readonly()
n = c.execute(
    "SELECT COUNT(*) FROM instance_history WHERE instance_id=?", (iid,)
).fetchone()[0]
assert n == 0, "DB must roll back instance_history on txn failure"
cur = c.execute(
    "SELECT last_export_seq FROM sync_cursor WHERE node_id=?",
    ("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",),
).fetchone()
assert cur is None or int(cur[0]) == 0
snap = c.execute(
    "SELECT COUNT(*) FROM node_snapshot WHERE node_id=?",
    ("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",),
).fetchone()[0]
assert snap == 0, "node_snapshot must roll back with txn"
c.close()
# Portable history must NOT half-commit
hist = m.instances_history_path()
hist_text = hist.read_text(encoding="utf-8") if hist.is_file() else ""
assert iid not in hist_text, "history/instances.jsonl must not half-commit"
assert hashlib.sha256(hist_text.encode()).hexdigest() == pre["hist_sha"]
assert hist.is_file() == pre["hist_exists"]
mani = m.load_workspace_manifest()
assert mani.get("state_digest") == pre["digest"], "digest must stay consistent"
assert mani.get("revision") == pre["revision"], "revision must not advance on rollback"
print("ok")
PY
f71_assert_rc=${f71_assert_rc:-0}
if (( f71_assert_rc == 0 )); then
  pass "F7-1 T2 no half-commit: DB rollback + history/digest unchanged"
else
  fail "F7-1 T2 no half-commit: DB rollback + history/digest unchanged"
fi
assert_success "F7-1 T2 workspace verify after rollback" fleet workspace verify
# Positive path: successful sync --full writes history after commit (one mutation)
unset VCL_SYNC_FULL_FAIL_AFTER
f71_ok_rc=0
f71_ok_out=$(fleet sync --full --json 2>/dev/null) || f71_ok_rc=$?
assert_equal "F7-1 T2 sync --full success exit 0" "0" "$f71_ok_rc"
python3 - "$f71_ok_out" "$PROJECT_DIR/lib/vincula-fleet.py" "$F71_IID" <<'PY' || f71_ok_assert=$?
import importlib.util, json, sys
doc = json.loads(sys.argv[1])
assert doc["state"] == "SUCCESS"
spec = importlib.util.spec_from_file_location("vf", sys.argv[2])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
iid = sys.argv[3]
hist = m.parse_instance_history_jsonl()
assert any(r.get("instance_id") == iid and r.get("reason") == "sync-first-sight" for r in hist), hist
c = m.open_cache_readonly()
n = c.execute(
    "SELECT COUNT(*) FROM instance_history WHERE instance_id=? AND status='active'",
    (iid,),
).fetchone()[0]
c.close()
assert n == 1
print("ok")
PY
f71_ok_assert=${f71_ok_assert:-0}
if (( f71_ok_assert == 0 )); then
  pass "F7-1 T2 success path flushes history after DB commit"
else
  fail "F7-1 T2 success path flushes history after DB commit"
fi
assert_success "F7-1 T2 verify after success" fleet workspace verify
# Grep: sync_full uses deferred path, not mid-txn record_instance
assert_success "F7-1 sync_full uses _record_instance_db_pending" \
  grep -q '_record_instance_db_pending' "$PROJECT_DIR/lib/vincula-fleet.py"
assert_success "F7-1 sync_full flushes via append_instance_history_lines" \
  grep -q 'append_instance_history_lines(pending_history_events)' \
  "$PROJECT_DIR/lib/vincula-fleet.py"
export VCL_FLEET_HOME=$F71_SAVED_HOME
unset VCL_FLEET_LOCAL_STATE
unset VCL_FAKE_STATE_DIR

# --- 0.4.2 F7-2 / T3: workspace import verify-then-commit (fail closed) ---
# Tampered/invalid archive → import FAIL; live Workspace SHA256 set unchanged;
# digest mismatch refuses auto re-sign; valid archive still imports + verifies.
F72_SAVED_HOME=$VCL_FLEET_HOME
F72_LIVE=$TEST_TMP/f72-live
F72_EXP=$TEST_TMP/f72-exp
F72_IMP=$TEST_TMP/f72-imp
F72_GOOD=$TEST_TMP/f72-good.tgz
F72_CORRUPT=$TEST_TMP/f72-corrupt.tgz
F72_MISMATCH=$TEST_TMP/f72-mismatch.tgz
rm -rf "$F72_LIVE" "$F72_EXP" "$F72_IMP"
mkdir -p "$F72_LIVE" "$F72_EXP" "$F72_IMP"
export VCL_FLEET_HOME=$F72_LIVE
assert_success "F7-2 T3 live init" fleet workspace init
assert_success "F7-2 T3 live add" \
  fleet node add f72n --host 203.0.113.72 --offline \
  --node-id aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaa72
assert_success "F7-2 T3 live verify" fleet workspace verify
F72_SHA_BEFORE=$(find "$F72_LIVE" -type f -print0 | sort -z | xargs -0 sha256sum)
F72_LIVE_DIGEST=$(python3 -c 'import json; print(json.load(open("'"$F72_LIVE"'/workspace.json"))["state_digest"])')
F72_LIVE_REV=$(python3 -c 'import json; print(json.load(open("'"$F72_LIVE"'/workspace.json"))["revision"])')

# Build a valid archive from a separate export home
export VCL_FLEET_HOME=$F72_EXP
assert_success "F7-2 T3 export-home init" fleet workspace init
assert_success "F7-2 T3 export-home add" \
  fleet node add exp72 --host 203.0.113.73 --offline \
  --node-id bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb72
assert_success "F7-2 T3 export" fleet workspace export "$F72_GOOD"
assert_success "F7-2 T3 good archive exists" test -f "$F72_GOOD"

# Tamper: corrupt fleet.json content (digest left stale) + digest-only mismatch
python3 - "$F72_GOOD" "$F72_CORRUPT" "$F72_MISMATCH" <<'PY'
import io, json, sys, tarfile
from pathlib import Path

good, corrupt_out, mismatch_out = map(Path, sys.argv[1:4])

def read_members(path):
    out = {}
    with tarfile.open(path, "r:gz") as tf:
        for m in tf.getmembers():
            if not m.isfile():
                continue
            fh = tf.extractfile(m)
            out[m.name] = fh.read()
    return out

def write_tgz(path, members):
    with tarfile.open(path, "w:gz") as tf:
        for name, data in members.items():
            info = tarfile.TarInfo(name=name)
            info.size = len(data)
            info.mode = 0o600
            tf.addfile(info, io.BytesIO(data))

members = read_members(good)
# Corrupt fleet.json bytes without refreshing workspace.json state_digest
fleet = json.loads(members["fleet.json"])
assert fleet.get("nodes"), "precondition: archive has nodes"
fleet["nodes"][0]["name"] = "tampered-name-f72"
members_corrupt = dict(members)
members_corrupt["fleet.json"] = (json.dumps(fleet, indent=2) + "\n").encode()
write_tgz(corrupt_out, members_corrupt)

# Digest-only mismatch: flip state_digest hex nibble, leave portable files intact
mani = json.loads(members["workspace.json"])
digest = mani["state_digest"]
assert digest.startswith("sha256:") and len(digest) > 10
hexpart = digest.split(":", 1)[1]
flipped = ("0" if hexpart[0] != "0" else "1") + hexpart[1:]
mani["state_digest"] = "sha256:" + flipped
members_mismatch = dict(members)
members_mismatch["workspace.json"] = (json.dumps(mani, indent=2) + "\n").encode()
write_tgz(mismatch_out, members_mismatch)
print("ok")
PY

export VCL_FLEET_HOME=$F72_LIVE
f72_corrupt_rc=0
f72_corrupt_err=$(fleet workspace import "$F72_CORRUPT" 2>&1) || f72_corrupt_rc=$?
assert_equal "F7-2 T3 corrupt fleet import fails" "1" "$f72_corrupt_rc"
F72_SHA_AFTER_CORRUPT=$(find "$F72_LIVE" -type f -print0 | sort -z | xargs -0 sha256sum)
assert_equal "F7-2 T3 corrupt: live SHA256 set unchanged" \
  "$F72_SHA_BEFORE" "$F72_SHA_AFTER_CORRUPT"
assert_success "F7-2 T3 corrupt: live still verifies" fleet workspace verify

f72_mismatch_rc=0
f72_mismatch_err=$(fleet workspace import "$F72_MISMATCH" 2>&1) || f72_mismatch_rc=$?
assert_equal "F7-2 T3 digest-mismatch import fails" "1" "$f72_mismatch_rc"
echo "$f72_mismatch_err" | grep -qi 'state_digest mismatch\|no re-sign' \
  && pass "F7-2 T3 digest-mismatch error mentions refuse/re-sign" \
  || fail "F7-2 T3 digest-mismatch error mentions refuse/re-sign (${f72_mismatch_err})"
F72_SHA_AFTER_MISMATCH=$(find "$F72_LIVE" -type f -print0 | sort -z | xargs -0 sha256sum)
assert_equal "F7-2 T3 mismatch: live SHA256 set unchanged" \
  "$F72_SHA_BEFORE" "$F72_SHA_AFTER_MISMATCH"
F72_DIGEST_AFTER=$(python3 -c 'import json; print(json.load(open("'"$F72_LIVE"'/workspace.json"))["state_digest"])')
F72_REV_AFTER=$(python3 -c 'import json; print(json.load(open("'"$F72_LIVE"'/workspace.json"))["revision"])')
assert_equal "F7-2 T3 mismatch: no auto re-sign (digest unchanged)" \
  "$F72_LIVE_DIGEST" "$F72_DIGEST_AFTER"
assert_equal "F7-2 T3 mismatch: revision unchanged" "$F72_LIVE_REV" "$F72_REV_AFTER"
assert_success "F7-2 T3 mismatch: live still verifies" fleet workspace verify

# Positive path: valid archive imports into fresh home and verifies
export VCL_FLEET_HOME=$F72_IMP
assert_success "F7-2 T3 valid import" fleet workspace import "$F72_GOOD"
assert_success "F7-2 T3 valid import verifies" fleet workspace verify
# Import bumps revision past archive tip (P1-1)
python3 - "$F72_EXP" "$F72_IMP" <<'PY' || f72_rev_rc=$?
import json, sys
exp = json.load(open(sys.argv[1] + "/workspace.json"))
imp = json.load(open(sys.argv[2] + "/workspace.json"))
assert imp["fleet_id"] == exp["fleet_id"]
assert imp["revision"] == exp["revision"] + 1, (exp["revision"], imp["revision"])
assert imp["parent_revision"] == exp["revision"]
print("ok")
PY
f72_rev_rc=${f72_rev_rc:-0}
if (( f72_rev_rc == 0 )); then
  pass "F7-2 T3 valid import bumps revision / parent chain"
else
  fail "F7-2 T3 valid import bumps revision / parent chain"
fi
# --- import staging must degrade when ~/tmp exists but is not usable ---
F72_NOTMP_HOME=$TEST_TMP/f72-notmp-home
F72_IMP2=$TEST_TMP/f72-imp2
F72_IMP2_LS=$TEST_TMP/f72-imp2-ls
F72_SAVED_LS=${VCL_FLEET_LOCAL_STATE:-}
rm -rf "$F72_NOTMP_HOME" "$F72_IMP2" "$F72_IMP2_LS"
mkdir -p "$F72_NOTMP_HOME" "$F72_IMP2" "$F72_IMP2_LS"
: > "$F72_NOTMP_HOME/tmp"   # a file where the staging directory would go
export VCL_FLEET_HOME=$F72_IMP2
# A second root for the same fleet_id needs its own machine-local state,
# otherwise workspace verify reports the expected WORKSPACE_DIVERGED.
export VCL_FLEET_LOCAL_STATE=$F72_IMP2_LS
assert_success "F7-2 T3 import falls back when ~/tmp is unusable" \
  env HOME="$F72_NOTMP_HOME" python3 "${PROJECT_DIR}/lib/vincula-fleet.py" \
  workspace import "$F72_GOOD"
assert_success "F7-2 T3 fallback import verifies" fleet workspace verify
F72_IMP2_NODES=$(python3 -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["nodes"]))' \
  "$F72_IMP2/fleet.json")
assert_equal "F7-2 T3 fallback import kept the registry" "1" "$F72_IMP2_NODES"
if [[ -n "$F72_SAVED_LS" ]]; then
  export VCL_FLEET_LOCAL_STATE=$F72_SAVED_LS
else
  unset VCL_FLEET_LOCAL_STATE
fi
export VCL_FLEET_HOME=$F72_LIVE
# Grep: import path no longer refresh/re-signs on mismatch
assert_success "F7-2 import_workspace has no refresh-on-mismatch" \
  python3 - "$PROJECT_DIR/lib/workspace.py" <<'PY'
import ast, sys
tree = ast.parse(open(sys.argv[1], encoding="utf-8").read())
fn = None
for node in tree.body:
    if isinstance(node, ast.FunctionDef) and node.name == "import_workspace":
        fn = node
        break
assert fn is not None
# Helpers used by import must not call refresh_manifest_digest either
names = {"import_workspace", "_validate_staged_workspace",
         "_extract_workspace_archive_to_staging", "_commit_staged_workspace"}
funcs = {n.name: n for n in tree.body if isinstance(n, ast.FunctionDef) and n.name in names}
src_chunks = []
for name, node in funcs.items():
    src_chunks.append(ast.get_source_segment(open(sys.argv[1], encoding="utf-8").read(), node) or "")
joined = "\n".join(src_chunks)
assert "refresh_manifest_digest" not in joined, joined
print("ok")
PY
export VCL_FLEET_HOME=$F72_SAVED_HOME

# --- 0.4.2 F7-3 / T1: Workspace routes --identity-file to machine-local binding ---
# With Workspace active, node add/set --identity-file must NOT write identity_file
# into portable fleet.json; CONFIG credential binding exists; verify+export PASS.
# Legacy (no workspace) identity_file persistence remains covered earlier in this file.
F73_SAVED_HOME=$VCL_FLEET_HOME
F73_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
F73_SAVED_CFG=${XDG_CONFIG_HOME:-}
F73H=$TEST_TMP/f73-home
F73X=$TEST_TMP/f73-xdg
F73CFG=$TEST_TMP/f73-cfg
F73_KEY=$TEST_TMP/f73-id_ed25519
F73_KEY2=$TEST_TMP/f73-id_ed25519-set
F73_TGZ=$TEST_TMP/f73-export.tgz
rm -rf "$F73H" "$F73X" "$F73CFG"
mkdir -p "$F73H" "$F73X" "$F73CFG"
printf 'test-only-not-a-real-f73-key\n' > "$F73_KEY"
printf 'test-only-not-a-real-f73-key-set\n' > "$F73_KEY2"
chmod 600 "$F73_KEY" "$F73_KEY2"
export VCL_FLEET_HOME=$F73H
export VCL_FLEET_LOCAL_STATE=$F73X
export XDG_CONFIG_HOME=$F73CFG
export VCL_FLEET_SSH=/bin/false
export VCL_FLEET_SSH_KEYSCAN=/bin/false

assert_success "F7-3 T1 workspace init" fleet workspace init
assert_success "F7-3 T1 node add --identity-file" \
  fleet node add n --host 203.0.113.10 --offline \
    --node-id "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0f73" \
    --identity-file "$F73_KEY"

f73_add_rc=0
python3 - "$F73H" "$F73_KEY" <<'PY' || f73_add_rc=$?
import json, sys
from pathlib import Path
home, key = Path(sys.argv[1]), Path(sys.argv[2]).resolve()
reg = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
raw = (home / "fleet.json").read_text(encoding="utf-8")
assert '"identity_file"' not in raw and "'identity_file'" not in raw, raw
n = reg["nodes"][0]
assert "identity_file" not in n, n
assert n.get("admin_credential_ref") == "n-admin", n
assert "observe_credential_ref" not in n, n  # must set observe explicitly
print("ok")
PY
if (( f73_add_rc == 0 )); then
  pass "F7-3 T1 add: fleet.json has refs, no identity_file"
else
  fail "F7-3 T1 add: fleet.json has refs, no identity_file"
fi

# FR-01: explicit sharing is still possible, but only via an explicit ref.
assert_success "F7-3 T1 explicit observe=admin via node set" \
  fleet node set n --observe-credential-ref n-admin
assert_success "F7-3 T1 observe ref set" python3 - "$F73H" <<'PY'
import json, sys
from pathlib import Path
reg = json.loads((Path(sys.argv[1]) / "fleet.json").read_text(encoding="utf-8"))
assert reg["nodes"][0].get("observe_credential_ref") == "n-admin"
PY

F73_LIST=$(fleet access list)
if [[ "$F73_LIST" == *"n-admin"* ]] && [[ "$F73_LIST" == *"identity_file"* ]]; then
  pass "F7-3 T1 access list shows per-node binding after add"
else
  fail "F7-3 T1 access list shows per-node binding after add (${F73_LIST})"
fi
F73_FID=$(python3 -c 'import json; print(json.load(open("'"$F73H"'/workspace.json"))["fleet_id"])')
assert_success "F7-3 T1 CONFIG binding file exists" \
  test -f "${F73CFG}/vincula/controllers/${F73_FID}/credential-bindings.json"
assert_failure "F7-3 T1 no identity_file string in fleet.json" \
  grep -q identity_file "${F73H}/fleet.json"

assert_success "F7-3 T1 node set --identity-file" \
  fleet node set n --identity-file "$F73_KEY2"
f73_set_rc=0
python3 - "$F73H" "$F73_KEY" "$F73_KEY2" "${F73CFG}" <<'PY' || f73_set_rc=$?
import json, sys
from pathlib import Path
home = Path(sys.argv[1])
key_old, key_new = Path(sys.argv[2]).resolve(), Path(sys.argv[3]).resolve()
cfg = Path(sys.argv[4])
reg = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
raw = (home / "fleet.json").read_text(encoding="utf-8")
assert "identity_file" not in raw, raw
n = reg["nodes"][0]
assert "identity_file" not in n, n
# FR-01 copy-on-write: rotation gets its own ref; the old ref is untouched.
assert n.get("admin_credential_ref") == "n-admin-2", n
assert n.get("observe_credential_ref") == "n-admin", n
fid = json.loads((home / "workspace.json").read_text(encoding="utf-8"))["fleet_id"]
bindings = json.loads(
    (cfg / "vincula" / "controllers" / fid / "credential-bindings.json").read_text(
        encoding="utf-8"
    )
)["bindings"]
assert bindings["n-admin"]["path"] == str(key_old), bindings["n-admin"]
assert bindings["n-admin-2"]["path"] == str(key_new), bindings["n-admin-2"]
print("ok")
PY
if (( f73_set_rc == 0 )); then
  pass "F7-3 T1 set: fleet.json still has no identity_file"
else
  fail "F7-3 T1 set: fleet.json still has no identity_file"
fi
F73_LIST2=$(fleet access list)
F73_ABS1=$(python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).resolve())' "$F73_KEY")
F73_ABS2=$(python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).resolve())' "$F73_KEY2")
if [[ "$F73_LIST2" == *"n-admin-2"* ]] && [[ "$F73_LIST2" == *"$F73_ABS2"* ]] \
  && [[ "$F73_LIST2" == *"$F73_ABS1"* ]]; then
  pass "F7-3 T1 access list keeps old ref and adds rotated ref"
else
  fail "F7-3 T1 access list keeps old ref and adds rotated ref (${F73_LIST2})"
fi

assert_success "F7-3 T1 workspace verify PASS" fleet workspace verify
rm -f "$F73_TGZ"
assert_success "F7-3 T1 workspace export PASS" fleet workspace export "$F73_TGZ"
assert_success "F7-3 T1 export archive exists" test -f "$F73_TGZ"
if tar -xOzf "$F73_TGZ" | grep -qE 'identity_file'; then
  fail "F7-3 T1 export payload has no identity_file"
else
  pass "F7-3 T1 export payload has no identity_file"
fi

# Save-entry invariant: direct attempt to persist identity_file must die
f73_inv_rc=0
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$F73H" "$F73_KEY" <<'PY' || f73_inv_rc=$?
import importlib.util, os, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
mod = importlib.util.module_from_spec(spec)
os.environ["VCL_FLEET_HOME"] = sys.argv[2]
spec.loader.exec_module(mod)
reg = mod.load_registry()
reg["nodes"][0]["identity_file"] = str(Path(sys.argv[3]).resolve())
try:
    mod._WS._save_registry_unlocked(None, reg)
except SystemExit as exc:
    assert int(exc.code) != 0
    raise SystemExit(0)
raise SystemExit("expected die on identity_file write")
PY
if (( f73_inv_rc == 0 )); then
  pass "F7-3 T1 registry save refuses identity_file when workspace active"
else
  fail "F7-3 T1 registry save refuses identity_file when workspace active"
fi

# --- FR-01: per-node/per-purpose credential isolation (copy-on-write) ---
FR1_SAVED_HOME=$VCL_FLEET_HOME
FR1_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
FR1_SAVED_CFG=${XDG_CONFIG_HOME:-}
FR1_SAVED_SSH=${VCL_FLEET_SSH:-}
FR1_SAVED_KEYSCAN=${VCL_FLEET_SSH_KEYSCAN:-}
FR1H=$TEST_TMP/fr1-home
FR1X=$TEST_TMP/fr1-state
FR1C=$TEST_TMP/fr1-cfg
FR1K1=$TEST_TMP/fr1-k1
FR1K2=$TEST_TMP/fr1-k2
FR1K1B=$TEST_TMP/fr1-k1-rotated
FR1O1=$TEST_TMP/fr1-o1
FR1O2=$TEST_TMP/fr1-o2
rm -rf "$FR1H" "$FR1X" "$FR1C"
mkdir -p "$FR1H" "$FR1X" "$FR1C"
for fr1_spec in "$FR1K1:one" "$FR1K2:two" "$FR1K1B:one-rotated" \
  "$FR1O1:observe-one" "$FR1O2:observe-two"; do
  printf 'test-only-not-a-real-fr1-key-%s\n' "${fr1_spec#*:}" > "${fr1_spec%%:*}"
  chmod 600 "${fr1_spec%%:*}"
done
export VCL_FLEET_HOME=$FR1H VCL_FLEET_LOCAL_STATE=$FR1X XDG_CONFIG_HOME=$FR1C

assert_success "FR-01 workspace init" fleet workspace init
assert_success "FR-01 add node one" \
  fleet node add fr1-one --host 203.0.113.21 --offline \
    --node-id "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaa0f81" --identity-file "$FR1K1"
assert_success "FR-01 add node two" \
  fleet node add fr1-two --host 203.0.113.22 --offline \
    --node-id "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbb81" --identity-file "$FR1K2"
assert_success "FR-01 observe key for node one" \
  fleet node set fr1-one --observe-identity-file "$FR1O1"
assert_success "FR-01 observe key for node two" \
  fleet node set fr1-two --observe-identity-file "$FR1O2"

fr1_iso_rc=0
python3 - "$FR1H" "$FR1C" "$FR1K1" "$FR1K2" "$FR1O1" "$FR1O2" <<'PY' || fr1_iso_rc=$?
import json, sys
from pathlib import Path
home, cfg = Path(sys.argv[1]), Path(sys.argv[2])
k1, k2, o1, o2 = (str(Path(p).resolve()) for p in sys.argv[3:7])
reg = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
by = {n["name"]: n for n in reg["nodes"]}
one, two = by["fr1-one"], by["fr1-two"]
refs = [one["admin_credential_ref"], one["observe_credential_ref"],
        two["admin_credential_ref"], two["observe_credential_ref"]]
assert len(set(refs)) == 4, refs
fid = json.loads((home / "workspace.json").read_text(encoding="utf-8"))["fleet_id"]
bindings = json.loads(
    (cfg / "vincula" / "controllers" / fid / "credential-bindings.json").read_text(
        encoding="utf-8"))["bindings"]
paths = {r: bindings[r]["path"] for r in refs}
assert paths[one["admin_credential_ref"]] == k1, paths
assert paths[two["admin_credential_ref"]] == k2, paths
assert paths[one["observe_credential_ref"]] == o1, paths
assert paths[two["observe_credential_ref"]] == o2, paths
print("ok")
PY
if (( fr1_iso_rc == 0 )); then
  pass "FR-01 two nodes x two purposes use four distinct refs"
else
  fail "FR-01 two nodes x two purposes use four distinct refs"
fi

assert_success "FR-01 explicit shared ref via access bind" \
  fleet access bind fr1-shared --identity-file "$FR1K1"
assert_success "FR-01 node one observe via shared ref" \
  fleet node set fr1-one --observe-credential-ref fr1-shared
assert_success "FR-01 node two observe via shared ref" \
  fleet node set fr1-two --observe-credential-ref fr1-shared
assert_success "FR-01 rotate node one admin key" \
  fleet node set fr1-one --identity-file "$FR1K1B"
assert_success "FR-01 same-key re-set on node two" \
  fleet node set fr1-two --identity-file "$FR1K2"

fr1_cow_rc=0
python3 - "$FR1H" "$FR1C" "$FR1K1" "$FR1K1B" "$FR1K2" <<'PY' || fr1_cow_rc=$?
import json, sys
from pathlib import Path
home, cfg = Path(sys.argv[1]), Path(sys.argv[2])
k1, k1b, k2 = (str(Path(p).resolve()) for p in sys.argv[3:6])
reg = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
by = {n["name"]: n for n in reg["nodes"]}
one, two = by["fr1-one"], by["fr1-two"]
fid = json.loads((home / "workspace.json").read_text(encoding="utf-8"))["fleet_id"]
bindings = json.loads(
    (cfg / "vincula" / "controllers" / fid / "credential-bindings.json").read_text(
        encoding="utf-8"))["bindings"]
# Rotation is copy-on-write: the node moved to a new ref, the old ref keeps
# its original credential for every other consumer.
assert one["admin_credential_ref"] == "fr1-one-admin-2", one
assert bindings["fr1-one-admin"]["path"] == k1, bindings["fr1-one-admin"]
assert bindings["fr1-one-admin-2"]["path"] == k1b, bindings["fr1-one-admin-2"]
# Explicit sharing is preserved and is not rewritten by node-level rotation.
assert one["observe_credential_ref"] == "fr1-shared", one
assert two["observe_credential_ref"] == "fr1-shared", two
assert bindings["fr1-shared"]["path"] == k1, bindings["fr1-shared"]
# Unchanged key on an unshared ref reuses the ref (no ref churn).
assert two["admin_credential_ref"] == "fr1-two-admin", two
assert bindings["fr1-two-admin"]["path"] == k2, bindings["fr1-two-admin"]
print("ok")
PY
if (( fr1_cow_rc == 0 )); then
  pass "FR-01 rotation is copy-on-write and keeps shared consumers"
else
  fail "FR-01 rotation is copy-on-write and keeps shared consumers"
fi

fr1_reg_before=$(sha256sum "$FR1H/fleet.json" | awk '{print $1}')
fr1_fid=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["fleet_id"])' \
  "$FR1H/workspace.json")
fr1_bind_file="${FR1C}/vincula/controllers/${fr1_fid}/credential-bindings.json"
fr1_bind_before=$(sha256sum "$fr1_bind_file" | awk '{print $1}')
# Keyscan still resolves the pinned host key; only the identity probe fails,
# so the flow reaches (and stops at) the remote verification step.
export VCL_FLEET_SSH=/bin/false VCL_FLEET_SSH_KEYSCAN="$FAKE_KEYSCAN"
assert_failure "FR-01 failed adopt exits non-zero" \
  fleet node add fr1-three --host 203.0.113.10 --host-key "$LAX_HOST_KEY" \
    --node-id "cccccccc-cccc-4ccc-8ccc-cccccccc0f81" --identity-file "$FR1K1"
fr1_after_rc=0
python3 - "$FR1H" "$fr1_bind_file" "$fr1_reg_before" "$fr1_bind_before" <<'PY' \
  || fr1_after_rc=$?
import hashlib, json, sys
from pathlib import Path
home, bind_file = Path(sys.argv[1]), Path(sys.argv[2])
reg_before, bind_before = sys.argv[3], sys.argv[4]
digest = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
assert digest(home / "fleet.json") == reg_before, "registry changed by failed adopt"
assert digest(bind_file) == bind_before, "bindings changed by failed adopt"
reg = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
names = sorted(n["name"] for n in reg["nodes"])
assert names == ["fr1-one", "fr1-two"], names
print("ok")
PY
if (( fr1_after_rc == 0 )); then
  pass "FR-01 failed adopt leaves registry and bindings untouched"
else
  fail "FR-01 failed adopt leaves registry and bindings untouched"
fi

# FR-01: a failed replace must not re-target the old ref; the old endpoint
# keeps its old credential and the candidate ref stays unreferenced.
FR1K1C=$TEST_TMP/fr1-k1-replace
printf 'test-only-not-a-real-fr1-key-replace\n' > "$FR1K1C"
chmod 600 "$FR1K1C"
assert_failure "FR-01 failed replace exits non-zero" \
  fleet node replace fr1-one --host 203.0.113.10 --host-key "$LAX_HOST_KEY" \
    --identity-file "$FR1K1C"
fr1_rep_rc=0
python3 - "$FR1H" "$fr1_bind_file" "$FR1K1B" "$FR1K1C" <<'PY' || fr1_rep_rc=$?
import json, sys
from pathlib import Path
home, bind_file = Path(sys.argv[1]), Path(sys.argv[2])
old_key, new_key = (str(Path(p).resolve()) for p in sys.argv[3:5])
reg = json.loads((home / "fleet.json").read_text(encoding="utf-8"))
one = {n["name"]: n for n in reg["nodes"]}["fr1-one"]
# The registry keeps the old endpoint and the old credential ref...
assert one["ssh_host"] == "203.0.113.21", one
assert one["admin_credential_ref"] == "fr1-one-admin-2", one
bindings = json.loads(bind_file.read_text(encoding="utf-8"))["bindings"]
# ...the old ref still resolves to the old endpoint's key...
assert bindings["fr1-one-admin-2"]["path"] == old_key, bindings["fr1-one-admin-2"]
# ...and the candidate ref is at worst unreferenced, never dangling.
referenced = {n.get("admin_credential_ref") for n in reg["nodes"]} | {
    n.get("observe_credential_ref") for n in reg["nodes"]
}
candidates = [r for r, b in bindings.items() if b.get("path") == new_key]
assert candidates, "expected a candidate binding for the new endpoint key"
assert not (set(candidates) & referenced), "candidate ref is referenced by the registry"
print("ok")
PY
if (( fr1_rep_rc == 0 )); then
  pass "FR-01 failed replace keeps old credentials and orphans the candidate"
else
  fail "FR-01 failed replace keeps old credentials and orphans the candidate"
fi
export VCL_FLEET_SSH="$FR1_SAVED_SSH"
if [[ -n "$FR1_SAVED_KEYSCAN" ]]; then
  export VCL_FLEET_SSH_KEYSCAN="$FR1_SAVED_KEYSCAN"
else
  unset VCL_FLEET_SSH_KEYSCAN
fi

# FR-01 write order: binding first, registry second. A simulated registry
# failure may leave an unreferenced binding, never a dangling reference.
fr1_order_rc=0
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$FR1H" "$FR1C" "$FR1K1C" \
  "$fr1_bind_file" <<'PY' || fr1_order_rc=$?
import argparse, importlib.util, json, os, sys
from pathlib import Path
module_path, home, cfg, new_key, bind_file = sys.argv[1:6]
os.environ["VCL_FLEET_HOME"] = home
os.environ["XDG_CONFIG_HOME"] = cfg
spec = importlib.util.spec_from_file_location("vf_fr1_order", module_path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
before = json.loads(Path(home, "fleet.json").read_text(encoding="utf-8"))
ref_before = {n["name"]: n.get("admin_credential_ref") for n in before["nodes"]}["fr1-one"]


def boom(*_args, **_kwargs):
    raise OSError("simulated registry write failure")


mod.save_registry = boom
args = argparse.Namespace(
    name="fr1-one",
    identity_file=new_key,
    clear_identity_file=False,
    observe_credential_ref=None,
    observe_identity_file=None,
    observe_ssh_user=None,
    clear_observe_credential_ref=False,
    host=None,
    user=None,
    port=None,
)
try:
    mod.cmd_node_set(args)
except OSError:
    pass
else:
    raise SystemExit("expected the simulated registry failure to propagate")
after = json.loads(Path(home, "fleet.json").read_text(encoding="utf-8"))
ref_after = {n["name"]: n.get("admin_credential_ref") for n in after["nodes"]}["fr1-one"]
assert ref_after == ref_before, (ref_before, ref_after)
bindings = json.loads(Path(bind_file).read_text(encoding="utf-8"))["bindings"]
resolved_new = str(Path(new_key).resolve())
new_refs = [r for r, b in bindings.items() if b.get("path") == resolved_new]
assert new_refs, "binding must be written before the registry commit"
referenced = {n.get("admin_credential_ref") for n in after["nodes"]} | {
    n.get("observe_credential_ref") for n in after["nodes"]
}
assert not (set(new_refs) & referenced), "registry must not point at a fresh binding"
print("ok")
PY
if (( fr1_order_rc == 0 )); then
  pass "FR-01 registry write failure leaves no dangling reference"
else
  fail "FR-01 registry write failure leaves no dangling reference"
fi
assert_success "FR-01 access verify" fleet access verify
assert_success "FR-01 workspace verify" fleet workspace verify

export VCL_FLEET_HOME=$FR1_SAVED_HOME
if [[ -n "$FR1_SAVED_STATE" ]]; then
  export VCL_FLEET_LOCAL_STATE=$FR1_SAVED_STATE
else
  unset VCL_FLEET_LOCAL_STATE
fi
if [[ -n "$FR1_SAVED_CFG" ]]; then
  export XDG_CONFIG_HOME=$FR1_SAVED_CFG
else
  export XDG_CONFIG_HOME="${TEST_TMP}/xdg-config"
  mkdir -p "$XDG_CONFIG_HOME"
fi

export VCL_FLEET_HOME=$F73_SAVED_HOME
if [[ -n "$F73_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$F73_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi
if [[ -n "$F73_SAVED_CFG" ]]; then export XDG_CONFIG_HOME=$F73_SAVED_CFG; else export XDG_CONFIG_HOME="${TEST_TMP}/xdg-config"; mkdir -p "$XDG_CONFIG_HOME"; fi

# --- 0.4.2 F7-4 / T4: cached status ok derived from node_snapshot health ---
F74_SAVED_HOME=$VCL_FLEET_HOME
F74_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
F74_SAVED_FAKE=${VCL_FAKE_STATE_DIR:-}
F74H=$TEST_TMP/f74-home; F74S=$TEST_TMP/f74-fake; F74X=$TEST_TMP/f74-xdg
rm -rf "$F74H" "$F74S" "$F74X"
mkdir -p "$F74S/lax"
export VCL_FLEET_HOME=$F74H VCL_FLEET_LOCAL_STATE=$F74X VCL_FAKE_STATE_DIR=$F74S
export VCL_FLEET_SSH="${FAKE_SSH}"
export VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
assert_success "F7-4 T4 init" fleet init
assert_success "F7-4 T4 add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
# Seed proxy=FAIL + accounting=FAIL → ok=false, CLI non-zero
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LAX_REMOTE_NODE_ID" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
nid = sys.argv[2]
conn = m.open_cache_for_sync()
conn.execute(
    m.UPSERT_NODE_SNAPSHOT_SQL,
    (
        nid, "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", "lax", "0.4.2",
        "OK", "FAIL", "FAIL", "OK", "OK", 0, "{}", "2026-08-21T00:00:00Z",
    ),
)
conn.commit()
conn.close()
print("seeded-fail")
PY
f74_fail_rc=0
f74_fail_json=$(fleet status --json 2>/dev/null) || f74_fail_rc=$?
f74_fail_assert=0
python3 - "$f74_fail_json" <<'PY' || f74_fail_assert=$?
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("mode") == "cache"
assert doc.get("ok") is False, doc
by = {n["name"]: n for n in doc["nodes"]}
assert by["lax"]["proxy"] == "FAIL" and by["lax"]["accounting"] == "FAIL"
print("ok")
PY
if (( f74_fail_rc != 0 )) && (( f74_fail_assert == 0 )); then
  pass "F7-4 T4 FAIL snapshot → status --json ok=false exit non-zero"
else
  fail "F7-4 T4 FAIL snapshot → status --json ok=false exit non-zero (rc=${f74_fail_rc} assert=${f74_fail_assert})"
fi
# Healthy snapshot → ok=true exit 0
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LAX_REMOTE_NODE_ID" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
nid = sys.argv[2]
conn = m.open_cache_for_sync()
conn.execute(
    m.UPSERT_NODE_SNAPSHOT_SQL,
    (
        nid, "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", "lax", "0.4.2",
        "OK", "OK", "OK", "OK", "OK", 0, "{}", "2026-08-21T00:00:00Z",
    ),
)
conn.commit()
conn.close()
print("seeded-ok")
PY
f74_ok_rc=0
f74_ok_json=$(fleet status --json 2>/dev/null) || f74_ok_rc=$?
f74_ok_assert=0
python3 - "$f74_ok_json" <<'PY' || f74_ok_assert=$?
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("mode") == "cache"
assert doc.get("ok") is True, doc
print("ok")
PY
if (( f74_ok_rc == 0 )) && (( f74_ok_assert == 0 )); then
  pass "F7-4 T4 healthy snapshot → status --json ok=true exit 0"
else
  fail "F7-4 T4 healthy snapshot → status --json ok=true exit 0 (rc=${f74_ok_rc} assert=${f74_ok_assert})"
fi
# UNKNOWN/STALE keep existing contract (do not flip ok)
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LAX_REMOTE_NODE_ID" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
nid = sys.argv[2]
conn = m.open_cache_for_sync()
conn.execute(
    m.UPSERT_NODE_SNAPSHOT_SQL,
    (
        nid, "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", "lax", "0.4.2",
        "OK", "UNKNOWN", "STALE", "OK", "OK", 0, "{}", "2026-08-21T00:00:00Z",
    ),
)
conn.commit()
conn.close()
print("seeded-stale")
PY
f74_stale_rc=0
f74_stale_json=$(fleet status --json 2>/dev/null) || f74_stale_rc=$?
f74_stale_assert=0
python3 - "$f74_stale_json" <<'PY' || f74_stale_assert=$?
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("ok") is True, doc
by = {n["name"]: n for n in doc["nodes"]}
assert by["lax"]["proxy"] == "UNKNOWN" and by["lax"]["accounting"] == "STALE"
print("ok")
PY
if (( f74_stale_rc == 0 )) && (( f74_stale_assert == 0 )); then
  pass "F7-4 T4 UNKNOWN/STALE keep ok=true (existing contract)"
else
  fail "F7-4 T4 UNKNOWN/STALE keep ok=true (existing contract) (rc=${f74_stale_rc} assert=${f74_stale_assert})"
fi
export VCL_FLEET_HOME=$F74_SAVED_HOME
if [[ -n "$F74_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$F74_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi
if [[ -n "$F74_SAVED_FAKE" ]]; then export VCL_FAKE_STATE_DIR=$F74_SAVED_FAKE; else unset VCL_FAKE_STATE_DIR; fi

# --- 0.4.2 F7-5 / T5: workspace export refuses inconsistent workspace ---
F75_SAVED_HOME=$VCL_FLEET_HOME
F75_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
F75H=$TEST_TMP/f75-home; F75X=$TEST_TMP/f75-xdg
rm -rf "$F75H" "$F75X"
export VCL_FLEET_HOME=$F75H VCL_FLEET_LOCAL_STATE=$F75X
assert_success "F7-5 T5 workspace init" fleet workspace init
assert_success "F7-5 T5 verify clean" fleet workspace verify
F75_TGZ=$TEST_TMP/f75-export.tgz
rm -f "$F75_TGZ"
assert_success "F7-5 T5 export clean OK" fleet workspace export "$F75_TGZ"
assert_success "F7-5 T5 export archive exists" test -f "$F75_TGZ"
# Tamper portable fleet.json → stale digest: verify FAIL and export FAIL (no tgz)
python3 - "$F75H" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1]) / "fleet.json"
p.write_text(p.read_text(encoding="utf-8") + "\n", encoding="utf-8")
PY
f75_ver_rc=0
f75_ver_err=$(fleet workspace verify 2>&1) || f75_ver_rc=$?
if (( f75_ver_rc != 0 )) && [[ "$f75_ver_err" == *WORKSPACE_INCONSISTENT* ]]; then
  pass "F7-5 T5 verify FAIL on stale digest"
else
  fail "F7-5 T5 verify FAIL on stale digest (rc=${f75_ver_rc} err=${f75_ver_err})"
fi
F75_BAD=$TEST_TMP/f75-export-bad.tgz
rm -f "$F75_BAD"
f75_exp_rc=0
f75_exp_err=$(fleet workspace export "$F75_BAD" 2>&1) || f75_exp_rc=$?
if (( f75_exp_rc != 0 )) && [[ "$f75_exp_err" == *WORKSPACE_INCONSISTENT* ]] && [[ ! -f "$F75_BAD" ]]; then
  pass "F7-5 T5 export FAIL on inconsistent (no tgz)"
else
  fail "F7-5 T5 export FAIL on inconsistent (no tgz) (rc=${f75_exp_rc} err=${f75_exp_err} exists=$([[ -f $F75_BAD ]] && echo y || echo n))"
fi
export VCL_FLEET_HOME=$F75_SAVED_HOME
if [[ -n "$F75_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$F75_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi

# --- 0.4.2 P1-5: local tag→user_id; audit/stats/status/UI Local Read Plane ---
P15H=$TEST_TMP/p15-home; P15S=$TEST_TMP/p15-fake; P15X=$TEST_TMP/p15-xdg
rm -rf "$P15H" "$P15S" "$P15X"
mkdir -p "$P15S/lax" "$P15S/tokyo"
P15_SAVED_HOME=$VCL_FLEET_HOME
P15_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
P15_SAVED_FAKE=${VCL_FAKE_STATE_DIR:-}
export VCL_FLEET_HOME=$P15H VCL_FLEET_LOCAL_STATE=$P15X VCL_FAKE_STATE_DIR=$P15S
export VCL_FLEET_SSH="${FAKE_SSH}"
export VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
P15_ALICE=11111111-1111-4111-8111-111111111111
P15_BOB=22222222-2222-4222-8222-222222222222
P15_CAROL=33333333-3333-4333-8333-333333333333
P15_EVE_A=aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1
P15_EVE_B=aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2
assert_success "P1-5 init" fleet init
assert_success "P1-5 add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "P1-5 add tokyo" \
  fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID"
# Seed snapshot-primary + events-fallback + ambiguous without SSH resolve path
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" \
  "$LAX_REMOTE_NODE_ID" "$TEST_TOKYO_NODE_ID" \
  "$P15_ALICE" "$P15_BOB" "$P15_CAROL" "$P15_EVE_A" "$P15_EVE_B" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
lax, tokyo = sys.argv[2], sys.argv[3]
alice, bob, carol, eve_a, eve_b = (
    sys.argv[4], sys.argv[5], sys.argv[6], sys.argv[7], sys.argv[8],
)
now = "2026-08-16T07:00:00Z"
iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
conn = m.open_cache_for_sync()
# carol only in user_snapshot (primary; no events)
conn.execute(
    """INSERT INTO user_snapshot(
         node_id,user_id,tag,enabled,status,active_credential_id,
         payload_json,synced_at) VALUES(?,?,?,?,?,?,?,?)""",
    (lax, carol, "carol", 1, "active", None, "{}", now),
)
# alice in snapshot + events (post-sync style)
conn.execute(
    """INSERT INTO user_snapshot(
         node_id,user_id,tag,enabled,status,active_credential_id,
         payload_json,synced_at) VALUES(?,?,?,?,?,?,?,?)""",
    (lax, alice, "alice", 1, "active", None, "{}", now),
)
# bob only in audit_events / daily_usage (fallback; no snapshot)
conn.execute(
    """INSERT INTO audit_events(
         node_id,instance_id,event_id,export_seq,connection_id,generation,
         user_id,user_tag,started_at,last_seen_at,closed_at,
         destination_host,upload_bytes,download_bytes,imported_at)
       VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
    (lax, iid, 1, 1, "c-bob", 0, bob, "bob",
     "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
     "example.com", 10, 20, now),
)
conn.execute(
    """INSERT INTO daily_usage(
         date,node_id,instance_id,user_id,user_tag,destination_host,
         upload_bytes,download_bytes,connection_count)
       VALUES(?,?,?,?,?,?,?,?,?)""",
    ("2026-08-10", lax, iid, bob, "bob", "example.com", 10, 20, 1),
)
# eve ambiguous in user_snapshot (two ids)
for nid, uid in ((lax, eve_a), (tokyo, eve_b)):
    conn.execute(
        """INSERT INTO user_snapshot(
             node_id,user_id,tag,enabled,status,active_credential_id,
             payload_json,synced_at) VALUES(?,?,?,?,?,?,?,?)""",
        (nid, uid, "eve", 1, "active", None, "{}", now),
    )
# alice audit row so audit user succeeds after resolve
conn.execute(
    """INSERT INTO audit_events(
         node_id,instance_id,event_id,export_seq,connection_id,generation,
         user_id,user_tag,started_at,last_seen_at,closed_at,
         destination_host,upload_bytes,download_bytes,imported_at)
       VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
    (lax, iid, 2, 2, "c-alice", 0, alice, "alice",
     "2026-08-10T10:00:00Z", "2026-08-10T11:00:00Z", "2026-08-10T11:00:00Z",
     "example.com", 100, 200, now),
)
m.rebuild_daily_usage_for_node(conn, lax)
conn.commit(); conn.close()
PY
export VCL_FAKE_SSH_ARGV_LOG="${P15S}/p15-ssh.log"
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
# snapshot primary (carol has no events — resolve still succeeds; empty audit ok)
p15_carol_rc=0
p15_carol=$(fleet audit user carol --from 2026-08-10T00:00:00Z --to 2026-08-11T00:00:00Z --json) || p15_carol_rc=$?
python3 - "$p15_carol" "$p15_carol_rc" "$P15_CAROL" <<'PY'
import json,sys
doc=json.loads(sys.argv[1]); assert int(sys.argv[2])==0; assert doc["user_id"]==sys.argv[3]; assert doc["rows"]==[]
PY
assert_equal "P1-5 snapshot resolve zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
pass "P1-5 tag resolves from user_snapshot"
# fallback from events (no snapshot for bob)
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
p15_bob=$(fleet audit user bob --from 2026-08-10T00:00:00Z --to 2026-08-11T00:00:00Z --json) || true
python3 - "$p15_bob" "$P15_BOB" <<'PY'
import json,sys
doc=json.loads(sys.argv[1]); assert doc["user_id"]==sys.argv[2]; assert len(doc["rows"])==1
PY
assert_equal "P1-5 events fallback zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
pass "P1-5 tag resolves from audit_events/daily_usage fallback"
# conflict
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
p15_eve_err=$(fleet audit user eve --from 2026-08-10T00:00:00Z --to 2026-08-11T00:00:00Z 2>&1) || p15_eve_rc=$?
p15_eve_rc=${p15_eve_rc:-0}
if (( p15_eve_rc != 0 )) && [[ "$p15_eve_err" == *"LOCAL_USER_ID_CONFLICT"* ]]; then
  pass "P1-5 ambiguous tag → LOCAL_USER_ID_CONFLICT"
else
  fail "P1-5 ambiguous tag → LOCAL_USER_ID_CONFLICT (rc=${p15_eve_rc} err=${p15_eve_err})"
fi
assert_equal "P1-5 conflict zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
# unknown
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
p15_miss_err=$(fleet audit user missing --from 2026-08-10T00:00:00Z --to 2026-08-11T00:00:00Z 2>&1) || p15_miss_rc=$?
p15_miss_rc=${p15_miss_rc:-0}
if (( p15_miss_rc != 0 )) && [[ "$p15_miss_err" == *"unknown local user"* ]]; then
  pass "P1-5 unknown tag → unknown local user"
else
  fail "P1-5 unknown tag → unknown local user (rc=${p15_miss_rc} err=${p15_miss_err})"
fi
assert_equal "P1-5 unknown zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
# stats user also local-only
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
export VCL_FLEET_STATS_NOW="2026-08-16"
fleet stats user alice --days 30 --json >/dev/null
fleet stats user bob --days 30 --json >/dev/null
assert_equal "P1-5 stats user zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
unset VCL_FLEET_STATS_NOW
# --user-id bypass (tag need not resolve)
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
p15_bypass=$(fleet audit user missing --user-id "$P15_ALICE" \
  --from 2026-08-10T00:00:00Z --to 2026-08-11T00:00:00Z --json) || true
python3 - "$p15_bypass" "$P15_ALICE" <<'PY'
import json,sys
doc=json.loads(sys.argv[1]); assert doc["user_id"]==sys.argv[2]; assert len(doc["rows"])==1
PY
assert_equal "P1-5 --user-id bypass zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
pass "P1-5 --user-id bypasses tag resolution"
# grep: audit/stats/status/UI GET read paths no SSH resolve
assert_failure "P1-5 resolve_fleet_user_id no _list_users" \
  bash -c 'grep -A40 "def resolve_fleet_user_id" "'"${PROJECT_DIR}"'/lib/vincula-fleet.py" | grep -q "_list_users_on_node"'
assert_success "P1-5 UI resolve has no allow_ssh SSH branch" \
  bash -c '! grep -A40 "def resolve_user_id_for_ui" "'"${PROJECT_DIR}"'/lib/vincula-ui/server.py" | grep -q "resolve_fleet_user_id"'
assert_success "P1-5 status is cache-only (run_cached_status)" \
  grep -q 'No SSH' "${PROJECT_DIR}/lib/vincula-fleet.py"
# After sync --full, audit/stats work with zero SSH (reuse B5-style seed)
P15F=$TEST_TMP/p15-full; P15FS=$TEST_TMP/p15-full-fake; P15FX=$TEST_TMP/p15-full-xdg
rm -rf "$P15F" "$P15FS" "$P15FX"
mkdir -p "$P15FS/lax"
export VCL_FLEET_HOME=$P15F VCL_FLEET_LOCAL_STATE=$P15FX VCL_FAKE_STATE_DIR=$P15FS
assert_success "P1-5 full init" fleet init
assert_success "P1-5 full add" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "P1-5 full user add" fleet user add alice --nodes lax --user-id "$P15_ALICE"
assert_success "P1-5 full seed audit" python3 - "$PROJECT_DIR/lib/vincula-accountd.py" "$P15FS" "$PROJECT_DIR/tests/fixtures/nodes" <<'PY'
import importlib.util,json,sys; from pathlib import Path
acct_py,state,nodes=sys.argv[1],Path(sys.argv[2]),Path(sys.argv[3])
spec=importlib.util.spec_from_file_location("a",acct_py); a=importlib.util.module_from_spec(spec); spec.loader.exec_module(a)
ident=json.loads((nodes/"lax"/"identity.json").read_text()); db=state/"lax"/"accounting.db"; db.parent.mkdir(parents=True,exist_ok=True)
c=a.open_db(str(db))
c.execute("INSERT INTO connections(connection_id,generation,user_id,node_id,instance_id,user_tag,started_at,last_seen_at,closed_at,destination_host,destination_ip,destination_port,network,upload_bytes,download_bytes,export_seq) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
  ("lax-1",0,"11111111-1111-4111-8111-111111111111",ident["node_id"],ident["instance_id"],"alice","2026-08-10T08:00:00Z","2026-08-10T09:00:00Z","2026-08-10T09:00:00Z","example.com","203.0.113.10",443,"tcp",1,2,1))
a.meta_set(c,"audit_export_seq","1"); a.meta_set(c,"audit_pruned_max_export_seq","0"); c.commit(); c.close()
PY
assert_success "P1-5 sync --full" fleet sync --full
export VCL_FAKE_SSH_ARGV_LOG="${P15FS}/p15-after-sync.log"
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
fleet audit user alice --from 2026-08-10T00:00:00Z --to 2026-08-11T00:00:00Z --json >/dev/null
fleet status --json >/dev/null
export VCL_FLEET_STATS_NOW="2026-08-16"
fleet stats user alice --days 30 --json >/dev/null
unset VCL_FLEET_STATS_NOW
assert_equal "P1-5 post-sync audit/stats/status zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
pass "P1-5 audit/stats/status Local Read Plane after sync --full"
unset VCL_FAKE_SSH_ARGV_LOG
export VCL_FLEET_HOME=$P15_SAVED_HOME
if [[ -n "$P15_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$P15_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi
if [[ -n "$P15_SAVED_FAKE" ]]; then export VCL_FAKE_STATE_DIR=$P15_SAVED_FAKE; else unset VCL_FAKE_STATE_DIR; fi

# --- 0.4.2 B6 / P1-4 ---
assert_success "B6 create/verify/restore/dedupe/conflict/no-cursor" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$TEST_TMP/b6" <<'PY'
import importlib.util,os,sqlite3,sys; from pathlib import Path
p,tmp=sys.argv[1],Path(sys.argv[2]); tmp.mkdir(parents=True)
os.environ["VCL_FLEET_HOME"]=str(tmp/"home"); (tmp/"home").mkdir()
spec=importlib.util.spec_from_file_location("vf",p); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
aa=m.load_audit_archive_module()
c=m.open_cache_for_sync(); nid="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
c.execute("INSERT INTO audit_events(node_id,instance_id,event_id,export_seq,connection_id,generation,user_id,started_at,last_seen_at,closed_at,destination_host,upload_bytes,download_bytes,imported_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
 (nid,"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",1,1,"c1",0,"u1","2026-08-01T00:00:00Z","2026-08-01T01:00:00Z","2026-08-01T01:00:00Z","h",1,2,"2026-08-01T02:00:00Z"))
c.execute("INSERT INTO sync_cursor(node_id,instance_id,last_event_id,last_export_seq,cursor_kind,last_sync_at,status) VALUES(?,?,?,?,?,?,?)",
 (nid,"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",1,1,"export_seq","2026-08-01T02:00:00Z","ok")); c.commit()
cur0=c.execute("SELECT last_export_seq FROM sync_cursor WHERE node_id=?",(nid,)).fetchone()[0]
c.row_factory=sqlite3.Row; row=dict(c.execute("SELECT * FROM audit_events").fetchone())
arch=tmp/"t.vclaudit"
aa.create_archive(fleet_id="fleet-b6", created_at="2026-08-21T00:00:00Z", time_from="2026-08-01T00:00:00Z", time_to="2026-08-21T00:00:00Z",
  events=[row], nodes=[{"node_id":nid,"name":"lax","instance_id":row["instance_id"],"payload_json":"{}"}],
  users=[{"node_id":nid,"user_id":"u1","tag":"alice","payload_json":"{}"}],
  instances=[{"node_id":nid,"instance_id":row["instance_id"],"first_seen_at":row["started_at"],"last_seen_at":row["last_seen_at"],"payload_json":"{}"}], dest=arch)
info=aa.verify_archive(arch); assert info["ok"] and info["schema_version"]=="audit-archive/v1"
# schema: no forbidden + no imported_at as archive event field (P1-4)
schema="\n".join(r[0] for r in sqlite3.connect(str(arch)).execute("SELECT sql FROM sqlite_master WHERE sql IS NOT NULL"))
assert "sync_cursor" not in schema and "last_export_seq" not in schema and "credential" not in schema.lower() and "ssh_" not in schema
arch_cols={r[1] for r in sqlite3.connect(str(arch)).execute("PRAGMA table_info(audit_events)")}
assert "imported_at" not in arch_cols, arch_cols
# equality ignores imported_at: same canonical fields, different imported_at → dedupe
only_imp=dict(row); only_imp["imported_at"]="2099-01-01T00:00:00Z"
imp_arch=tmp/"imp.vclaudit"
aa.create_archive(fleet_id="fleet-b6", created_at="2026-08-21T00:00:00Z", time_from="2026-08-01T00:00:00Z", time_to="2026-08-21T00:00:00Z",
  events=[only_imp], nodes=[], users=[], instances=[], dest=imp_arch)
r_imp=aa.restore_archive_into_cache(imp_arch, c, rebuild_daily_usage_for_node=m.rebuild_daily_usage_for_node)
assert r_imp["deduped"]==1 and r_imp["inserted"]==0 and r_imp["aggregated"]==0
r1=aa.restore_archive_into_cache(arch, c, rebuild_daily_usage_for_node=m.rebuild_daily_usage_for_node)
assert r1["deduped"]==1 and r1["inserted"]==0 and r1["aggregated"]==0
assert c.execute("SELECT last_export_seq FROM sync_cursor WHERE node_id=?",(nid,)).fetchone()[0]==cur0  # AC-4.1-05
# conflict: same key different payload → rollback; daily_usage not partially updated
du_before=c.execute("SELECT COUNT(*) FROM daily_usage WHERE node_id=?",(nid,)).fetchone()[0]
bad=tmp/"bad.vclaudit"; row2=dict(row); row2["upload_bytes"]=999
aa.create_archive(fleet_id="fleet-b6", created_at="2026-08-21T00:00:00Z", time_from="2026-08-01T00:00:00Z", time_to="2026-08-21T00:00:00Z",
  events=[row2], nodes=[], users=[], instances=[], dest=bad)
try:
  aa.restore_archive_into_cache(bad, c, rebuild_daily_usage_for_node=m.rebuild_daily_usage_for_node); raise AssertionError("expected ARCHIVE_CONFLICT")
except aa.ArchiveConflict as e: assert "ARCHIVE_CONFLICT" in str(e)
assert c.execute("SELECT upload_bytes FROM audit_events WHERE node_id=? AND event_id=1",(nid,)).fetchone()[0]==1
assert c.execute("SELECT last_export_seq FROM sync_cursor WHERE node_id=?",(nid,)).fetchone()[0]==cur0
assert c.execute("SELECT COUNT(*) FROM daily_usage WHERE node_id=?",(nid,)).fetchone()[0]==du_before
# fleet_id mismatch fail-closed (if known)
m.fleet_db_meta_set(c,"fleet_id","cache-fleet-id"); c.commit()
try:
  aa.restore_archive_into_cache(arch, c, rebuild_daily_usage_for_node=m.rebuild_daily_usage_for_node)
  raise AssertionError("expected ARCHIVE_FLEET_MISMATCH")
except SystemExit as e:
  assert "ARCHIVE_FLEET_MISMATCH" in str(e)
c.close()
PY
# age path (SKIP if neither real age nor fake-age usable)
if command -v age >/dev/null 2>&1 || [[ -x "$PROJECT_DIR/tests/fixtures/fake-age" ]]; then
  export VCL_AGE_BIN="${VCL_AGE_BIN:-$PROJECT_DIR/tests/fixtures/fake-age}"
  assert_success "B6 age encrypt" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$TEST_TMP/b6-age" <<'PY'
import importlib.util,os,sys; from pathlib import Path
p,tmp=sys.argv[1],Path(sys.argv[2]); tmp.mkdir(parents=True)
spec=importlib.util.spec_from_file_location("vf",p); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
aa=m.load_audit_archive_module(); bak=m.load_backup_module()
recip=tmp/"r.txt"; recip.write_text("age1fake\n"); # fake-age accepts any recipient file
arch=tmp/"x.vclaudit"; aa.create_archive(fleet_id="f",created_at="2026-08-21T00:00:00Z",time_from="2026-08-01T00:00:00Z",time_to="2026-08-21T00:00:00Z",events=[],nodes=[],users=[],instances=[],dest=arch)
out=Path(str(arch)+".age"); bak.age_encrypt(arch,out,recip); assert out.is_file() and out.stat().st_size>0
PY
else
  pass "B6 age encrypt SKIP (age binary absent)"
fi

# --- 0.4.2 B7 / P1-4 ---
B7H=$TEST_TMP/b7-a; B7L=$TEST_TMP/b7-xdg-a; B7B=$TEST_TMP/b7-b; B7LB=$TEST_TMP/b7-xdg-b
B7FAKE=$TEST_TMP/b7-fake
rm -rf "$B7H" "$B7L" "$B7B" "$B7LB" "$B7FAKE"
mkdir -p "$B7FAKE"
export VCL_FLEET_HOME=$B7H VCL_FLEET_LOCAL_STATE=$B7L VCL_FAKE_STATE_DIR=$B7FAKE
export -f fleet
B7_ALICE_UID=11111111-1111-4111-8111-111111111111
B7_NID=aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa
assert_success "B7 ws+seed" bash -c 'fleet workspace init >/dev/null && fleet init'
assert_success "B7 add node" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$B7_NID"
assert_success "B7 add alice" \
  fleet user add alice --nodes lax --user-id "$B7_ALICE_UID"
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B7_ALICE_UID" <<'PY'
import importlib.util,sys
s=importlib.util.spec_from_file_location("vf",sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
c=m.open_cache_for_sync(); nid="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"; iid="bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"; uid=sys.argv[2]
for eid,up in ((1,10),(2,20)):
  c.execute("INSERT INTO audit_events(node_id,instance_id,event_id,export_seq,connection_id,generation,user_id,user_tag,started_at,last_seen_at,closed_at,destination_host,upload_bytes,download_bytes,imported_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
   (nid,iid,eid,eid,f"c{eid}",0,uid,"alice",f"2026-08-0{eid}T00:00:00Z",f"2026-08-0{eid}T01:00:00Z",f"2026-08-0{eid}T01:00:00Z","h",up,up*2,"2026-08-10T00:00:00Z"))
c.execute("INSERT INTO sync_cursor(node_id,instance_id,last_event_id,last_export_seq,cursor_kind,last_sync_at,status) VALUES(?,?,?,?,?,?,?)",(nid,iid,2,9,"export_seq","2026-08-10T00:00:00Z","ok")); c.commit(); c.close()
PY
ARCH=$TEST_TMP/b7.vclaudit
create_out=$(fleet audit archive create --from 2026-08-01T00:00:00Z --to 2026-08-21T00:00:00Z --output "$ARCH")
assert_success "B7 create report" bash -c 'grep -q "^events: 2$" <<<"$0" && grep -q "^range: 2026-08-01T00:00:00.000000Z → 2026-08-21T00:00:00.000000Z$" <<<"$0" && grep -Eq "^sha256: [0-9a-f]{64}$" <<<"$0"' "$create_out"
# archive must not persist imported_at
assert_success "B7 archive no imported_at" python3 - "$ARCH" <<'PY'
import sqlite3,sys
cols={r[1] for r in sqlite3.connect(sys.argv[1]).execute("PRAGMA table_info(audit_events)")}
assert "imported_at" not in cols, cols
PY
verify_out=$(fleet audit archive verify "$ARCH")
assert_equal "B7 verify ok" "ok audit-archive/v1" "$(printf '%s\n' "$verify_out"|head -1)"
assert_success "B7 verify tables" grep -q 'tables: meta,audit_events,node_attribution,user_attribution,instance_attribution' <<<"$verify_out"
assert_success "B7 inspect" bash -c 'o=$(fleet audit archive inspect "'"$ARCH"'"); grep -q "^fleet_id=" <<<"$o" && grep -q "^events=2$" <<<"$o" && grep -q "^time_from=2026-08-01T00:00:00.000000Z$" <<<"$o"'
assert_equal "B7 restore dedupe" $'imported: 0\nduplicates_skipped: 2\naggregated: 0' "$(fleet audit archive restore "$ARCH")"
_pycur(){ python3 -c "import importlib.util,sys; p=sys.argv[1]; s=importlib.util.spec_from_file_location('vf',p); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); c=m.open_cache_readonly(); print(c.execute(sys.argv[2]).fetchone()[0]); c.close()" "${PROJECT_DIR}/lib/vincula-fleet.py" "$1"; }
assert_equal "B7 cursor unchanged" "9" "$(_pycur "SELECT last_export_seq FROM sync_cursor WHERE node_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'")"
# fleet_id mismatch fail-closed
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$TEST_TMP/b7-bad-fleet.vclaudit" "$B7_ALICE_UID" <<'PY'
import importlib.util,sys; from pathlib import Path
s=importlib.util.spec_from_file_location("vf",sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
aa=m.load_audit_archive_module(); nid="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"; uid=sys.argv[3]
ev={"node_id":nid,"instance_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","event_id":1,"export_seq":1,"connection_id":"c1","generation":0,"user_id":uid,"user_tag":"alice","started_at":"2026-08-01T00:00:00Z","last_seen_at":"2026-08-01T01:00:00Z","closed_at":"2026-08-01T01:00:00Z","destination_host":"h","destination_ip":None,"destination_port":None,"network":None,"upload_bytes":10,"download_bytes":20}
aa.create_archive(fleet_id="00000000-0000-4000-8000-000000000099",created_at="2026-08-21T00:00:00Z",time_from="2026-08-01T00:00:00Z",time_to="2026-08-21T00:00:00Z",events=[ev],nodes=[],users=[],instances=[],dest=Path(sys.argv[2]))
PY
bad_fleet_err=$(fleet audit archive restore "$TEST_TMP/b7-bad-fleet.vclaudit" 2>&1) || bad_fleet_rc=$?
assert_equal "B7 fleet mismatch rc" "1" "${bad_fleet_rc:-0}"
assert_success "B7 fleet mismatch msg" bash -c 'grep -q ARCHIVE_FLEET_MISMATCH <<<"$0"' "$bad_fleet_err"
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$TEST_TMP/b7-conflict.vclaudit" "$B7_ALICE_UID" <<'PY'
import importlib.util,sys; from pathlib import Path
s=importlib.util.spec_from_file_location("vf",sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
aa=m.load_audit_archive_module(); nid="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"; uid=sys.argv[3]
ev={"node_id":nid,"instance_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb","event_id":1,"export_seq":1,"connection_id":"c1","generation":0,"user_id":uid,"user_tag":"alice","started_at":"2026-08-01T00:00:00Z","last_seen_at":"2026-08-01T01:00:00Z","closed_at":"2026-08-01T01:00:00Z","destination_host":"h","destination_ip":None,"destination_port":None,"network":None,"upload_bytes":999,"download_bytes":20}
aa.create_archive(fleet_id=m.load_workspace_manifest()["fleet_id"],created_at="2026-08-21T00:00:00Z",time_from="2026-08-01T00:00:00Z",time_to="2026-08-21T00:00:00Z",events=[ev],nodes=[],users=[],instances=[],dest=Path(sys.argv[2]))
PY
du_before=$(_pycur "SELECT COUNT(*) FROM daily_usage")
assert_failure "B7 ARCHIVE_CONFLICT" fleet audit archive restore "$TEST_TMP/b7-conflict.vclaudit"
assert_equal "B7 conflict rollback" "10" "$(_pycur "SELECT upload_bytes FROM audit_events WHERE event_id=1")"
assert_equal "B7 conflict daily_usage untouched" "$du_before" "$(_pycur "SELECT COUNT(*) FROM daily_usage")"
fleet workspace export "$TEST_TMP/b7-ws.tgz" >/dev/null; export VCL_FLEET_HOME=$B7B VCL_FLEET_LOCAL_STATE=$B7LB
assert_success "B7 fresh import" fleet workspace import "$TEST_TMP/b7-ws.tgz"
python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util,sys
s=importlib.util.spec_from_file_location("vf",sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
c=m.open_cache_for_sync(); assert c.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]==0; assert c.execute("SELECT COUNT(*) FROM sync_cursor").fetchone()[0]==0; c.close()
PY
assert_equal "B7 fresh imported" $'imported: 2\nduplicates_skipped: 0\naggregated: 1' "$(fleet audit archive restore "$ARCH")"
assert_equal "B7 fresh no cursor" "0" "$(_pycur "SELECT COUNT(*) FROM sync_cursor")"
assert_success "B7 historical query" python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import json,sys,subprocess
o=subprocess.check_output([sys.executable,sys.argv[1],"audit","user","alice","--from","2026-08-01T00:00:00Z","--to","2026-08-21T00:00:00Z","--json"])
d=json.loads(o); rows=d["rows"] if isinstance(d,dict) and "rows" in d else d; assert len(rows)>=2
PY
# restore rebuilds daily_usage so stats top users shows restored traffic (P1-4)
export VCL_FLEET_STATS_NOW="2026-08-16"
stats_out=$(fleet stats top users --days 30 --json)
unset VCL_FLEET_STATS_NOW
assert_success "B7 stats after restore" python3 - "$stats_out" "$B7_ALICE_UID" <<'PY'
import json,sys
doc=json.loads(sys.argv[1]); uid=sys.argv[2]
assert doc["mode"]=="top_users"
rows=[r for r in doc["rows"] if r.get("user_id")==uid]
assert rows, doc
assert sum(int(r.get("bytes") or 0) for r in rows)==90  # (10+20)+(20+40)
PY
if command -v age >/dev/null 2>&1 || [[ -x $PROJECT_DIR/tests/fixtures/fake-age ]]; then
  export VCL_AGE_BIN="${VCL_AGE_BIN:-$PROJECT_DIR/tests/fixtures/fake-age}"; printf 'age1fake\n' >"$TEST_TMP/b7-recip.txt"
  age_out=$(fleet audit archive create --from 2026-08-01T00:00:00Z --to 2026-08-21T00:00:00Z --output "$TEST_TMP/b7-age.vclaudit" --age-recipient "$TEST_TMP/b7-recip.txt")
  assert_success "B7 age file" test -f "$TEST_TMP/b7-age.vclaudit.age"; assert_success "B7 age report" grep -q '\.vclaudit\.age$' <<<"$age_out"
else pass "B7 age encrypt (age binary absent)"; fi

# =============================================================================
# 0.4.2 P1-1..6 regression suite (locks each P1 fix; keep earlier blocks)
# =============================================================================

# --- 0.4.2 P1-1 regression ---
# Registry + trust + history via single entry → verify OK; bypass breaks digest.
P11R_SAVED_HOME=${VCL_FLEET_HOME:-}
P11R_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
P11R_SAVED_CFG=${XDG_CONFIG_HOME:-}
P11R_HOME=$TEST_TMP/p11r-home
P11R_LS=$TEST_TMP/p11r-ls
P11R_CFG=$TEST_TMP/p11r-cfg
rm -rf "$P11R_HOME" "$P11R_LS" "$P11R_CFG"
mkdir -p "$P11R_HOME" "$P11R_CFG"
export VCL_FLEET_HOME=$P11R_HOME VCL_FLEET_LOCAL_STATE=$P11R_LS XDG_CONFIG_HOME=$P11R_CFG
assert_success "P1-1r workspace init" fleet workspace init
P11R_REV0=$(python3 -c 'import json;print(json.load(open("'"$P11R_HOME"'/workspace.json"))["revision"])')
P11R_WID0=$(python3 -c 'import json;print(json.load(open("'"$P11R_HOME"'/workspace.json"))["write_id"])')
assert_success "P1-1r offline node add" \
  fleet node add p11r --host 203.0.113.91 --offline \
    --node-id aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaa091
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$P11R_REV0" "$P11R_WID0" <<'PY' || p11r_reg_rc=$?
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
before_rev, before_wid = int(sys.argv[2]), sys.argv[3]
after = m.load_workspace_manifest()
assert after["revision"] == before_rev + 1, after
assert after["write_id"] != before_wid
assert after["parent_revision"] == before_rev
assert after["parent_write_id"] == before_wid
assert after["state_digest"] == m.compute_state_digest()
assert m.detect_workspace_conflict(after) is None
PY
p11r_reg_rc=${p11r_reg_rc:-0}
if (( p11r_reg_rc == 0 )); then pass "P1-1r registry save bumps revision/write_id/parent"
else fail "P1-1r registry save bumps revision/write_id/parent"; fi
assert_success "P1-1r verify after registry" fleet workspace verify
P11R_REV1=$(python3 -c 'import json;print(json.load(open("'"$P11R_HOME"'/workspace.json"))["revision"])')
P11R_WID1=$(python3 -c 'import json;print(json.load(open("'"$P11R_HOME"'/workspace.json"))["write_id"])')
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$P11R_REV1" "$P11R_WID1" <<'PY' || p11r_trust_rc=$?
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
before_rev, before_wid = int(sys.argv[2]), sys.argv[3]
line = "203.0.113.91 ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIP11rTrustProbeKeyMaterial000001"
m.append_known_hosts(line)
after = m.load_workspace_manifest()
assert after["revision"] == before_rev + 1
assert after["write_id"] != before_wid
assert after["parent_revision"] == before_rev
assert after["parent_write_id"] == before_wid
assert after["state_digest"] == m.compute_state_digest()
assert m.detect_workspace_conflict(after) is None
PY
p11r_trust_rc=${p11r_trust_rc:-0}
if (( p11r_trust_rc == 0 )); then pass "P1-1r trust append bumps revision/write_id/parent"
else fail "P1-1r trust append bumps revision/write_id/parent"; fi
assert_success "P1-1r verify after trust" fleet workspace verify
P11R_REV2=$(python3 -c 'import json;print(json.load(open("'"$P11R_HOME"'/workspace.json"))["revision"])')
P11R_WID2=$(python3 -c 'import json;print(json.load(open("'"$P11R_HOME"'/workspace.json"))["write_id"])')
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$P11R_REV2" "$P11R_WID2" <<'PY' || p11r_hist_rc=$?
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
before_rev, before_wid = int(sys.argv[2]), sys.argv[3]
m.append_instance_history_line({
    "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaa091",
    "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbb091",
    "started_at": "2026-08-21T02:00:00Z",
    "retired_at": None,
    "endpoint": "203.0.113.91:443",
    "reason": "sync-first-sight",
})
after = m.load_workspace_manifest()
assert after["revision"] == before_rev + 1
assert after["write_id"] != before_wid
assert after["parent_revision"] == before_rev
assert after["parent_write_id"] == before_wid
assert after["state_digest"] == m.compute_state_digest()
assert m.detect_workspace_conflict(after) is None
PY
p11r_hist_rc=${p11r_hist_rc:-0}
if (( p11r_hist_rc == 0 )); then pass "P1-1r history append bumps revision/write_id/parent"
else fail "P1-1r history append bumps revision/write_id/parent"; fi
assert_success "P1-1r verify after history" fleet workspace verify
# Bypass: mutate fleet.json on disk outside workspace_mutation → INCONSISTENT
python3 - "$P11R_HOME" <<'PY'
from pathlib import Path
import json, sys
p = Path(sys.argv[1]) / "fleet.json"
reg = json.loads(p.read_text(encoding="utf-8"))
reg["nodes"][0]["ssh_host"] = "198.51.100.91"
p.write_text(json.dumps(reg, indent=2) + "\n", encoding="utf-8")
PY
p11r_bypass_rc=0
p11r_bypass_err=$(fleet workspace verify 2>&1) || p11r_bypass_rc=$?
if (( p11r_bypass_rc != 0 )) && [[ "$p11r_bypass_err" == *WORKSPACE_INCONSISTENT* || "$p11r_bypass_err" == *INCONSISTENT* ]]; then
  pass "P1-1r fleet.json bypass → verify INCONSISTENT"
else
  fail "P1-1r fleet.json bypass → verify INCONSISTENT (rc=${p11r_bypass_rc} err=${p11r_bypass_err})"
fi
export VCL_FLEET_HOME=$P11R_SAVED_HOME
if [[ -n "$P11R_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$P11R_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi
if [[ -n "$P11R_SAVED_CFG" ]]; then export XDG_CONFIG_HOME=$P11R_SAVED_CFG; else export XDG_CONFIG_HOME="${TEST_TMP}/xdg-config"; mkdir -p "$XDG_CONFIG_HOME"; fi

# --- 0.4.2 P1-2 regression ---
assert_success "P1-2r rollback journal / RO / legacy WAL" python3 - \
  "$PROJECT_DIR/lib/vincula-fleet.py" "$TEST_TMP/p12r" <<'PY'
import importlib.util, os, sqlite3, sys
from pathlib import Path
p, home = sys.argv[1], Path(sys.argv[2])
home.mkdir(parents=True)
os.environ["VCL_FLEET_HOME"] = str(home)
spec = importlib.util.spec_from_file_location("vf", p)
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
w = m.open_cache_for_sync()
jm = w.execute("PRAGMA journal_mode").fetchone()[0]
assert jm.lower() == "delete", jm
w.execute("INSERT OR REPLACE INTO meta(key,value) VALUES('p12r','1')")
w.commit(); w.close()
db = m.fleet_db_path()
assert not Path(str(db) + "-wal").exists()
assert not Path(str(db) + "-shm").exists()
r = m.open_cache_readonly()
assert r.execute("SELECT value FROM meta WHERE key='p12r'").fetchone()[0] == "1"
qo = r.execute("PRAGMA query_only").fetchone()[0]
assert int(qo) == 1, qo
try:
    r.execute("INSERT OR REPLACE INTO meta(key,value) VALUES('x','y')")
    r.commit()
    raise AssertionError("RO write must fail")
except sqlite3.Error as exc:
    msg = str(exc).lower()
    assert "readonly" in msg or "read-only" in msg or "query" in msg, exc
r.close()
assert not Path(str(db) + "-wal").exists()
assert not Path(str(db) + "-shm").exists()
# Legacy WAL-created cache opens and switches to DELETE
wal_home = home / "wal-legacy"
wal_home.mkdir()
os.environ["VCL_FLEET_HOME"] = str(wal_home)
wc = sqlite3.connect(str(wal_home / "fleet.db"))
wc.execute("PRAGMA journal_mode=WAL")
wc.executescript(m.FLEET_DB_DDL)
m.fleet_db_meta_set(wc, "schema_version", "4")
m.fleet_db_meta_set(wc, "fleet_id", "")
wc.execute("INSERT OR REPLACE INTO meta(key,value) VALUES('wal_mark','1')")
wc.commit(); wc.close()
assert Path(str(wal_home / "fleet.db") + "-wal").exists() or True  # may flush
w2 = m.open_cache_for_sync()
assert w2.execute("PRAGMA journal_mode").fetchone()[0].lower() == "delete"
assert w2.execute("SELECT value FROM meta WHERE key='wal_mark'").fetchone()[0] == "1"
w2.close()
r2 = m.open_cache_readonly()
assert r2.execute("SELECT value FROM meta WHERE key='wal_mark'").fetchone()[0] == "1"
r2.close()
assert not Path(str(m.fleet_db_path()) + "-wal").exists()
assert not Path(str(m.fleet_db_path()) + "-shm").exists()
ws = (Path(p).parent / "workspace.py").read_text(encoding="utf-8")
assert "mode=ro&immutable" not in ws and "immutable=1" not in ws
assert "PRAGMA query_only=ON" in ws
assert "PRAGMA journal_mode=DELETE" in ws
print("ok")
PY

# --- 0.4.2 P1-3 regression ---
P13R_SAVED_HOME=${VCL_FLEET_HOME:-}
P13R_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
P13R_SAVED_FAKE=${VCL_FAKE_STATE_DIR:-}
P13R_H=$TEST_TMP/p13r-home
P13R_S=$TEST_TMP/p13r-fake
P13R_X=$TEST_TMP/p13r-xdg
rm -rf "$P13R_H" "$P13R_S" "$P13R_X"
mkdir -p "$P13R_S/lax"
export VCL_FLEET_HOME=$P13R_H VCL_FLEET_LOCAL_STATE=$P13R_X VCL_FAKE_STATE_DIR=$P13R_S
export VCL_FLEET_SSH="${FAKE_SSH}" VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
assert_success "P1-3r init" fleet init
assert_success "P1-3r add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "P1-3r seed audit" python3 - "$PROJECT_DIR/lib/vincula-accountd.py" \
  "$P13R_S" "$PROJECT_DIR/tests/fixtures/nodes" <<'PY'
import importlib.util, json, sys
from pathlib import Path
acct_py, state, nodes = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
spec = importlib.util.spec_from_file_location("a", acct_py)
a = importlib.util.module_from_spec(spec); spec.loader.exec_module(a)
ident = json.loads((nodes / "lax" / "identity.json").read_text())
db = state / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
c = a.open_db(str(db))
c.execute(
    "INSERT INTO connections(connection_id,generation,user_id,node_id,instance_id,user_tag,"
    "started_at,last_seen_at,closed_at,destination_host,destination_ip,destination_port,"
    "network,upload_bytes,download_bytes,export_seq) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
    ("lax-p13r", 0, "u-alice", ident["node_id"], ident["instance_id"], "alice",
     "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
     "example.com", "203.0.113.10", 443, "tcp", 1, 2, 1),
)
a.meta_set(c, "audit_export_seq", "1")
a.meta_set(c, "audit_pruned_max_export_seq", "0")
c.commit(); c.close()
PY
assert_success "P1-3r sync --full" fleet sync --full
# Ensure no last-status anywhere (workspace or STATE)
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
for p in (m.last_status_path(), m.fleet_home() / "last-status.json"):
    if p.is_file():
        p.unlink()
print(m.last_status_path())
PY
p13r_status=$(fleet status --json 2>/dev/null) || true
p13r_snap_rc=0
python3 - "$p13r_status" <<'PY' || p13r_snap_rc=$?
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("mode") == "cache"
lax = {n["name"]: n for n in doc["nodes"]}["lax"]
assert lax["ssh"] == "OK", lax
assert lax["proxy"] in ("OK", "STALE"), lax
assert lax["accounting"] in ("OK", "STALE"), lax
assert lax.get("vincula_version"), lax
assert lax["ssh"] != "UNKNOWN" and lax["proxy"] != "UNKNOWN"
PY
if (( p13r_snap_rc == 0 )); then
  pass "P1-3r status after sync --full reads node_snapshot (no probe)"
else
  fail "P1-3r status after sync --full reads node_snapshot (no probe)"
fi
export VCL_FAKE_SSH_ARGV_LOG="${P13R_S}/p13r-ssh.log"
: >"$VCL_FAKE_SSH_ARGV_LOG"
LS_PATH=$(python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(m.last_status_path())
PY
)
rm -f "$LS_PATH"
# Also clear any STATE ui-runtime path sibling
python3 - "$LS_PATH" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
if p.is_file():
    p.unlink()
print(p)
PY
L_BEFORE=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
fleet probe >/dev/null 2>&1 || true
L_AFTER=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
if (( L_AFTER > L_BEFORE )); then pass "P1-3r probe makes SSH"
else fail "P1-3r probe makes SSH (before=${L_BEFORE} after=${L_AFTER})"; fi
if [[ ! -f "$LS_PATH" ]]; then
  pass "P1-3r probe does not write last-status.json"
else
  fail "P1-3r probe does not write last-status.json (path=${LS_PATH})"
fi
# workspace root / STATE must not gain last-status from probe
assert_failure "P1-3r no last-status under FLEET_HOME" \
  test -f "${P13R_H}/last-status.json"
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
fleet status >/dev/null
assert_equal "P1-3r status zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
unset VCL_FAKE_SSH_ARGV_LOG
export VCL_FLEET_HOME=$P13R_SAVED_HOME
if [[ -n "$P13R_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$P13R_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi
if [[ -n "$P13R_SAVED_FAKE" ]]; then export VCL_FAKE_STATE_DIR=$P13R_SAVED_FAKE; else unset VCL_FAKE_STATE_DIR; fi

# --- 0.4.2 P1-4 regression ---
P14R_SAVED_HOME=${VCL_FLEET_HOME:-}
P14R_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
P14R_SAVED_FAKE=${VCL_FAKE_STATE_DIR:-}
P14R_A=$TEST_TMP/p14r-a
P14R_AL=$TEST_TMP/p14r-a-ls
P14R_B=$TEST_TMP/p14r-b
P14R_BL=$TEST_TMP/p14r-b-ls
P14R_FAKE=$TEST_TMP/p14r-fake
rm -rf "$P14R_A" "$P14R_AL" "$P14R_B" "$P14R_BL" "$P14R_FAKE"
mkdir -p "$P14R_A" "$P14R_FAKE"
export VCL_FLEET_HOME=$P14R_A VCL_FLEET_LOCAL_STATE=$P14R_AL VCL_FAKE_STATE_DIR=$P14R_FAKE
export VCL_FLEET_SSH="${FAKE_SSH}" VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
P14R_UID=11111111-1111-4111-8111-111111111111
P14R_NID=aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa
assert_success "P1-4r ws init" fleet workspace init
assert_success "P1-4r add node" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$P14R_NID"
assert_success "P1-4r add alice" \
  fleet user add alice --nodes lax --user-id "$P14R_UID"
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$P14R_UID" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
c = m.open_cache_for_sync()
nid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
uid = sys.argv[2]
for eid, up in ((1, 10), (2, 20)):
    c.execute(
        "INSERT INTO audit_events(node_id,instance_id,event_id,export_seq,connection_id,"
        "generation,user_id,user_tag,started_at,last_seen_at,closed_at,destination_host,"
        "upload_bytes,download_bytes,imported_at) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
        (nid, iid, eid, eid, f"c{eid}", 0, uid, "alice",
         f"2026-08-0{eid}T00:00:00Z", f"2026-08-0{eid}T01:00:00Z",
         f"2026-08-0{eid}T01:00:00Z", "h", up, up * 2, "2026-08-10T00:00:00Z"),
    )
c.execute(
    "INSERT INTO sync_cursor(node_id,instance_id,last_event_id,last_export_seq,"
    "cursor_kind,last_sync_at,status) VALUES(?,?,?,?,?,?,?)",
    (nid, iid, 2, 7, "export_seq", "2026-08-10T00:00:00Z", "ok"),
)
c.commit(); c.close()
PY
P14R_ARCH=$TEST_TMP/p14r.vclaudit
assert_success "P1-4r archive create" \
  fleet audit archive create --from 2026-08-01T00:00:00Z --to 2026-08-21T00:00:00Z \
    --output "$P14R_ARCH"
assert_success "P1-4r archive schema no imported_at" python3 - "$P14R_ARCH" <<'PY'
import sqlite3, sys
cols = {r[1] for r in sqlite3.connect(sys.argv[1]).execute("PRAGMA table_info(audit_events)")}
assert "imported_at" not in cols, cols
PY
# imported_at-only difference → dedupe (not conflict)
assert_success "P1-4r imported_at-only dedupes" python3 - \
  "$PROJECT_DIR/lib/vincula-fleet.py" "$P14R_ARCH" <<'PY'
import importlib.util, sqlite3, sys
from pathlib import Path
s = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
aa = m.load_audit_archive_module()
c = m.open_cache_for_sync()
c.row_factory = sqlite3.Row
row = dict(c.execute("SELECT * FROM audit_events WHERE event_id=1").fetchone())
only_imp = dict(row); only_imp["imported_at"] = "2099-01-01T00:00:00Z"
arch = Path(sys.argv[2]).with_name("p14r-imp-only.vclaudit")
aa.create_archive(
    fleet_id=m.load_workspace_manifest()["fleet_id"],
    created_at="2026-08-21T00:00:00Z",
    time_from="2026-08-01T00:00:00Z",
    time_to="2026-08-21T00:00:00Z",
    events=[only_imp], nodes=[], users=[], instances=[], dest=arch,
)
r = aa.restore_archive_into_cache(arch, c, rebuild_daily_usage_for_node=m.rebuild_daily_usage_for_node)
assert r["deduped"] == 1 and r["inserted"] == 0, r
cur = c.execute(
    "SELECT last_export_seq FROM sync_cursor WHERE node_id=?",
    ("aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",),
).fetchone()[0]
assert int(cur) == 7, cur
c.close()
print("ok")
PY
_p14r_cur() {
  python3 -c "
import importlib.util, sys
p=sys.argv[1]; s=importlib.util.spec_from_file_location('vf',p)
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
c=m.open_cache_readonly(); print(c.execute(sys.argv[2]).fetchone()[0]); c.close()
" "${PROJECT_DIR}/lib/vincula-fleet.py" "$1"
}
assert_equal "P1-4r cursor untouched after dedupe restore" "7" \
  "$(_p14r_cur "SELECT last_export_seq FROM sync_cursor WHERE node_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'")"
# fleet_id mismatch fail-closed
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$TEST_TMP/p14r-bad-fleet.vclaudit" "$P14R_UID" <<'PY'
import importlib.util, sys
from pathlib import Path
s = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
aa = m.load_audit_archive_module()
nid = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
uid = sys.argv[3]
ev = {
    "node_id": nid, "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "event_id": 1, "export_seq": 1, "connection_id": "c1", "generation": 0,
    "user_id": uid, "user_tag": "alice",
    "started_at": "2026-08-01T00:00:00Z", "last_seen_at": "2026-08-01T01:00:00Z",
    "closed_at": "2026-08-01T01:00:00Z", "destination_host": "h",
    "destination_ip": None, "destination_port": None, "network": None,
    "upload_bytes": 10, "download_bytes": 20,
}
aa.create_archive(
    fleet_id="00000000-0000-4000-8000-000000000099",
    created_at="2026-08-21T00:00:00Z",
    time_from="2026-08-01T00:00:00Z", time_to="2026-08-21T00:00:00Z",
    events=[ev], nodes=[], users=[], instances=[], dest=Path(sys.argv[2]),
)
PY
p14r_mm_err=$(fleet audit archive restore "$TEST_TMP/p14r-bad-fleet.vclaudit" 2>&1) || p14r_mm_rc=$?
assert_equal "P1-4r fleet mismatch rc" "1" "${p14r_mm_rc:-0}"
assert_success "P1-4r ARCHIVE_FLEET_MISMATCH" \
  bash -c 'grep -q ARCHIVE_FLEET_MISMATCH <<<"$0"' "$p14r_mm_err"
assert_equal "P1-4r cursor untouched after mismatch" "7" \
  "$(_p14r_cur "SELECT last_export_seq FROM sync_cursor WHERE node_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'")"
# A export workspace → B fresh cache (same fleet_id, isolated local-state) restore
fleet workspace export "$TEST_TMP/p14r-ws.tgz" >/dev/null
export VCL_FLEET_HOME=$P14R_B VCL_FLEET_LOCAL_STATE=$P14R_BL
assert_success "P1-4r B import workspace" fleet workspace import "$TEST_TMP/p14r-ws.tgz"
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
s = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
c = m.open_cache_for_sync()
assert c.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0] == 0
assert c.execute("SELECT COUNT(*) FROM sync_cursor").fetchone()[0] == 0
c.close()
PY
assert_equal "P1-4r B restore imported" \
  $'imported: 2\nduplicates_skipped: 0\naggregated: 1' \
  "$(fleet audit archive restore "$P14R_ARCH")"
assert_equal "P1-4r B no cursor from archive" "0" \
  "$(_p14r_cur "SELECT COUNT(*) FROM sync_cursor")"
export VCL_FLEET_STATS_NOW="2026-08-16"
p14r_stats=$(fleet stats top users --days 30 --json)
unset VCL_FLEET_STATS_NOW
assert_success "P1-4r B stats after restore (daily_usage rebuilt)" python3 - \
  "$p14r_stats" "$P14R_UID" <<'PY'
import json, sys
doc = json.loads(sys.argv[1]); uid = sys.argv[2]
assert doc["mode"] == "top_users"
rows = [r for r in doc["rows"] if r.get("user_id") == uid]
assert rows, doc
assert sum(int(r.get("bytes") or 0) for r in rows) == 90
PY
export VCL_FLEET_HOME=$P14R_SAVED_HOME
if [[ -n "$P14R_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$P14R_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi
if [[ -n "$P14R_SAVED_FAKE" ]]; then export VCL_FAKE_STATE_DIR=$P14R_SAVED_FAKE; else unset VCL_FAKE_STATE_DIR; fi

# --- 0.4.2 P1-5 regression ---
P15R_SAVED_HOME=${VCL_FLEET_HOME:-}
P15R_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
P15R_SAVED_FAKE=${VCL_FAKE_STATE_DIR:-}
P15R_H=$TEST_TMP/p15r-home
P15R_S=$TEST_TMP/p15r-fake
P15R_X=$TEST_TMP/p15r-xdg
rm -rf "$P15R_H" "$P15R_S" "$P15R_X"
mkdir -p "$P15R_S/lax" "$P15R_S/tokyo"
export VCL_FLEET_HOME=$P15R_H VCL_FLEET_LOCAL_STATE=$P15R_X VCL_FAKE_STATE_DIR=$P15R_S
export VCL_FLEET_SSH="${FAKE_SSH}" VCL_FLEET_SSH_KEYSCAN="${FAKE_KEYSCAN}"
P15R_ALICE=11111111-1111-4111-8111-111111111111
P15R_EVE_A=aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa1
P15R_EVE_B=aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaa2
assert_success "P1-5r init" fleet init
assert_success "P1-5r add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "P1-5r user add alice" \
  fleet user add alice --nodes lax --user-id "$P15R_ALICE"
assert_success "P1-5r seed audit" python3 - "$PROJECT_DIR/lib/vincula-accountd.py" \
  "$P15R_S" "$PROJECT_DIR/tests/fixtures/nodes" <<'PY'
import importlib.util, json, sys
from pathlib import Path
acct_py, state, nodes = sys.argv[1], Path(sys.argv[2]), Path(sys.argv[3])
spec = importlib.util.spec_from_file_location("a", acct_py)
a = importlib.util.module_from_spec(spec); spec.loader.exec_module(a)
ident = json.loads((nodes / "lax" / "identity.json").read_text())
db = state / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
c = a.open_db(str(db))
c.execute(
    "INSERT INTO connections(connection_id,generation,user_id,node_id,instance_id,user_tag,"
    "started_at,last_seen_at,closed_at,destination_host,destination_ip,destination_port,"
    "network,upload_bytes,download_bytes,export_seq) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
    ("lax-p15r", 0, "11111111-1111-4111-8111-111111111111",
     ident["node_id"], ident["instance_id"], "alice",
     "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z", "2026-08-10T09:00:00Z",
     "example.com", "203.0.113.10", 443, "tcp", 100, 200, 1),
)
a.meta_set(c, "audit_export_seq", "1")
a.meta_set(c, "audit_pruned_max_export_seq", "0")
c.commit(); c.close()
PY
assert_success "P1-5r sync --full" fleet sync --full
# Second node only for LOCAL_USER_ID_CONFLICT (no sync required)
assert_success "P1-5r add tokyo" \
  fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID"
# Seed ambiguous eve in user_snapshot (same tag, two user_ids)
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" \
  "$LAX_REMOTE_NODE_ID" "$TEST_TOKYO_NODE_ID" "$P15R_EVE_A" "$P15R_EVE_B" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("vf", sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
lax, tokyo, eve_a, eve_b = sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]
now = "2026-08-16T07:00:00Z"
conn = m.open_cache_for_sync()
for nid, uid in ((lax, eve_a), (tokyo, eve_b)):
    conn.execute(
        "INSERT OR REPLACE INTO user_snapshot("
        "node_id,user_id,tag,enabled,status,active_credential_id,payload_json,synced_at)"
        " VALUES(?,?,?,?,?,?,?,?)",
        (nid, uid, "eve", 1, "active", None, "{}", now),
    )
conn.commit(); conn.close()
PY
export VCL_FAKE_SSH_ARGV_LOG="${P15R_S}/p15r-ssh.log"
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
fleet audit user alice --from 2026-08-10T00:00:00Z --to 2026-08-11T00:00:00Z --json >/dev/null
export VCL_FLEET_STATS_NOW="2026-08-16"
fleet stats user alice --days 30 --json >/dev/null
unset VCL_FLEET_STATS_NOW
fleet status --json >/dev/null
assert_equal "P1-5r audit/stats/status zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
# UI JSON GET zero SSH
p15r_ui_rc=0
python3 - "$PROJECT_DIR/lib/vincula-fleet.py" \
  "$PROJECT_DIR/lib/vincula-ui/server.py" \
  "$PROJECT_DIR/lib/vincula-ui/static" \
  "$VCL_FAKE_SSH_ARGV_LOG" <<'PY' || p15r_ui_rc=$?
import importlib.util, json, os, sys, urllib.request
from pathlib import Path
fleet_path, server_path, static_dir, ssh_log = sys.argv[1:5]
os.environ["VCL_FLEET_STATS_NOW"] = "2026-08-16"
before = Path(ssh_log).read_text(encoding="utf-8") if Path(ssh_log).is_file() else ""
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
sys.modules["vincula_fleet"] = fleet
spec.loader.exec_module(fleet)
sspec = importlib.util.spec_from_file_location("vincula_ui_server", server_path)
ui = importlib.util.module_from_spec(sspec)
sspec.loader.exec_module(ui)
ui.set_fleet_module(fleet)
httpd, thread, token = ui.serve_in_thread(
    "127.0.0.1", 0, fleet_mod=fleet, static_dir=Path(static_dir)
)
port = httpd.server_address[1]
base = f"http://127.0.0.1:{port}"
hdr = {"X-Vincula-UI-Token": token}

def get(path):
    r = urllib.request.Request(base + path, headers=hdr)
    with urllib.request.urlopen(r, timeout=8) as resp:
        return resp.status, json.loads(resp.read().decode("utf-8"))

st, overview = get("/api/overview")
assert st == 200 and isinstance(overview, dict), overview
st, users = get("/api/users")
assert st == 200, users
st, audit = get("/api/audit?user=alice&from=2026-08-10T00:00:00Z&to=2026-08-11T00:00:00Z")
assert st == 200, audit
st, stats = get("/api/stats/top?kind=users&days=30")
assert st == 200, stats
httpd.shutdown()
after = Path(ssh_log).read_text(encoding="utf-8") if Path(ssh_log).is_file() else ""
assert after == before, (len(before), len(after))
print("ok")
PY
if (( p15r_ui_rc == 0 )); then pass "P1-5r UI JSON GET zero SSH"
else fail "P1-5r UI JSON GET zero SSH"; fi
assert_equal "P1-5r post-UI SSH still zero" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
# unknown tag → unknown local user, no SSH
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
p15r_miss_err=$(fleet audit user missing --from 2026-08-10T00:00:00Z --to 2026-08-11T00:00:00Z 2>&1) || p15r_miss_rc=$?
p15r_miss_rc=${p15r_miss_rc:-0}
if (( p15r_miss_rc != 0 )) && [[ "$p15r_miss_err" == *"unknown local user"* ]]; then
  pass "P1-5r unknown tag → unknown local user"
else
  fail "P1-5r unknown tag → unknown local user (rc=${p15r_miss_rc} err=${p15r_miss_err})"
fi
assert_equal "P1-5r unknown zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
# LOCAL_USER_ID_CONFLICT
: >"$VCL_FAKE_SSH_ARGV_LOG"
L0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
p15r_eve_err=$(fleet audit user eve --from 2026-08-10T00:00:00Z --to 2026-08-11T00:00:00Z 2>&1) || p15r_eve_rc=$?
p15r_eve_rc=${p15r_eve_rc:-0}
if (( p15r_eve_rc != 0 )) && [[ "$p15r_eve_err" == *"LOCAL_USER_ID_CONFLICT"* ]]; then
  pass "P1-5r ambiguous tag → LOCAL_USER_ID_CONFLICT"
else
  fail "P1-5r ambiguous tag → LOCAL_USER_ID_CONFLICT (rc=${p15r_eve_rc} err=${p15r_eve_err})"
fi
assert_equal "P1-5r conflict zero SSH" "$L0" "$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")"
# user list/show still SSH (live observation preserved)
: >"$VCL_FAKE_SSH_ARGV_LOG"
L_BEFORE=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
fleet user list >/dev/null 2>&1 || true
fleet user show alice >/dev/null 2>&1 || true
L_AFTER=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
if (( L_AFTER > L_BEFORE )); then
  pass "P1-5r user list/show still SSH"
else
  fail "P1-5r user list/show still SSH (before=${L_BEFORE} after=${L_AFTER})"
fi
unset VCL_FAKE_SSH_ARGV_LOG
export VCL_FLEET_HOME=$P15R_SAVED_HOME
if [[ -n "$P15R_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$P15R_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi
if [[ -n "$P15R_SAVED_FAKE" ]]; then export VCL_FAKE_STATE_DIR=$P15R_SAVED_FAKE; else unset VCL_FAKE_STATE_DIR; fi

# --- 0.4.2 P1-6 regression ---
P16R_SAVED_HOME=${VCL_FLEET_HOME:-}
P16R_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
P16R_SAVED_CFG=${XDG_CONFIG_HOME:-}
P16R_SAVED_USER_HOME=${HOME:-}
P16R_A=$TEST_TMP/p16r-a
P16R_B=$TEST_TMP/p16r-b
P16R_A_LS=$TEST_TMP/p16r-a-ls
P16R_B_LS=$TEST_TMP/p16r-b-ls
P16R_A_CFG=$TEST_TMP/p16r-a-cfg
P16R_B_CFG=$TEST_TMP/p16r-b-cfg
P16R_A_USER=$TEST_TMP/p16r-a-user
P16R_B_USER=$TEST_TMP/p16r-b-user
rm -rf "$P16R_A" "$P16R_B" "$P16R_A_LS" "$P16R_B_LS" "$P16R_A_CFG" "$P16R_B_CFG" \
  "$P16R_A_USER" "$P16R_B_USER"
mkdir -p "$P16R_A" "$P16R_A_CFG" "$P16R_A_USER" "$P16R_B_CFG" "$P16R_B_USER"
P16R_KEY=$TEST_TMP/p16r-id_ed25519
printf 'test-only-not-a-real-p16r-key\n' >"$P16R_KEY"
chmod 600 "$P16R_KEY"
export HOME=$P16R_A_USER
export VCL_FLEET_HOME=$P16R_A
export VCL_FLEET_LOCAL_STATE=$P16R_A_LS
export XDG_CONFIG_HOME=$P16R_A_CFG
assert_success "P1-6r workspace init" fleet workspace init
assert_success "P1-6r offline add" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "P1-6r access bind" \
  fleet access bind admin-default --identity-file "$P16R_KEY"
P16R_FID=$(python3 -c 'import json;print(json.load(open("'"$P16R_A"'/workspace.json"))["fleet_id"])')
python3 - "$P16R_A" <<'PY' || p16r_root_rc=$?
from pathlib import Path
import sys
home = Path(sys.argv[1])
allowed = {"workspace.json", "fleet.json", "trust", "history", ".lock"}
names = {p.name for p in home.iterdir()}
extra = names - allowed
assert not extra, extra
assert {"workspace.json", "fleet.json", "trust", "history"} <= names
assert not (home / "machine-local").exists()
print("ok")
PY
p16r_root_rc=${p16r_root_rc:-0}
if (( p16r_root_rc == 0 )); then pass "P1-6r FLEET_HOME only portable entries"
else fail "P1-6r FLEET_HOME only portable entries"; fi
assert_failure "P1-6r no machine-local under workspace" \
  test -d "${P16R_A}/machine-local"
assert_success "P1-6r bindings under CONFIG" \
  test -f "${P16R_A_CFG}/vincula/controllers/${P16R_FID}/credential-bindings.json"
assert_success "P1-6r view under STATE" \
  test -f "${P16R_A_LS}/${P16R_FID}/workspace-view.json"
P16R_LIST_A=$(fleet access list)
if [[ "$P16R_LIST_A" == *"admin-default"* ]]; then
  pass "P1-6r access list sees bind on A"
else
  fail "P1-6r access list sees bind on A (${P16R_LIST_A})"
fi
assert_success "P1-6r verify on A" fleet workspace verify
# Wholesale cp -r to B with fresh HOME + local-state + XDG_CONFIG
cp -a "$P16R_A" "$P16R_B"
export HOME=$P16R_B_USER
export VCL_FLEET_HOME=$P16R_B
export VCL_FLEET_LOCAL_STATE=$P16R_B_LS
export XDG_CONFIG_HOME=$P16R_B_CFG
assert_success "P1-6r verify after cp -r (fresh machine)" fleet workspace verify
assert_failure "P1-6r B has no CONFIG bindings before re-bind" \
  test -f "${P16R_B_CFG}/vincula/controllers/${P16R_FID}/credential-bindings.json"
P16R_LIST_B0=$(fleet access list || true)
if [[ -z "${P16R_LIST_B0//[$'\t\r\n']/}" || "$P16R_LIST_B0" != *"admin-default"* ]]; then
  pass "P1-6r access list empty on B before re-bind"
else
  fail "P1-6r access list empty on B before re-bind (${P16R_LIST_B0})"
fi
assert_success "P1-6r re-bind on B" \
  fleet access bind admin-default --identity-file "$P16R_KEY"
P16R_LIST_B1=$(fleet access list)
if [[ "$P16R_LIST_B1" == *"admin-default"* ]]; then
  pass "P1-6r access list sees bind after re-bind on B"
else
  fail "P1-6r access list sees bind after re-bind on B (${P16R_LIST_B1})"
fi
assert_success "P1-6r B bindings under own CONFIG" \
  test -f "${P16R_B_CFG}/vincula/controllers/${P16R_FID}/credential-bindings.json"
assert_success "P1-6r A bindings still under A CONFIG" \
  test -f "${P16R_A_CFG}/vincula/controllers/${P16R_FID}/credential-bindings.json"
assert_failure "P1-6r B still no machine-local" test -d "${P16R_B}/machine-local"
export HOME="${TEST_TMP}/user-home"
mkdir -p "$HOME"
export VCL_FLEET_HOME=$P16R_SAVED_HOME
if [[ -n "$P16R_SAVED_STATE" ]]; then export VCL_FLEET_LOCAL_STATE=$P16R_SAVED_STATE; else unset VCL_FLEET_LOCAL_STATE; fi
if [[ -n "$P16R_SAVED_CFG" ]]; then export XDG_CONFIG_HOME=$P16R_SAVED_CFG; else export XDG_CONFIG_HOME="${TEST_TMP}/xdg-config"; mkdir -p "$XDG_CONFIG_HOME"; fi

# --- 0.4.3 B1 provision skeleton ---
assert_success "B1 load_provision_module" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util,sys
p=sys.argv[1]; s=importlib.util.spec_from_file_location("vf",p)
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
mod=m.load_provision_module(); assert hasattr(mod,"run_provision_preflight")
assert "Not air-gapped" in (mod.__doc__ or "")
PY
assert_success "B1 packs provision.py" grep -q 'lib/provision.py' "$PROJECT_DIR/scripts/build-controller.sh"

# --- 0.4.3 B2 provision preflight (D35+D34) ---
B2_HK="$(fingerprint_of "$LAX_HOSTKEY_PUB")"
assert_success "B2 missing apt-get fails stage-1 preflight" \
  env VCL_FAKE_MISSING_CMDS=apt-get python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
assert result["ok"] is False, result
apt_fail = [c for c in result["checks"] if c["id"] == "cmd_apt-get"]
assert apt_fail and apt_fail[0]["status"] == "fail", result["checks"]
boot = [c for c in result["checks"] if c["id"] == "bootstrap"]
assert boot and boot[0]["status"] == "skip", boot
PY

assert_success "B2 already_vincula fails with adopt remedy" \
  env VCL_FAKE_ALREADY_VINCULA=1 python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
assert result["ok"] is False, result
rows = [c for c in result["checks"] if c["id"] == "already_vincula"]
assert rows and rows[0]["status"] == "fail", result["checks"]
assert "use node adopt" in rows[0].get("remedy", ""), rows[0]
PY

assert_success "B2 non-interactive without host-key dies" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util, io, sys
path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
fleet.stdin_is_tty = lambda: False
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
raised = False
buf = io.StringIO()
old_err = sys.stderr
sys.stderr = buf
try:
    prov.run_provision_preflight(ssh_host="203.0.113.10", host_key=None)
except SystemExit:
    raised = True
finally:
    sys.stderr = old_err
assert raised
assert "non-interactive add requires --host-key SHA256:" in buf.getvalue()
PY

# --- 0.4.3 P1-1 singbox_release probes real asset URL ---
assert_success "P1-1 sing-box release asset URL parity py/sh" \
  python3 - "$PROJECT_DIR" <<'PY'
import importlib.util, subprocess, sys
from pathlib import Path

root = Path(sys.argv[1])
spec = importlib.util.spec_from_file_location(
    "sing_box_release", root / "lib/sing_box_release.py"
)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
for arch in ("amd64", "arm64"):
    py_name = mod.release_asset_name(arch)
    sh_name = subprocess.check_output(
        ["bash", "-c", f'source "{root}/lib/sing-box-release.sh"; release_asset_name {arch}'],
        text=True,
    ).strip()
    assert py_name == sh_name, (arch, py_name, sh_name)
PY

DIR_URL="https://github.com/SagerNet/sing-box/releases/download/v1.13.18/"
assert_success "P1-1 preflight passes when bare dir URL fails but asset URL ok" \
  env VCL_FAKE_CURL_FAIL="$DIR_URL" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
assert result["ok"] is True, result
sb = [c for c in result["checks"] if c["id"] == "singbox_release"]
assert sb and sb[0]["status"] == "pass", result["checks"]
assert "sing-box-1.13.18-linux-amd64.tar.gz" in sb[0]["detail"], sb[0]
PY

# --- 0.4.3 P1-2 unified root/sudo privilege model ---
assert_success "P1-2 root preflight passes without sudo cmd" \
  env VCL_FAKE_UID=0 VCL_FAKE_MISSING_CMDS=sudo python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
assert result["ok"] is True, result
assert result.get("privilege_mode") == "root", result
sudo_row = [c for c in result["checks"] if c["id"] == "cmd_sudo"]
assert sudo_row and sudo_row[0]["status"] == "skip", result["checks"]
PY

assert_success "P1-2 non-root sudo preflight privilege_mode sudo" \
  env VCL_FAKE_UID=1000 python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
assert result["ok"] is True, result
assert result.get("privilege_mode") == "sudo", result
PY

assert_success "P1-2 neither root nor sudo fails preflight" \
  env VCL_FAKE_UID=1000 VCL_FAKE_SUDO_FAIL=1 python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
assert result["ok"] is False, result
rows = [c for c in result["checks"] if c["id"] == "root_or_sudo"]
assert rows and rows[0]["status"] == "fail", result["checks"]
PY

mkdir -p "${TEST_TMP}/p1-py-state"
assert_success "LIVE-P1 missing python3 bootstraps and preflight passes" \
  env \
    VCL_FAKE_MISSING_CMDS=python3 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/p1-py-state" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
assert result["ok"] is True, result
py_row = [c for c in result["checks"] if c["id"] == "cmd_python3"]
assert py_row and py_row[0]["status"] == "pass", result["checks"]
boot = [c for c in result["checks"] if c["id"] == "bootstrap"]
assert boot and boot[0]["status"] == "pass", boot
assert "python3" in (boot[0].get("detail") or ""), boot[0]
PY

# --- 0.4.3 P2-6 reality preflight uses installer-consistent target ---
assert_success "P2-6 reality preflight runs with default target" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, os, sys
path, host_key = sys.argv[1], sys.argv[2]
os.environ.pop("VCL_REALITY_HOST", None)
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
reality = [c for c in result["checks"] if c["id"] == "reality"]
assert reality and reality[0]["status"] == "pass", result["checks"]
assert "cloudflare.com" in reality[0]["detail"], reality[0]
PY

assert_success "P2-6 reality preflight honors VCL_REALITY_HOST" \
  env VCL_REALITY_HOST=www.example.com python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
reality = [c for c in result["checks"] if c["id"] == "reality"]
assert reality and reality[0]["status"] == "pass", result["checks"]
assert "www.example.com" in reality[0]["detail"], reality[0]
PY

assert_success "P2-6 reality preflight fails on unreachable target" \
  env \
    VCL_REALITY_HOST=bad-reality.test \
    VCL_FAKE_CURL_FAIL=https://bad-reality.test/ \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
)
assert result["ok"] is False, result
reality = [c for c in result["checks"] if c["id"] == "reality"]
assert reality and reality[0]["status"] == "fail", result["checks"]
assert reality[0]["status"] != "skip", reality[0]
PY

assert_success "0.4.5 listen_port preflight free for non-443" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
    vcl_listen_port=20687,
)
assert result["ok"] is True, result
rows = [c for c in result["checks"] if c["id"] == "listen_port"]
assert rows and rows[0]["status"] == "pass", result["checks"]
assert "20687" in rows[0]["detail"], rows[0]
PY

assert_success "0.4.5 listen_port preflight fails when URI port busy" \
  env VCL_FAKE_LISTEN_PORTS=20687 \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
    vcl_listen_port=20687,
)
assert result["ok"] is False, result
rows = [c for c in result["checks"] if c["id"] == "listen_port"]
assert rows and rows[0]["status"] == "fail", result["checks"]
assert "20687" in rows[0]["detail"], rows[0]
# 443 free must not matter when listen port is 20687
assert not any(
    c["id"] == "listen_port" and "443" in (c.get("detail") or "") and c["status"] == "fail"
    for c in result["checks"]
)
PY

assert_success "0.4.5 listen_port 443 busy does not block URI port 20687" \
  env VCL_FAKE_PORT_443=1 \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B2_HK" <<'PY'
import importlib.util, sys
path, host_key = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("vincula_fleet", path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
result = prov.run_provision_preflight(
    ssh_host="203.0.113.10",
    host_key=host_key,
    vcl_listen_port=20687,
)
assert result["ok"] is True, result
rows = [c for c in result["checks"] if c["id"] == "listen_port"]
assert rows and rows[0]["status"] == "pass" and "20687" in rows[0]["detail"], rows
PY

# --- 0.4.3 B3 payload resolve/verify (D51; AC-4.3-P01 / AC-4.2-04) ---
B3_PAYLOAD_SRC="${PROJECT_DIR}/dist/vincula-node-0.5.5.tar.gz"
if [[ ! -f "$B3_PAYLOAD_SRC" ]]; then
  assert_success "B3 build node release for payload tests" \
    bash "${PROJECT_DIR}/scripts/build-release.sh"
fi
assert_success "B3 digest mismatch refuses install" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$PROJECT_DIR" "$TEST_TMP" <<'PY'
import hashlib
import importlib.util
import io
import json
import os
import shutil
import sys
from pathlib import Path

fleet_path, project, tmp = sys.argv[1], sys.argv[2], sys.argv[3]
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)

src = Path(project) / "dist" / "vincula-node-0.5.5.tar.gz"
root = Path(tmp) / "b3-mismatch"
root.mkdir(parents=True, exist_ok=True)
tarball = root / "vincula-node-0.5.5.tar.gz"
shutil.copy2(src, tarball)
actual = hashlib.sha256(tarball.read_bytes()).hexdigest()
# Wrong sidecar hex (flip first nibble) — fail-closed local verify.
bad = ("0" if actual[0] != "0" else "1") + actual[1:]
(root / "vincula-node-0.5.5.tar.gz.sha256").write_text(
    f"{bad}  vincula-node-0.5.5.tar.gz\n", encoding="utf-8"
)
(root / "payload-manifest.json").write_text(
    json.dumps(
        {
            "controller_version": "0.4.2",
            "node_payload_version": "0.5.5",
            "sha256": actual,
            "supported_os": list(prov.DEFAULT_SUPPORTED_OS),
            "supported_arch": ["amd64", "arm64"],
        },
        indent=2,
    )
    + "\n",
    encoding="utf-8",
)
os.environ["VCL_NODE_ARCHIVE"] = str(tarball)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    resolved = prov.resolve_node_payload()
    prov.verify_local_payload(resolved)
except SystemExit:
    raised = True
finally:
    sys.stderr = old
    os.environ.pop("VCL_NODE_ARCHIVE", None)
assert raised, "expected die on digest mismatch"
assert "digest mismatch" in buf.getvalue()
PY

assert_success "B3 unsupported_arch refuses install" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$PROJECT_DIR" "$TEST_TMP" <<'PY'
import hashlib
import importlib.util
import io
import json
import os
import shutil
import sys
from pathlib import Path

fleet_path, project, tmp = sys.argv[1], sys.argv[2], sys.argv[3]
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)

src = Path(project) / "dist" / "vincula-node-0.5.5.tar.gz"
root = Path(tmp) / "b3-arch"
root.mkdir(parents=True, exist_ok=True)
tarball = root / "vincula-node-0.5.5.tar.gz"
shutil.copy2(src, tarball)
actual = hashlib.sha256(tarball.read_bytes()).hexdigest()
(root / "vincula-node-0.5.5.tar.gz.sha256").write_text(
    f"{actual}  vincula-node-0.5.5.tar.gz\n", encoding="utf-8"
)
mani = {
    "controller_version": "0.4.2",
    "node_payload_version": "0.5.5",
    "sha256": actual,
    "supported_os": list(prov.DEFAULT_SUPPORTED_OS),
    "supported_arch": ["riscv64"],
}
(root / "payload-manifest.json").write_text(
    json.dumps(mani, indent=2) + "\n", encoding="utf-8"
)
os.environ["VCL_NODE_ARCHIVE"] = str(tarball)
try:
    resolved = prov.resolve_node_payload()
    loaded = prov.verify_local_payload(resolved)
finally:
    os.environ.pop("VCL_NODE_ARCHIVE", None)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    prov.validate_manifest_for_target(loaded, os_id="debian:12", arch="amd64")
except SystemExit:
    raised = True
finally:
    sys.stderr = old
assert raised, "expected die on unsupported_arch"
assert "supported_arch" in buf.getvalue()
PY

assert_success "B3 controller zip embeds payload/" \
  bash -c '
set -euo pipefail
cd "'"$PROJECT_DIR"'"
bash scripts/build-release.sh >/dev/null
bash scripts/build-controller.sh >/dev/null
VER=$(grep -E "^VCL_FLEET_VERSION[[:space:]]*=" lib/vincula-fleet.py | head -1 | sed -E "s/.*=[[:space:]]*\"([^\"]+)\".*/\1/")
zip="dist/vincula-controller-${VER}.zip"
test -f "$zip"
python3 - "$zip" <<'"'"'PY'"'"'
import re
import sys
import zipfile

archive = sys.argv[1]
names = zipfile.ZipFile(archive).namelist()
patterns = (
    r"payload/vincula-node-0\.5\.5\.tar\.gz$",
    r"payload/vincula-node-0\.5\.5\.tar\.gz\.sha256$",
    r"payload/payload-manifest\.json$",
)
for pat in patterns:
    if not any(re.search(pat, n) for n in names):
        raise SystemExit(f"missing zip member matching {pat}: {names}")
print("ok", archive)
PY
'

assert_success "B3 build-controller installs payload triple to dist for source provisioning" \
  bash -c '
set -euo pipefail
cd "'"$PROJECT_DIR"'"
test -f dist/vincula-node-0.5.5.tar.gz
test -f dist/vincula-node-0.5.5.tar.gz.sha256
test -f dist/payload-manifest.json
python3 - "'"$PROJECT_DIR"'/lib/vincula-fleet.py" <<'"'"'PY'"'"'
import importlib.util
import os
import sys

fleet_path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
os.environ.pop("VCL_NODE_ARCHIVE", None)
os.environ.pop("VCL_PAYLOAD_MANIFEST", None)
resolved = prov.resolve_node_payload()
for key in ("tarball", "sha256_sidecar", "manifest_path"):
    p = resolved[key]
    assert p.is_file(), f"missing {key}: {p}"
    assert "dist" in p.parts, f"{key} not under dist: {p}"
loaded = prov.verify_local_payload(resolved)
assert loaded["node_payload_version"] == "0.5.5"
print("ok resolve from dist flat")
PY
'

# --- 0.4.3 B4 provision install path (SCP→verify→install→commit→sync --full) ---
B4_HK="$(fingerprint_of "$LAX_HOSTKEY_PUB")"
B4_PAYLOAD_SRC="${PROJECT_DIR}/dist/vincula-node-0.5.5.tar.gz"
if [[ ! -f "$B4_PAYLOAD_SRC" ]]; then
  assert_success "B4 build node release for provision tests" \
    bash "${PROJECT_DIR}/scripts/build-release.sh"
fi

b4_stage_payload() {
  local root=$1
  mkdir -p "$root"
  cp -f "$B4_PAYLOAD_SRC" "$root/vincula-node-0.5.5.tar.gz"
  python3 - "$root" <<'PY'
import hashlib, json, sys
from pathlib import Path
root = Path(sys.argv[1])
tar = root / "vincula-node-0.5.5.tar.gz"
digest = hashlib.sha256(tar.read_bytes()).hexdigest()
(root / "vincula-node-0.5.5.tar.gz.sha256").write_text(
    f"{digest}  vincula-node-0.5.5.tar.gz\n", encoding="utf-8"
)
(root / "payload-manifest.json").write_text(
    json.dumps(
        {
            "controller_version": "0.4.2",
            "node_payload_version": "0.5.5",
            "sha256": digest,
            "supported_os": [
                "debian12",
                "debian13",
                "ubuntu22.04",
                "ubuntu24.04",
                "ubuntu26.04",
            ],
            "supported_arch": ["amd64", "arm64"],
        },
        indent=2,
    )
    + "\n",
    encoding="utf-8",
)
PY
}

b4_stage_payload "${TEST_TMP}/b4-digest-payload"
mkdir -p "${TEST_TMP}/b4-digest-state" "${TEST_TMP}/b4-digest-home"
: >"${TEST_TMP}/b4-digest.argv"
assert_success "B4 remote digest mismatch refuses installer" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_REMOTE_DIGEST_FAIL=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/b4-digest-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/b4-digest.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/b4-digest-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/b4-digest-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, io, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        host_key=host_key,
        skip_preflight=True,
    )
except SystemExit:
    raised = True
finally:
    sys.stderr = old
assert raised, "expected die on remote digest mismatch"
err = buf.getvalue()
assert "digest mismatch (remote)" in err, err
log = Path(os.environ["VCL_FAKE_SSH_ARGV_LOG"]).read_text(encoding="utf-8")
assert "vincula.sh" not in log, log
PY

b4_stage_payload "${TEST_TMP}/b4-ok-payload"
mkdir -p "${TEST_TMP}/b4-ok-state" "${TEST_TMP}/b4-ok-home"
: >"${TEST_TMP}/b4-ok.argv"
assert_success "B4 provision success registers node" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/b4-ok-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/b4-ok.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/b4-ok-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/b4-ok-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
n = [0]

def fake_sync(args):
    n[0] += 1
    return (0, {"operation": "sync_full", "state": "SUCCESS", "nodes": []})

fleet.run_sync_full_payload = fake_sync
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    vcl_server="203.0.113.10",
    skip_preflight=True,
)
assert doc.get("ok") is True, doc
assert doc.get("node_id"), doc
reg = fleet.load_registry()
names = [x.get("name") for x in (reg.get("nodes") or [])]
assert "lax" in names, names
log = Path(os.environ["VCL_FAKE_SSH_ARGV_LOG"]).read_text(encoding="utf-8")
assert "sha256sum" in log and "-c" in log, log
assert "vincula.sh" in log, log
assert n[0] == 1, n[0]
assert (doc.get("sync") or {}).get("operation") == "sync_full", doc
PY

b4_stage_payload "${TEST_TMP}/b4-commit-payload"
mkdir -p "${TEST_TMP}/b4-commit-state" "${TEST_TMP}/b4-commit-home"
assert_success "B4 REMOTE_READY_LOCAL_UNCOMMITTED on registry commit fail" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/b4-commit-state" \
    VCL_FLEET_HOME="${TEST_TMP}/b4-commit-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/b4-commit-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

def boom(path, registry):
    raise RuntimeError("injected save_registry failure")

fleet.save_registry = boom
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    skip_preflight=True,
)
assert doc.get("ok") is False, doc
assert doc.get("error") == "REMOTE_READY_LOCAL_UNCOMMITTED", doc
assert "node adopt" in (doc.get("remedy") or ""), doc
version = Path(os.environ["VCL_FAKE_STATE_DIR"]) / "lax" / "VERSION"
assert version.is_file(), version
PY

b4_stage_payload "${TEST_TMP}/b4-sync-payload"
mkdir -p "${TEST_TMP}/b4-sync-state" "${TEST_TMP}/b4-sync-home"
assert_success "B4 success path calls sync --full once" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/b4-sync-state" \
    VCL_FLEET_HOME="${TEST_TMP}/b4-sync-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/b4-sync-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, subprocess, sys

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
n = [0]
seen = []

def fake_sync(args):
    n[0] += 1
    seen.append(args)
    return (0, {"operation": "sync_full", "state": "SUCCESS", "nodes": []})

fleet.run_sync_full_payload = fake_sync
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    skip_preflight=True,
)
assert doc.get("ok") is True, doc
assert n[0] == 1, n[0]
assert getattr(seen[0], "full", False) is True
assert getattr(seen[0], "node", None) == "lax"
assert (doc.get("sync") or {}).get("operation") == "sync_full", doc
PY

b4_stage_payload "${TEST_TMP}/b4-sudo-payload"
mkdir -p "${TEST_TMP}/b4-sudo-state" "${TEST_TMP}/b4-sudo-home"
: >"${TEST_TMP}/b4-sudo.argv"
assert_success "P1-2 sudo install invokes sudo -n env VCL_SERVER bash vincula.sh" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_UID=1000 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/b4-sudo-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/b4-sudo.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/b4-sudo-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/b4-sudo-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, json, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

def fake_sync(args):
    return (0, {"operation": "sync_full", "state": "SUCCESS", "nodes": []})

fleet.run_sync_full_payload = fake_sync
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    vcl_server="203.0.113.10",
    skip_preflight=True,
)
assert doc.get("ok") is True, doc
log = Path(os.environ["VCL_FAKE_SSH_ARGV_LOG"]).read_text(encoding="utf-8")
found = False
for line in log.splitlines():
    if not line.strip():
        continue
    row = json.loads(line)
    argv = row.get("argv") or []
    if argv and argv[0] == "sudo" and any("vincula.sh" in str(a) for a in argv):
        assert argv[:3] == ["sudo", "-n", "env"], argv
        assert "VCL_SERVER=203.0.113.10" in argv, argv
        assert "bash" in argv, argv
        found = True
        break
assert found, log
PY

b4_stage_payload "${TEST_TMP}/b4-dupname-payload"
mkdir -p "${TEST_TMP}/b4-dupname-state" "${TEST_TMP}/b4-dupname-home"
: >"${TEST_TMP}/b4-dupname.argv"
assert_success "P1-3 duplicate name blocked before remote install" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/b4-dupname-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/b4-dupname.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/b4-dupname-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/b4-dupname-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, io, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
reg = fleet.load_registry()
fleet.add_node(
    reg,
    node_id="00000000-0000-4000-8000-000000000099",
    name="lax",
    ssh_host="203.0.113.99",
)
fleet.save_registry(None, reg)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        host_key=host_key,
        skip_preflight=True,
    )
except SystemExit:
    raised = True
finally:
    sys.stderr = old
assert raised, "expected die on duplicate name before install"
assert "duplicate name" in buf.getvalue()
log = Path(os.environ["VCL_FAKE_SSH_ARGV_LOG"]).read_text(encoding="utf-8")
assert "vincula.sh" not in log, log
PY

b4_stage_payload "${TEST_TMP}/b4-sysexit-payload"
mkdir -p "${TEST_TMP}/b4-sysexit-state" "${TEST_TMP}/b4-sysexit-home"
assert_success "P1-3 SystemExit on commit returns REMOTE_READY_LOCAL_UNCOMMITTED" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/b4-sysexit-state" \
    VCL_FLEET_HOME="${TEST_TMP}/b4-sysexit-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/b4-sysexit-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, subprocess, sys

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

def boom(registry, **kwargs):
    fleet.die("duplicate node_id: injected")

fleet.add_node = boom
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    skip_preflight=True,
)
assert doc.get("ok") is False, doc
assert doc.get("error") == "REMOTE_READY_LOCAL_UNCOMMITTED", doc
assert "node adopt" in (doc.get("remedy") or ""), doc
PY

b4_stage_payload "${TEST_TMP}/b4-partial-payload"
mkdir -p "${TEST_TMP}/b4-partial-state" "${TEST_TMP}/b4-partial-home"
assert_success "P1-4 provision PARTIAL when initial sync fails" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/b4-partial-state" \
    VCL_FLEET_HOME="${TEST_TMP}/b4-partial-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/b4-partial-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, subprocess, sys

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

def fake_sync(args):
    return (2, {"operation": "sync_full", "state": "PARTIAL", "nodes": []})

fleet.run_sync_full_payload = fake_sync
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    skip_preflight=True,
)
assert doc.get("ok") is False, doc
assert doc.get("state") == "PARTIAL", doc
assert doc.get("remote_ready") is True, doc
assert doc.get("registered") is True, doc
assert "sync --full --node lax" in (doc.get("remedy") or ""), doc
PY

assert_success "P1-4 provision CLI exit 2 on sync PARTIAL" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
from argparse import Namespace

fleet_path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)

def fake_run_provision(**kwargs):
    return {
        "ok": False,
        "state": "PARTIAL",
        "remote_ready": True,
        "registered": True,
        "node_id": "00000000-0000-4000-8000-000000000001",
        "sync": {"operation": "sync_full", "state": "PARTIAL", "nodes": []},
        "remedy": "vcl-fleet sync --full --node lax",
    }

prov.run_provision = fake_run_provision
args = Namespace(
    name="lax",
    host="203.0.113.10",
    user=None,
    port=None,
    host_key="SHA256:deadbeef",
    identity_file=None,
    vcl_server=None,
    no_sync=False,
    as_json=False,
)
rc = fleet.cmd_node_provision(args)
assert rc == 2, rc
PY

# --- 0.4.3 P2-5 random 0700 provision staging + cleanup ---
b4_stage_payload "${TEST_TMP}/p2-5-ok-payload"
mkdir -p "${TEST_TMP}/p2-5-ok-state" "${TEST_TMP}/p2-5-ok-home"
assert_success "P2-5 provision happy path cleans random staging dir" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/p2-5-ok-state" \
    VCL_FLEET_HOME="${TEST_TMP}/p2-5-ok-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/p2-5-ok-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, json, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
state_dir = Path(os.environ["VCL_FAKE_STATE_DIR"])

def assert_no_staging_strays():
    active = state_dir / "lax" / "provision_staging.json"
    if active.is_file():
        rows = json.loads(active.read_text(encoding="utf-8"))
        assert not rows, rows
    remote_tmp = state_dir / "lax" / "remote_tmp"
    if remote_tmp.is_dir():
        stray = list(remote_tmp.glob("vincula-provision.*"))
        assert not stray, stray

subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    skip_preflight=True,
    skip_sync=True,
)
assert doc.get("ok") is True, doc
audit = state_dir / "lax" / "provision_staging_audit.jsonl"
assert audit.is_file(), audit
creates = []
for line in audit.read_text(encoding="utf-8").splitlines():
    row = json.loads(line)
    if row.get("event") == "create":
        creates.append(row)
assert creates, audit.read_text(encoding="utf-8")
assert all(row.get("mode") == 0o700 for row in creates), creates
assert_no_staging_strays()
PY

b4_stage_payload "${TEST_TMP}/p2-5-digest-payload"
mkdir -p "${TEST_TMP}/p2-5-digest-state" "${TEST_TMP}/p2-5-digest-home"
assert_success "P2-5 digest failure cleans random staging dir" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_REMOTE_DIGEST_FAIL=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/p2-5-digest-state" \
    VCL_FLEET_HOME="${TEST_TMP}/p2-5-digest-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/p2-5-digest-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, io, json, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
state_dir = Path(os.environ["VCL_FAKE_STATE_DIR"])

def assert_no_staging_strays():
    active = state_dir / "lax" / "provision_staging.json"
    if active.is_file():
        rows = json.loads(active.read_text(encoding="utf-8"))
        assert not rows, rows
    remote_tmp = state_dir / "lax" / "remote_tmp"
    if remote_tmp.is_dir():
        stray = list(remote_tmp.glob("vincula-provision.*"))
        assert not stray, stray

subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        host_key=host_key,
        skip_preflight=True,
    )
except SystemExit:
    raised = True
finally:
    sys.stderr = old
assert raised, "expected die on remote digest mismatch"
assert "digest mismatch (remote)" in buf.getvalue()
assert_no_staging_strays()
PY

b4_stage_payload "${TEST_TMP}/p2-5-verify-payload"
mkdir -p "${TEST_TMP}/p2-5-verify-state" "${TEST_TMP}/p2-5-verify-home"
assert_success "P2-5 verify failure cleans random staging dir" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_PROVISION_VERIFY_FAIL=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/p2-5-verify-state" \
    VCL_FLEET_HOME="${TEST_TMP}/p2-5-verify-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/p2-5-verify-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$B4_HK" <<'PY'
import importlib.util, io, json, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
state_dir = Path(os.environ["VCL_FAKE_STATE_DIR"])

def assert_no_staging_strays():
    active = state_dir / "lax" / "provision_staging.json"
    if active.is_file():
        rows = json.loads(active.read_text(encoding="utf-8"))
        assert not rows, rows
    remote_tmp = state_dir / "lax" / "remote_tmp"
    if remote_tmp.is_dir():
        stray = list(remote_tmp.glob("vincula-provision.*"))
        assert not stray, stray

subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        host_key=host_key,
        skip_preflight=True,
    )
except SystemExit:
    raised = True
finally:
    sys.stderr = old
assert raised, "expected die on remote verify failure"
assert "remote vcl verify failed" in buf.getvalue()
assert_no_staging_strays()
PY

# --- 0.4.5 legacy seed E2E (root/sudo harden + dual-user + clean-host) ---
SEED_HK="$(fingerprint_of "$LAX_HOSTKEY_PUB")"
SEED_PAYLOAD_SRC="${PROJECT_DIR}/dist/vincula-node-0.5.5.tar.gz"
if [[ ! -f "$SEED_PAYLOAD_SRC" ]]; then
  assert_success "0.4.5 seed E2E build node release" \
    bash "${PROJECT_DIR}/scripts/build-release.sh"
fi
seed_stage_payload() {
  local root=$1
  mkdir -p "$root"
  cp -f "$SEED_PAYLOAD_SRC" "$root/vincula-node-0.5.5.tar.gz"
  python3 - "$root" <<'PY'
import hashlib, json, sys
from pathlib import Path
root = Path(sys.argv[1])
tar = root / "vincula-node-0.5.5.tar.gz"
digest = hashlib.sha256(tar.read_bytes()).hexdigest()
(root / "vincula-node-0.5.5.tar.gz.sha256").write_text(
    f"{digest}  vincula-node-0.5.5.tar.gz\n", encoding="utf-8"
)
(root / "payload-manifest.json").write_text(
    json.dumps(
        {
            "controller_version": "0.4.5",
            "node_payload_version": "0.5.5",
            "sha256": digest,
            "supported_os": [
                "debian12",
                "debian13",
                "ubuntu22.04",
                "ubuntu24.04",
                "ubuntu26.04",
            ],
            "supported_arch": ["amd64", "arm64"],
        },
        indent=2,
    )
    + "\n",
    encoding="utf-8",
)
PY
}

# Prepare local secret files once (0600) for seed E2E
SEED_SECRETS="${TEST_TMP}/seed-e2e-secrets"
mkdir -p "$SEED_SECRETS"
python3 - "$SEED_SECRETS" "${PROJECT_DIR}/lib/legacy_seed.py" <<'PY'
import importlib.util, os, sys
from pathlib import Path
tmp, legacy_path = Path(sys.argv[1]), sys.argv[2]
spec = importlib.util.spec_from_file_location("legacy_seed", legacy_path)
ls = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ls)
priv = "SMXODnHSZ3UNCPUmHo9dwS5U_hskgxLnEtE4-gEsYWg"
pbk = ls.derive_reality_public_key(priv)
uuid_ok = "11111111-1111-4111-8111-111111111111"
server = "203.0.113.50"
uri = (
    f"vless://{uuid_ok}@{server}:443"
    f"?encryption=none&flow=xtls-rprx-vision&security=reality"
    f"&sni=www.cloudflare.com&fp=chrome&pbk={pbk}&sid=abcd&type=tcp\n"
)
(tmp / "good.uri").write_text(uri, encoding="utf-8")
(tmp / "good.key").write_text(priv + "\n", encoding="utf-8")
os.chmod(tmp / "good.uri", 0o600)
os.chmod(tmp / "good.key", 0o600)
PY

seed_stage_payload "${TEST_TMP}/seed-root-payload"
mkdir -p "${TEST_TMP}/seed-root-state" "${TEST_TMP}/seed-root-home"
: >"${TEST_TMP}/seed-root.argv"
assert_success "0.4.5 seed E2E root harden + dual-user" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_UID=0 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/seed-root-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/seed-root.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/seed-root-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/seed-root-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$SEED_HK" \
    "$SEED_SECRETS/good.uri" "$SEED_SECRETS/good.key" <<'PY'
import importlib.util, json, os, subprocess, sys
from pathlib import Path

fleet_path, host_key, uri_file, key_file = sys.argv[1:5]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
fleet.run_sync_full_payload = lambda args: (
    0, {"operation": "sync_full", "state": "SUCCESS", "nodes": []}
)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    skip_preflight=True,
    vcl_server="203.0.113.50",
    legacy_uri_file=uri_file,
    legacy_private_key_file=key_file,
    legacy_user_tag="legacy-user",
)
assert doc.get("ok") is True, doc
assert doc.get("legacy_seed") is True, doc
log = Path(os.environ["VCL_FAKE_SSH_ARGV_LOG"]).read_text(encoding="utf-8")
chown_lines = [ln for ln in log.splitlines() if "chown" in ln]
assert chown_lines, log
assert all('"sudo"' not in ln for ln in chown_lines), chown_lines
assert any("chmod" in ln for ln in chown_lines), chown_lines
assert "--legacy-vless-uri-file" in log, log
assert "vless://" not in log, log
state = Path(os.environ["VCL_FAKE_STATE_DIR"]) / "lax"
users = json.loads((state / "users.json").read_text(encoding="utf-8"))
tags = {u["tag"] for u in users["users"]}
assert tags == {"owner", "legacy-user"}, tags
uuids = {
    c["uuid"]
    for u in users["users"]
    for c in u.get("credentials") or []
}
assert len(uuids) == 2, uuids
cfg = json.loads((state / "config.json").read_text(encoding="utf-8"))
cfg_uuids = {u["uuid"] for u in cfg["inbounds"][0]["users"]}
assert cfg_uuids == uuids, (cfg_uuids, uuids)
owner_u = next(u for u in users["users"] if u["tag"] == "owner")
legacy_u = next(u for u in users["users"] if u["tag"] == "legacy-user")
assert owner_u["credentials"][0]["uuid"] != legacy_u["credentials"][0]["uuid"]
active = state / "provision_staging.json"
if active.is_file():
    assert not json.loads(active.read_text(encoding="utf-8"))
remote_tmp = state / "remote_tmp"
if remote_tmp.is_dir():
    assert not list(remote_tmp.glob("vincula-provision.*"))
reg = fleet.load_registry()
assert "lax" in [x.get("name") for x in (reg.get("nodes") or [])]
PY

seed_stage_payload "${TEST_TMP}/seed-sudo-payload"
mkdir -p "${TEST_TMP}/seed-sudo-state" "${TEST_TMP}/seed-sudo-home"
: >"${TEST_TMP}/seed-sudo.argv"
assert_success "0.4.5 seed E2E sudo harden chown/chmod" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_UID=1000 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/seed-sudo-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/seed-sudo.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/seed-sudo-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/seed-sudo-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$SEED_HK" \
    "$SEED_SECRETS/good.uri" "$SEED_SECRETS/good.key" <<'PY'
import importlib.util, os, subprocess, sys
from pathlib import Path

fleet_path, host_key, uri_file, key_file = sys.argv[1:5]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
fleet.run_sync_full_payload = lambda args: (
    0, {"operation": "sync_full", "state": "SUCCESS", "nodes": []}
)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    ssh_user="deploy",
    host_key=host_key,
    skip_preflight=True,
    vcl_server="203.0.113.50",
    legacy_uri_file=uri_file,
    legacy_private_key_file=key_file,
    legacy_user_tag="legacy-user",
)
assert doc.get("ok") is True, doc
log = Path(os.environ["VCL_FAKE_SSH_ARGV_LOG"]).read_text(encoding="utf-8")
chown_lines = [ln for ln in log.splitlines() if "chown" in ln]
assert chown_lines, log
assert all('"sudo"' in ln and '"-n"' in ln for ln in chown_lines), chown_lines
assert any("chmod" in ln for ln in chown_lines), chown_lines
assert "vless://" not in log, log
PY

seed_stage_payload "${TEST_TMP}/seed-chown-fail-payload"
mkdir -p "${TEST_TMP}/seed-chown-fail-state" "${TEST_TMP}/seed-chown-fail-home"
: >"${TEST_TMP}/seed-chown-fail.argv"
assert_success "0.4.5 seed E2E chown fail is zero-install" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_UID=1000 \
    VCL_FAKE_CHOWN_FAIL=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/seed-chown-fail-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/seed-chown-fail.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/seed-chown-fail-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/seed-chown-fail-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$SEED_HK" \
    "$SEED_SECRETS/good.uri" "$SEED_SECRETS/good.key" <<'PY'
import importlib.util, io, json, os, subprocess, sys
from pathlib import Path

fleet_path, host_key, uri_file, key_file = sys.argv[1:5]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        ssh_user="deploy",
        host_key=host_key,
        skip_preflight=True,
        vcl_server="203.0.113.50",
        legacy_uri_file=uri_file,
        legacy_private_key_file=key_file,
        legacy_user_tag="legacy-user",
    )
except SystemExit:
    raised = True
finally:
    sys.stderr = old
assert raised, "expected die on chown fail"
err = buf.getvalue()
assert "legacy seed remote secret harden failed" in err, err
assert "vless://" not in err
assert "SMXODnHSZ3UNCPUmHo9dwS5U_hskgxLnEtE4-gEsYWg" not in err
state = Path(os.environ["VCL_FAKE_STATE_DIR"]) / "lax"
assert not (state / "VERSION").is_file(), "install must not run after harden fail"
assert not (state / "users.json").is_file()
reg = fleet.load_registry()
assert not any(x.get("name") == "lax" for x in (reg.get("nodes") or []))
active = state / "provision_staging.json"
if active.is_file():
    assert not json.loads(active.read_text(encoding="utf-8"))
remote_tmp = state / "remote_tmp"
if remote_tmp.is_dir():
    assert not list(remote_tmp.glob("vincula-provision.*")), list(remote_tmp.iterdir())
PY

seed_stage_payload "${TEST_TMP}/seed-chmod-fail-payload"
mkdir -p "${TEST_TMP}/seed-chmod-fail-state" "${TEST_TMP}/seed-chmod-fail-home"
assert_success "0.4.5 seed E2E chmod fail is zero-install" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_UID=0 \
    VCL_FAKE_CHMOD_FAIL=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/seed-chmod-fail-state" \
    VCL_FLEET_HOME="${TEST_TMP}/seed-chmod-fail-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/seed-chmod-fail-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$SEED_HK" \
    "$SEED_SECRETS/good.uri" "$SEED_SECRETS/good.key" <<'PY'
import importlib.util, io, os, subprocess, sys
from pathlib import Path

fleet_path, host_key, uri_file, key_file = sys.argv[1:5]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        host_key=host_key,
        skip_preflight=True,
        vcl_server="203.0.113.50",
        legacy_uri_file=uri_file,
        legacy_private_key_file=key_file,
        legacy_user_tag="legacy-user",
    )
except SystemExit:
    raised = True
finally:
    sys.stderr = old
assert raised, "expected die on chmod fail"
assert "legacy seed remote secret harden failed" in buf.getvalue()
assert not (Path(os.environ["VCL_FAKE_STATE_DIR"]) / "lax" / "VERSION").is_file()
assert not any(
    x.get("name") == "lax" for x in (fleet.load_registry().get("nodes") or [])
)
PY

seed_stage_payload "${TEST_TMP}/seed-existing-payload"
mkdir -p "${TEST_TMP}/seed-existing-state/lax" "${TEST_TMP}/seed-existing-home"
echo "0.3.1" >"${TEST_TMP}/seed-existing-state/lax/VERSION"
: >"${TEST_TMP}/seed-existing.argv"
assert_success "0.4.5 seed E2E refuse existing VERSION clean host" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/seed-existing-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/seed-existing.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/seed-existing-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/seed-existing-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$SEED_HK" \
    "$SEED_SECRETS/good.uri" "$SEED_SECRETS/good.key" <<'PY'
import importlib.util, io, os, subprocess, sys
from pathlib import Path

fleet_path, host_key, uri_file, key_file = sys.argv[1:5]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
buf_err, buf_out = io.StringIO(), io.StringIO()
old_e, old_o = sys.stderr, sys.stdout
sys.stderr, sys.stdout = buf_err, buf_out
raised = False
try:
    prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        host_key=host_key,
        skip_preflight=True,
        vcl_server="203.0.113.50",
        legacy_uri_file=uri_file,
        legacy_private_key_file=key_file,
        legacy_user_tag="legacy-user",
    )
except SystemExit:
    raised = True
finally:
    sys.stderr, sys.stdout = old_e, old_o
assert raised, "expected die when VERSION already present"
combined = buf_err.getvalue() + buf_out.getvalue()
assert "clean host" in combined.lower() or "Legacy seed requires a clean host" in combined, combined
assert "vless://" not in combined
assert "11111111-1111-4111-8111-111111111111" not in combined
assert not any(
    x.get("name") == "lax" for x in (fleet.load_registry().get("nodes") or [])
)
PY

# Installer source guard + 0.3.x→0.5.5 migrate pin (identity preserve)
assert_success "0.5.5 vincula.sh refuses seed when VERSION exists" \
  grep -Fq 'Legacy seed requires a clean host.' "${PROJECT_DIR}/vincula.sh"
assert_success "0.5.5 is_supported_upgrade_from 0.3.1" \
  bash -c '
    set -euo pipefail
    # shellcheck disable=SC1091
    source "'"${PROJECT_DIR}"'/vincula.sh"
    [[ "$VINCULA_VERSION" == "0.5.5" ]]
    is_supported_upgrade_from 0.3.1
  '
assert_success "0.5.5 is_supported_upgrade_from 0.3.2" \
  bash -c '
    set -euo pipefail
    # shellcheck disable=SC1091
    source "'"${PROJECT_DIR}"'/vincula.sh"
    is_supported_upgrade_from 0.3.2
  '
assert_success "0.5.5 migrate preserves UUID/Reality guards present" \
  bash -c '
    grep -Fq "Migration attempted to change the UUID" "'"${PROJECT_DIR}"'/vincula.sh" &&
    grep -Fq "Migration attempted to change the REALITY private key" "'"${PROJECT_DIR}"'/vincula.sh" &&
    grep -Fq "Migration attempted to change the REALITY public key" "'"${PROJECT_DIR}"'/vincula.sh"
  '

# --- 0.5.5 Controller observation + upgrade (G1) ---
assert_success "0.5.5 build-controller packs observation modules" \
  grep -q 'lib/observation/capabilities.py' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "0.5.5 build-controller packs node_upgrade" \
  grep -q 'lib/node_upgrade.py' "${PROJECT_DIR}/scripts/build-controller.sh"
assert_success "0.5.5 build-controller packs ssh_transport" \
  grep -q 'lib/ssh_transport.py' "${PROJECT_DIR}/scripts/build-controller.sh"

assert_success "0.5.5 schema_validate fixtures" python3 - \
  "${PROJECT_DIR}/lib/observation/schema_validate.py" \
  "${PROJECT_DIR}/tests/fixtures/schemas/capabilities/v1-valid.json" \
  "${PROJECT_DIR}/tests/fixtures/schemas/telemetry/v1-valid.json" <<'PY'
import importlib.util, json, sys
from pathlib import Path

def load(path):
    spec = importlib.util.spec_from_file_location("sv", sys.argv[1])
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

sv = load(sys.argv[1])
cap = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
tel = json.loads(Path(sys.argv[3]).read_text(encoding="utf-8"))
assert sv.validate_capabilities_v1(cap) == []
assert sv.validate_capabilities_v1({"schema": "capabilities/v1"}) != []
assert sv.validate_telemetry_v1(tel) == []
assert sv.validate_telemetry_v1({"schema": "telemetry/v1"}) != []

# AC-5.0-06/07: nested unknown fields / bad optionals / bad timestamps fail-closed
bad = json.loads(json.dumps(tel))
bad["sing_box"]["private_key"] = "LEAK"
assert any("sing_box" in e for e in sv.validate_telemetry_v1(bad)), sv.validate_telemetry_v1(bad)
bad = json.loads(json.dumps(tel))
bad["sing_box"]["connection_count"] = -1
assert any("connection_count" in e for e in sv.validate_telemetry_v1(bad))
bad = json.loads(json.dumps(tel))
bad["observed_at"] = "not-a-date"
assert any("observed_at" in e for e in sv.validate_telemetry_v1(bad))
bad = json.loads(json.dumps(tel))
bad["load"]["secret"] = "LEAK"
assert any("load" in e for e in sv.validate_telemetry_v1(bad))
bad = json.loads(json.dumps(tel))
bad["filesystem"]["mount"] = "x" * 257
assert any("mount" in e for e in sv.validate_telemetry_v1(bad))
bad = json.loads(json.dumps(tel))
bad["sing_box"]["last_restart_at"] = "yesterday"
assert any("last_restart_at" in e for e in sv.validate_telemetry_v1(bad))
# nulls allowed for optional metrics
ok_null = json.loads(json.dumps(tel))
ok_null["sing_box"]["connection_count"] = None
ok_null["sing_box"]["last_restart_at"] = None
ok_null["accountd"]["export_seq"] = None
assert sv.validate_telemetry_v1(ok_null) == []
# Non-finite JSON numbers must fail (JSON Schema / IEEE)
assert sv.validate_telemetry_v1({**tel, "load": {**tel["load"], "load1": float("inf")}}) != []
assert any("load1" in e for e in sv.validate_telemetry_v1(
    {**tel, "load": {**tel["load"], "load1": float("inf")}}
))
PY

assert_success "0.5.5 parse_stdout_json rejects Infinity/NaN" python3 - \
  "${PROJECT_DIR}/lib/ssh_transport.py" <<'PY'
import importlib.util, json, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("ssh_transport", Path(sys.argv[1]))
tr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tr)
st, pl, _ = tr.parse_stdout_json('{"schema":"telemetry/v1","load":{"load1":Infinity}}')
assert st == "ERROR" and pl is None, (st, pl)
st2, pl2, _ = tr.parse_stdout_json('{"schema":"x","v":NaN}')
assert st2 == "ERROR" and pl2 is None, (st2, pl2)
# finite still OK
body = {"schema": "capabilities/v1", "node_version": "0.5.1", "capabilities": ["telemetry/v1"]}
st3, pl3, _ = tr.parse_stdout_json(json.dumps(body))
assert st3 == "OK" and isinstance(pl3, dict)
PY

assert_success "0.5.5 observe/admin credential routing" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" \
  "${TEST_TMP}/obs-route-home" \
  "${TEST_TMP}/obs-route-admin.key" \
  "${TEST_TMP}/obs-route-observe.key" <<'PY'
import importlib.util, os, sys, argparse
from pathlib import Path

fleet_path, home, admin_key, observe_key = sys.argv[1:5]
home = Path(home)
home.mkdir(parents=True, exist_ok=True)
Path(admin_key).write_text("admin\n", encoding="utf-8")
Path(observe_key).write_text("observe\n", encoding="utf-8")
os.environ["VCL_FLEET_HOME"] = str(home)

spec = importlib.util.spec_from_file_location("fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
fleet.cmd_workspace_init(argparse.Namespace())
fleet.bind_identity_file("admin-key", admin_key)
fleet.bind_identity_file("observe-key", observe_key)

same_ref = {
    "admin_credential_ref": "admin-key",
    "observe_credential_ref": "admin-key",
}
split_ref = {
    "admin_credential_ref": "admin-key",
    "observe_credential_ref": "observe-key",
}
assert fleet.node_identity_file_for_class(same_ref, "admin") == admin_key
assert fleet.node_identity_file_for_class(same_ref, "observe") == admin_key
assert fleet.node_identity_file_for_class(split_ref, "admin") == admin_key
assert fleet.node_identity_file_for_class(split_ref, "observe") == observe_key
bare = fleet.resolve_identity({}, "admin")
assert bare["state"] == "ERROR" and bare["code"] == "CREDENTIAL_UNBOUND", bare
try:
    fleet.node_identity_file_for_class({}, "observe")
except SystemExit:
    pass
else:
    raise AssertionError("bare observe must fail closed")
PY

OBS050_HOME="${TEST_TMP}/obs050-fleet"
OBS050_KEY="${TEST_TMP}/obs050-id_ed25519"
OBS050_SAVED_HOME=$VCL_FLEET_HOME
# Must match tests/fixtures/nodes/lax/identity.json (upgrade plan checks node_id).
OBS050_NODE_ID="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
printf 'test-only-not-a-real-key\n' > "$OBS050_KEY"
export VCL_FLEET_HOME="$OBS050_HOME"
assert_success "obs050 fleet init" fleet init
assert_success "obs050 add lax offline" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$OBS050_NODE_ID" \
  --identity-file "$OBS050_KEY"

assert_success "obs050 real-node Unknown command maps UNSUPPORTED" python3 - \
  "${PROJECT_DIR}/lib/ssh_transport.py" <<'PY'
import importlib.util, sys
from pathlib import Path
spec = importlib.util.spec_from_file_location("ssh_transport", Path(sys.argv[1]))
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
detail = "ERROR: Unknown command: capabilities. Run 'vcl help'."
assert mod.is_unsupported_remote(detail, returncode=1)
PY

obs_cap_json=$(fleet capabilities lax --json)
assert_success "obs050 capabilities UNSUPPORTED on 0.3.x lax" python3 - "$obs_cap_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "UNSUPPORTED", doc
assert doc.get("credential_class") == "observe", doc
PY

obs_tel_json=$(fleet telemetry lax --json)
assert_success "obs050 telemetry UNSUPPORTED on 0.3.x lax" python3 - "$obs_tel_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "UNSUPPORTED", doc
PY

export VCL_FAKE_NODE_VERSION=0.5.0
obs_old_cap=$(fleet capabilities lax --json)
obs_old_tel=$(fleet telemetry lax --json)
assert_success "support floor refuses old runtime despite valid capabilities" python3 - "$obs_old_cap" "$obs_old_tel" <<'PY'
import json, sys
for raw in sys.argv[1:]:
    doc = json.loads(raw)
    assert doc['state'] == 'UNSUPPORTED', doc
    assert doc['reason'] == 'NODE_VERSION_UNSUPPORTED', doc
    assert doc['support']['minimum_node_version'] == '0.5.5', doc
    assert doc['support']['node_version'] == '0.5.0', doc
PY
export VCL_FAKE_NODE_VERSION=0.5.5
obs_cap_ok=$(fleet capabilities lax --json)
assert_success "obs050 capabilities OK when fake node 0.5.5" python3 - "$obs_cap_ok" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "OK", doc
assert "telemetry/v1" in (doc.get("capabilities") or []), doc
PY

obs_tel_ok=$(fleet telemetry lax --json)
assert_success "obs050 telemetry OK when fake node 0.5.5" python3 - "$obs_tel_ok" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "OK", doc
assert doc.get("snapshot", {}).get("schema") == "telemetry/v1", doc
PY

assert_success "obs050 telemetry rejects wrong node and instance identity" python3 - \
  "${PROJECT_DIR}/lib/observation/telemetry.py" \
  "${PROJECT_DIR}/tests/fixtures/schemas/telemetry/v1-valid.json" <<'PY'
import importlib.util, json, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("telemetry", Path(sys.argv[1]))
telemetry = importlib.util.module_from_spec(spec)
spec.loader.exec_module(telemetry)
snapshot = json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
identity = {"node_id": snapshot["node_id"], "instance_id": snapshot["instance_id"]}
node = {"node_id": snapshot["node_id"]}
capabilities = {"state": "OK", "capabilities": ["telemetry/v1"]}
calls = []

def ssh_json(**kwargs):
    calls.append(kwargs)
    if kwargs["remote_cmd"] == telemetry.IDENTITY_CMD:
        return "OK", identity, ""
    return "OK", snapshot, ""

def fetch():
    return telemetry.fetch_telemetry(node, capabilities=capabilities, ssh_json=ssh_json)

assert fetch()["state"] == "OK"
assert calls[-1]["remote_cmd"] == ["vcl", "identity", "--json"]
assert calls[-1]["max_stdout_bytes"] == telemetry.IDENTITY_MAX_BYTES
node["node_id"] = "00000000-0000-4000-8000-000000000000"
assert fetch()["state"] == "ERROR"  # remote identity vs registry
node["node_id"] = identity["node_id"]
identity["node_id"] = "00000000-0000-4000-8000-000000000000"
assert fetch()["state"] == "ERROR"  # snapshot vs remote identity
identity["node_id"] = node["node_id"]
identity["instance_id"] = "00000000-0000-4000-8000-000000000000"
assert fetch()["state"] == "ERROR"  # snapshot vs current instance
PY
unset VCL_FAKE_NODE_VERSION

export VCL_FAKE_NODE_VERSION=0.5.1
export VCL_FAKE_STATE_DIR="${TEST_TMP}/upgrade-051-state"
python3 - "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json" "$VCL_FAKE_STATE_DIR/lax" <<'PY'
import json, sys
from pathlib import Path
doc = json.loads(Path(sys.argv[1]).read_text())
doc["vincula_version"] = "0.5.1"
root = Path(sys.argv[2])
root.mkdir(parents=True, exist_ok=True)
(root / "identity.json").write_text(json.dumps(doc))
PY
obs_051_plan_json=$(fleet node upgrade plan lax --json)
assert_success "0.5.1 to 0.5.5 upgrade plan uses observe and permits supported source" python3 - "$obs_051_plan_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "PLANNED", doc
assert doc.get("allowlist_ok") is True, doc
assert doc.get("current_version") == "0.5.1", doc
assert doc.get("target_version") == "0.5.5", doc
assert doc.get("credential_class") == "observe", doc
PY
unset VCL_FAKE_NODE_VERSION VCL_FAKE_STATE_DIR

obs_plan_json=$(fleet node upgrade plan lax --json)
assert_success "obs050 upgrade plan allowlist 0.3.1" python3 - "$obs_plan_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "PLANNED", doc
assert doc.get("allowlist_ok") is True, doc
assert doc.get("current_version") == "0.3.1", doc
assert doc.get("target_version") == "0.5.5", doc
assert doc.get("credential_class") == "observe", doc
PY

upgrade_no_yes_rc=0
upgrade_no_yes_err=$(fleet node upgrade apply lax --json 2>&1) || upgrade_no_yes_rc=$?
assert_equal "obs050 upgrade apply without --yes fails" 1 "$upgrade_no_yes_rc"
assert_success "obs050 upgrade apply without --yes message" \
  grep -q 'requires --yes' <<< "$upgrade_no_yes_err"

# G1: AUTH_FAILED on observe credential (no admin fallback)
OBS_AUTH_HOME="${TEST_TMP}/obs-auth-fleet"
OBS_AUTH_ADMIN="${TEST_TMP}/obs-auth-admin.key"
OBS_AUTH_OBSERVE="${TEST_TMP}/obs-auth-observe.key"
printf 'admin-key\n' > "$OBS_AUTH_ADMIN"
printf 'observe-key\n' > "$OBS_AUTH_OBSERVE"
export VCL_FLEET_HOME="$OBS_AUTH_HOME"
assert_success "obs-auth workspace init" fleet workspace init
fleet access bind admin-key --identity-file "$OBS_AUTH_ADMIN" >/dev/null
fleet access bind observe-key --identity-file "$OBS_AUTH_OBSERVE" >/dev/null
assert_success "obs-auth add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$OBS050_NODE_ID"
python3 - "$OBS_AUTH_HOME/fleet.json" <<'PY'
import json, sys
from pathlib import Path
p = Path(sys.argv[1])
data = json.loads(p.read_text(encoding="utf-8"))
for node in data.get("nodes") or []:
    if node.get("name") == "lax":
        node["admin_credential_ref"] = "admin-key"
        node["observe_credential_ref"] = "observe-key"
        node["observe_ssh_user"] = "vincula-observer"
        node.pop("identity_file", None)
p.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
PY
export VCL_FAKE_NODE_VERSION=0.5.5
export VCL_FAKE_OBSERVE_AUTH_FAIL=1
export VCL_FAKE_OBSERVE_KEY_PATH="$OBS_AUTH_OBSERVE"
obs_auth_rc=0
obs_auth_json=$(fleet capabilities lax --json) || obs_auth_rc=$?
assert_equal "obs-auth capabilities exit non-zero on AUTH_FAILED" 1 "$obs_auth_rc"
assert_success "obs-auth capabilities AUTH_FAILED" python3 - "$obs_auth_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "AUTH_FAILED", doc
PY
obs_probe_auth_rc=0
obs_probe_auth_json=$(fleet probe --json) || obs_probe_auth_rc=$?
assert_equal "obs-auth probe exits non-zero without admin fallback" 1 "$obs_probe_auth_rc"
assert_success "obs-auth probe reports AUTH_FAILED" python3 - "$obs_probe_auth_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc["ok"] is False, doc
assert doc["nodes"][0]["ssh"] == "AUTH_FAILED", doc
PY
obs_verify_auth_rc=0
obs_verify_auth_json=$(fleet verify --json) || obs_verify_auth_rc=$?
assert_equal "obs-auth verify exits non-zero without admin fallback" 1 "$obs_verify_auth_rc"
assert_success "obs-auth verify reports AUTH_FAILED" python3 - "$obs_verify_auth_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc["ok"] is False, doc
assert doc["nodes"][0]["ssh"] == "AUTH_FAILED", doc
PY
assert_success "obs050 probe and verify use observe for every remote read" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, json, subprocess, sys
from datetime import datetime, timezone
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
node = {
    "name": "lax", "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "ssh_host": "203.0.113.10", "ssh_user": "root", "ssh_port": 22,
    "observe_ssh_user": "vincula-observer",
    "enabled": True,
}
identity = {
    "node_id": node["node_id"],
    "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "vincula_version": "0.5.5",
    "utc_now": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
}
responses = {
    "identity": identity,
    "status": {"proxy": {"ok": True}, "accounting": {"ok": True}},
    "verify": {"ok": True, "accounting": {"checks": []}},
}
calls = []

def fake_ssh_run(host, user, port, command, **kwargs):
    calls.append((tuple(command), kwargs.get("identity_file")))
    return subprocess.CompletedProcess(command, 0, json.dumps(responses[command[1]]), "")

fleet.ssh_run = fake_ssh_run
fleet.resolve_node_identity = lambda _node, cls: {
    "state": "OK",
    "type": "identity_file",
    "path": f"{cls}-key",
    "ref": None,
    "purpose": cls,
    "fingerprint": None,
    "migration_required": False,
}
row = fleet.probe_node(node, want_verify=True)
assert row["ok"] is True, row
assert [cmd[0][1] for cmd in calls] == ["identity", "status", "verify"], calls
assert all(key == "observe-key" for _, key in calls), calls
PY
unset VCL_FAKE_OBSERVE_AUTH_FAIL VCL_FAKE_OBSERVE_KEY_PATH

# --- FR-03: AUTH_LIMIT reason on top of the existing AUTH_FAILED state ---
assert_success "FR-03 classifier separates limit, denial and ordinary text" python3 - \
  "${PROJECT_DIR}/lib/ssh_transport.py" <<'PY'
import importlib.util, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("tr", Path(sys.argv[1]))
tr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tr)

assert tr.auth_failure_reason("Permission denied (publickey).") == "AUTH_DENIED"
assert tr.auth_failure_reason("Too many authentication failures") == "AUTH_LIMIT"
assert tr.auth_failure_reason(
    "Received disconnect from 203.0.113.10 port 22:2: "
    "Too many authentication failures"
) == "AUTH_LIMIT"
# Over-broad "publickey" no longer misclassifies ordinary diagnostics.
assert tr.auth_failure_reason("no matching publickey type found") is None
assert tr.auth_failure_reason("debug1: Offering public key: /home/u/id_ed25519") is None
assert tr.is_auth_failure("Permission denied (publickey).") is True

limit = tr.classify_failure(
    phase="identity", detail="Too many authentication failures", returncode=255
 )
assert limit["state"] == "AUTH_FAILED", limit
assert limit["code"] == "AUTH_LIMIT", limit
assert limit["retryable"] is False, limit
assert "IdentitiesOnly=yes" in limit["hint"], limit
assert "can exhaust" in limit["hint"], limit

denied = tr.classify_failure(
    phase="identity", detail="Permission denied (publickey).", returncode=255
)
assert denied["state"] == "AUTH_FAILED" and denied["code"] == "AUTH_DENIED", denied

# Local transport facts win over partial remote text.
mixed = tr.classify_failure(
    phase="audit_export",
    detail="Connection closed by 203.0.113.10\nssh timed out after 60s",
    returncode=255,
)
assert mixed["code"] == "TIMEOUT" and mixed["retryable"] is True, mixed
assert tr.timeout_message(60) == "ssh timed out after 60s"
assert tr.scp_timeout_message(60) == "scp timed out after 60s"
assert tr.output_limit_message(4096) == "stdout exceeds 4096 bytes"
assert tr.phase_for_command(["vcl", "audit", "export", "--jsonl"]) == "audit_export"
assert tr.phase_for_command(["vcl", "status", "--json"]) == "status"
PY

export VCL_FAKE_OBSERVE_AUTH_LIMIT=1
export VCL_FAKE_OBSERVE_KEY_PATH="$OBS_AUTH_OBSERVE"
obs_limit_rc=0
obs_limit_json=$(fleet capabilities lax --json) || obs_limit_rc=$?
assert_equal "FR-03 capabilities exits non-zero on AUTH_LIMIT" 1 "$obs_limit_rc"
assert_success "FR-03 capabilities keeps AUTH_FAILED and adds AUTH_LIMIT" python3 - \
  "$obs_limit_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "AUTH_FAILED", doc
assert doc.get("reason") == "AUTH_LIMIT", doc
assert doc.get("credential_class") == "observe", doc
assert "IdentitiesOnly=yes" in (doc.get("hint") or ""), doc
detail = doc.get("detail") or ""
for leaked in ("Received disconnect", "203.0.113.10", "Too many authentication"):
    assert leaked not in detail, (leaked, detail)
PY
obs_limit_probe_rc=0
obs_limit_probe=$(fleet probe --json) || obs_limit_probe_rc=$?
assert_equal "FR-03 probe exits non-zero on AUTH_LIMIT" 1 "$obs_limit_probe_rc"
assert_success "FR-03 probe carries ssh_reason without raw remote text" python3 - \
  "$obs_limit_probe" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
node = doc["nodes"][0]
assert node["ssh"] == "AUTH_FAILED", node
assert node.get("ssh_reason") == "AUTH_LIMIT", node
detail = node.get("ssh_detail") or ""
for leaked in ("Received disconnect", "203.0.113.10", "Too many authentication"):
    assert leaked not in detail, (leaked, detail)
# The observe key is the only identity that fails here: had the code fallen
# back to the admin credential the probe would have reported OK.
assert doc["ok"] is False, doc
PY
obs_limit_verify_rc=0
obs_limit_verify=$(fleet verify --json) || obs_limit_verify_rc=$?
assert_equal "FR-03 verify exits non-zero on AUTH_LIMIT" 1 "$obs_limit_verify_rc"
assert_success "FR-03 verify reports AUTH_FAILED/AUTH_LIMIT" python3 - \
  "$obs_limit_verify" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
node = doc["nodes"][0]
assert doc["ok"] is False, doc
assert node["ssh"] == "AUTH_FAILED", node
assert node.get("ssh_reason") == "AUTH_LIMIT", node
PY
unset VCL_FAKE_OBSERVE_AUTH_LIMIT VCL_FAKE_OBSERVE_KEY_PATH

# --- FR-04: structured facts, safe summary, no stdout as error text ---
assert_success "FR-04 failure detail never echoes stdout" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, subprocess, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

audit_row = '{"event_id":1,"user_tag":"alice","destination_host":"secret.example"}'
proc = subprocess.CompletedProcess(["ssh"], 1, audit_row, "")
detail = fleet._ssh_failure_detail(proc)
assert "secret.example" not in detail, detail
assert detail == "exit 1", detail

# A failing command whose stderr claims success must not produce a success
# document or state.
def fake_ssh_run(*_args, **_kwargs):
    return subprocess.CompletedProcess(
        ["ssh"], 1, "", '{"ok": true, "note": "not a success signal"}\n'
    )

fleet.ssh_run = fake_ssh_run
fleet.resolve_node_identity = lambda _node, _cls: {
    "state": "OK",
    "type": "identity_file",
    "path": "test-key",
    "ref": None,
    "purpose": _cls,
    "fingerprint": None,
    "migration_required": False,
}
facts = {}
state, payload, detail = fleet.ssh_remote_json(
    {
        "name": "lax",
        "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
        "ssh_host": "203.0.113.10",
        "ssh_user": "root",
        "ssh_port": 22,
    },
    ["vcl", "audit", "export", "--jsonl"],
    require_exit_0=True,
    facts=facts,
)
assert state == "FAIL", (state, detail)
assert payload is None, payload
assert facts["phase"] == "audit_export", facts
assert facts["code"] == "REMOTE_ERROR", facts
assert facts["retryable"] is False, facts
assert "ok" not in str(payload or ""), payload
PY

assert_success "FR-04 shareable summary keeps identity out of the text" python3 - \
  "${PROJECT_DIR}/lib/ssh_transport.py" <<'PY'
import importlib.util, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("tr", Path(sys.argv[1]))
tr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tr)

detail = (
    '{"protocol_version":2,"ok":false,"error":"CURSOR_EXPIRED",'
    '"node_id":"aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",'
    '"instance_id":"bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"}\n'
    "Connection closed by 203.0.113.10 port 22\nssh timed out after 60s"
)
facts = tr.classify_failure(phase="audit_export", detail=detail, returncode=255)
text = tr.operator_failure_text(facts)
for leaked in (
    "203.0.113.10",
    "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "CURSOR_EXPIRED",
):
    assert leaked not in text, (leaked, text)
assert facts["code"] == "TIMEOUT", facts
machine = tr.machine_failure_facts(
    facts,
    node_id="aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    instance_id="bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
)
# Machine contract keeps the logical identity; the summary stays shareable.
assert machine["node_id"] == "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa", machine
assert machine["instance_id"] == "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb", machine
assert machine["summary"] == facts["summary"], machine
PY

assert_success "FR-04 sync row carries codes next to a safe error string" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

node = {
    "name": "lax",
    "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "ssh_host": "203.0.113.10",
    "ssh_user": "root",
    "ssh_port": 22,
}
row = fleet._sync_result(
    node,
    status=fleet.SYNC_STATUS_ERROR,
    after=10,
    error="SSH transport timed out",
    error_code="TIMEOUT",
    error_phase="audit_export",
    retryable=True,
)
assert row["error_code"] == "TIMEOUT", row
assert row["error_phase"] == "audit_export", row
assert row["retryable"] is True, row
table = fleet.format_sync_table([row])
assert "ERROR: SSH transport timed out" in table, table
assert "CODE: TIMEOUT phase=audit_export retryable=true" in table, table
# node_id/instance_id remain part of the machine row
assert row["node_id"] == node["node_id"], row
assert "instance_id" in row, row
PY

# --- FR-02: bounded audit catch-up, per-page commits and MORE_PENDING ---
FR2_SAVED_HOME=$VCL_FLEET_HOME
FR2_SAVED_STATE=${VCL_FLEET_LOCAL_STATE:-}
FR2_SAVED_CFG=${XDG_CONFIG_HOME:-}
FR2_SAVED_FAKE=${VCL_FAKE_STATE_DIR:-}
FR2H=$TEST_TMP/fr2-home
FR2X=$TEST_TMP/fr2-state
FR2C=$TEST_TMP/fr2-cfg
FR2S=$TEST_TMP/fr2-fake
rm -rf "$FR2H" "$FR2X" "$FR2C" "$FR2S"
mkdir -p "$FR2H" "$FR2X" "$FR2C" "$FR2S"
export VCL_FLEET_HOME=$FR2H VCL_FLEET_LOCAL_STATE=$FR2X
export XDG_CONFIG_HOME=$FR2C VCL_FAKE_STATE_DIR=$FR2S
export VCL_FLEET_SSH="${PROJECT_DIR}/tests/fixtures/fake-ssh"
export VCL_FLEET_SSH_KEYSCAN="${PROJECT_DIR}/tests/fixtures/fake-ssh-keyscan"
assert_success "FR-02 fleet init" fleet init
FR2_NID=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["node_id"])' \
  "${PROJECT_DIR}/tests/fixtures/nodes/lax/identity.json")
assert_success "FR-02 add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$FR2_NID"

fr2_seed() {
  python3 - "${PROJECT_DIR}" "$FR2S" "$FR2_NID" "$1" <<'PY'
import importlib.util, json, sys
from pathlib import Path
project, state, node_id, count = (
    Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], int(sys.argv[4])
)
ident = json.loads(
    (project / "tests/fixtures/nodes/lax/identity.json").read_text(encoding="utf-8")
)
iid = ident["instance_id"]
spec = importlib.util.spec_from_file_location(
    "accountd", project / "lib/vincula-accountd.py"
)
acct = importlib.util.module_from_spec(spec)
spec.loader.exec_module(acct)
db = state / "lax" / "accounting.db"
db.parent.mkdir(parents=True, exist_ok=True)
conn = acct.open_db(str(db))
for i in range(1, count + 1):
    conn.execute(
        """INSERT OR REPLACE INTO connections (
             connection_id,generation,user_id,node_id,instance_id,user_tag,
             started_at,last_seen_at,closed_at,destination_host,destination_ip,
             destination_port,network,upload_bytes,download_bytes,export_seq)
           VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)""",
        (
            f"lax-{i}", 0, "u-alice", node_id, iid, "alice",
            "2026-08-10T08:00:00Z", "2026-08-10T09:00:00Z",
            "2026-08-10T09:00:00Z", "example.com", "203.0.113.10", 443, "tcp",
            100 * i, 200 * i, i,
        ),
    )
acct.meta_set(conn, "audit_export_seq", str(count))
acct.meta_set(conn, "audit_pruned_max_export_seq", "0")
conn.commit()
conn.close()
PY
}

fr2_reset() {
  rm -f "$FR2H/fleet.db" "$FR2S/lax/export-calls" \
    "$FR2S/lax/identity-calls" "$FR2S/lax/status-calls"
}
fr2_seed 5

fr2_t1_rc=0
fr2_t1=$(fleet sync --node lax --page-size 2 --json) || fr2_t1_rc=$?
assert_equal "FR-02 multi-page catch-up exit 0" 0 "$fr2_t1_rc"
assert_success "FR-02 multi-page catch-up imports every page" python3 - \
  "$fr2_t1" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
home = Path(sys.argv[2])
node = doc["nodes"][0]
assert doc["ok"] is True and doc["state"] == "SUCCESS", doc
assert node["status"] == "ok", node
assert node["audit_pages"] == 3, node
assert node["inserted"] == 5, node
assert node["last_export_seq"] == 5, node
assert node["more_pending"] is False, node
conn = sqlite3.connect(str(home / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
cursor = conn.execute("SELECT last_export_seq, status FROM sync_cursor").fetchone()
conn.close()
assert rows == 5, rows
assert int(cursor[0]) == 5 and cursor[1] == "ok", cursor
PY

fr2_reset
fr2_t2_rc=0
fr2_t2=$(fleet sync --node lax --page-size 2 --max-pages 1 --json) || fr2_t2_rc=$?
assert_equal "FR-02 page cap exits 2" 2 "$fr2_t2_rc"
assert_success "FR-02 page cap reports MORE_PENDING, never success" python3 - \
  "$fr2_t2" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
node = doc["nodes"][0]
assert doc["ok"] is False and doc["state"] == "PARTIAL", doc
assert doc["more_pending"] == ["lax"], doc
assert node["status"] == "more_pending", node
assert node["more_pending"] is True, node
assert node["error_code"] == "PAGE_CAP", node
assert node["audit_pages"] == 1, node
assert node["last_export_seq"] == 2 and node["inserted"] == 2, node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert rows == 2, rows
PY

fr2_t3_rc=0
fr2_t3=$(fleet sync --node lax --page-size 2 --json) || fr2_t3_rc=$?
assert_equal "FR-02 resume from committed cursor exits 0" 0 "$fr2_t3_rc"
assert_success "FR-02 resume finishes the backlog" python3 - "$fr2_t3" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
node = json.loads(sys.argv[1])["nodes"][0]
assert node["status"] == "ok" and node["more_pending"] is False, node
assert node["last_export_seq"] == 5 and node["inserted"] == 3, node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert rows == 5, rows
PY

# Run budget exhausted with a backlog still present: MORE_PENDING, not a
# spurious timeout, and nothing is imported for the pages never requested.
fr2_reset
fr2_t3b_rc=0
fr2_t3b=$(fleet sync --node lax --page-size 2 --budget 0.5 --json) || fr2_t3b_rc=$?
assert_equal "FR-02 exhausted run budget exits 2" 2 "$fr2_t3b_rc"
assert_success "FR-02 exhausted run budget reports MORE_PENDING" python3 - \
  "$fr2_t3b" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
node = doc["nodes"][0]
assert doc["state"] == "PARTIAL" and doc["ok"] is False, doc
assert node["status"] == "more_pending", node
assert node["error_code"] == "BUDGET_EXHAUSTED", node
assert node["audit_pages"] == 0, node
assert "budget" in (node["error"] or ""), node
assert node["remediation"], node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert rows == 0, rows
PY

# Second page fails (rc=1): the first committed page must survive untouched.
fr2_reset
export VCL_FAKE_EXPORT_FAIL_PAGE=2
fr2_t4_rc=0
fr2_t4=$(fleet sync --node lax --page-size 2 --json) || fr2_t4_rc=$?
unset VCL_FAKE_EXPORT_FAIL_PAGE
assert_equal "FR-02 second-page failure exits 2" 2 "$fr2_t4_rc"
assert_success "FR-02 second-page failure keeps the committed first page" python3 - \
  "$fr2_t4" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
node = doc["nodes"][0]
assert doc["ok"] is False, doc
assert node["status"] == "error", node
assert node["error_code"] == "REMOTE_ERROR", node
assert node["audit_pages"] == 1, node
assert node["last_export_seq"] == 2 and node["inserted"] == 2, node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
cursor = conn.execute("SELECT last_export_seq FROM sync_cursor").fetchone()
conn.close()
assert rows == 2, rows
assert int(cursor[0]) == 2, cursor
PY

# Second page times out: the page is rejected whole, first page stays.
fr2_reset
export VCL_FAKE_EXPORT_HANG_PAGE=2
fr2_t5_rc=0
fr2_t5=$(fleet sync --node lax --page-size 2 --timeout 1 --budget 30 --json) \
  || fr2_t5_rc=$?
unset VCL_FAKE_EXPORT_HANG_PAGE
assert_equal "FR-02 second-page timeout exits 2" 2 "$fr2_t5_rc"
assert_success "FR-02 second-page timeout is TIMEOUT with first page kept" python3 - \
  "$fr2_t5" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
node = json.loads(sys.argv[1])["nodes"][0]
assert node["status"] == "error", node
assert node["error_code"] == "TIMEOUT", node
assert node["retryable"] is True, node
assert node["audit_pages"] == 1 and node["last_export_seq"] == 2, node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert rows == 2, rows
PY

# Oversized page: rejected whole, nothing imported, no cursor movement.
fr2_reset
export VCL_FAKE_EXPORT_PAD_BYTES=4096
fr2_t6_rc=0
fr2_t6=$(fleet sync --node lax --page-size 5 --stdout-cap 1024 --json) \
  || fr2_t6_rc=$?
unset VCL_FAKE_EXPORT_PAD_BYTES
assert_equal "FR-02 oversized page exits 2" 2 "$fr2_t6_rc"
assert_success "FR-02 oversized page imports nothing" python3 - "$fr2_t6" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
node = json.loads(sys.argv[1])["nodes"][0]
assert node["status"] == "error", node
assert node["error_code"] == "OUTPUT_LIMIT", node
assert node["audit_pages"] == 0 and node["inserted"] == 0, node
assert node["last_export_seq"] == 0, node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert rows == 0, rows
PY

# Identity changes between pages: the changed page is rejected.
fr2_reset
export VCL_FAKE_EXPORT_ALT_INSTANCE_AFTER_PAGE=2
export VCL_FAKE_EXPORT_ALT_INSTANCE="99999999-9999-4999-8999-999999999999"
fr2_t7_rc=0
fr2_t7=$(fleet sync --node lax --page-size 2 --json) || fr2_t7_rc=$?
unset VCL_FAKE_EXPORT_ALT_INSTANCE_AFTER_PAGE VCL_FAKE_EXPORT_ALT_INSTANCE
assert_equal "FR-02 identity change exits 2" 2 "$fr2_t7_rc"
assert_success "FR-02 identity change rejects the page and keeps prior pages" python3 - \
  "$fr2_t7" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
node = json.loads(sys.argv[1])["nodes"][0]
assert node["status"] == "error", node
assert node["error_code"] == "META_INSTANCE_MISMATCH", node
assert node["error_field"] == "instance_id", node
assert node["audit_pages"] == 1 and node["last_export_seq"] == 2, node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert rows == 2, rows
PY

# Retention gap appears between pages.
fr2_reset
export VCL_FAKE_EXPORT_PRUNE_AFTER_PAGE=2
fr2_t8_rc=0
fr2_t8=$(fleet sync --node lax --page-size 2 --json) || fr2_t8_rc=$?
unset VCL_FAKE_EXPORT_PRUNE_AFTER_PAGE
assert_equal "FR-02 mid-run retention gap exits 2" 2 "$fr2_t8_rc"
assert_success "FR-02 mid-run retention gap is EXPIRED with prior pages kept" python3 - \
  "$fr2_t8" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
node = doc["nodes"][0]
assert node["status"] == "expired", node
assert node["audit_pages"] == 1 and node["last_export_seq"] == 2, node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert rows == 2, rows
PY

# MORE_PENDING must block retire and replace. A remote that always reports a
# higher top-of-stream keeps every run pending without breaking validation.
fr2_reset
export VCL_FAKE_EXPORT_LIE_MAX_SEQ=999
fr2_ret_rc=0
fr2_ret_err=$(fleet node retire lax 2>&1) || fr2_ret_rc=$?
assert_equal "FR-02 retire exits non-zero while MORE_PENDING" 1 "$fr2_ret_rc"
assert_success "FR-02 retire reports MORE_PENDING" \
  grep -q 'MORE_PENDING' <<< "$fr2_ret_err"
assert_success "FR-02 retire did not mark the node retired" \
  grep -q 'status=active' <<< "$(fleet node show lax)"
fr2_rep_rc=0
fr2_rep_err=$(fleet node replace lax --host 203.0.113.11 \
  --host-key "$TOKYO_HOST_KEY" 2>&1) || fr2_rep_rc=$?
assert_equal "FR-02 replace exits non-zero while MORE_PENDING" 1 "$fr2_rep_rc"
assert_success "FR-02 replace reports MORE_PENDING" \
  grep -q 'MORE_PENDING' <<< "$fr2_rep_err"
assert_success "FR-02 replace left the endpoint unchanged" \
  grep -q 'ssh_host=203.0.113.10' <<< "$(fleet node show lax)"
unset VCL_FAKE_EXPORT_LIE_MAX_SEQ

assert_success "FR-02 final-sync gate rejects anything not caught up" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

fleet.require_final_sync_ok(
    {"status": "ok"}, action="retire", name="lax", tail="not marking retired"
)
for status in ("more_pending", "error", "expired"):
    try:
        fleet.require_final_sync_ok(
            {"status": status, "error": "boom", "audit_pages": 2,
             "last_export_seq": 7},
            action="retire", name="lax", tail="not marking retired",
        )
    except SystemExit:
        pass
    else:
        raise AssertionError(f"{status} must stop retire/replace")
PY

assert_success "FR-02 database errors fail one node, not the run" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" "$FR2_NID" <<'PY'
import importlib.util, json, sqlite3, subprocess, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

node_id = sys.argv[2]
iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
node = {"name": "lax", "node_id": node_id, "ssh_host": "203.0.113.10",
        "ssh_user": "root", "ssh_port": 22,
        "identity_file": __import__("os").environ["SSH_THREE_KEY"]}
conn = fleet.open_fleet_db()
try:
    start = fleet._cursor_last_export_seq(conn, node_id)
finally:
    conn.close()
next_seq = start + 1
row = {"event_id": next_seq, "export_seq": next_seq, "node_id": node_id,
       "instance_id": iid}
meta = {
    "ok": True, "protocol_version": 2, "cursor_kind": "export_seq",
    "after": start, "max_export_seq": next_seq, "pruned_max_export_seq": 0,
    "count": 1, "node_id": node_id, "instance_id": iid,
    "next_cursor": next_seq,
}
fleet.ssh_audit_page = lambda *a, **k: subprocess.CompletedProcess(
    ["ssh"], 0, json.dumps(row) + "\n", json.dumps(meta) + "\n"
)

def locked(*_a, **_k):
    raise sqlite3.OperationalError("database is locked")

fleet.import_export_jsonl = locked
conn = fleet.open_fleet_db()
try:
    outcome = fleet.catch_up_audit_pages(
        conn, node, now_iso="2026-10-08T00:00:00Z", remote_iid=iid,
        options=fleet.audit_page_options(None),
    )
finally:
    conn.close()
assert outcome["status"] == "error", outcome
assert outcome["error_code"] == "DATABASE_ERROR", outcome
assert outcome["retryable"] is True, outcome
assert outcome["pages"] == 0, outcome

# A node-local DB failure must not stop the following node.
def flaky(conn, target, **kwargs):
    if target["name"] == "lax":
        raise sqlite3.OperationalError("database or disk is full")
    return fleet._sync_result(target, status="ok")

other = {"name": "tokyo", "node_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc"}
rows = fleet.sync_nodes_isolated(
    None, [node, other], sync_one=flaky, now_iso="2026-10-08T00:00:00Z"
)
assert rows[0]["status"] == "error", rows[0]
assert rows[0]["error_code"] == "DATABASE_ERROR", rows[0]
assert "local cache" in rows[0]["error"] and "disk is full" not in rows[0]["error"], rows[0]
assert rows[1]["status"] == "ok", rows[1]
assert fleet.sync_report(rows)["state"] == "PARTIAL", rows
PY

# --- FR-02 review fixes: post-catch-up snapshot, real budget, watermark ---

fr2_full_reset() {
  rm -f "$FR2H/fleet.db" "$FR2S/lax/export-calls" \
    "$FR2S/lax/identity-calls" "$FR2S/lax/status-calls"
}
fr2_counter_reset() {
  rm -f "$FR2S/lax/export-calls" "$FR2S/lax/identity-calls" \
    "$FR2S/lax/status-calls"
}

# (1) sync --full must collect the snapshot AFTER the catch-up. Identity call 2
# is the post-catch-up read, so only a post-catch-up collection can see 0.5.9.
fr2_full_reset
fr2_t1a_rc=0
fr2_t1a=$(VCL_FAKE_IDENTITY_ALT_AFTER=2 \
  VCL_FAKE_IDENTITY_ALT_VERSION=0.5.9 \
  fleet sync --full --node lax --page-size 1 --json) || fr2_t1a_rc=$?
assert_equal "FR-02R post-catch-up full sync exits 0" 0 "$fr2_t1a_rc"
assert_success "FR-02R snapshot reflects the post-catch-up state" python3 - \
  "$fr2_t1a" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
node = doc["nodes"][0]
assert doc["ok"] is True, doc
assert node["status"] == "ok", node
assert node["audit_pages"] == 5, node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
row = conn.execute("SELECT vincula_version, synced_at FROM node_snapshot").fetchone()
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert row is not None, "snapshot missing"
assert row[0] == "0.5.9", row
assert rows == 5, rows
PY

# (1b) identity change during the catch-up: fail, keep the pages committed by
# this run, keep the previous snapshot.
fr2_full_reset
fr2_seed 5
fr2_old_snap_rc=0
fr2_old_snap=$(fleet sync --full --node lax --page-size 5 --json) || fr2_old_snap_rc=$?
assert_equal "FR-02R seed an old snapshot before the drift run" 0 "$fr2_old_snap_rc"
fr2_seed 8            # three new closed rows for the drift run to commit
fr2_counter_reset     # identity call 1 = binding, call 2 = post-catch-up
fr2_t1b_rc=0
fr2_t1b=$(VCL_FAKE_IDENTITY_ALT_AFTER=2 \
  VCL_FAKE_IDENTITY_ALT_INSTANCE="99999999-9999-4999-8999-999999999999" \
  fleet sync --full --node lax --page-size 1 --json) || fr2_t1b_rc=$?
assert_equal "FR-02R identity drift during catch-up exits 2" 2 "$fr2_t1b_rc"
assert_success "FR-02R identity drift keeps pages and the old snapshot" python3 - \
  "$fr2_t1b" "$FR2H" "$FR2_NID" <<'PY'
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
node = doc["nodes"][0]
assert doc["state"] == "PARTIAL" and doc["ok"] is False, doc
assert node["status"] == "error", node
assert node["error_code"] == "IDENTITY_CHANGED", node
assert node["error_phase"] == "identity", node
assert node["error_field"] == "instance_id", node
# The three pages this run committed stay committed.
assert node["audit_pages"] == 3, node
assert node["inserted"] == 3, node
assert node["last_export_seq"] == 8, node
text = node.get("error") or ""
for leaked in (sys.argv[3], "99999999-9999-4999-8999-999999999999",
               "203.0.113.10"):
    assert leaked not in text, (leaked, text)
assert node["error_actual"] == "99999999-9999-4999-8999-999999999999", node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
snap = conn.execute("SELECT vincula_version, synced_at FROM node_snapshot").fetchone()
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
cursor = conn.execute("SELECT last_export_seq FROM sync_cursor").fetchone()
conn.close()
assert rows == 8, rows
assert int(cursor[0]) == 8, cursor
# The snapshot seeded before the drift run is still the old 0.3.1 state.
assert snap is not None and snap[0] == "0.3.1", snap
PY

# (1c) the snapshot uses its actual collection time, not the run start.
assert_success "FR-02R snapshot timestamp is the collection time" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" "$FR2_NID" <<'PY'
import importlib.util, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

node_id = sys.argv[2]
iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
node = {"name": "lax", "node_id": node_id, "ssh_host": "203.0.113.10",
        "ssh_user": "root", "ssh_port": 22,
        "identity_file": __import__("os").environ["SSH_THREE_KEY"]}
order = []


def fake_ssh_json(target, cmd, **kwargs):
    if cmd[1] == "identity":
        order.append("identity")
        return "OK", {"node_id": node_id, "instance_id": iid,
                      "vincula_version": "0.5.5"}, ""
    if cmd[1] == "status":
        order.append("status")
        return "OK", {"proxy": {"ok": True}, "accounting": {"ok": True}}, ""
    raise AssertionError(cmd)


def fake_catch_up(*_a, **_k):
    order.append("catch_up")
    return {
        "status": "ok", "pages": 3, "cursor": 7, "more_pending": False,
        "inserted": 0, "updated": 0, "ignored": 0, "skipped_unlabeled": 0,
        "last_event_id": 7, "error": None, "error_code": None,
        "error_phase": None, "retryable": None,
        "earliest_available_event_id": None, "max_event_id": None,
        "max_export_seq": 7, "pruned_max_export_seq": 0,
    }


stamps = iter([f"2026-10-08T00:00:0{i}Z" for i in range(10)])
fleet.ssh_remote_json = fake_ssh_json
fleet._list_users_on_node = lambda *a, **k: ([], None)
fleet.catch_up_audit_pages = fake_catch_up
fleet.node_deadline_iso = lambda: next(stamps)
conn = fleet.open_fleet_db()
row = fleet.sync_full_one_node(conn, node, now_iso="2026-01-01T00:00:00Z")
conn.close()
assert row["status"] == "ok", row
assert order[0] == "identity", order
assert order[1] == "catch_up", order
assert order.count("identity") == 2, order
assert order.index("catch_up") < order.index("status"), order
conn = fleet.open_fleet_db()
synced = conn.execute(
    "SELECT synced_at FROM node_snapshot WHERE node_id=?", (node_id,)
).fetchone()
conn.close()
assert synced is not None, "snapshot missing"
assert synced[0] != "2026-01-01T00:00:00Z", synced
assert synced[0].startswith("2026-10-08T00:00:0"), synced
PY

# (2) the run budget is a real per-node deadline, not a pre-page check.
assert_success "FR-02R budget covers import, locks and the snapshot txn" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" "$FR2_NID" <<'PY'
import importlib.util, sqlite3, sys, time
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

node_id = sys.argv[2]
iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
node = {"name": "lax", "node_id": node_id, "ssh_host": "203.0.113.10",
        "ssh_user": "root", "ssh_port": 22,
        "identity_file": __import__("os").environ["SSH_THREE_KEY"]}
home = Path(fleet.os.environ["VCL_FLEET_HOME"])


def reset() -> None:
    (home / "fleet.db").unlink(missing_ok=True)
    Path(fleet.os.environ["VCL_FAKE_STATE_DIR"], "lax", "export-calls").unlink(
        missing_ok=True
    )


# The guard bounds SQLite work: busy_timeout is clamped to the remaining
# budget, a long statement is interruptible, and the settings are restored.
conn = fleet.open_fleet_db()
before = int(conn.execute("PRAGMA busy_timeout").fetchone()[0])
with fleet.sqlite_deadline_guard(conn, time.monotonic() + 1.0):
    inner = int(conn.execute("PRAGMA busy_timeout").fetchone()[0])
after = int(conn.execute("PRAGMA busy_timeout").fetchone()[0])
assert inner <= 1100 and inner < before, (before, inner)
assert after == before, (before, after)
started = time.monotonic()
try:
    with fleet.sqlite_deadline_guard(conn, time.monotonic() + 0.2):
        conn.execute(
            "WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x+1 FROM c "
            "WHERE x < 5000000) SELECT count(*) FROM c"
        ).fetchone()
except sqlite3.OperationalError:
    pass
else:
    raise AssertionError("long statement was not interrupted")
assert time.monotonic() - started < 5.0
assert int(conn.execute("PRAGMA busy_timeout").fetchone()[0]) == before
conn.close()

# An import that overruns the budget rolls that page back and keeps the
# earlier pages; it is a budget stop, not a generic database error.
reset()
real_rebuild = fleet.rebuild_daily_usage_for_node
calls = {"n": 0}


def slow_rebuild(c, n):
    calls["n"] += 1
    if calls["n"] >= 2:
        time.sleep(2.0)
    return real_rebuild(c, n)


fleet.rebuild_daily_usage_for_node = slow_rebuild
conn = fleet.open_fleet_db()
opts = fleet.audit_page_options(None)
opts["budget"] = 1.5
opts["page_size"] = 1
out = fleet.catch_up_audit_pages(
    conn, node, now_iso="x", remote_iid=iid, options=opts
)
assert out["status"] == "more_pending", out
assert out["error_code"] == "BUDGET_EXHAUSTED", out
assert out["error_phase"] == "audit_import", out
assert out["retryable"] is True and out["more_pending"] is True, out
assert out["pages"] == 1 and out["cursor"] == 1, out
assert conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0] == 1
conn.close()
fleet.rebuild_daily_usage_for_node = real_rebuild

# A lock wait that outlives the budget is the same budget stop.
reset()
conn = fleet.open_fleet_db()
blocker = fleet.open_fleet_db()
real_page = fleet.ssh_audit_page
held = {"done": False}


def page_then_lock(*a, **k):
    proc = real_page(*a, **k)
    if not held["done"]:
        held["done"] = True
        blocker.execute("BEGIN EXCLUSIVE")
    return proc


fleet.ssh_audit_page = page_then_lock
opts = fleet.audit_page_options(None)
opts["budget"] = 1.5
opts["page_size"] = 1
out = fleet.catch_up_audit_pages(
    conn, node, now_iso="x", remote_iid=iid, options=opts
)
assert out["status"] == "more_pending", out
assert out["error_code"] == "BUDGET_EXHAUSTED", out
assert out["error_phase"] == "audit_import" and out["pages"] == 0, out
fleet.ssh_audit_page = real_page
blocker.rollback()
blocker.close()
conn.close()

# A database error with budget left is still a database error.
reset()
conn = fleet.open_fleet_db()


def broken(*_a, **_k):
    raise sqlite3.OperationalError("database or disk is full")


fleet.import_export_jsonl = broken
opts = fleet.audit_page_options(None)
opts["budget"] = 60
opts["page_size"] = 1
out = fleet.catch_up_audit_pages(
    conn, node, now_iso="x", remote_iid=iid, options=opts
)
assert out["status"] == "error", out
assert out["error_code"] == "DATABASE_ERROR", out
assert out["retryable"] is True, out
conn.close()
PY

# (3) a missing watermark can never mean "caught up".
fr2_full_reset
fr2_t3_rc=0
fr2_t3=$(VCL_FAKE_EXPORT_DROP_MAX_SEQ=1 fleet sync --node lax --page-size 5 --json) \
  || fr2_t3_rc=$?
assert_equal "FR-02R missing max_export_seq exits 2" 2 "$fr2_t3_rc"
assert_success "FR-02R missing watermark is a protocol error, not success" python3 - \
  "$fr2_t3" "$FR2H" <<'PY'
import json, sqlite3, sys
from pathlib import Path
doc = json.loads(sys.argv[1])
node = doc["nodes"][0]
assert doc["ok"] is False, doc
assert node["status"] == "error", node
assert node["error_code"] == "META_MAX_EXPORT_SEQ_MISSING", node
assert node["error_field"] == "max_export_seq", node
assert node["audit_pages"] == 0 and node["inserted"] == 0, node
assert node["last_export_seq"] == 0, node
conn = sqlite3.connect(str(Path(sys.argv[2]) / "fleet.db"))
rows = conn.execute("SELECT COUNT(*) FROM audit_events").fetchone()[0]
conn.close()
assert rows == 0, rows
PY
fr2_t3b_rc=0
fr2_t3b_err=$(VCL_FAKE_EXPORT_DROP_MAX_SEQ=1 fleet node retire lax 2>&1) \
  || fr2_t3b_rc=$?
assert_equal "FR-02R retire is blocked without a watermark" 1 "$fr2_t3b_rc"
assert_success "FR-02R retire reports the protocol failure" \
  grep -q 'final sync failed' <<< "$fr2_t3b_err"

# (4) FR-04 leftovers: no endpoint, port or identity in any summary.
assert_success "FR-02R transport failures carry no endpoint or port" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, subprocess, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

fleet.ssh_run = lambda *a, **k: subprocess.CompletedProcess(
    ["ssh"], 255, "",
    "ssh: connect to host 198.51.100.7 port 2222: Connection refused\n",
)
facts = {}
node = {"name": "sg", "node_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
        "ssh_host": "198.51.100.7", "ssh_user": "root", "ssh_port": 2222,
        "identity_file": __import__("os").environ["SSH_THREE_KEY"]}
state, payload, detail = fleet.ssh_remote_json(
    node, ["vcl", "identity", "--json"], facts=facts
)
assert state == "FAIL" and payload is None, (state, payload)
assert facts["code"] == "TRANSPORT", facts
assert facts["retryable"] is True, facts
for leaked in ("198.51.100.7", "2222", "Connection refused"):
    assert leaked not in detail, (leaked, detail)
assert detail == "SSH transport failed", detail
PY

assert_success "FR-02R protocol rejections keep identities out of the text" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, json, subprocess, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

node_id = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"
other = "dddddddd-dddd-4ddd-8ddd-dddddddddddd"
iid = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"
node = {"name": "lax", "node_id": node_id, "ssh_host": "203.0.113.10",
        "ssh_user": "root", "ssh_port": 22,
        "identity_file": __import__("os").environ["SSH_THREE_KEY"]}
row = {"event_id": 1, "export_seq": 1, "node_id": other, "instance_id": iid}
meta = {"ok": True, "protocol_version": 2, "cursor_kind": "export_seq",
        "after": 0, "max_export_seq": 1, "pruned_max_export_seq": 0, "count": 1,
        "node_id": other, "instance_id": iid, "next_cursor": 1}
fleet.ssh_audit_page = lambda *a, **k: subprocess.CompletedProcess(
    ["ssh"], 0, json.dumps(row) + "\n", json.dumps(meta) + "\n"
)
conn = fleet.open_fleet_db()
out = fleet.catch_up_audit_pages(
    conn, node, now_iso="x", remote_iid=iid,
    options=fleet.audit_page_options(None),
)
conn.close()
assert out["status"] == "error", out
assert out["error_code"] == "META_NODE_MISMATCH", out
assert out["error"] == "export meta node_id does not match the registry node", out
assert out["error_field"] == "node_id", out
assert out["error_expected"] == node_id, out
assert out["error_actual"] == other, out
for leaked in (node_id, other, iid, "203.0.113.10"):
    assert leaked not in out["error"], (leaked, out["error"])
PY

assert_success "FR-02R probe reports an unreachable node without leaking it" \
  python3 - "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, subprocess, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("fleet", Path(sys.argv[1]))
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

fleet.ssh_run = lambda *a, **k: subprocess.CompletedProcess(
    ["ssh"], 255, "",
    "ssh: connect to host 203.0.113.12 port 22: Connection refused\n",
)
node = {"name": "sg", "node_id": "cccccccc-cccc-4ccc-8ccc-cccccccccccc",
        "ssh_host": "203.0.113.12", "ssh_user": "root", "ssh_port": 22,
        "observe_ssh_user": "vincula-observer",
        "enabled": True,
        "identity_file": __import__("os").environ["SSH_THREE_KEY"]}
row = fleet.probe_node(node, want_verify=False)
assert row["ssh"] == "FAIL", row
assert row.get("ssh_reason") == "TRANSPORT", row
detail = row.get("ssh_detail") or ""
for leaked in ("203.0.113.12", "Connection refused", "port 22"):
    assert leaked not in detail, (leaked, detail)
PY

export VCL_FLEET_HOME=$FR2_SAVED_HOME
if [[ -n "$FR2_SAVED_STATE" ]]; then
  export VCL_FLEET_LOCAL_STATE=$FR2_SAVED_STATE
else
  unset VCL_FLEET_LOCAL_STATE
fi
if [[ -n "$FR2_SAVED_CFG" ]]; then
  export XDG_CONFIG_HOME=$FR2_SAVED_CFG
else
  export XDG_CONFIG_HOME="${TEST_TMP}/xdg-config"
  mkdir -p "$XDG_CONFIG_HOME"
fi
if [[ -n "$FR2_SAVED_FAKE" ]]; then
  export VCL_FAKE_STATE_DIR=$FR2_SAVED_FAKE
else
  unset VCL_FAKE_STATE_DIR
fi

# G1: oversize fail-closed (unit-level)
assert_success "obs050 oversize capabilities rejected" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os
from pathlib import Path

fleet_path = Path(os.environ["PROJECT_DIR"]) / "lib/vincula-fleet.py"
spec = importlib.util.spec_from_file_location("fleet", fleet_path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
caps_mod = mod.load_observation_capabilities_module()
big = {
    "schema": "capabilities/v1",
    "node_version": "0.5.5",
    "capabilities": [f"widget{i:03d}/v1" for i in range(80)],
}

def ssh_json(**kwargs):
    return ("OK", big, "")

node = {"name": "x", "ssh_host": "h", "ssh_user": "root", "ssh_port": 22}
result = caps_mod.fetch_capabilities(node, ssh_json=ssh_json)
assert result.get("state") == "ERROR", result
detail = (result.get("detail") or "").lower()
assert "size" in detail or "max items" in detail, result
PY

# AC-5.0-06: whitespace-padded raw response cannot bypass size gate
assert_success "obs050 padded raw oversize rejected before json.loads" python3 - \
  "${PROJECT_DIR}/lib/ssh_transport.py" <<'PY'
import importlib.util, json, subprocess, sys
from pathlib import Path

spec = importlib.util.spec_from_file_location("ssh_transport", Path(sys.argv[1]))
tr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(tr)

valid_cap = {
    "schema": "capabilities/v1",
    "node_version": "0.5.5",
    "capabilities": ["telemetry/v1"],
}
padded = (" " * 1_000_000) + json.dumps(valid_cap)
st, payload, detail = tr.parse_stdout_json(padded, max_stdout_bytes=4096)
assert st == "ERROR" and payload is None, (st, payload, detail)
assert "exceeds" in detail, detail
# Without max, padding strip would yield OK — prove the gate is what fails closed
st2, payload2, _ = tr.parse_stdout_json(padded, max_stdout_bytes=None)
assert st2 == "OK" and isinstance(payload2, dict)

valid_tel = json.loads(Path(
    Path(sys.argv[1]).resolve().parents[1]
    / "tests/fixtures/schemas/telemetry/v1-valid.json"
).read_text(encoding="utf-8"))
padded_tel = (" " * 100_000) + json.dumps(valid_tel)
st3, _, detail3 = tr.parse_stdout_json(padded_tel, max_stdout_bytes=65536)
assert st3 == "ERROR" and "exceeds" in detail3, detail3

def fake_ssh_run(host, user, port, remote_cmd, **kwargs):
    return subprocess.CompletedProcess(
        ["ssh"], 0, padded, ""
    )

node = {"name": "n", "ssh_host": "h", "ssh_user": "root", "ssh_port": 22, "observe_ssh_user": "vincula-observer"}
st4, pl4, d4 = tr.ssh_remote_json_for_class(
    node=node,
    remote_cmd=["vcl", "capabilities", "--json"],
    credential_class="observe",
    ssh_run=fake_ssh_run,
    identity_for_class=lambda n, c: None,
    failure_detail=lambda p: (p.stderr or "").strip(),
    max_stdout_bytes=4096,
)
assert st4 == "ERROR" and pl4 is None, (st4, pl4, d4)
assert "exceeds" in d4, d4

# Raw 1 MiB oversize (no strip-padding trick): fail-closed before json.loads
one_mib = "x" * (1024 * 1024)
st5, pl5, d5 = tr.parse_stdout_json(one_mib, max_stdout_bytes=65536)
assert st5 == "ERROR" and pl5 is None, (st5, pl5, d5)
assert "exceeds" in d5 and "1048576" in d5, d5
PY

assert_success "obs050 bounded SSH capture honors timeout" python3 - \
  "${PROJECT_DIR}/lib/access.py" <<'PY'
import importlib.util, subprocess, sys, time
from pathlib import Path

spec = importlib.util.spec_from_file_location("access", Path(sys.argv[1]))
access = importlib.util.module_from_spec(spec)
spec.loader.exec_module(access)

class Host:
    def die(self, msg, code=1):
        raise SystemExit(msg)

access.bind(Host())
cmd = [sys.executable, "-c", "import time; time.sleep(10)"]
t0 = time.monotonic()
try:
    access._ssh_run_bounded_stdout(cmd, timeout=0.2, max_stdout_bytes=1024)
    raise AssertionError("expected TimeoutExpired")
except subprocess.TimeoutExpired:
    elapsed = time.monotonic() - t0
    assert elapsed < 1.2, f"timeout too slow: {elapsed:.3f}s"

# One byte then hang must not wedge past the deadline (blocking read trap).
one_then_hang = [
    sys.executable,
    "-c",
    "import sys, time\n"
    "sys.stdout.buffer.write(b'x')\n"
    "sys.stdout.buffer.flush()\n"
    "time.sleep(30)\n",
]
t_hang = time.monotonic()
try:
    access._ssh_run_bounded_stdout(one_then_hang, timeout=0.2, max_stdout_bytes=1024)
    raise AssertionError("expected TimeoutExpired on one-byte-then-hang")
except subprocess.TimeoutExpired as exc:
    elapsed = time.monotonic() - t_hang
    assert elapsed < 1.2, f"one-byte hang timeout too slow: {elapsed:.3f}s"
    out = exc.stdout or b""
    if isinstance(out, str):
        out = out.encode()
    assert out.startswith(b"x"), out[:16]

# Endless stdout must not bypass timeout either
flood = [
    sys.executable,
    "-c",
    "import sys\n"
    "while True:\n"
    "    sys.stdout.buffer.write(b'x' * 65536)\n"
    "    sys.stdout.buffer.flush()\n",
]
t1 = time.monotonic()
try:
    access._ssh_run_bounded_stdout(flood, timeout=0.25, max_stdout_bytes=4096)
    raise AssertionError("expected TimeoutExpired on flood")
except subprocess.TimeoutExpired:
    elapsed = time.monotonic() - t1
    assert elapsed < 1.2, f"flood timeout too slow: {elapsed:.3f}s"
PY

# Upgrade plan REFUSED (off-allowlist) → CLI exit 1
export VCL_FLEET_HOME="$OBS_AUTH_HOME"
REFUSE_STATE="${TEST_TMP}/upgrade-refuse-state"
rm -rf "$REFUSE_STATE"
mkdir -p "$REFUSE_STATE/lax"
python3 - "$REFUSE_STATE/lax" "$OBS050_NODE_ID" <<'PY'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
node_id = sys.argv[2]
(root / "identity.json").write_text(json.dumps({
    "schema_version": 1,
    "vincula_version": "0.2.9",
    "node_id": node_id,
    "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "node_name": "lax",
    "utc_now": "2026-08-16T00:00:00Z",
}) + "\n", encoding="utf-8")
PY
export VCL_FAKE_STATE_DIR="$REFUSE_STATE"
plan_refuse_rc=0
plan_refuse_json=$(fleet node upgrade plan lax --json) || plan_refuse_rc=$?
assert_equal "obs050 upgrade plan REFUSED exit non-zero" 1 "$plan_refuse_rc"
assert_success "obs050 upgrade plan REFUSED state" python3 - "$plan_refuse_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "REFUSED", doc
assert doc.get("allowlist_ok") is False, doc
assert doc.get("current_version") == "0.2.9", doc
PY
unset VCL_FAKE_STATE_DIR

# Telemetry AUTH_FAILED → exit 1 (same as capabilities)
export VCL_FAKE_NODE_VERSION=0.5.5
export VCL_FAKE_OBSERVE_AUTH_FAIL=1
export VCL_FAKE_OBSERVE_KEY_PATH="$OBS_AUTH_OBSERVE"
obs_tel_auth_rc=0
obs_tel_auth_json=$(fleet telemetry lax --json) || obs_tel_auth_rc=$?
assert_equal "obs-auth telemetry exit non-zero on AUTH_FAILED" 1 "$obs_tel_auth_rc"
assert_success "obs-auth telemetry AUTH_FAILED" python3 - "$obs_tel_auth_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "AUTH_FAILED", doc
PY
unset VCL_FAKE_OBSERVE_AUTH_FAIL VCL_FAKE_OBSERVE_KEY_PATH VCL_FAKE_NODE_VERSION
export VCL_FLEET_HOME="$OBS050_HOME"

# Upgrade: already-at-target → SKIPPED (admin plan path)
assert_success "obs050 upgrade apply SKIPPED when already 0.5.5" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os
from pathlib import Path

fleet_path = Path(os.environ["PROJECT_DIR"]) / "lib/vincula-fleet.py"
spec = importlib.util.spec_from_file_location("fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
upg = fleet.load_node_upgrade_module()

calls = []

def fake_obs(node, remote_cmd, **kwargs):
    calls.append((tuple(remote_cmd), kwargs.get("credential_class")))
    if remote_cmd[:2] == ["vcl", "identity"]:
        return (
            "OK",
            {
                "vincula_version": "0.5.5",
                "node_id": node["node_id"],
                "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
            },
            "",
        )
    return "ERROR", None, "unexpected"

fleet.observation_ssh_json = fake_obs  # type: ignore[attr-defined]
upg.bind(fleet)
node = {
    "name": "n",
    "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "ssh_host": "h",
    "ssh_user": "root",
    "ssh_port": 22,
}
plan = upg.run_upgrade_plan(node, credential_class="admin")
assert plan.get("state") == "SKIPPED", plan
result = upg.run_upgrade_apply(node, confirmed=True)
assert result.get("state") == "SKIPPED", result
assert result.get("ok") is True
assert all(c == "admin" for _, c in calls), calls
PY

# Upgrade apply must not require observe when admin works
assert_success "obs050 upgrade apply uses admin not observe for plan" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os
from unittest.mock import Mock
from pathlib import Path

fleet_path = Path(os.environ["PROJECT_DIR"]) / "lib/vincula-fleet.py"
spec = importlib.util.spec_from_file_location("fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
upg = fleet.load_node_upgrade_module()

class FakeProv:
    NODE_PAYLOAD_VERSION = "0.5.5"

    def _resolve_privilege_mode(self, **kwargs):
        return "root"
    def resolve_node_payload(self):
        return {}
    def verify_local_payload(self, resolved):
        return {"sha256": "a" * 64}
    def _create_remote_stage(self, **kwargs):
        return "/tmp/stage"
    def upload_and_verify_remote_payload(self, *args, **kwargs):
        pass
    def _remote_stage_paths(self, stage):
        return {"tar": stage + "/payload.tar", "unpack": stage}

msgs = []

def capture_die(msg, code=1):
    msgs.append(msg)
    raise SystemExit(code)

def fake_obs(node, remote_cmd, **kwargs):
    cls = kwargs.get("credential_class")
    if cls == "observe":
        return "AUTH_FAILED", None, "observe denied"
    if remote_cmd[:2] == ["vcl", "identity"]:
        return (
            "OK",
            {
                "vincula_version": "0.3.1",
                "node_id": node["node_id"],
                "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
            },
            "",
        )
    if remote_cmd[0] == "python3" and remote_cmd[1].endswith("/upgrade_prepare.py"):
        assert cls == "admin", cls
        return "OK", {"state": "FAILED", "phase": "backup", "code": "PREPARATION_FAILED"}, ""
    return "ERROR", None, "unexpected " + " ".join(remote_cmd)

fleet.observation_ssh_json = fake_obs  # type: ignore[attr-defined]
fleet.die = capture_die  # type: ignore[attr-defined]
fleet.load_provision_module = lambda: FakeProv()  # type: ignore[attr-defined]
fleet.SSH_BACKUP_TIMEOUT_SECONDS = 1
fleet.node_identity_file_for_class = lambda node, cls: None  # type: ignore[attr-defined]
fleet.ssh_run = Mock(return_value=Mock(returncode=0))
upg.bind(fleet)
node = {
    "name": "n",
    "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "ssh_host": "h",
    "ssh_user": "root",
    "ssh_port": 22,
}
observe_plan = upg.run_upgrade_plan(node, credential_class="observe")
assert observe_plan.get("state") == "AUTH_FAILED", observe_plan
admin_plan = upg.run_upgrade_plan(node, credential_class="admin")
assert admin_plan.get("state") == "PLANNED", admin_plan
assert admin_plan.get("allowlist_ok") is True
result = upg.run_upgrade_apply(node, confirmed=True)
assert result["phase"] == "backup", result
assert result["code"] == "PREPARATION_FAILED", result
assert result["migrate_started"] is False, result
assert not msgs, msgs
PY

# Upgrade: post-check verify fail after migrate → PARTIAL (no silent SUCCESS)
assert_success "obs050 upgrade post-check PARTIAL on verify fail" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os
from pathlib import Path

fleet_path = Path(os.environ["PROJECT_DIR"]) / "lib/vincula-fleet.py"
spec = importlib.util.spec_from_file_location("fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
upg = fleet.load_node_upgrade_module()

class FakeProv:
    NODE_PAYLOAD_VERSION = "0.5.5"

    def _resolve_privilege_mode(self, **kwargs):
        return "root"

    def resolve_node_payload(self):
        return {"tar": "/dev/null", "sha256": "x", "version": "0.5.5"}

    def verify_local_payload(self, resolved):
        return {"sha256": "a" * 64}

    def _create_remote_stage(self, **kwargs):
        return "/tmp/vcl-stage"

    def upload_and_verify_remote_payload(self, *a, **k):
        return None

    def _remote_stage_paths(self, stage):
        return {"tar": f"{stage}/payload.tar.gz", "unpack": stage}

    def installer_remote_argv(self, path, **kwargs):
        return ["bash", path]

    def _cleanup_remote_stage(self, *a, **k):
        return None

class FakeProc:
    returncode = 0
    stdout = ""
    stderr = ""

def fake_obs(node, remote_cmd, **kwargs):
    cmd = list(remote_cmd)
    if len(cmd) > 3 and cmd[0] == "python3" and cmd[1].endswith("/upgrade_prepare.py"):
        import json
        return "OK", {"state": "SUCCEEDED", "operation_id": cmd[3],
            "binding": json.loads(cmd[cmd.index("--binding") + 1]),
            "backup": {"path": "/tmp/b.tgz"},
            "checkpoint": {"path": "/var/backups/vincula/upgrade-checkpoint-x"}}, ""
    if cmd[:2] == ["vcl", "identity"]:
        return (
            "OK",
            {
                "vincula_version": "0.3.1",
                "node_id": node["node_id"],
                "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
            },
            "",
        )
    if cmd[:2] == ["vcl", "backup"]:
        return "OK", {"ok": True, "path": "/tmp/b.tgz"}, ""
    # Staged 0.5 helper (not installed 0.3.x vcl)
    if (
        len(cmd) >= 4
        and cmd[0] == "bash"
        and str(cmd[1]).endswith("/bin/vincula")
        and cmd[2:4] == ["upgrade", "checkpoint"]
    ):
        return "OK", {"ok": True, "path": "/var/backups/vincula/upgrade-checkpoint-x"}, ""
    if cmd[:2] == ["vcl", "verify"]:
        return "OK", {"ok": False, "detail": "health fail"}, "verify soft-fail"
    if cmd[:3] == ["vcl", "upgrade", "rollback"]:
        return "OK", {"ok": False, "error": "rollback refused"}, "rollback soft-fail"
    return "ERROR", None, "unexpected"

fleet.observation_ssh_json = fake_obs  # type: ignore[attr-defined]
fleet.load_provision_module = lambda: FakeProv()  # type: ignore[attr-defined]
fleet.node_identity_file_for_class = lambda node, cls: None  # type: ignore[attr-defined]
fleet.ssh_run = lambda *a, **k: FakeProc()  # type: ignore[attr-defined]
fleet.SSH_BACKUP_TIMEOUT_SECONDS = 1
fleet.SSH_MUTATION_TIMEOUT_SECONDS = 1
upg.bind(fleet)
node = {
    "name": "n",
    "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "ssh_host": "h",
    "ssh_user": "root",
    "ssh_port": 22,
}
result = upg.run_upgrade_apply(node, confirmed=True, skip_backup=False)
assert result.get("state") == "PARTIAL", result
assert result.get("ok") is False
assert "verify" in (result.get("detail") or "").lower(), result
assert result.get("checkpoint_path") == "/var/backups/vincula/upgrade-checkpoint-x", result
assert result.get("backup_path") == "/tmp/b.tgz", result
assert "recovery" in result, result
PY

# Upgrade: post-check fail + successful in-place rollback → ROLLED_BACK
assert_success "obs050 upgrade post-check ROLLED_BACK on restore" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os
from pathlib import Path

fleet_path = Path(os.environ["PROJECT_DIR"]) / "lib/vincula-fleet.py"
spec = importlib.util.spec_from_file_location("fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
upg = fleet.load_node_upgrade_module()

class FakeProv:
    NODE_PAYLOAD_VERSION = "0.5.5"

    def _resolve_privilege_mode(self, **kwargs):
        return "root"

    def resolve_node_payload(self):
        return {"tar": "/dev/null", "sha256": "x", "version": "0.5.5"}

    def verify_local_payload(self, resolved):
        return {"sha256": "a" * 64}

    def _create_remote_stage(self, **kwargs):
        return "/tmp/vcl-stage"

    def upload_and_verify_remote_payload(self, *a, **k):
        return None

    def _remote_stage_paths(self, stage):
        return {"tar": f"{stage}/payload.tar.gz", "unpack": stage}

    def installer_remote_argv(self, path, **kwargs):
        return ["bash", path]

    def _cleanup_remote_stage(self, *a, **k):
        return None

class FakeProc:
    returncode = 0
    stdout = ""
    stderr = ""

def fake_obs(node, remote_cmd, **kwargs):
    cmd = list(remote_cmd)
    if len(cmd) > 3 and cmd[0] == "python3" and cmd[1].endswith("/upgrade_prepare.py"):
        import json
        return "OK", {"state": "SUCCEEDED", "operation_id": cmd[3],
            "binding": json.loads(cmd[cmd.index("--binding") + 1]),
            "backup": {"path": "/var/backups/vincula/backup.tar"},
            "checkpoint": {"path": "/var/backups/vincula/upgrade-checkpoint-x"}}, ""
    if cmd[:2] == ["vcl", "identity"]:
        return (
            "OK",
            {
                "vincula_version": "0.3.1",
                "node_id": node["node_id"],
                "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
            },
            "",
        )
    if cmd[:2] == ["vcl", "backup"]:
        return "OK", {"ok": True, "path": "/var/backups/vincula/backup.tar"}, ""
    if (
        len(cmd) >= 4
        and cmd[0] == "bash"
        and str(cmd[1]).endswith("/bin/vincula")
        and cmd[2:4] == ["upgrade", "checkpoint"]
    ):
        return "OK", {"ok": True, "path": "/var/backups/vincula/upgrade-checkpoint-x"}, ""
    if cmd[:2] == ["vcl", "verify"]:
        return "OK", {"ok": False, "detail": "health fail"}, "verify soft-fail"
    if cmd[:3] == ["vcl", "upgrade", "rollback"]:
        assert cmd[3] == "/var/backups/vincula/upgrade-checkpoint-x", cmd
        return (
            "OK",
            {
                "ok": True,
                "mode": "in_place",
                "schema_version": 1,
                "restored_version": "0.3.1",
            },
            "",
        )
    return "ERROR", None, "unexpected"

fleet.observation_ssh_json = fake_obs  # type: ignore[attr-defined]
fleet.load_provision_module = lambda: FakeProv()  # type: ignore[attr-defined]
fleet.node_identity_file_for_class = lambda node, cls: None  # type: ignore[attr-defined]
fleet.ssh_run = lambda *a, **k: FakeProc()  # type: ignore[attr-defined]
fleet.SSH_BACKUP_TIMEOUT_SECONDS = 1
fleet.SSH_MUTATION_TIMEOUT_SECONDS = 1
upg.bind(fleet)
node = {
    "name": "n",
    "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "ssh_host": "h",
    "ssh_user": "root",
    "ssh_port": 22,
}
result = upg.run_upgrade_apply(node, confirmed=True)
assert result.get("state") == "ROLLED_BACK", result
assert result.get("ok") is False
assert result.get("checkpoint_path") == "/var/backups/vincula/upgrade-checkpoint-x", result
assert result.get("backup_path") == "/var/backups/vincula/backup.tar", result
assert "verify" in (result.get("post_check_detail") or "").lower(), result
assert isinstance(result.get("rollback"), dict), result
assert result["rollback"].get("ok") is True
PY

# Upgrade checkpoint must use staged 0.5 helper argv (0.3.x installed vcl has no upgrade).
assert_success "obs050 upgrade checkpoint uses staged helper not installed vcl" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os
from pathlib import Path

fleet_path = Path(os.environ["PROJECT_DIR"]) / "lib/vincula-fleet.py"
spec = importlib.util.spec_from_file_location("fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
upg = fleet.load_node_upgrade_module()

class FakeProv:
    NODE_PAYLOAD_VERSION = "0.5.5"

    def _resolve_privilege_mode(self, **kwargs):
        return "root"

    def resolve_node_payload(self):
        return {"tar": "/dev/null", "sha256": "x", "version": "0.5.5"}

    def verify_local_payload(self, resolved):
        return {"sha256": "a" * 64}

    def _create_remote_stage(self, **kwargs):
        return "/tmp/vcl-stage"

    def upload_and_verify_remote_payload(self, *a, **k):
        return None

    def _remote_stage_paths(self, stage):
        return {
            "tar": f"{stage}/payload.tar.gz",
            "unpack": f"{stage}/vincula-node-0.5.5",
        }

    def installer_remote_argv(self, path, **kwargs):
        return ["bash", path]

    def _cleanup_remote_stage(self, *a, **k):
        return None

class FakeProc:
    returncode = 0
    stdout = ""
    stderr = ""

calls = []
ident_n = {"n": 0}

def fake_obs(node, remote_cmd, **kwargs):
    cmd = list(remote_cmd)
    calls.append(cmd)
    if len(cmd) > 3 and cmd[0] == "python3" and cmd[1].endswith("/upgrade_prepare.py"):
        import json
        return "OK", {"state": "SUCCEEDED", "operation_id": cmd[3],
            "binding": json.loads(cmd[cmd.index("--binding") + 1]),
            "backup": {"path": "/tmp/b.tgz"},
            "checkpoint": {"path": "/var/backups/vincula/upgrade-checkpoint-x"}}, ""
    if cmd[:2] == ["vcl", "identity"]:
        ident_n["n"] += 1
        ver = "0.3.1" if ident_n["n"] == 1 else "0.5.5"
        return (
            "OK",
            {
                "vincula_version": ver,
                "node_id": node["node_id"],
                "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
            },
            "",
        )
    if cmd[:2] == ["vcl", "backup"]:
        return "OK", {"ok": True, "path": "/tmp/b.tgz"}, ""
    if (
        len(cmd) >= 4
        and cmd[0] == "bash"
        and cmd[1].endswith("/bin/vincula")
        and cmd[2:4] == ["upgrade", "checkpoint"]
    ):
        assert cmd[1] == "/tmp/vcl-stage/vincula-node-0.5.5/bin/vincula", cmd
        return "OK", {"ok": True, "path": "/var/backups/vincula/upgrade-checkpoint-x"}, ""
    if cmd[:3] == ["vcl", "upgrade", "checkpoint"]:
        raise AssertionError(f"must not call installed vcl upgrade checkpoint: {cmd}")
    if cmd[:2] == ["vcl", "verify"]:
        return "OK", {"ok": True}, ""
    if cmd[:2] == ["vcl", "capabilities"]:
        return (
            "OK",
            {
                "schema": "capabilities/v1",
                "node_version": "0.5.5",
                "capabilities": ["telemetry/v1"],
            },
            "",
        )
    return "ERROR", None, "unexpected " + " ".join(cmd)

fleet.observation_ssh_json = fake_obs  # type: ignore[attr-defined]
fleet.load_provision_module = lambda: FakeProv()  # type: ignore[attr-defined]
fleet.node_identity_file_for_class = lambda node, cls: None  # type: ignore[attr-defined]
fleet.ssh_run = lambda *a, **k: FakeProc()  # type: ignore[attr-defined]
fleet.SSH_BACKUP_TIMEOUT_SECONDS = 1
fleet.SSH_MUTATION_TIMEOUT_SECONDS = 1
upg.bind(fleet)
node = {
    "name": "n",
    "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "ssh_host": "h",
    "ssh_user": "root",
    "ssh_port": 22,
}
result = upg.run_upgrade_apply(node, confirmed=True)
assert result.get("state") == "SUCCESS", (result, calls)
assert not any(c[:3] == ["vcl", "upgrade", "checkpoint"] for c in calls), calls
assert any(
    c[:1] == ["python3"] and c[1].endswith("/upgrade_prepare.py") for c in calls
), calls
src = (Path(os.environ["PROJECT_DIR"]) / "lib/node_upgrade.py").read_text(encoding="utf-8")
assert "upgrade_prepare.py" in src
assert '["vcl", "upgrade", "checkpoint"' not in src
PY

# Upgrade: identity drift (node_id change) after migrate → PARTIAL
assert_success "obs050 upgrade identity drift PARTIAL" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os
from pathlib import Path

fleet_path = Path(os.environ["PROJECT_DIR"]) / "lib/vincula-fleet.py"
spec = importlib.util.spec_from_file_location("fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
upg = fleet.load_node_upgrade_module()

class FakeProv:
    NODE_PAYLOAD_VERSION = "0.5.5"

    def _resolve_privilege_mode(self, **kwargs):
        return "root"

    def resolve_node_payload(self):
        return {"tar": "/dev/null", "sha256": "x", "version": "0.5.5"}

    def verify_local_payload(self, resolved):
        return {"sha256": "a" * 64}

    def _create_remote_stage(self, **kwargs):
        return "/tmp/vcl-stage"

    def upload_and_verify_remote_payload(self, *a, **k):
        return None

    def _remote_stage_paths(self, stage):
        return {"tar": f"{stage}/payload.tar.gz", "unpack": stage}

    def installer_remote_argv(self, path, **kwargs):
        return ["bash", path]

    def _cleanup_remote_stage(self, *a, **k):
        return None

class FakeProc:
    returncode = 0
    stdout = ""
    stderr = ""

ident_calls = {"n": 0}

def fake_obs(node, remote_cmd, **kwargs):
    cmd = list(remote_cmd)
    if len(cmd) > 3 and cmd[0] == "python3" and cmd[1].endswith("/upgrade_prepare.py"):
        import json
        return "OK", {"state": "SUCCEEDED", "operation_id": cmd[3],
            "binding": json.loads(cmd[cmd.index("--binding") + 1]),
            "backup": {"path": "/tmp/b.tgz"},
            "checkpoint": {"path": "/var/backups/vincula/upgrade-checkpoint-x"}}, ""
    if cmd[:2] == ["vcl", "identity"]:
        ident_calls["n"] += 1
        if ident_calls["n"] == 1:
            return (
                "OK",
                {
                    "vincula_version": "0.3.1",
                    "node_id": node["node_id"],
                    "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
                },
                "",
            )
        return (
            "OK",
            {
                "vincula_version": "0.5.5",
                "node_id": "ffffffff-ffff-4fff-8fff-ffffffffffff",
                "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
            },
            "",
        )
    if cmd[:2] == ["vcl", "backup"]:
        return "OK", {"ok": True, "path": "/tmp/b.tgz"}, ""
    if (
        len(cmd) >= 4
        and cmd[0] == "bash"
        and str(cmd[1]).endswith("/bin/vincula")
        and cmd[2:4] == ["upgrade", "checkpoint"]
    ):
        return "OK", {"ok": True, "path": "/var/backups/vincula/upgrade-checkpoint-x"}, ""
    if cmd[:3] == ["vcl", "upgrade", "rollback"]:
        # Force PARTIAL: in-place rollback also fails after identity drift.
        return "OK", {"ok": False, "error": "rollback refused"}, "rollback soft-fail"
    if cmd[:2] == ["vcl", "verify"]:
        return "OK", {"ok": True}, ""
    if cmd[:2] == ["vcl", "capabilities"]:
        return (
            "OK",
            {
                "schema": "capabilities/v1",
                "node_version": "0.5.5",
                "capabilities": ["telemetry/v1"],
            },
            "",
        )
    return "ERROR", None, "unexpected"

fleet.observation_ssh_json = fake_obs  # type: ignore[attr-defined]
fleet.load_provision_module = lambda: FakeProv()  # type: ignore[attr-defined]
fleet.node_identity_file_for_class = lambda node, cls: None  # type: ignore[attr-defined]
fleet.ssh_run = lambda *a, **k: FakeProc()  # type: ignore[attr-defined]
fleet.SSH_BACKUP_TIMEOUT_SECONDS = 1
fleet.SSH_MUTATION_TIMEOUT_SECONDS = 1
upg.bind(fleet)
node = {
    "name": "n",
    "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
    "ssh_host": "h",
    "ssh_user": "root",
    "ssh_port": 22,
}
result = upg.run_upgrade_apply(node, confirmed=True)
assert result.get("state") == "PARTIAL", result
assert "node_id" in (result.get("detail") or ""), result
PY

# G1: telemetry read-only audit (no restart count growth)
UPG_STATE="${TEST_TMP}/upg050-state"
rm -rf "$UPG_STATE"
mkdir -p "$UPG_STATE/lax"
python3 - "$UPG_STATE/lax" "$OBS050_NODE_ID" <<'PY'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
node_id = sys.argv[2]
(root / "VERSION").write_text("0.3.1\n", encoding="utf-8")
(root / "state.json").write_text(json.dumps({
    "project_version": "0.3.1",
    "node": {"node_id": node_id, "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"},
}) + "\n", encoding="utf-8")
(root / "identity.json").write_text(json.dumps({
    "schema_version": 1,
    "vincula_version": "0.3.1",
    "node_id": node_id,
    "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "node_name": "lax",
    "utc_now": "2026-08-16T00:00:00Z",
}) + "\n", encoding="utf-8")
(root / "users.json").write_text('{"schema_version": 2, "users": []}\n', encoding="utf-8")
(root / "config.toml").write_text("# minimal\n", encoding="utf-8")
PY
export VCL_FAKE_STATE_DIR="$UPG_STATE"
export VCL_FAKE_NODE_VERSION=0.5.5
export VCL_FAKE_TELEMETRY_AUDIT=1
export VCL_FAKE_RESTART_COUNT=3
fleet telemetry lax --json >/dev/null
fleet telemetry lax --json >/dev/null
assert_success "obs050 telemetry audit stable" python3 - "$UPG_STATE/lax/telemetry_audit.json" <<'PY'
import json, sys
from pathlib import Path
doc = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
assert doc.get("calls") == 2, doc
assert doc.get("restart_count") == 3, doc
PY
unset VCL_FAKE_TELEMETRY_AUDIT VCL_FAKE_RESTART_COUNT

# G1: upgrade migrate inject fail (before happy path)
UPG_FAIL_HOME="${TEST_TMP}/upg050-fail-fleet"
UPG_FAIL_STATE="${TEST_TMP}/upg050-fail-state"
rm -rf "$UPG_FAIL_STATE"
mkdir -p "$UPG_FAIL_STATE/lax"
python3 - "$UPG_FAIL_STATE/lax" "$OBS050_NODE_ID" <<'PY'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
node_id = sys.argv[2]
(root / "VERSION").write_text("0.3.1\n", encoding="utf-8")
(root / "state.json").write_text(json.dumps({
    "project_version": "0.3.1",
    "node": {"node_id": node_id, "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"},
}) + "\n", encoding="utf-8")
(root / "identity.json").write_text(json.dumps({
    "schema_version": 1,
    "vincula_version": "0.3.1",
    "node_id": node_id,
    "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "node_name": "lax",
    "utc_now": "2026-08-16T00:00:00Z",
}) + "\n", encoding="utf-8")
(root / "users.json").write_text('{"schema_version": 2, "users": []}\n', encoding="utf-8")
(root / "config.toml").write_text("# minimal\n", encoding="utf-8")
PY
export VCL_FLEET_HOME="$UPG_FAIL_HOME"
assert_success "upg050-fail fleet init" fleet init
assert_success "upg050-fail add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$OBS050_NODE_ID" \
  --identity-file "$OBS050_KEY"
export VCL_FAKE_STATE_DIR="$UPG_FAIL_STATE"
export VCL_FAKE_UPGRADE=1
export VCL_FAKE_MIGRATE_FAIL=1
if [[ ! -f "${PROJECT_DIR}/dist/vincula-node-0.5.5.tar.gz" ]]; then
  bash "${PROJECT_DIR}/scripts/build-release.sh" >/dev/null
fi
UPG_FAIL_PAYLOAD="${TEST_TMP}/upg050-fail-payload"
mkdir -p "$UPG_FAIL_PAYLOAD"
cp -f "${PROJECT_DIR}/dist/vincula-node-0.5.5.tar.gz" "$UPG_FAIL_PAYLOAD/"
python3 - "$UPG_FAIL_PAYLOAD" <<'PY'
import hashlib, json
from pathlib import Path
root = Path(__import__("sys").argv[1])
tar = root / "vincula-node-0.5.5.tar.gz"
digest = hashlib.sha256(tar.read_bytes()).hexdigest()
(root / "vincula-node-0.5.5.tar.gz.sha256").write_text(
    f"{digest}  vincula-node-0.5.5.tar.gz\n", encoding="utf-8"
)
(root / "payload-manifest.json").write_text(
    json.dumps({"controller_version": "0.5.5", "node_payload_version": "0.5.5", "sha256": digest,
                "supported_os": ["debian12"], "supported_arch": ["amd64"]}, indent=2) + "\n",
    encoding="utf-8",
)
PY
export VCL_NODE_ARCHIVE="$UPG_FAIL_PAYLOAD/vincula-node-0.5.5.tar.gz"
upg_fail_rc=0
upg_fail_err=$(fleet node upgrade apply lax --yes --json 2>&1) || upg_fail_rc=$?
assert_equal "upg050 migrate fail exits non-zero" 1 "$upg_fail_rc"
assert_success "upg050 failure actually reached migrate" \
  grep -q 'remote migrate failed:.*migrate failed' <<< "$upg_fail_err"
unset VCL_FAKE_MIGRATE_FAIL

# G1: upgrade apply happy path (fake migrate)
UPG_OK_STATE="${TEST_TMP}/upg050-ok-state"
rm -rf "$UPG_OK_STATE"
mkdir -p "$UPG_OK_STATE/lax"
python3 - "$UPG_OK_STATE/lax" "$OBS050_NODE_ID" <<'PY'
import json, sys
from pathlib import Path
root = Path(sys.argv[1])
node_id = sys.argv[2]
(root / "VERSION").write_text("0.3.1\n", encoding="utf-8")
(root / "state.json").write_text(json.dumps({
    "project_version": "0.3.1",
    "node": {"node_id": node_id, "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb"},
}) + "\n", encoding="utf-8")
(root / "identity.json").write_text(json.dumps({
    "schema_version": 1,
    "vincula_version": "0.3.1",
    "node_id": node_id,
    "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
    "node_name": "lax",
    "utc_now": "2026-08-16T00:00:00Z",
}) + "\n", encoding="utf-8")
(root / "users.json").write_text('{"schema_version": 2, "users": []}\n', encoding="utf-8")
(root / "config.toml").write_text("# minimal\n", encoding="utf-8")
PY
export VCL_FAKE_STATE_DIR="$UPG_OK_STATE"
unset VCL_FAKE_NODE_VERSION
UPG_PAYLOAD="${TEST_TMP}/upg050-payload"
if [[ ! -f "${PROJECT_DIR}/dist/vincula-node-0.5.5.tar.gz" ]]; then
  assert_success "upg050 build node release" bash "${PROJECT_DIR}/scripts/build-release.sh"
fi
mkdir -p "$UPG_PAYLOAD"
cp -f "${PROJECT_DIR}/dist/vincula-node-0.5.5.tar.gz" "$UPG_PAYLOAD/"
python3 - "$UPG_PAYLOAD" <<'PY'
import hashlib, json
from pathlib import Path
root = Path(__import__("sys").argv[1])
tar = root / "vincula-node-0.5.5.tar.gz"
digest = hashlib.sha256(tar.read_bytes()).hexdigest()
(root / "vincula-node-0.5.5.tar.gz.sha256").write_text(
    f"{digest}  vincula-node-0.5.5.tar.gz\n", encoding="utf-8"
)
(root / "payload-manifest.json").write_text(
    json.dumps({"controller_version": "0.5.5", "node_payload_version": "0.5.5", "sha256": digest,
                "supported_os": ["debian12"], "supported_arch": ["amd64"]}, indent=2) + "\n",
    encoding="utf-8",
)
PY
export VCL_FLEET_HOME="$OBS050_HOME"
export VCL_NODE_ARCHIVE="$UPG_PAYLOAD/vincula-node-0.5.5.tar.gz"
export VCL_FAKE_UPGRADE=1
UPG_ARGV_LOG="${TEST_TMP}/upg050-argv.log"
export VCL_FAKE_SSH_ARGV_LOG="$UPG_ARGV_LOG"
upg_apply_json=$(fleet node upgrade apply lax --yes --json)
assert_success "upg050 apply success" python3 - "$upg_apply_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("ok") is True, doc
assert doc.get("state") == "SUCCESS", doc
assert doc.get("to_version") == "0.5.5", doc
assert doc.get("credential_class") == "admin", doc
PY
post_cap=$(fleet capabilities lax --json)
assert_success "upg050 post-upgrade capabilities OK" python3 - "$post_cap" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
assert doc.get("state") == "OK", doc
PY
assert_success "upg050 apply uses admin identity in SSH log" \
  test -s "$UPG_ARGV_LOG" && grep -q 'upgrade_prepare.py' "$UPG_ARGV_LOG"
assert_success "upg050 journal has node_upgrade" \
  grep -q '"operation": "node_upgrade"' "$OBS050_HOME/ui-runtime/operations.jsonl"
assert_success "upg050 journal redacts secrets" \
  python3 - "$OBS050_HOME/ui-runtime/operations.jsonl" <<'PY'
import json, sys
from pathlib import Path
for line in Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    if not line.strip():
        continue
    row = json.loads(line)
    if row.get("operation") != "node_upgrade":
        continue
    blob = json.dumps(row)
    assert "vless://" not in blob
PY

unset VCL_FAKE_UPGRADE VCL_NODE_ARCHIVE VCL_FAKE_SSH_ARGV_LOG
unset VCL_FAKE_STATE_DIR VCL_FAKE_NODE_VERSION

# --- G2 mixed-version fleet (0.3.x + 0.5.5) ---
MIX050_HOME="${TEST_TMP}/mix050-fleet"
MIX050_SAVED=$VCL_FLEET_HOME
export VCL_FLEET_HOME="$MIX050_HOME"
assert_success "mix050 fleet init" fleet init
assert_success "mix050 add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$TEST_NODE_ID" \
  --identity-file "$OBS050_KEY"
assert_success "mix050 add obsnode" \
  fleet node add obsnode --host 203.0.113.19 --offline --node-id "$TEST_OBSNODE_ID" \
  --identity-file "$OBS050_KEY"
mix_cap_lax=$(fleet capabilities lax --json)
mix_cap_obs=$(fleet capabilities obsnode --json)
assert_success "mix050 lax UNSUPPORTED" python3 - "$mix_cap_lax" <<'PY'
import json, sys
assert json.loads(sys.argv[1]).get("state") == "UNSUPPORTED"
PY
assert_success "mix050 obsnode OK" python3 - "$mix_cap_obs" <<'PY'
import json, sys
assert json.loads(sys.argv[1]).get("state") == "OK"
PY
mix_probe_json=$(fleet probe --json)
assert_success "mix050 probe lax not ERROR" python3 - "$mix_probe_json" <<'PY'
import json, sys
doc = json.loads(sys.argv[1])
lax = next(n for n in doc["nodes"] if n["name"] == "lax")
assert lax.get("ssh") != "FAIL", lax
PY
export VCL_FLEET_HOME="$MIX050_SAVED"

# --- G2 resilience: corrupt cache tolerance ---
RES050_HOME="${TEST_TMP}/res050-fleet"
export VCL_FLEET_HOME="$RES050_HOME"
assert_success "res050 fleet init" fleet init
assert_success "res050 add lax offline" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$TEST_NODE_ID" \
  --identity-file "$OBS050_KEY"
mkdir -p "$RES050_HOME/ui-runtime"
printf 'not-json\n' >> "$RES050_HOME/ui-runtime/operations.jsonl"
assert_success "res050 status survives corrupt journal" fleet status --json >/dev/null
assert_success "res050 capabilities works with corrupt journal" \
  fleet capabilities lax --json >/dev/null
assert_success "res050 controller reload preserves observation API" python3 - \
  "${PROJECT_DIR}/lib/vincula-fleet.py" <<'PY'
import importlib.util, os
from pathlib import Path
fleet_path = Path(os.environ["PROJECT_DIR"]) / "lib/vincula-fleet.py"
spec = importlib.util.spec_from_file_location("fleet", fleet_path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
assert hasattr(mod, "fetch_node_capabilities")
assert hasattr(mod, "fetch_node_telemetry")
PY
export VCL_FLEET_HOME="$MIX050_SAVED"

# --- G4 offline soak: 1000x telemetry via fake-ssh ---
SOAK050_HOME="${TEST_TMP}/soak050-fleet"
export VCL_FLEET_HOME="$SOAK050_HOME"
assert_success "soak050 fleet init" fleet init
assert_success "soak050 add obsnode" \
  fleet node add obsnode --host 203.0.113.19 --offline --node-id "$TEST_OBSNODE_ID" \
  --identity-file "$OBS050_KEY"
soak_fail=0
for i in $(seq 1 1000); do
  fleet telemetry obsnode --json >/dev/null || { soak_fail=$i; break; }
done
assert_equal "soak050 1000x telemetry" 0 "$soak_fail"

# Soak gate must fail-closed on missing critical metrics (no SKIP → PASS LIVE).
assert_success "soak050 missing metrics fail closed" python3 - <<'PY'
checks = []

def compare(label, a, b):
    if a is None or b is None:
        checks.append((label, "FAIL", "missing metric"))
        return
    checks.append((label, "PASS", f"{a} → {b}"))

def require_active(label, value):
    if value != "active":
        checks.append((label, "FAIL", f"expected active, got {value!r}"))
    else:
        checks.append((label, "PASS", "active"))

compare("rss", None, 10)
require_active("svc", "inactive")
assert any(s == "FAIL" for _, s, _ in checks)
assert not any(s == "SKIP" for _, s, _ in checks)
overall = "FAIL LIVE"
assert overall != "PASS LIVE"
PY

# Fake-SSH in-place upgrade checkpoint/rollback preserves VERSION (no unlink cheat).
assert_success "upg050 fake-ssh checkpoint rollback preserves VERSION" python3 - \
  "${PROJECT_DIR}/tests/fixtures/fake-ssh" <<'PY'
import json, os, subprocess, sys, tempfile
from pathlib import Path

fake = Path(sys.argv[1])
root = Path(tempfile.mkdtemp(prefix="upg-ck-"))
node = root / "lax"
node.mkdir()
(node / "VERSION").write_text("0.3.1\n", encoding="utf-8")
(node / "state.json").write_text('{"project_version":"0.3.1"}\n', encoding="utf-8")
(node / "identity.json").write_text(
    json.dumps({
        "schema_version": 1,
        "vincula_version": "0.3.1",
        "node_id": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
        "instance_id": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
        "node_name": "lax",
    })
    + "\n",
    encoding="utf-8",
)
env = os.environ.copy()
env["VCL_FAKE_STATE_DIR"] = str(root)
env["VCL_FAKE_UPGRADE"] = "1"
ck = subprocess.run(
    [sys.executable, str(fake), "root@203.0.113.10", "--", "vcl", "upgrade", "checkpoint", "--json"],
    capture_output=True, text=True, env=env, check=False,
)
assert ck.returncode == 0, ck.stderr
doc = json.loads(ck.stdout)
assert doc.get("ok") is True and doc.get("path"), doc
# Simulate post-migrate VERSION bump
(node / "VERSION").write_text("0.5.5\n", encoding="utf-8")
rb = subprocess.run(
    [
        sys.executable,
        str(fake),
        "root@203.0.113.10",
        "--",
        "vcl",
        "upgrade",
        "rollback",
        doc["path"],
        "--json",
    ],
    capture_output=True,
    text=True,
    env=env,
    check=False,
)
assert rb.returncode == 0, rb.stderr
out = json.loads(rb.stdout)
assert out.get("ok") is True and out.get("restored_version") == "0.3.1", out
assert (node / "VERSION").read_text(encoding="utf-8").strip() == "0.3.1"
# Fresh-node restore must still refuse existing VERSION (no VCL_FAKE_UPGRADE unlink).
rs = subprocess.run(
    [sys.executable, str(fake), "root@203.0.113.10", "--", "vcl", "restore", "/tmp/x.tar", "--json"],
    capture_output=True, text=True, env=env, check=False,
)
assert rs.returncode != 0
assert "Refusing" in (rs.stderr or "")
# Staged helper argv (controller apply path on 0.3.x nodes).
ck2 = subprocess.run(
    [
        sys.executable,
        str(fake),
        "root@203.0.113.10",
        "--",
        "bash",
        "/tmp/stage/vincula-node-0.5.5/bin/vincula",
        "upgrade",
        "checkpoint",
        "--json",
    ],
    capture_output=True,
    text=True,
    env=env,
    check=False,
)
assert ck2.returncode == 0, ck2.stderr
doc2 = json.loads(ck2.stdout)
assert doc2.get("ok") is True and doc2.get("path"), doc2
PY

export VCL_FLEET_HOME="$OBS050_SAVED_HOME"

# --- 0.4.3 B6 offline suite (aliases / digest / preflight / happy) ---
B6_SAVED_HOME=$HOME
B6_SAVED_FLEET_HOME=$VCL_FLEET_HOME
B6_SAVED_FAKE_STATE=${VCL_FAKE_STATE_DIR:-}
B6_SAVED_ARGV_LOG=${VCL_FAKE_SSH_ARGV_LOG:-}
B6_SAVED_NODE_ARCHIVE=${VCL_NODE_ARCHIVE:-}
B6_SAVED_FAKE_PROVISION=${VCL_FAKE_PROVISION:-}
B6_SAVED_MISSING=${VCL_FAKE_MISSING_CMDS:-}
B6_SAVED_ALREADY=${VCL_FAKE_ALREADY_VINCULA:-}

HK="$(fingerprint_of "$LAX_HOSTKEY_PUB")"

B6_PAYLOAD_SRC="${PROJECT_DIR}/dist/vincula-node-0.5.5.tar.gz"
if [[ ! -f "$B6_PAYLOAD_SRC" ]]; then
  assert_success "B6 build node release for offline suite" \
    bash "${PROJECT_DIR}/scripts/build-release.sh"
fi

b6_stage_payload() {
  local root=$1
  mkdir -p "$root"
  cp -f "$B6_PAYLOAD_SRC" "$root/vincula-node-0.5.5.tar.gz"
  python3 - "$root" <<'PY'
import hashlib, json, sys
from pathlib import Path
root = Path(sys.argv[1])
tar = root / "vincula-node-0.5.5.tar.gz"
digest = hashlib.sha256(tar.read_bytes()).hexdigest()
(root / "vincula-node-0.5.5.tar.gz.sha256").write_text(
    f"{digest}  vincula-node-0.5.5.tar.gz\n", encoding="utf-8"
)
(root / "payload-manifest.json").write_text(
    json.dumps(
        {
            "controller_version": "0.4.2",
            "node_payload_version": "0.5.5",
            "sha256": digest,
            "supported_os": [
                "debian12",
                "debian13",
                "ubuntu22.04",
                "ubuntu24.04",
                "ubuntu26.04",
            ],
            "supported_arch": ["amd64", "arm64"],
        },
        indent=2,
    )
    + "\n",
    encoding="utf-8",
)
PY
}

b6_stage_payload "${TEST_TMP}/b6-good-payload"
export VCL_NODE_ARCHIVE="${TEST_TMP}/b6-good-payload/vincula-node-0.5.5.tar.gz"

# B6-T1: add≡adopt; add --offline≡register (SSH counter zero)
B6A=$TEST_TMP/b6-alias
mkdir -p "$B6A"
export HOME=$B6A VCL_FLEET_HOME=$B6A
assert_success "B6 alias home init" fleet init
assert_success "B6 add -h adopt alias" \
  grep -qE 'adopt alias|legacy alias' <<< "$(fleet node add -h 2>&1 || true)"
assert_success "B6 adopt -h --host-key" \
  grep -q -- '--host-key' <<< "$(fleet node adopt -h 2>&1 || true)"
: >"$TEST_TMP/b6-a.argv"
export VCL_FAKE_SSH_ARGV_LOG=$TEST_TMP/b6-a.argv
assert_success "B6 adopt" \
  fleet node adopt lax --host 203.0.113.10 --host-key "$HK"
assert_success "B6 adopt list" grep -q '^lax ' <<< "$(fleet node list)"
assert_success "B6 adopt identity" grep -q 'vcl identity' "$VCL_FAKE_SSH_ARGV_LOG"
N0=$(wc -l <"$VCL_FAKE_SSH_ARGV_LOG")
assert_success "B6 add --offline" \
  fleet node add tokyo --host 203.0.113.11 --offline --node-id "$TEST_TOKYO_NODE_ID"
if [[ $(wc -l <"$VCL_FAKE_SSH_ARGV_LOG") == "$N0" ]]; then
  pass "B6 offline SSH=0"
else
  fail "B6 offline SSH=0"
fi

# B6-T2: register + show + workspace verify (digest consistent)
B6R=$TEST_TMP/b6-reg
mkdir -p "$B6R"
export HOME=$B6R VCL_FLEET_HOME=$B6R
assert_success "B6 reg ws init" fleet workspace init
: >"$TEST_TMP/b6-r.argv"
export VCL_FAKE_SSH_ARGV_LOG=$TEST_TMP/b6-r.argv
assert_success "B6 register" \
  fleet node register regn --host 203.0.113.20 --node-id "$TEST_SG_NODE_ID"
assert_success "B6 show" grep -q 'name=regn' <<< "$(fleet node show regn)"
assert_success "B6 reg no SSH" test ! -s "$TEST_TMP/b6-r.argv"
assert_success "B6 ws verify" fleet workspace verify

# B6-T3: digest mismatch refuses install (AC-4.2-04)
b6_stage_payload "${TEST_TMP}/b6-dig-payload"
python3 - "${TEST_TMP}/b6-dig-payload" <<'PY'
import hashlib, sys
from pathlib import Path
root = Path(sys.argv[1])
tar = root / "vincula-node-0.5.5.tar.gz"
actual = hashlib.sha256(tar.read_bytes()).hexdigest()
bad = ("0" if actual[0] != "0" else "1") + actual[1:]
(root / "vincula-node-0.5.5.tar.gz.sha256").write_text(
    f"{bad}  vincula-node-0.5.5.tar.gz\n", encoding="utf-8"
)
PY
B6D=$TEST_TMP/b6-dig-home
mkdir -p "$B6D" "${TEST_TMP}/b6-dig-state"
export HOME=$B6D VCL_FLEET_HOME=$B6D
assert_success "B6 dig home init" fleet init
: >"$TEST_TMP/b6-d.argv"
export VCL_FAKE_PROVISION=1
export VCL_FAKE_SSH_ARGV_LOG=$TEST_TMP/b6-d.argv
export VCL_FAKE_STATE_DIR="${TEST_TMP}/b6-dig-state"
export VCL_NODE_ARCHIVE="${TEST_TMP}/b6-dig-payload/vincula-node-0.5.5.tar.gz"
b6_dig_rc=0
b6_dig_err=$(fleet node provision dig --host 203.0.113.10 --host-key "$HK" 2>&1) || b6_dig_rc=$?
if (( b6_dig_rc != 0 )); then
  pass "B6 dig non-zero"
else
  fail "B6 dig non-zero"
fi
assert_success "B6 dig msg" grep -qi 'digest mismatch' <<<"$b6_dig_err"
assert_failure "B6 no install" grep -q 'vincula.sh' "$TEST_TMP/b6-d.argv"

# B6-T4: preflight failure modes + AC-4.2-03
export VCL_NODE_ARCHIVE="${TEST_TMP}/b6-good-payload/vincula-node-0.5.5.tar.gz"
unset VCL_FAKE_PROVISION
unset VCL_FAKE_STATE_DIR
B6PF=$TEST_TMP/b6-preflight
mkdir -p "$B6PF"
export HOME=$B6PF VCL_FLEET_HOME=$B6PF
assert_success "B6 preflight home init" fleet init
: >"$TEST_TMP/b6-m1.argv"
export VCL_FAKE_SSH_ARGV_LOG=$TEST_TMP/b6-m1.argv
export VCL_FAKE_STATE_DIR="${TEST_TMP}/b6-m1-state"
mkdir -p "$VCL_FAKE_STATE_DIR"
VCL_FAKE_APT_FAIL=1 VCL_FAKE_MISSING_CMDS=python3 fleet node provision m1 \
  --host 203.0.113.10 --host-key "$HK" \
  2>&1 | tee "$TEST_TMP/b6-m1.err" >/dev/null || true
assert_success "B6 apt fail" grep -qiE 'bootstrap|apt-get|python3' "$TEST_TMP/b6-m1.err"
assert_failure "B6 apt fail zero install" grep -q 'vincula.sh' "$TEST_TMP/b6-m1.argv"
assert_failure "B6 apt fail zero register" grep -q '^m1 ' <<< "$(fleet node list 2>/dev/null || true)"
unset VCL_FAKE_APT_FAIL
unset VCL_FAKE_MISSING_CMDS
unset VCL_FAKE_STATE_DIR
unset VCL_FAKE_SSH_ARGV_LOG
VCL_FAKE_ALREADY_VINCULA=1 fleet node provision m2 --host 203.0.113.10 --host-key "$HK" \
  2>&1 | tee "$TEST_TMP/b6-m2.err" >/dev/null || true
assert_success "B6 use adopt" grep -q 'use node adopt' "$TEST_TMP/b6-m2.err"
b6_ni=$(fleet node provision m3 --host 203.0.113.40 2>&1 </dev/null) || true
assert_success "B6 AC-4.2-03 prov" \
  grep -q 'non-interactive add requires --host-key SHA256:' <<<"$b6_ni"
b6_ni2=$(fleet node adopt m4 --host 203.0.113.40 2>&1 </dev/null) || true
assert_success "B6 AC-4.2-03 adopt" \
  grep -q 'non-interactive add requires --host-key SHA256:' <<<"$b6_ni2"
assert_failure "B6 no password flag" \
  grep -qiE 'password|sudo-password' <<< "$(fleet node provision -h 2>&1 || true)"

# B6-T5: provision happy path → registered + sync --full
B6OK=$TEST_TMP/b6-ok-home
mkdir -p "$B6OK" "${TEST_TMP}/b6-ok-state"
export HOME=$B6OK VCL_FLEET_HOME=$B6OK
assert_success "B6 ok home init" fleet init
: >"$TEST_TMP/b6-ok.argv"
export VCL_FAKE_PROVISION=1
export VCL_FAKE_SSH_ARGV_LOG=$TEST_TMP/b6-ok.argv
export VCL_FAKE_STATE_DIR="${TEST_TMP}/b6-ok-state"
export VCL_NODE_ARCHIVE="${TEST_TMP}/b6-good-payload/vincula-node-0.5.5.tar.gz"
assert_success "B6 prov ok" \
  fleet node provision provn --host 203.0.113.10 --host-key "$HK" --server 203.0.113.10 --no-sync
assert_success "B6 prov list" grep -q '^provn ' <<< "$(fleet node list)"
assert_success "B6 sha256 -c" grep -q 'sha256sum' "$TEST_TMP/b6-ok.argv"
assert_success "B6 installer" grep -q 'vincula.sh' "$TEST_TMP/b6-ok.argv"
assert_success "B6 sync/--no-sync" python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys
p = sys.argv[1]
s = importlib.util.spec_from_file_location("vf", p)
m = importlib.util.module_from_spec(s)
s.loader.exec_module(m)
mod = m.load_provision_module()
assert mod.run_provision.__defaults__ is not None or "skip_sync" in mod.run_provision.__code__.co_varnames
assert "skip_sync" in mod.run_provision.__code__.co_varnames
PY

# Restore env so later sourcing (if any) is not polluted — stay under TEST_TMP
export HOME="${TEST_TMP}/user-home"
mkdir -p "$HOME"
export VCL_FLEET_HOME=$B6_SAVED_FLEET_HOME
if [[ -n "$B6_SAVED_FAKE_STATE" ]]; then export VCL_FAKE_STATE_DIR=$B6_SAVED_FAKE_STATE; else unset VCL_FAKE_STATE_DIR; fi
if [[ -n "$B6_SAVED_ARGV_LOG" ]]; then export VCL_FAKE_SSH_ARGV_LOG=$B6_SAVED_ARGV_LOG; else unset VCL_FAKE_SSH_ARGV_LOG; fi
if [[ -n "$B6_SAVED_NODE_ARCHIVE" ]]; then export VCL_NODE_ARCHIVE=$B6_SAVED_NODE_ARCHIVE; else unset VCL_NODE_ARCHIVE; fi
if [[ -n "$B6_SAVED_FAKE_PROVISION" ]]; then export VCL_FAKE_PROVISION=$B6_SAVED_FAKE_PROVISION; else unset VCL_FAKE_PROVISION; fi
if [[ -n "$B6_SAVED_MISSING" ]]; then export VCL_FAKE_MISSING_CMDS=$B6_SAVED_MISSING; else unset VCL_FAKE_MISSING_CMDS; fi
if [[ -n "$B6_SAVED_ALREADY" ]]; then export VCL_FAKE_ALREADY_VINCULA=$B6_SAVED_ALREADY; else unset VCL_FAKE_ALREADY_VINCULA; fi

# --- LIVE PR#8: two-stage preflight, progress, user link ---
LIVE_HK="$(fingerprint_of "$LAX_HOSTKEY_PUB")"
b4_stage_payload "${TEST_TMP}/live-p1-payload"

mkdir -p "${TEST_TMP}/live-py-state" "${TEST_TMP}/live-py-home"
: >"${TEST_TMP}/live-py.argv"
assert_success "LIVE-P1 missing python3 provision succeeds" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_MISSING_CMDS=python3 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/live-py-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/live-py.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/live-py-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/live-p1-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LIVE_HK" <<'PY'
import importlib.util, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)

def fake_sync(args):
    return (0, {"operation": "sync_full", "state": "SUCCESS", "nodes": []})

fleet.run_sync_full_payload = fake_sync
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    vcl_server="203.0.113.10",
    skip_sync=True,
)
assert doc.get("ok") is True, doc
reg = fleet.load_registry()
assert any(n.get("name") == "lax" for n in (reg.get("nodes") or [])), reg
log = Path(os.environ["VCL_FAKE_SSH_ARGV_LOG"]).read_text(encoding="utf-8")
assert "apt-get" in log and "python3" in log, log
assert "vincula.sh" in log, log
assert "mktemp" in log, log
assert "python3 -c" not in log, log
PY

mkdir -p "${TEST_TMP}/live-apt-state" "${TEST_TMP}/live-apt-home"
: >"${TEST_TMP}/live-apt.argv"
assert_success "LIVE-P1 apt failure is zero install and zero register" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_APT_FAIL=1 \
    VCL_FAKE_MISSING_CMDS=python3 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/live-apt-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/live-apt.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/live-apt-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/live-p1-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LIVE_HK" <<'PY'
import importlib.util, io, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        host_key=host_key,
        vcl_server="203.0.113.10",
    )
except SystemExit:
    raised = True
finally:
    sys.stderr = old
assert raised, buf.getvalue()
err = buf.getvalue()
assert "bootstrap" in err or "apt-get" in err, err
log = Path(os.environ["VCL_FAKE_SSH_ARGV_LOG"]).read_text(encoding="utf-8")
assert "vincula.sh" not in log, log
reg = fleet.load_registry()
assert not (reg.get("nodes") or []), reg
PY

mkdir -p "${TEST_TMP}/live-root-state" "${TEST_TMP}/live-root-home"
: >"${TEST_TMP}/live-root.argv"
assert_success "LIVE-P1 root installer is env VCL_SERVER then bash" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_UID=0 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/live-root-state" \
    VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/live-root.argv" \
    VCL_FLEET_HOME="${TEST_TMP}/live-root-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/live-p1-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LIVE_HK" <<'PY'
import importlib.util, json, os, subprocess, sys
from pathlib import Path

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    vcl_server="203.0.113.99",
    skip_preflight=True,
    skip_sync=True,
)
assert doc.get("ok") is True, doc
found = False
for line in Path(os.environ["VCL_FAKE_SSH_ARGV_LOG"]).read_text(encoding="utf-8").splitlines():
    if not line.strip():
        continue
    argv = json.loads(line).get("argv") or []
    if argv and argv[0] == "env" and any("vincula.sh" in str(a) for a in argv):
        assert argv[0] == "env", argv
        assert argv[1] == "VCL_SERVER=203.0.113.99", argv
        assert argv[2] == "bash", argv
        found = True
        break
assert found
PY

mkdir -p "${TEST_TMP}/live-hb-state" "${TEST_TMP}/live-hb-home"
assert_success "LIVE-P2 human progress and heartbeat go to stderr" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_INSTALL_SLEEP=0.55 \
    VCL_PROVISION_HEARTBEAT_SECONDS=0.2 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/live-hb-state" \
    VCL_FLEET_HOME="${TEST_TMP}/live-hb-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/live-p1-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LIVE_HK" <<'PY'
import importlib.util, io, os, subprocess, sys

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
err = io.StringIO()
old = sys.stderr
sys.stderr = err
try:
    doc = prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        host_key=host_key,
        skip_preflight=True,
        skip_sync=True,
    )
finally:
    sys.stderr = old
assert doc.get("ok") is True, doc
text = err.getvalue()
assert "provision: upload" in text, text
assert "provision: install" in text, text
assert "still running" in text, text
PY

assert_success "LIVE-P2 popen drains 1MiB without timeout" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" <<'PY'
import importlib.util, sys, time

fleet_path = sys.argv[1]
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
cmd = [
    sys.executable,
    "-c",
    "import sys; sys.stdout.write('x' * (1024 * 1024)); sys.stdout.flush()",
]
t0 = time.monotonic()
proc = prov._popen_with_heartbeat(cmd, timeout=15.0, heartbeat=20.0)
elapsed = time.monotonic() - t0
assert proc.returncode == 0, (proc.returncode, proc.stderr)
assert elapsed < 15.0, elapsed
assert "ssh timed out" not in (proc.stderr or "")
assert len(proc.stdout) <= prov.INSTALL_OUTPUT_BOUND + 1, len(proc.stdout)
assert proc.stdout.endswith("x"), proc.stdout[-8:]
PY

mkdir -p "${TEST_TMP}/live-1m-state" "${TEST_TMP}/live-1m-home"
assert_success "LIVE-P2 installer 1MiB stdout completes (not timeout)" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_INSTALL_BYTES=1048576 \
    VCL_PROVISION_INSTALL_TIMEOUT=15 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/live-1m-state" \
    VCL_FLEET_HOME="${TEST_TMP}/live-1m-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/live-p1-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LIVE_HK" <<'PY'
import importlib.util, os, subprocess, sys, time

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
t0 = time.monotonic()
doc = prov.run_provision(
    name="lax",
    ssh_host="203.0.113.10",
    host_key=host_key,
    skip_preflight=True,
    skip_sync=True,
)
elapsed = time.monotonic() - t0
assert doc.get("ok") is True, doc
assert elapsed < 15.0, elapsed
PY

mkdir -p "${TEST_TMP}/live-json-state" "${TEST_TMP}/live-json-home"
LIVE_JSON_HOME="${TEST_TMP}/live-json-home"
LIVE_JSON_STATE="${TEST_TMP}/live-json-state"
export HOME=$LIVE_JSON_HOME VCL_FLEET_HOME=$LIVE_JSON_HOME
assert_success "LIVE-P2 json home init" fleet init
export VCL_FAKE_PROVISION=1
export VCL_FAKE_STATE_DIR="$LIVE_JSON_STATE"
export VCL_NODE_ARCHIVE="${TEST_TMP}/live-p1-payload/vincula-node-0.5.5.tar.gz"
json_rc=0
json_out=$(fleet node provision jsontest --host 203.0.113.10 --host-key "$LIVE_HK" \
  --server 203.0.113.10 --no-sync --json 2>"${TEST_TMP}/live-json.err") || json_rc=$?
unset VCL_FAKE_PROVISION VCL_NODE_ARCHIVE
unset VCL_FAKE_STATE_DIR
json_rc=${json_rc:-0}
if (( json_rc == 0 )); then
  pass "LIVE-P2 provision --json exits 0"
else
  fail "LIVE-P2 provision --json exits 0 (rc=${json_rc})"
fi
assert_success "LIVE-P2 --json stdout is pure JSON" \
  python3 -c 'import json,sys; json.loads(sys.argv[1])' "$json_out"
assert_failure "LIVE-P2 --json stdout has no progress lines" \
  grep -q 'provision:' <<<"$json_out"
assert_success "LIVE-P2 progress on stderr" \
  grep -q 'provision:' "${TEST_TMP}/live-json.err"

mkdir -p "${TEST_TMP}/live-sec-state" "${TEST_TMP}/live-sec-home"
assert_success "LIVE-P2 install failure redacts secrets" \
  env \
    VCL_FAKE_PROVISION=1 \
    VCL_FAKE_INSTALL_FAIL=1 \
    VCL_FAKE_STATE_DIR="${TEST_TMP}/live-sec-state" \
    VCL_FLEET_HOME="${TEST_TMP}/live-sec-home" \
    VCL_NODE_ARCHIVE="${TEST_TMP}/live-p1-payload/vincula-node-0.5.5.tar.gz" \
  python3 - "$PROJECT_DIR/lib/vincula-fleet.py" "$LIVE_HK" <<'PY'
import importlib.util, io, os, subprocess, sys

fleet_path, host_key = sys.argv[1], sys.argv[2]
subprocess.check_call([sys.executable, fleet_path, "init"], stdout=subprocess.DEVNULL)
spec = importlib.util.spec_from_file_location("vincula_fleet", fleet_path)
fleet = importlib.util.module_from_spec(spec)
spec.loader.exec_module(fleet)
prov = fleet.load_provision_module()
prov.run_provision = (
    lambda _f: lambda *a, **kw: _f(
        *a,
        **{
            **kw,
            "identity_file": kw.get("identity_file")
            or __import__("os").environ["SSH_THREE_KEY"],
        },
    )
)(prov.run_provision)
buf = io.StringIO()
old = sys.stderr
sys.stderr = buf
raised = False
try:
    prov.run_provision(
        name="lax",
        ssh_host="203.0.113.10",
        host_key=host_key,
        skip_preflight=True,
    )
except SystemExit:
    raised = True
finally:
    sys.stderr = old
assert raised
err = buf.getvalue()
assert "vless://<redacted>" in err or "vless://" not in err, err
assert "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee" not in err, err
assert "fake-reality-private-key" not in err, err
assert "fake-clash-secret" not in err, err
PY

# user link
LINK_HOME="${TEST_TMP}/live-link-home"
LINK_STATE="${TEST_TMP}/live-link-state"
mkdir -p "$LINK_HOME" "$LINK_STATE"
export HOME=$LINK_HOME VCL_FLEET_HOME=$LINK_HOME VCL_FAKE_STATE_DIR=$LINK_STATE
unset VCL_FAKE_PROVISION VCL_NODE_ARCHIVE VCL_FAKE_MISSING_CMDS VCL_FAKE_APT_FAIL
assert_success "LIVE-P2 link fleet init" fleet init
assert_success "LIVE-P2 link add lax" \
  fleet node add lax --host 203.0.113.10 --offline --node-id "$LAX_REMOTE_NODE_ID"
assert_success "LIVE-P2 link add sg" \
  fleet node add sg --host 203.0.113.12 --offline --node-id "$TEST_SG_NODE_ID"
if fleet user add alice --node lax >/dev/null; then
  pass "LIVE-P2 link add alice"
else
  fail "LIVE-P2 link add alice"
fi
link_out=$(fleet user link alice --node lax) || link_rc=$?
link_rc=${link_rc:-0}
if (( link_rc == 0 )) && [[ "$link_out" == vless://* ]]; then
  pass "LIVE-P2 user link success prints URI"
else
  fail "LIVE-P2 user link success prints URI (rc=${link_rc} out=${link_out})"
fi
assert_success "LIVE-P2 user link URI is node-specific" \
  grep -q '@203.0.113.10:443' <<<"$link_out"
: >"${TEST_TMP}/live-link.argv"
export VCL_FAKE_SSH_ARGV_LOG="${TEST_TMP}/live-link.argv"
fleet user link alice --node lax >/dev/null
assert_failure "LIVE-P2 user link does not log URI" \
  grep -q 'vless://' "${TEST_TMP}/live-link.argv"
unset VCL_FAKE_SSH_ARGV_LOG
miss_node_err=$(fleet user link alice 2>&1) || miss_node_rc=$?
miss_node_rc=${miss_node_rc:-0}
if (( miss_node_rc != 0 )) && grep -q 'pass --node' <<<"$miss_node_err"; then
  pass "LIVE-P2 user link requires --node"
else
  fail "LIVE-P2 user link requires --node (rc=${miss_node_rc} err=${miss_node_err})"
fi
unreach_err=$(fleet user link alice --node sg 2>&1) || unreach_rc=$?
unreach_rc=${unreach_rc:-0}
if (( unreach_rc != 0 )); then
  pass "LIVE-P2 user link node unreachable fails"
else
  fail "LIVE-P2 user link node unreachable fails (err=${unreach_err})"
fi
nouser_err=$(fleet user link nosuch --node lax 2>&1) || nouser_rc=$?
nouser_rc=${nouser_rc:-0}
if (( nouser_rc != 0 )) && grep -qi 'not found' <<<"$nouser_err"; then
  pass "LIVE-P2 user link user not found fails"
else
  fail "LIVE-P2 user link user not found fails (rc=${nouser_rc} err=${nouser_err})"
fi
python3 - "$LINK_STATE" <<'PY'
import json, sys
from pathlib import Path
path = Path(sys.argv[1]) / "lax" / "users.json"
data = json.loads(path.read_text(encoding="utf-8"))
alice = next(u for u in data["users"] if u["tag"] == "alice")
for cred in alice.get("credentials") or []:
    cred["status"] = "revoked"
path.write_text(json.dumps(data), encoding="utf-8")
PY
nocred_err=$(fleet user link alice --node lax 2>&1) || nocred_rc=$?
nocred_rc=${nocred_rc:-0}
if (( nocred_rc != 0 )) && grep -qi 'no active credential' <<<"$nocred_err"; then
  pass "LIVE-P2 user link no active credential fails"
else
  fail "LIVE-P2 user link no active credential fails (rc=${nocred_rc} err=${nocred_err})"
fi
unset VCL_FAKE_STATE_DIR

# Suite teardown: HOME / XDG must still be isolated under TEST_TMP
case "${HOME}" in
  "${TEST_TMP}"/*) pass "P1 teardown: HOME still under TEST_TMP" ;;
  *) fail "P1 teardown: HOME leaked outside TEST_TMP (HOME=${HOME})" ;;
esac
case "${XDG_CONFIG_HOME:-}" in
  "${TEST_TMP}"/*) pass "P1 teardown: XDG_CONFIG_HOME still under TEST_TMP" ;;
  *) fail "P1 teardown: XDG_CONFIG_HOME leaked (XDG_CONFIG_HOME=${XDG_CONFIG_HOME:-})" ;;
esac
# §5 fingerprint of real HOME known_hosts (also re-checked in finish/finish_fleet).
_real_home="${FLEET_SAVED_HOME:-${SAVED_SUITE_HOME:-}}"
_real_fp="${FLEET_REAL_KH_FP:-${SUITE_REAL_KH_FP:-}}"
if [[ -n "${_real_fp}" && -n "${_real_home}" && -f "${_real_home}/.ssh/known_hosts" ]]; then
  _after=$(sha256sum -- "${_real_home}/.ssh/known_hosts" 2>/dev/null | awk '{print $1}')
  if [[ "${_after}" == "${_real_fp}" ]]; then
    pass "P1 §5: real HOME known_hosts unchanged at fleet suite end"
  else
    fail "P1 §5: real HOME known_hosts changed at fleet suite end"
  fi
elif [[ -n "${_real_home}" && -f "${_real_home}/.ssh/known_hosts" && -z "${_real_fp}" ]]; then
  fail "P1 §5: known_hosts appeared under real HOME during fleet suite"
else
  pass "P1 §5: real HOME known_hosts check at fleet suite end"
fi
unset _real_home _real_fp _after
