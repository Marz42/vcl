# F06-01 可行性与实施验证报告 — 0.6.0 M0 SSH & Observer 三层闭环重构

> **状态：** `PASS OFFLINE`（Windows Controller 离线单测与 Schema 全量通过；Linux bash 全量/Live 待在 Linux 环境执行）
>
> **开发分支与基线：** `codex/0.6.0`（基于 `codex/docs-0.5.5-roadmap` `e055635d528999b4c79cf925544c99c1c322feb0`，`main` `9cab4ac2517e7283a0eae36f7cf3eb078d4af64a`）
>
> **对应规格：** [`docs/specs/V0.6.0_Spec.md`](../../specs/V0.6.0_Spec.md) §3（F06-01 / AC-6.0-00）

---

## 一、交付摘要与 4 条闭环接线落地

| 接线 | 目标与问题 | 实际落点与关键符号 | 状态 |
| --- | --- | --- | --- |
| **Wiring 1：生命周期 Ref/Agent 绑定、`ssh-ed25519` 提取校验与自动同步** | 消除凭据绑定、公钥校验与远端受管 observer 部署之间的断线 | `lib/access.py`（`validate_ed25519_public_key`、`extract_identity_public_key`、`public_key_for_binding`、`validate_observe_ref`、`plan_node_agent_credential_binding`）；`lib/vincula-fleet.py`（`has_bound_observe_credential`、`sync_node_observer`、`cmd_access_sync_observer`、`add_node`、`cmd_node_{add,register,adopt,provision,set,replace}`）；`lib/provision.py`（`run_provision`）；`lib/node_upgrade.py`（`run_upgrade_apply`） | 已实现并离线验证 |
| **Wiring 2：`observer-batch/v1` 单连接合并采样与向后兼容** | 消除单轮监控采样多次 SSH 建连开销 | `lib/observer.py`（`BATCH_ARGS`、`BATCH_INSPECT_ARGS`、`MAX_BATCH_RESPONSE = 196608`、`BATCH_SPECS`、`run_batch`）；`bin/vincula`（`cmd_capabilities` 宣告 `"observer-batch/v1"`、`cmd_telemetry batch`）；`lib/vincula-fleet.py`（`MAX_OBSERVER_BATCH_STDOUT_BYTES`、`observation_ssh_json`、`_fetch_node_telemetry_batch`、`fetch_node_telemetry`） | 已实现并离线验证 |
| **Wiring 3：POSIX `ControlMaster`/`ControlPersist` 与禁用 `root` 隐式回退** | 隔离多身份复用连接，强制 `observe` 使用非 root 账号 | `lib/access.py`（`ssh_mux_enabled`、`ssh_control_dir`、`ssh_control_socket_path`、`ssh_mux_options`、`invalidate_control_sockets`、`save_bindings()` 失效清理、`ssh_run` Mux 错误单次直连重试）；`lib/ssh_transport.py` 与 `lib/vincula-fleet.py`（`observe_ssh_user` 缺失或为 `"root"` 直接返回 `CREDENTIAL_UNBOUND` / `OBSERVE_USER_UNCONFIGURED`，零 `root` 回退；`sync_full_one_node` 只读 `identity`/`status` 路由至 `observe`） | 已实现并离线验证 |
| **Wiring 4：`TIMEOUT` 保真、结构化失败持久化与健康检查超时** | 避免超时折叠丢失、`observation.db` 留存可审计失败原因而不污染公开视图、透传升级健康检查超时 | `lib/ssh_transport.py`（`phase="batch"`、`returncode == 255` 时保留 `"TIMEOUT"`）；`lib/observation/{capabilities,telemetry}.py`（透传 `"TIMEOUT"` 与 `phase`/`reason`/`hint`/`credential_state`）；`lib/observation/store.py`（`clean_failure`、`Store.record` 持久化 `observation_failure`、`Store.read(include_audit=False)` 弹出以维持 `monitor/v1`/`monitor/v3` `additionalProperties: false`）；`lib/provision.py`（`accountd_health_timeout_env()`、`installer_remote_argv` 透传 `VCL_ACCOUNTD_HEALTH_TIMEOUT` 1..3600） | 已实现并离线验证 |

---

## 二、测试资产与离线验证记录

### 2.1 新增与更新的测试资产

