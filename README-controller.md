# Vincula controller (`vcl-fleet`)

**0.6.0-dev.1 development build. Live verification is pending.** Use an independent
Workspace with blank test nodes. Retain older installations and backups separately.
The first-generation [H05 runbook](https://github.com/Marz42/vcl/blob/9cab4ac/docs/operations/0.5.5-closeout-runbook.md) covers the previous release.

Workstation Fleet Users & Audit CLI. **No root, no systemd, no `/etc/vincula`.**
This zip is a user-local tool: it has no installer and no node `release.lock`.
Integrity: `controller.lock` (per-member SHA-256) inside the zip, plus an
independent sidecar `vincula-controller-<version>.zip.sha256`. Verify with
`sha256sum -c` on the sidecar, then `sha256sum -c controller.lock` after unzip.

Runtime siblings next to `lib/vincula-fleet.py` include `vincula-audit.py`,
`vincula-backup.py`, `vincula-audit-archive.py`, `workspace.py`, `access.py`,
`trust.py`, `provision.py`, `legacy_seed.py`, and `vincula-ui/` (Local Audit UI).

**Compatibility**. This build pairs Controller 0.6.0 with Node 0.6.0.
New installations use `www.apple.com` for REALITY. Specify `node provision --sni`
or `VCL_REALITY_HOST` to select an alternative. A conflicting or invalid target
stops provisioning. Existing installations retain their configured SNI.
The SSH credential manager supports deterministic Agent-fingerprint and Identity-File modes, machine-local public-key
selectors, `CREDENTIAL_MIGRATION_REQUIRED`, and `access migrate`. Connections use
`-F <null config>`, an explicit `-i`, and `IdentitiesOnly=yes`; OpenSSH no longer
walks default/config identities. `~/.ssh/config` is intentionally ignored for VCL
connections (ProxyJump/ProxyCommand/custom Host aliases do not apply).

Includes read-only Inspect, machine-local inspection cache, explicit SHA-based
baseline acceptance, seven Drift findings and baseline Timeline events.
`inspect [NODE] --json` and `GET /api/inspect` read local caches. The UI displays
observation, baseline and comparison summaries.

`monitor --json` uses `monitor/v3`; `health` and `GET /api/monitor` remain `monitor/v1`.
`findings` and `timeline` use v2; frozen v1 schemas remain packaged.
`verify --extended [--name NODE] --json` uses observe credentials and eight explicit
checks. Data Plane stays UNKNOWN unless `--probe-profiles` explicitly runs a
private dedicated proxy probe and the post-probe identity still matches.
Invalid or contradictory probe results remain UNKNOWN. A failed post-probe
identity check discards the earlier snapshot and reports AUTH_FAILED, TIMEOUT
or ERROR; checks from a replaced instance are not shown as current evidence.
Legacy `verify --json` is unchanged for upgrade/restore consumers.

Controller 0.6.0 refuses upgrade plans from the first generation and reports
`NODE_VERSION_UNSUPPORTED` for other runtimes. Use a fresh schema-2 Workspace.
The declarative controller stores `desired-state/v2`. Keep probe profiles outside
the Workspace. Approved changes require `apply PLAN --yes --probe-profiles FILE`
and a working local sing-box client. The Node awaits external confirmation for
120 seconds starting before activation. Check pending operations with
`vcl config transaction status --json`. Treat a missing acknowledgement as an
unknown result and inspect the Node before retrying. If the marker reads
`RECOVERY_PROBE_REQUIRED`, supply the **restored** profile to
`vcl-fleet verify-recovery NAME --operation-id ID --probe-profiles FILE --yes`.
Refresh observations and generate a new plan after recovery. A successful
recovery check confirms the restored path. The original change may have rolled back.

Accounting and fleet-cache schema 5 use verified staged migrations. Independent
daily history survives raw pruning. `cache status --json` reports the local
8 GiB cap, 80% warning and 512 MiB free-space floor; over-limit imports stop
without deleting history. Node secrets use descriptors/private inputs, and Agent
selector publication isolates refs and failed rebindings.

The first-generation
[H05 record](https://github.com/Marz42/vcl/blob/9cab4ac/docs/evidence/0.5.5/HUMAN_ACCEPTANCE.md) documents the real-node
upgrade checks, continuous run, and support limitations.



Requires **Python 3.10+** and the **system OpenSSH client**. Vincula does not
bundle CPython or `ssh`.

Full operator guide (repo): `docs/user-guide.md`. Architecture and contracts:
`docs/technical-guide.md`. Spec: `docs/specs/V0.5.4_SSH_Credential_Management.md`. Evidence:
`docs/evidence/0.5.4/CREDENTIALS.md`. Findings: `docs/operations/findings-runbook.md`.
Inspect / baseline / Drift / Verify: `docs/operations/inspect-runbook.md`.
Monitoring and dedicated probe setup: `docs/operations/monitoring-runbook.md`.

## Windows 11

1. Install Python 3.10+ (enable “Add python.exe to PATH”).
2. Install **OpenSSH Client** (Settings → Apps → Optional features).
3. Unzip `vincula-controller-<version>.zip`.
4. From the unzipped folder:

```bat
bin\vcl-fleet.cmd version
bin\vcl-fleet.cmd help
bin\vcl-fleet.cmd workspace init
bin\vcl-fleet.cmd access bind admin --identity-file %USERPROFILE%\.ssh\id_ed25519
bin\vcl-fleet.cmd node provision NAME --host HOST --host-key SHA256:… --identity-file "%USERPROFILE%\.ssh\id_ed25519" --server HOST
bin\vcl-fleet.cmd sync --full
bin\vcl-fleet.cmd status
bin\vcl-fleet.cmd probe
bin\vcl-fleet.cmd ui
```

`bin\vcl-fleet.cmd` locates `lib\vincula-fleet.py` beside `bin\` or one level up.

**Paths:** portable workspace = `VCL_FLEET_HOME` / `--workspace` /
`%APPDATA%\vincula\` (`workspace.json`, `fleet.json`, `trust/`, `history/`).
Machine-local bindings under `%APPDATA%\vincula\controllers\<fleet_id>\`.
Cache `fleet.db` (schema 5 after verified migration) and UI runtime under
`%LOCALAPPDATA%\vincula\<fleet_id>\` (override `VCL_FLEET_LOCAL_STATE`).

## Linux / macOS

```bash
python3 bin/vcl-fleet version
python3 bin/vcl-fleet workspace init
python3 bin/vcl-fleet access bind admin --identity-file ~/.ssh/id_ed25519
python3 bin/vcl-fleet sync --full
python3 bin/vcl-fleet status
python3 bin/vcl-fleet probe
python3 bin/vcl-fleet ui
```

Portable root: `${XDG_CONFIG_HOME:-~/.config}/vincula/`. STATE cache:
`${XDG_STATE_HOME:-~/.local/state}/vincula/<fleet_id>/`.

## Notes

- `status` is **cache-only** (no SSH). Live health: `probe`.
- `ui` is **localhost-only** (default `http://127.0.0.1:8765`). Non-loopback
  binds are refused. Mutations stay on the CLI; Command Builder copies only.
- `node set` = endpoint rebind (credentials stay). `node replace` = physical
  replacement onto a **runtime-only** host (`vincula.sh --runtime-only`, then
  remote `vcl restore --reissue-output`). See repo
  `docs/operations/node-replace-runbook.md`.
- There is **no** `--replace-node` flag on node `vcl restore`.
