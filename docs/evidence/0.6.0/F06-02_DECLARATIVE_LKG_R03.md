# F06-02 验证报告 — 0.6.0 声明式架构与配置事务 / LKG / R-03

> **状态：** `PASS OFFLINE`（Windows Controller 离线单测与集成验证全部通过；Linux/WSL 全量 shell 测试与构建脚本按计划于 0.6.0 收尾阶段集中补跑）
>
> **开发分支与基线：** `codex/0.6.0`（基于 `codex/docs-0.5.5-roadmap` `e055635d528999b4c79cf925544c99c1c322feb0`，`main` `9cab4ac2517e7283a0eae36f7cf3eb078d4af64a`）
>
> **对应规格：** [`docs/specs/V0.6.0_Spec.md`](../../specs/V0.6.0_Spec.md) §4（F06-02 / AC-6.0-01..06）、[`docs/specs/V0.6.x_SPEC.md`](../../specs/V0.6.x_SPEC.md) §2.2 & §3

---

## 一、架构与实现落点

| 组件 | 核心职责与合同 | 关键实现落点 | 状态 |
| --- | --- | --- | --- |
| **Authoritative Desired State (`desired-state/v1`)** | 建模 Node、User、Deployment、Service(`port`/`reality_server_name`/`server`) 及 0.7 `Policy`/`Egress` 扩展槽；严格拒绝 `uuid`/`private_key`/`vless://` 等密钥进入状态；支持 Workspace 显式迁移、导出校验及本地备份回滚 | [`lib/declarative.py`](../../../lib/declarative.py)（`validate_desired_state`, `migrate_workspace_to_desired`, `rollback_desired_migration`, `set_desired_user`, `remove_desired_user`, `set_desired_node_service`）；[`lib/workspace.py`](../../../lib/workspace.py)（`validate_registry` 校验并保留可选 `desired` 字段） | 已实现并离线验证 |
| **6-State Diff & Deterministic Plan** | 覆盖 `MATCH`/`DRIFT`/`MISSING`/`EXTRA`/`DEGRADED`/`UNKNOWN` 六态；`UNKNOWN`（缺失或陈旧观测）永不推断删除或修改；未纳管 `EXTRA` 永不静默删除；`plan`/`reconcile` 默认只计划、字节确定、零密钥；目标一致输出 `NOOP` | [`lib/declarative.py`](../../../lib/declarative.py)（`compute_desired_diff`, `build_reconcile_plan`, `assert_secret_free`） | 已实现并离线验证 |
| **Unified Operation & Precondition (`PLAN_STALE`)** | 统一 `operation/v1` 模型；显式 `approve` 与 `--yes` 确认；Apply 前双重校验 Workspace revision/digest、Node identity/`instance_id`/capabilities/`config_nonsecret_sha256`（漂移返回 `PLAN_STALE`，能力缺失返回 `UNSUPPORTED`，零远端写入）；Per-Node 互斥锁防并发重入；接入 `append_operation_journal` | [`lib/declarative.py`](../../../lib/declarative.py)（`approve_plan`, `apply_plan`, `_per_node_lock`, `_remote_preflight`） | 已实现并离线验证 |
| **Node Config Transaction & LKG** | 同步维护 `config.toml`、`state.json`、`users.json`、`config.json`、`owner.uri`；`staged`/`current`/`previous (LKG)` 三代管理；`generate -> validate -> sing-box check -> stage -> atomic activate -> health gate -> commit`；`NOOP` 保真零写零重启；异常中断 `active_txn.json` 自动恢复；Health Gate 失败自动回滚 LKG（`ROLLED_BACK`）或报告 `PARTIAL` + 恢复指引 | [`lib/config_transaction.py`](../../../lib/config_transaction.py)（`apply_transaction`, `recover_if_needed`, `transaction_status`）；[`bin/vincula`](../../../bin/vincula)（`vcl config transaction`, `vcl reconfigure`, 宣告 `"declarative-apply/v1"` & `"reconfigure/v1"`） | 已实现并离线验证 |
| **R-03 Typed Reconfiguration** | 在不重建节点、`node_id`/`instance_id`/用户身份/历史 `accounting.db` 连续的前提下变更 VLESS `port`、REALITY `reality_server_name`（SNI）与 `server`，输出脱敏 `client_refresh_required`/`client_refresh_hint` 并通过 Read-only `verify/v2` | [`lib/config_transaction.py`](../../../lib/config_transaction.py)、[`lib/declarative.py`](../../../lib/declarative.py)、[`lib/vincula-fleet.py`](../../../lib/vincula-fleet.py)（`node reconfigure`） | 已实现并离线验证 |
| **Controller CLI / Read-Only UI 与构建接入** | 在 `vincula-fleet.py` 暴露薄 CLI 入口，在 `vincula-ui/server.py` 暴露只读缓存 `GET /api/declarative`；更新安装与构建脚本清单 | [`lib/vincula-fleet.py`](../../../lib/vincula-fleet.py)（`desired`, `diff`, `plan`, `approve`, `apply`, `reconcile`, `node reconfigure`）；[`lib/vincula-ui/server.py`](../../../lib/vincula-ui/server.py)（`GET /api/declarative`）；[`tests/fixtures/fake-ssh`](../../../tests/fixtures/fake-ssh)；[`vincula.sh`](../../../vincula.sh)；[`scripts/build-release.sh`](../../../scripts/build-release.sh)；[`scripts/gen-release-lock.sh`](../../../scripts/gen-release-lock.sh)；[`scripts/build-controller.sh`](../../../scripts/build-controller.sh)；[`scripts/check-controller-artifact.py`](../../../scripts/check-controller-artifact.py) | 已实现并离线验证 |

---

## 二、验收标准（AC-6.0-01 ～ AC-6.0-06）与失败注入验证覆盖

