# Vincula 文档导航

主线 `main` 已合入 **Controller/Node 0.5.5**，见 [PR #15](https://github.com/Marz42/vcl/pull/15) 与 [H05 人工验收](evidence/0.5.5/HUMAN_ACCEPTANCE.md)。[第二代长期维护规格](specs/V0.6.x_SPEC.md) 从 [0.6.0 新装基线](specs/V0.6.0_Spec.md) 起实施，H06 尚未签署。0.5.5 的迁移和恢复见 [操作手册](operations/0.5.5-closeout-runbook.md)，原 RC 的中止与后续实机结果见 [中止记录](evidence/0.5.5/RC_FREEZE_21ABA22.md) 与 [实机执行序列](evidence/0.5.5/LIVE_FOLLOWUP.md)。以下日期段落记录当时的候选状态。

2026-10-08：现场混合版本Fleet已恢复七台管理面与审计观测，见[恢复记录](operations/fleet-recovery-status.md)和[脱敏汇总](operations/fleet-recovery-20261008.json)。恢复暴露的凭据引用P1（FR-01）已在本地修复并回归，见[FR-01记录](evidence/0.5.3/FR01_CREDENTIAL_ISOLATION.md)；认证分类与错误摘要P2（FR-03/04）也已在本地修复并回归，见[FR-03/04记录](evidence/0.5.3/FR03_FR04_ERROR_MODEL.md)；有界审计同步P1（FR-02）同样已本地修复并回归，见[FR-02记录](evidence/0.5.3/FR02_BOUNDED_SYNC.md)。本轮四项现场缺陷的本地修复已全部落地，统一跟踪于[0.5.x可靠性待办](plans/Fleet_Recovery_Reliability_Backlog.md)。临时工具恢复成功不关闭产品缺陷；FR-01 的远端 required CI 已在 `7836b14` 全绿（[#88](https://github.com/Marz42/vcl/actions/runs/37731099502)），但现场混合 Fleet 复验、soak 与 H05 仍 PENDING。四项修复的评审补修已回归并推送（[FR-02 记录](evidence/0.5.3/FR02_BOUNDED_SYNC.md)）；新候选已冻结：Node `8abe989c` / Controller `65dbcc7b`，188 个固定输入，[远端 CI #100](https://github.com/Marz42/vcl/actions/runs/37874931681) 七项全绿，见[冻结候选](evidence/0.5.3/CANDIDATE_FREEZE.md)；「先只验 Controller、保留混合版本 Node」的现场方案与人工步骤见[验证方案](plans/RC_0.5.3_VERIFICATION_PLAN.md)（方案 PREPARED，现场 **NOT EXECUTED**）。

2026-11-02：MPTCP 单元加固（`GODEBUG=multipathtcp=0`）已进入源码并重建安装包，原冻结产物 SHA 仅对应旧构建，见[MPTCP 记录](evidence/0.5.3/MPTCP_UNIT_HARDENING.md)。2026-10-26 的七台巡检、hot-beam-1/urgentfury 取证和独立代码审查已归档：见[巡检](operations/2026-10-26-fleet-inspection.md)、[断连取证](operations/2026-10-26-urgentfury-disconnect.md)与[代码审查](plans/CODE_REVIEW_2026-10-26.md)（R-01/R-02 为未修 P1，尚未排期）。

2026-10-04 实现 **0.5.2 Findings / Audit / Anomalies**，M1～M3离线验证通过，M4正式合同/版本/打包收口见[当前记录](evidence/0.5.2/M4.md)。**Human Gate H05/H06/H07 = PENDING HUMAN；实机与 soak = PENDING LIVE。**按[最新用户指令](plans/MANUAL_VALIDATION_DEFERRED.md)跳过等待并记录，正式验收状态保留。

0.5.3 的 Node Inspect、Controller 缓存/显式 baseline/Drift 与增强 Verify 已完成（Node stamp 0.5.3）。Controller 0.5.4 新增 SSH 凭据管理 v2（Agent 指纹 / Identity File、v1 迁移、严格身份选择），见 [SPEC](specs/V0.5.4_SSH_Credential_Management.md)；Human Gate/实机与 24h soak 仍 PENDING。

## 按受众阅读

| 你是… | 先读 |
| --- | --- |
| 新用户 / 想 10 分钟了解项目 | 根目录 [`README.md`](../README.md) |
| 日常用终端管 VPS 的管理员 | [`user-guide.md`](user-guide.md) |
| 维护者 / 要对齐实现与合同 | [`technical-guide.md`](technical-guide.md) |
| 做换机等高风险操作 | [`operations/node-replace-runbook.md`](operations/node-replace-runbook.md) |
| 使用 0.5.1 监控、专用 probe 与 observer | [`operations/monitoring-runbook.md`](operations/monitoring-runbook.md) |
| 使用首批 Findings 与本地时间轴 | [`operations/findings-runbook.md`](operations/findings-runbook.md) |
| 使用 Inspect、显式基线、Drift 与增强 Verify | [`operations/inspect-runbook.md`](operations/inspect-runbook.md) |
| 核对七台Fleet恢复及下一批0.5.x补修 | [`恢复记录`](operations/fleet-recovery-status.md) · [`可靠性待办`](plans/Fleet_Recovery_Reliability_Backlog.md) |
| 查 2026-10-26 巡检/断连取证与独立代码审查 | [`巡检`](operations/2026-10-26-fleet-inspection.md) · [`断连`](operations/2026-10-26-urgentfury-disconnect.md) · [`代码审查`](plans/CODE_REVIEW_2026-10-26.md) |
| 核对规格或验收 | [`specs/`](specs/README.md) · [`evidence/`](evidence/README.md) |
| 测试 0.6.0-dev.1 | [现场 Agent 双节点指南](operations/0.6.0-field/README.md) · [结果模板](operations/0.6.0-field/REPORT.md) · [开发版手册](operations/0.6.0-dev.md) · [F06-03 离线记录](evidence/0.6.0/F06-03_SECOND_GENERATION.md) |
| 开始第二代实现或验收 | [阶段规格](specs/V0.6.x_SPEC.md) · [0.6.0 验收矩阵](specs/V0.6.0_Spec.md#ac-060) · [H06](plans/VCL_0.5-0.7_Human_Acceptance.md#h06-06x-declarative-controller) |
| 推进 0.5.x～0.7.x 开发与阶段验收 | [`实施方案`](plans/VCL_0.5-0.7_Implementation_Plan.md) · [`人工验收清单`](plans/VCL_0.5-0.7_Human_Acceptance.md) |
| 了解 0.7.x 之后长期架构（0.8～1.0+） | [`Post-0.7.x 演进白皮书`](specs/VCL_Post_0.7_Whitepaper.md) |
| 迁移 SSH 凭据 / 解决多密钥 AUTH_LIMIT | [`0.5.4 SPEC`](specs/V0.5.4_SSH_Credential_Management.md) · [`0.5.4 证据`](evidence/0.5.4/CREDENTIALS.md) |
| 冻结新候选并做 Controller 优先现场验证 | [`冻结候选`](evidence/0.5.3/CANDIDATE_FREEZE.md) · [`验证方案与手工步骤`](plans/RC_0.5.3_VERIFICATION_PLAN.md) |
| 查历史冻结 / 旧 known-issues | [`legacy/`](legacy/README.md)（只读，非当前操作依据） |

## 目录结构

```text
docs/
  README.md                 # 本页
  user-guide.md             # 用户手册（操作权威）
  technical-guide.md        # 技术手册（架构与合同权威）
  operations/               # 高风险独立 runbook
  release-readiness-0.3.1.md
  known-issues-0.3.1.md
  specs/                    # 设计规格
  plans/                    # 实施步骤、阶段验收与人工关卡
  evidence/                 # 验收证据（勿改写失真）
  legacy/                   # 历史材料
```

## 单一权威原则

| 主题 | 权威文档 |
| --- | --- |
| 安装与日常工作流 | `user-guide.md` |
| 版本兼容、身份、backup、accounting、UI 边界 | `technical-guide.md` |
| replace 逐步检查表 | `operations/node-replace-runbook.md` |
| CLI 全参数 | 各命令 `--help` |
| 产品版本戳 | 代码中的 `VCL_FLEET_VERSION` / `VINCULA_VERSION` |

同一事实不要在多份「当前手册」里各维护一份；用链接引用权威章节。

## Gate 与限制（Node 线）

- [`release-readiness-0.3.1.md`](release-readiness-0.3.1.md)
- [`known-issues-0.3.1.md`](known-issues-0.3.1.md)
- Controller 0.4.5：[`evidence/0.4.5/SUMMARY.md`](evidence/0.4.5/SUMMARY.md)