- [`tests/test_m0_ssh_observer.py`](../../../tests/test_m0_ssh_observer.py)：覆盖 Wiring 1～4 的 10 个单元与闭环测试：
  1. `test_validate_ed25519_and_extract_sidecar_and_ssh_keygen`（公钥提取、`.pub` sidecar、`ssh-keygen -y`、`OBSERVE_KEY_TYPE_UNSUPPORTED` / `INVALID_PUBLIC_KEY`）
  2. `test_observe_binding_rejects_non_ed25519_and_agent_planning`（`observe` 拒绝 RSA、`admin` 允许、`agent` observe binding planning）
  3. `test_sync_observer_and_upgrade_auto_sync`（`sync_node_observer` 经 `fake-ssh`/`fake-scp` 安装 key 与 `vcl-fleet access sync-observer lax --json`）
  4. `test_upgrade_apply_syncs_observer_key_when_bound`（`run_upgrade_apply` 后置校验成功后自动同步 observer 公钥）
  5. `test_observer_allowed_and_run_batch_envelope`（`observer.ALLOWED` 白名单、`run_batch` 含/不含 `--with-inspect`、`observer-batch/v1` 包络）
  6. `test_fetch_node_telemetry_uses_single_batch_ssh_call_and_fallback`（单次 SSH 批采样、`AUTH_FAILED` fail-closed 不重试、`UNSUPPORTED` 回退逐项采样）
  7. `test_posix_mux_options_isolation_length_invalidation_and_retry`（`ControlMaster=auto`/`ControlPersist=60`、身份隔离哈希、104B 路径限制、socket 失效清理、mux 失败退回 `use_mux=False` 重试）
  8. `test_observe_ssh_user_zero_root_fallback_and_sync_probe_routing`（`observe_ssh_user` 缺失/`root` 直接拒绝、`sync_full_one_node` 3 次只读探针全走 `observe`）
  9. `test_timeout_state_failure_persistence_and_accountd_timeout`（`TIMEOUT` 保真、`observation_failure` 持久化、`monitor/v1` strict schema 校验通过、`VCL_ACCOUNTD_HEALTH_TIMEOUT` 校验与透传）
  10. `test_lifecycle_cli_observe_flags_and_clear`（`node add --observe-identity-file --observe-user` 与 `node set --clear-observe-credential-ref`）
- [`tests/fixtures/fake-ssh`](../../../tests/fixtures/fake-ssh)：新增 `vcl observer install-key --file` 与 `vcl telemetry batch [--with-inspect] --json` 模拟支持（含 oversize / padded-oversize / `VCL_FAKE_DISABLE_BATCH=1`）。
- [`tests/test-fleet.sh`](../../../tests/test-fleet.sh)：补充 `F7-1 T2` 迁移后显式绑定 `observe_credential_ref`，以及 4 处内联构造的受管节点测试 dict 补齐 `"observe_ssh_user": "vincula-observer"`。

### 2.2 本轮实测命令与结果

1. **M0 专项单元/集成套件：**
   - 命令：`python -m unittest tests/test_m0_ssh_observer.py -v`
   - 结果：**`Ran 10 tests in 1.108s — OK`**（全部 10 项通过）
2. **全仓 Python 单元测试发现（标准沙箱）：**
   - 命令：`python -m unittest discover -s tests -p "test_*.py"`
   - 结果：共发现 `250` 项；其中 `219` 项直接通过、`30` 项因 Windows 缺失 Unix Socket / `SO_PEERCRED` / POSIX 权限语义跳过、仅 `test_inspection_cache.py` 中 1 项本地 loopback HTTP 测试因 Windows 沙箱网络策略报错（`WinError 10013`）。
3. **Loopback HTTP 专项验证（沙箱外执行）：**
   - 命令：`python -m unittest discover -s tests -p test_inspection_cache.py`（`BypassSandbox: true`）
   - 结果：**`Ran 17 tests in 1.531s — OK`**（全部 17 项通过）
4. **格式检查：**
   - 命令：`git diff --check`
   - 结果：**退出码 0（无空白符或冲突标记错误）**

---

## 三、待后续 Linux CI / Live 补验项

1. 在 Linux/WSL 环境运行完整 shell 集成套件与打包脚本：
   - `bash tests/test.sh`
   - `bash scripts/build-release.sh`
   - `bash scripts/build-controller.sh`
2. 真实 Linux OpenSSH 目标上的 POSIX `ControlMaster`/`ControlPersist` 跨进程并发复用与 `vincula-observer.socket` 端到端压测（随 0.6.0 全版 LIVE 验证统一记录）。