新增专项测试套件 [`tests/test_declarative_lkg.py`](../../../tests/test_declarative_lkg.py)（共 7 项集成与失败注入用例）实测覆盖：

1. `test_ac60_01_06_workspace_migration_export_and_rollback`（`AC-6.0-01`, `AC-6.0-06`）：
   - `VCL_DESIRED_MIGRATE_FAIL_AFTER=verify` 失败注入触发自动回滚，`fleet.json` 字节、`workspace.json` `state_digest` 恢复原值，`desired` 未残留，且可携带根目录保持纯净；
   - 正常迁移后保留 `node_id`、`instance_id`、`daily_usage` 计量历史，支持 `workspace export` 与 `workspace verify`，并验证 secret 字段被 `validate_desired_state` 拒绝。
2. `test_ac60_01_diff_six_states_and_safety`（`AC-6.0-01`）：
   - 验证全部六态：`MATCH`、`DRIFT`、`MISSING`、`EXTRA`（默认仅告警不删除，显式 `--allow-remove-extra` 时生成 `explicit_deletion: True`）、`DEGRADED`（monitor `sing_box.active=False`）、`UNKNOWN`（陈旧或缺失观测禁止推断任何删除/修改）。
3. `test_ac60_02_deterministic_plan_and_noop_idempotent`（`AC-6.0-02`）：
   - 相同输入两次生成 Plan 完全一致、零 SSH 且通过 `assert_secret_free`；
   - `MATCH` 时 Plan 与 Apply 均为 `NOOP`（0 次 SSH，0 次重启，Node `config.json` `st_mtime_ns` 与 SHA-256 严格不变）。
4. `test_ac60_03_approval_plan_stale_capability_and_lock`（`AC-6.0-03`）：
   - 拒绝未审批 / 未确认 Apply（零 SSH）；
   - 缺失 `"declarative-apply/v1"` 能力返回 `UNSUPPORTED`（退出码 `2`，零变更）；
   - Plan 后 Node `config_nonsecret_sha256` 漂移或 Workspace/Desired 变更均返回 `PLAN_STALE`（退出码 `20`，零变更）；
   - Per-Node 并发锁占用返回 `NODE_LOCK_BUSY`（退出码 `4`）。
5. `test_ac60_04_node_tx_check_crash_lkg_and_partial`（`AC-6.0-04`）：
   - Schema 非法与 `sing-box check` 失败在激活前阻断（0 次重启，原配置零修改）；
   - `VCL_TX_FAIL_STAGE=mid_activate` 模拟激活中途崩溃后，`recover_if_needed()` 确定性恢复至完整可用配置并通过 `verify_snapshot.build_snapshot()`；
   - Health Gate 失败自动回滚到 LKG（`ROLLED_BACK`，退出码 `21`）并恢复 `verify/v2` `configuration=PASS`；
   - 回滚健康检查也失败时返回 `PARTIAL`（退出码 `22`）并附带明确 `recovery_guidance`。
6. `test_ac60_05_06_r03_reconfigure_end_to_end_and_cli_ui`（`AC-6.0-05`, `AC-6.0-06`）：
   - `port=8443`、`reality_server_name=www.microsoft.com`、`server=edge.example.com` + 用户启用走 `plan -> approve -> apply`，输出脱敏 `client_refresh_required=True` 及 `client_refresh_hint`；
   - `verify_snapshot.build_snapshot()` 验证 `identity=PASS`、`configuration=PASS`；`accounting.db` 流量记录完整保留；再次 `plan` 直接返回 `NOOP`；Operation Journal 与只读 UI 总结均不含秘密。
7. `test_fake_ssh_fixture_and_ui_declarative_surface`：
   - 验证 `tests/fixtures/fake-ssh` 能力宣告与 `VCL_FAKE_DISABLE_DECLARATIVE=1` 降级开关、`node reconfigure --json` CLI 与只读 `readonly_ui_summary` 无副作用行为。

---

## 三、本轮实测命令与结果

1. **0.6.0 声明式 / LKG / R-03 专项套件：**
   - 命令：`python -m unittest discover -s tests -p "test_declarative_lkg.py" -v`
   - 结果：**`Ran 7 tests in 2.998s — OK`**（全部 7 项通过）
2. **全仓 Python 单元测试发现（标准沙箱）：**
   - 命令：`python -m unittest discover -s tests -p "test_*.py"`
   - 结果：共运行 `257` 项；其中 `226` 项在沙箱内直接通过、`30` 项因 Windows 无 Unix Domain Socket / `SO_PEERCRED` / POSIX 权限位跳过、1 项 `test_inspection_cache.py` loopback TCP 测试因 Windows 沙箱网络策略报错（`WinError 10013`）。
3. **Loopback HTTP 专项验证（沙箱外执行）：**
   - 命令：`python -m unittest discover -s tests -p "test_inspection_cache.py" -v`（`BypassSandbox: true`）
   - 结果：**`Ran 17 tests in 1.517s — OK`**（全部 17 项通过）
4. **格式与空白检查：**
   - 命令：`git diff --check`
   - 结果：**退出码 0（无空白符或冲突标记错误）**

---

## 四、待 0.6.0 收尾阶段集中补跑项（Linux / WSL 环境）

依据开发约定，以下 Linux/WSL 验证推后至 0.6.0 收尾阶段统一执行：
- `bash tests/test.sh`（全量 Node + Fleet shell 集成套件）
- `bash scripts/build-release.sh` 与 `bash scripts/build-controller.sh`（打包、SHA-256 锁定及离源码白盒/黑盒产物校验）
- 基于真实 OpenSSH + systemd / `sing-box` 的 Live 节点 LKG 回滚、R-03 重配置与 0.6.0 Human Acceptance 预演。
