# VCL 0.5.x～0.7.x 实施与验收方案

**2026-12-24 当前入口**　[0.6.x 阶段规格](../specs/V0.6.x_SPEC.md) · [0.6.0 实现规格](../specs/V0.6.0_Spec.md) · [第二代实施清单](#phase-06) · [人工验收](VCL_0.5-0.7_Human_Acceptance.md#h06-06x-declarative-controller)

0.5.5 已通过 [H05](../evidence/0.5.5/HUMAN_ACCEPTANCE.md) 并合入 `main`。0.6.0 起从新装建立长期维护基线。本计划不授权重置或发布。H06 前使用隔离测试身份和明确选择的节点。转入正式使用须完成相应阶段验收。

## 1. 起点、范围与使用规则

§1.1、§4 记录第一代工作。[早期执行约定和原阶段安排](https://github.com/Marz42/vcl/blob/5b804077368e8d581127a2058b2cd718aaad6fa1/docs/plans/VCL_0.5-0.7_Implementation_Plan.md) 按原日期保留在版本历史。既有现场、失败和签署范围不变。第二代按 §5 和 §7.6 推进。

### 1.1 本地起点

本方案编制时核对的本地分支为 `main`，HEAD 为 `d8734eb`（`Merge release/0.5.0 as development baseline`）；编制前工作区无未提交变更。Controller 与 Node 代码版本均为 `0.5.0`，最低兼容 Node 为 `0.3.1`。这只是本地开发基线，不据此推断远端发布、tag 或当前 CI 状态。

| 项目 | 已有事实及证据边界 | 本计划处理方式 |
| --- | --- | --- |
| 0.5.0 实现 | 已有 capability/telemetry、observe 路由、SSH 封装、单节点 typed upgrade | 复用现有实现，从基线核对开始，不重新开发一遍 |
| 自动化 | [TESTS](../evidence/0.5.0/TESTS.md) 记录代码提交 `98423ed` 的 1863 项通过及制品构建通过 | 历史结果只绑定原提交；后续候选必须产生自己的 G1/CI 证据 |
| 现场与 soak | [SUMMARY](../evidence/0.5.0/SUMMARY.md)、[LIVE](../evidence/0.5.0/LIVE.md)、[SOAK](../evidence/0.5.0/SOAK.md) 已记录 L1–L5 与 1000 次调用通过；包含历史现场结果和保存快照复核 | 保留原结果与原始失败记录；保存快照复核不描述为新一次 Live |
| 升级连续性 | L2 记录一秒轮询未观察到失败，同时明确“未精确测得断流时长” | 不改写历史 PASS；为 SPEC 的 **≤3 秒**要求补专门的新连接可用性测量 |
| 安全遗留 | [SECURITY](../evidence/0.5.0/SECURITY.md)：`SEC-050-01` accountd 仍为 root；`SEC-050-02` observer forced-command 延后 | accountd 降权纳入 0.5.1；observer 白名单纳入 0.5.1，最晚在 0.5.3 收口 |
| 文档状态差异 | README/索引/CHANGELOG 与最新 SUMMARY 对“开发分支、待合并、待 Live”的描述存在差异 | 基线核对时更新当前状态入口，并以补充记录解释差异；不覆盖历史测量结果 |

本次只编制方案与验收清单，不执行升级、现场故障注入、功能开发、提交、推送或发布。

### 1.2 规范与新增执行约定

- Master SPEC 的 MUST/MUST NOT 是不可降低的门槛；每个子版本都保留 G0～G5，不因大阶段人工验收而省略子版本门禁。
- 本文标为“执行默认”的数值、人工关卡和任务安排，是为落地补充的约定。SPEC 中的 SHOULD/MAY 仍保留原等级；偏离默认须在该版本 G0 记录理由、替代判据与风险。
- 新 schema/capability 名称、CLI 参数和模块名在子版本 G0 冻结。本文的拟新增路径是建议归属，不表示现有 API 已可调用。
- 0.6.2 按实际可见性和用户隔离证据冻结策略能力。延期的 QoS 与 SOCKS5 另行选型。0.7.1 仍需 Transport Decision Gate。
- 每版独立验收。0.8+ 的自动路由、无人值守 failover/修复、3-hop 生产路径、分布式权威均不在范围内。

## 2. 总体顺序与阶段依赖

```text
0.5.0 基线核对与补证
  → 0.5.1 Monitor / Health / hardening
  → 0.5.2 Finding / Audit / Timeline
  → 0.5.3 Inspect / Drift / Verify
  → 0.5.5 H05 第一代收口
  → 0.6.0 新装、受限观测、用户隔离、配置与恢复、原客户端样本
  → 0.6.1 Controller 恢复、滚动升级、基础告警
  → 0.6.2 逐用户访问策略、Steam、命中审计
  → 0.6.3 用量、去抖与通知
  → 0.6.4 归档、长期运行与 H06
  → 0.7.0 Roles / Transit Identity / ACL
  → 0.7.1 Static 2-Hop（先 benchmark + transport ADR）
  → 0.7.2 Link / Path Observation
  → 0.7.3 Primary / Backup / Manual Failover
  → 0.7.4 Path Accounting / Capacity
  → H07：0.7.x 人工验收与总收口
```

| 大阶段 | 子版本 | 交付目标 | 进入条件 | 收尾关卡 |
| --- | --- | --- | --- | --- |
| A：Observation Plane | 0.5.0～0.5.5 | 事实可信、问题可解释、观察不改变数据面 | 核对当前 0.5.0 基线 | 全链路 soak + H05 |
| B：第二代长期维护 | 0.6.0～0.6.4 | 配置连续、节点升级可回退、用户授权准确、策略可验证 | H05 已签署，独立测试环境 | 固定候选综合回归与 H06 |
| C：Programmable Data Plane | 0.7.0～0.7.4 | 静态两跳、观测、人工切换、计量不双计 | H06 明确 PASS | 两跳全链路 soak + H07 |

### 2.1 可以并行的工作

先冻结第二代身份和维护协议，再交付首份基线。可以同时准备可控目标、匿名大库、真实客户端样本保管流程与告警重放数据。策略编译依赖用户绑定和可靠事务。策略上线后必须补测保留策略的下一次升级。H06 前可隔离研究传输，不将路径或外部出口带入本阶段候选。

## 3. 每个子版本统一执行流程

### 3.1 门禁与完成条件

| Gate | 实施步骤 | 可判定的通过标准 | 证据 |
| --- | --- | --- | --- |
| G0 SPEC | 冻结子版本 SPEC、schema/capability、兼容矩阵、AC、Live Matrix、Non-Goals、数值阈值、回退方案；核对干净基线；创建版本分支，默认 `codex/0.x.y` | 每项 AC 有唯一编号、测试方法、期望值；研究前置项已完成；无会影响核心行为的未决合同 | 版本 SPEC、决策记录、基线 SHA |
| G1 Offline | 实现并跑全量回归、schema 正反例、失败注入、脱敏、制品检查 | 必需测试零失败；必需项不以 skip 代替；`git diff --check` 通过；真实 HOME/Workspace/known_hosts 不被污染；digest/manifest 通过 | `TESTS.md`、CI、构建摘要 |
| G2 Integration | 共用 service layer；混合版本；Controller/Node daemon crash；坏 cache/journal/DB row；并发/锁；幂等 | 失败被隔离、可恢复或明确 PARTIAL；不发生重复 mutation、静默提权或假成功；CLI/UI 对同一事实一致 | 集成与注入记录、兼容矩阵 |
| G3 Security | 核对 listener、进程身份、文件 owner/mode、systemd sandbox、secret 流向、管理路径 | 无未声明管理端口；observe 不能 mutation；不 silent admin/direct fallback；无 secret 落入日志/cache/journal/UI/evidence | `SECURITY.md` |
| G4 Live | 在真实 VPS 执行本版本所有必需 Live 项，保存脱敏前后状态和测量 | 每项具有实际结果且 PASS；未执行一律 `PENDING LIVE`；模拟、fixture 和人工报告明确标注来源 | `LIVE.md`、原始证据位置及摘要 digest |
| G5 Release/Soak | 候选制品固定，required CI 全绿，版本 soak，文档与兼容表收口 | 必需 G0～G4 全部通过；无 P0/P1、无未解释损坏/泄漏；证据绑定候选 SHA/digest；已记录限制 | `SUMMARY.md`、soak、发布检查记录 |
| H05/H06/H07 | 大阶段最后一个 RC 上执行人工验收与签署 | 指定人工验收人逐项检查并明确 PASS；签署绑定候选，不能由自动化代签 | [人工验收清单](VCL_0.5-0.7_Human_Acceptance.md)及实际 `HUMAN_ACCEPTANCE.md` |

大阶段最后一个子版本的 G5 先形成“技术门禁通过、待人工验收”的 RC；H 通过后才允许宣布大阶段完成。合并、tag、推送、对外发布另按实际授权执行，人工验收签署本身不等于这些动作已发生。

### 3.2 全程保持的不变量

| 约束 | 落实与重复验证位置 |
| --- | --- |
| Controller 唯一权威，Node 不传播控制状态；Controller 离线保留 LKG | 全版本；H05/H06/H07 均断开 Controller 检查真实用户连接 |
| observation/accounting/UI 故障不停止 sing-box；只读命令不修复 | 0.5.1～0.5.3、0.7.2；比较受管文件 hash/mtime、服务重启计数及真实代理结果，排除正常业务计数增长 |
| typed mutation；stage → validate → activate → verify；LKG 可恢复 | 沿用 0.5.0 upgrade 事务；0.6.0 建统一事务；后续所有 mutation 复用 |
| 无 generic exec；无隐式权限回退；默认无新增公网管理 listener | observe/operator/admin 分离；0.7 transit 只可新增明确声明并受 ACL 约束的数据面 listener |
| secret 不进入普通日志、telemetry、Workspace 明文、Fleet cache、journal、Finding、UI API、证据 | 每版 G1/G3；新 secret 类型必须加入反例 fixture 与扫描面 |
| 状态有界且损坏行为明确 | G0 列出 Node/Controller 每个 store 的 retention、size/row cap、清理所有权、满盘/坏行处理；G1/G2/G5 验证 |
| 能力协商决定可用功能；不强制全 Fleet 升级 | 0.5.x 对旧 Node 缺能力显示 UNSUPPORTED；0.6 旧 Node 不参与不支持的 reconcile mutation；0.7 Path 编译拒绝缺 capability 的节点 |
| Egress/Path 默认 fail-closed；不自动改变策略 | 独立出口延期，0.7.x 路径启用后检查实际出口与新连接，不仅检查生成配置 |
| 业务通过 Application/Fleet Service 进入 CLI/UI | 新业务从入口拆出；UI GET 只读本地 cache，禁止为展示临时 SSH/probe |

### 3.3 默认测量口径

- **执行默认：** H05、H06、H07 各自要求固定 RC 连续 **24h** 综合 soak；0.5.1 采用 SPEC 推荐的 24h；0.6.1 和 0.7.1 的 24h 是 SPEC 门槛。相同候选且覆盖矩阵一致的 soak 可复用，须逐项映射。
- monitor 默认 **30s** interval；建议 timeout **5s**、最大并发 **8**、jitter **±10%**、指数退避上限 **300s**，后三类数值为执行默认，G0 冻结。10 个模拟节点含 1 个超时节点时，健康节点采样不能跨过下一次调度周期；不得因重试叠加形成无界队列。
- telemetry 保留 SPEC 的 **≤64 KiB** 和低配 VPS **p95 ≤2s**目标；分别记录 Node 命令耗时与端到端 SSH 耗时，不把 1000 次 soak 的总耗时除以次数当作 p95。执行默认至少 100 次有时间戳样本，超标解释计入 G0/发布偏差记录。
- retention 采用 SPEC 推荐的 raw **24h**、5m rollup **7d**、hourly **90d**；用推进时钟 fixture 验证长周期清理，再用 Live 检查增长趋势，不能声称 24h soak 已实测 90 天。
- 未给绝对预算的性能项采用同机器/拓扑/负载的 A/B 样本，记录基线、环境与干扰。QoS 与 SOCKS5 延期，后续选型需独立证据。
- 所有 Live 故障注入先固定测试目标、维护窗口、备份与恢复步骤；由执行者显式触发。代理成功以真实新连接/HTTPS/UDP 等任务结果判断，`systemctl active` 或配置文本不能替代数据面证据。

## 4. 阶段 A：0.5.x Observation Plane

### 4.1 0.5.0：复用 Observation Foundation，核对基线与补证

**依据：** Master §7.1；V0.5.0 SPEC 的 AC-5.0-01～14。**产出：**可继承的开发基线、遗留事项表、补充 Live 记录。

实施顺序：

1. 对齐本地 HEAD、代码版本、候选制品 source/epoch/digest、当前入口文档和既有 evidence；分别标记代码已合入、历史验收、未核对的远端状态。
2. 复核 capability/telemetry schema、unknown capability 保留、malformed/oversize fail-closed、identity 绑定和 observe/admin 路由；已有实现通过回归保留。
3. 沿用 `node upgrade plan/apply`，核对 0.3.1/0.3.2 升级 allowlist、identity/URI/accounting 不变量及失败回滚；不把 fleet upgrade 扩展提前放入本版本。
4. 补 ≤3 秒测量：对两个来源版本分别准备可恢复节点，在整个 upgrade 窗口连续建立真实代理新连接。执行默认采样间隔 ≤250ms，保存单调时间、成功/失败、timeout 和测量空窗；报告最坏不可用上界。无失败时报告“采样未观察到失败”和分辨率，不宣称零断流；有空窗或不能给出 ≤3 秒上界时保留 `PENDING LIVE`。
5. 保留 1000-call soak 与其原始失败/复核链；登记 `SEC-050-01/02` 的完成版本和验证办法；按改变的代码范围补测，不重写历史 PASS。

| 验收项 | 通过标准 |
| --- | --- |
| 原合同 | AC-5.0-01～14 有对应证据；fixture/Offline/Live 不互相代替 |
| 升级连续性补证 | 0.3.1、0.3.2 → 0.5.0 实测可用性上界 ≤3s，身份、客户端 profile 和 accounting 连续；长连接允许重启断开但明确记录 |
| observer 边界 | 独立 observe 成功；撤销后 AUTH_FAILED，零 admin fallback；mutation 使用 admin |
| soak 与兼容 | 至少一真实 Node 1000 次 telemetry 无失败/泄漏，资源检查完整；旧 Node 缺能力为 UNSUPPORTED，旧管理能力可用 |
| 基线交接 | 版本/证据状态差异有解释；安全遗留纳入 0.5.1/0.5.3；不得把“documented blocker”改写成已降权 |

**推进规则：**已有合入的 0.5.0 可以作为 0.5.1 开发输入；补证与文档差异最晚在 H05 前闭合。此安排不豁免 ≤3 秒要求，也不撤销已保存的历史验收结论。

### 4.2 0.5.1：Monitoring & Health，完成基础 hardening

**依据：** Master §7.2、§12.1；`SEC-050-01/02`。**依赖：**0.5.0 已有 capability/telemetry/credential 路由。

实施顺序：

1. 冻结 Health 状态机、时间戳/缺测语义、probe 独立身份、监控调度预算、数据库迁移与 retention。
2. 实现前台 `monitor [NODE]` 调度：timeout、并发上限、jitter、退避、单节点隔离、退出/重启恢复。
3. 实现 samples、5m/hourly rollup、清理和坏行容错；分别计算 Node、Observation、Proxy、Accounting Health，并附可解释原因。
4. 实现专用身份的 VLESS/Reality → 已知 HTTPS 端点 probe；记录 success、connect latency、HTTPS/TTFB、observed_at。
5. 完成 accountd 独立 service user、非 secret identity mapping、最小权限 Clash credential 注入、目录权限迁移与 systemd sandbox；迁移失败安全回退。实现 observer no-sudo/no-PTY/no-forwarding 与只读命令白名单。
6. CLI/UI 接入共享服务和本地 cache，展示健康、年龄、负载、资源、连接、网络速率与服务/probe 状态；执行故障矩阵与 soak。

| AC | 通过标准与测试方法 |
| --- | --- |
| AC-5.1-01 | 10+ 模拟节点通过调度/退避/并发测试；单节点超时不阻塞健康节点；crash/restart 无重复失控任务 |
| AC-5.1-02 | HEALTHY/SUSPECT/DEGRADED/UNREACHABLE/RECOVERING 转移与 G0 阈值一致；进程存活但 HTTPS 失败不能显示 Proxy HEALTHY |
| AC-5.1-03 | raw/rollup retention、满盘/坏行/重启用例通过；无数据时显示未知/缺测，不能填造正常值；UI GET 零 SSH |
| AC-5.1-04 | accountd 以非 root 运行，所需读写正常且不能读取 Reality 私钥/用户 credential；observer 任意 shell、sudo、mutation、转发均被拒；破坏 observe 不回退 admin |
| AC-5.1-05 | ≥10 Node 的真实或受控混合矩阵以 30s interval 运行 ≥2h，明确真实/模拟数量；真实节点停止 sing-box/accountd、阻断 SSH、恢复、kill Controller 的结果符合 SPEC |
| AC-5.1-06 | 24h soak 无 P0/P1、无无界 DB/任务增长；accountd/Controller 故障期间已有代理服务持续可用；probe credential 不泄漏 |

**Live 最小矩阵：**正常监控；代理故障；仅 accounting 故障；SSH 故障与恢复；Controller 离线；受限 observer 拒绝越权；accountd 降权后 restart/upgrade。降权若仍受阻必须保留实际 BLOCKED，不能标 hardening 完成；本计划要求 H05 前关闭。observer 白名单也最晚于 H05 前关闭。

### 4.3 0.5.2：Findings、审计可信度与事件时间轴

**依据：** Master §7.3。**依赖：**monitor、分层 Health、bounded telemetry store。

实施顺序：

1. 定义 Finding contract/store：稳定去重键、ACTIVE/RESOLVED、first/last seen、证据/解释与 retention；预留 ACKNOWLEDGED/SUPPRESSED。
2. 接入 accountd heartbeat、poll/event age、export_seq 及推进、Controller cursor、sync lag、schema、SQLite、retention gap，生成审计可信度 Finding。
3. 实现可解释的 median/MAD/EWMA/percentile 等基础检测；冻结最小样本、冷启动、缺测、持续时长和阈值，数据不足显示 unknown。
4. 覆盖用户流量/连接尖峰、持续异常及磁盘/内存/重启循环/遥测陈旧/网络速率异常；destination diversity 仅数据足够时作为可选项。
5. 将 Finding、health、service lifecycle、operation journal、sync/probe/verify 串成本地 Timeline；实现排序、坏记录隔离和 CLI/UI 展示。
6. 跑并发、失败注入、误报对照与真实 accountd/用户负载场景，完成 release evidence。

| AC | 通过标准与测试方法 |
| --- | --- |
| AC-5.2-01 | 同一事件重复输入只更新同一 ACTIVE Finding；恢复转 RESOLVED；固定异常样本命中、正常对照样本不出现持续误报；无重复 flood |
| AC-5.2-02 | AUDIT_STALLED、EXPORT_GAP、SYNC_LAG、SCHEMA_MISMATCH、ACCOUNTING_DB_CORRUPT 均有正反例；审计不可用明确降级而非伪造零用量 |
| AC-5.2-03 | USER_TRAFFIC_SPIKE、USER_CONNECTION_SPIKE、SUSTAINED_TRAFFIC_ANOMALY 及五类 Node 异常可解释；阈值/基线/数据不足原因可查 |
| AC-5.2-04 | monitor 与 Finding 并发、Timeline 坏行/同时间戳排序可容错；展示零临时 SSH；所有 detector 零 mutation hook |
| AC-5.2-05 | Live 停 accountd 产生 AUDIT_STALLED，恢复 RESOLVED；制造流量尖峰产生 Finding；真实 service disruption 可在 Timeline 关联；普通波动无持续误报 |
| AC-5.2-06 | soak Finding/store 有界；evidence/explanation 不含 UUID/URI/敏感 argv；异常检测不改变配置、策略或服务状态 |

### 4.4 0.5.3：Inspect、Drift 与 Verify 收口

**依据：** Master §7.4、§16.1。**依赖：**分层 Health、Finding/Timeline。

实施顺序：

1. 冻结 `inspect`、强化 `verify --json` 合同及 OS 支持矩阵；定义无权限/缺工具/未知结果，禁止把未知标 PASS。
2. 实现有界只读 inventory：OS/kernel、CPU/RAM/swap、文件系统、clock/NTP、接口、拥塞控制/qdisc、选定 sysctl、limits、服务/版本、防火墙/listener、廉价 update/reboot-required 状态。
3. 生成脱敏 canonical config、unit、runtime artifact、sing-box binary 指纹；仅比较 baseline，输出 MATCH/DRIFT/UNKNOWN，不 reconcile。
4. 强化 verify 的 Identity/Configuration/Integrity/Permissions/Services/Listeners/Accounting/Data Plane 分项，接入 Finding 与 Timeline。
5. 完成 0.5.x 安全遗留、混合版本与完整 Observation 链回归，生成 RC、24h 综合 soak 和 H05 验收包。

| AC | 通过标准与测试方法 |
| --- | --- |
| AC-5.3-01 | 支持 OS fixture、inspect/verify schema 正反例齐全；不存在 secret 全配置回传；public/loopback listener 列表与现场核对一致 |
| AC-5.3-02 | 非预期 listener、受管 unit/config/version/artifact drift 可检测；恢复后 MATCH；信息不足为 UNKNOWN |
| AC-5.3-03 | inspect/verify 前后受管文件 hash/mtime、服务 restart count 不变；无 package update、无隐式修复/重启 |
| AC-5.3-04 | Live 人工新增 listener、修改受管非 secret config/unit 可检出；恢复可闭合 Finding；verify 分项与人工检查一致 |
| AC-5.3-05 | 0.5.x 全链路 24h RC soak 无数据面回归；accountd de-root、observer 白名单已实际验证；H05 所需证据齐全 |

**人工关卡 H05：**按[专用清单](VCL_0.5-0.7_Human_Acceptance.md#h05-05x-observation-plane)演示“节点是否存活、代理是否真可用、审计是否可信、是否漂移、变化何时发生”。人工签署前，状态为 `PENDING HUMAN`，不得启动 0.6.x 实现。

<a id="phase-06"></a>

## 5. 阶段 B · 第二代长期维护

从 [阶段合同](../specs/V0.6.x_SPEC.md) 读取连续性、默认值和延期边界。下列 AC 是验收索引。2026-12-24 以前同号 AC 保留旧版含义，引用证据须附规格修订或提交。H06 前不能将模拟结果填为实机通过。

### 5.1 0.6.0 基线

完整 AC-6.0-00～09 见[子规格 §六](../specs/V0.6.0_Spec.md#ac-060)。按以下顺序执行。

1. 先在干净的 Git 快照校验源码锁、版本标识、包内清单与原始 Shell 入口。构建脚本会写锁，构建和未构建快照分开。对照清单内容与实际分发文件，避免只修改固定文件数。
2. 固定 A、B 两节点，Alice、Bob 两用户，先补作用域、策略忽略、失败恢复三个回归。再完善身份模型、审批、锁、代次、文件归属、重启和真实后置检查。覆盖还原旧授权不能复活已撤销凭据。
3. 使用独立 Workspace 验证第二代首次安装和备份恢复。核对 Controller、安装器、远端参数和客户端入口。依 [SNI 判定表](../specs/V0.6.0_Spec.md#sni-060) 逐项实测，不变更存量入口。
4. 在 Linux 实测受限 observer、SSH 复用和慢节点。用测试用户跑启用、单节点停用与恢复、轮换、撤销、回滚及 R-03。保存首份客户端配置和长期运行数据样本的受限引用。记录实际客户端、内核和 OS 版本。

### 5.2 0.6.1 可靠升级

| AC | 执行与通过判据 |
| --- | --- |
| AC-6.1-01 | 将 Controller 升级、迁移中断、恢复旧程序及兼容状态。核对审批和账本。无远端写入、服务重启或权限倒退 |
| AC-6.1-02 | 新 Controller 同时管理旧、新第二代节点。老节点保留原能力。缺能力只拒绝相应变更。旧 Controller 遇未知节点不得写入。用能力缺失夹具验证不安全的回退会被拒绝 |
| AC-6.1-03 | A 试升，B 保持原版。用原配置实测 0.6.0 → 0.6.1 → 回退 → 再升级，逐段记录新连接、长连接和回滚耗时。常规升级的不可用上界 ≤3 秒 |
| AC-6.1-04 | 损坏包、空间不足、断电、SSH 失联、检查失败均停止后续节点。核对 B 未触碰、逐节点恢复记录和重试幂等。验证 accountd 超时可控 |
| AC-6.1-05 | 区分 observer、受限 operator、安装及恢复身份。拒绝任意 shell、PTY、转发和越权。窗口仅覆盖批准对象，到期自动结束。无关故障和恢复可见，连续 24h 记录 |

### 5.3 0.6.2 访问策略

| AC | 执行与通过判据 |
| --- | --- |
| AC-6.2-00 | 规则组版本、绑定展开、冲突处理、默认动作及规则摘要可复现。预览列出实际受影响部署。缺能力拒绝写入 |
| AC-6.2-01 | 可控目标验证 Alice 拒绝、Bob 放行，同用户跨节点与单部署覆盖准确。精确域、后缀边界、无匹配和域名未知分测 |
| AC-6.2-02 | 实测 Steam 对照下载、启用限制、登录与商店、办公流量、游戏安装或更新、撤销后恢复。核实流量路径与命中，标明无法覆盖的客户端和协议 |
| AC-6.2-03 | Inspect 识别已生效规则版本。核对拒绝证据、正常流量按用户计量、无串账。重启、Controller 离线、规则更新失败及回退后重测 |

### 5.4 0.6.3 用量和告警

| AC | 执行与通过判据 |
| --- | --- |
| AC-6.3-01 | 升级保留 0.6.2 策略和用户身份。对已启用限制的样本尝试降级到无策略能力的版本，确认拒绝且限制仍生效。按用户核对跨节点、跨日长连接、同步滞后、重复导入与缺测。预算触发只有提示 |
| AC-6.3-02 | 重放正常突发、同步暂停、真实故障、恢复与反复抖动。原始事实完整，验证去抖、确认、限时静默及同期无关故障 |
| AC-6.3-03 | 在授权接收端检查投递、重试和恢复。模拟超时、限流、积压与 Controller 重启，队列有界，无整批重发，转发不受影响 |

### 5.5 0.6.4 运行与恢复

| AC | 执行与通过判据 |
| --- | --- |
| AC-6.4-01 | 约 10 万、100 万、724 万条 Fleet 事件及约 1.42 GB Node 库对账。测重算、增量、锁等待和临时空间，核对独立日汇总与游标 |
| AC-6.4-02 | 归档、摘要检查、隔离恢复、对账后才允许有界修剪。损坏、热 journal、掉电与磁盘不足可恢复。压缩单独执行 |
| AC-6.4-03 | Doctor 默认零 SSH、只读、脱敏，区分未知、待恢复与损坏。R-14 仅清理确认归属的资源，拒绝外部文件、符号链接和路径越界 |
| AC-6.4-04 | 固定候选重跑跨版、策略、灾备、真实客户端和告警矩阵，连续 ≥24h，形成 H06 证据包 |

逐用户硬限速、硬连接保护、SOCKS5 及其 A/B/C 实验均为 `DEFERRED`。重新启动前按[阶段合同 §8](../specs/V0.6.x_SPEC.md#deferred-06) 单独评审。

## 6. 阶段 C：0.7.x Programmable Data Plane

### 6.1 0.7.0：Node Roles、Transit Identity 与 ACL

**依据：** Master §9.1。**进入条件：**H06 PASS；可靠 plan/apply/verify、secret-ref、restricted management 已成立。

实施顺序：

1. 冻结 entry/transit/egress role、能力要求及默认 transit disabled；角色来自 desired state，不通过开放端口猜测。
2. 实现独立 Node principal 和 credential issue/rotate/revoke/audit，secret 不入 Workspace 明文；普通用户 UUID 不能当 transit credential。
3. 实现目标端显式 source principal ACL，未授权默认拒绝；声明必要数据面 listener、源限制与最小暴露范围。
4. 定义用户身份在 Entry 终止，Egress 仅识别上游 Node principal；先建立 transit 分类与路径关联，为 0.7.4 去重计量预留来源。
5. 将角色/ACL/credential 生命周期纳入 typed plan/apply/verify/rollback，执行未授权、授权、轮换、撤销和 legacy single-hop 回归。

| AC | 通过标准与测试方法 |
| --- | --- |
| AC-7.0-01 | 默认 transit 关闭；角色/capability 不满足则拒绝变更；声明之外无可用 open transit |
| AC-7.0-02 | Live 未授权 A→B 必须拒绝，授权后成功，revoke 后新连接立即失败；rotate 后新凭据正常、旧凭据按冻结的撤销语义失效 |
| AC-7.0-03 | 普通用户 credential 不能认证为 Node；撤销 Node credential 不影响普通用户连接；legacy single-hop 回归通过 |
| AC-7.0-04 | Node secret 不进入 Workspace/journal/cache/evidence；Egress 无原始用户 credential；ACL 与 compromise 影响范围有安全审阅记录 |
| AC-7.0-05 | role/ACL 变更经过 plan/apply/verify，失败可恢复；transit accounting 识别 `node:<name>`，不混作普通用户身份 |

### 6.2 0.7.1：Static 2-Hop Path

**依据：** Master §9.2。**依赖：**0.7.0；production baseline 冻结前必须完成 Transport Decision Gate。

实施顺序：

1. 在可重复真实网络测试中比较 VLESS/WireGuard，必要时增加 Hysteria2/TUIC；覆盖 connect setup、HTTPS TTFB、TCP 吞吐、UDP/QUIC、0%/1%/3% loss、CPU/RAM、运维、rotation、rollback。
2. 形成 transport ADR 并冻结安全、端口/ACL、维护、MTU/DNS/UDP 能力与回退模型；SOCKS5 继续作为外部 Egress adapter，不默认选作内部长期 transport。
3. 定义 Path/User binding schema，生产 `max_hops=2`；compiler 检查 role、capability、credential readiness、loop、重复节点/hop 上限，生成 deterministic Entry/Egress plan。
4. 建跨节点有序 apply：先验证 Egress 就绪再激活 Entry 引用，定义移除顺序、单侧失败补偿和 PARTIAL 恢复；不把部分成功显示全成功。
5. 冻结 Entry/Egress DNS resolve、domain routing、CDN/DNS leak、remote resolver failure、UDP/QUIC/HTTP3、MTU/MSS/PMTU 与 session 语义。冻结逐连接的实际 Path 和配置代次来源，覆盖切换前后会话与观测缺口。
6. 实现静态两跳、显式移除到 direct/指定出口、NOOP、失败隔离；执行全部 Live 协议/故障矩阵与 ≥24h soak。

| AC | 通过标准与测试方法 |
| --- | --- |
| AC-7.1-01 | benchmark+ADR 完成，保留每个 loss/协议场景数据与选型理由；核心 DNS/UDP/QUIC/MTU 要求未满足不得冻结 production baseline |
| AC-7.1-02 | 非法 role/capability/credential/loop/>2-hop 在 schema/compiler 阶段被拒；相同输入 plan 一致；不支持的 Node 不进入 Path |
| AC-7.1-03 | Live 单用户 A→B 两跳生效，direct 用户仍单跳；remove 恢复显式声明出口；重复 reconcile 为 NOOP；单侧失败明确 PARTIAL 并恢复可验证旧态，禁止留下继续承载流量的未知半配置 |
| AC-7.1-04 | TCP 网站、DNS UDP、generic UDP、QUIC/HTTP3、DNS leak/CDN、fragmentation/PMTU/large TLS/QUIC packet size/TCP MSS 均有实际结果；不支持显式失败，不静默绕行 |
| AC-7.1-05 | 新连接按变更后的 Path 转发。记录旧会话可继续或中断的实际行为，测量无关用户影响和 Entry/Egress 重启影响。逐用户变更保持无关用户可用，整实例重载按维护处理；故障禁止 silent direct fallback |
| AC-7.1-06 | Controller 离线已有静态 Path 继续转发；独立 Node credential/ACL/listener 安全检查通过；两跳 ≥24h soak 无未知断流、资源泄漏或错误 fallback |

选型完成前允许研究原型，不对外宣称完整 Path 能力已交付。某协议若需排除，必须先明确修订 SPEC 范围，不能用 `UNSUPPORTED` 自动冲抵原有发布要求。

### 6.3 0.7.2：Link / Path Observation 与拓扑

**依据：** Master §9.3。**依赖：**已验证的静态 Path、bounded observation、Health/Finding。

实施顺序：

1. 定义 Link（source/target/measured_at/RTT/loss/connect latency/availability，可选吞吐）及 freshness/unknown 语义。
2. 实现 Controller→A 发起、A→B 有界测量、A→Controller 返回的 probe；只允许已声明 Path 和 configured backup candidate links。
3. 冻结每任务 timeout/payload/rate/concurrency/总预算；measurement 使用受限非 admin/root 身份，禁止持续 peer gossip 或默认 N² 探测。
4. 组合 Entry+Link+Egress 为 HEALTHY/DEGRADED/UNAVAILABLE/UNKNOWN；采集 Path connect/TTFB/failure rate，可选低频吞吐。
5. WebUI 从本地 cache 展示 Entry/Egress/Link/Path、health、RTT/loss、绑定用户、流量；缺测清晰可见；执行 loss/failure/恢复与开销对照。

| AC | 通过标准与测试方法 |
| --- | --- |
| AC-7.2-01 | Link schema、loss/timeout、health 聚合、过期 UNKNOWN fixture 通过；100 节点只调度 declared/candidate links，任务数按声明边数增长而非默认 9900 条有向边 |
| AC-7.2-02 | probe 数量/超时/payload/并发不超过 G0 上限；worker crash/timeout 不形成重试风暴；非受限目标和任意探测 payload 被拒 |
| AC-7.2-03 | Live A→B RTT/loss 实测；注入 loss→DEGRADED，Egress 停止→UNAVAILABLE，恢复→HEALTHY；measurement 停止→UNKNOWN/陈旧标记，静态转发继续 |
| AC-7.2-04 | 拓扑 UI GET 零 SSH/node-to-node probe；probe failure 不改 data plane；不引入 peer control channel；无 admin/root credential |
| AC-7.2-05 | 同负载 A/B 对照记录 CPU/网络开销。执行默认：持续 30 分钟测量额外 CPU 平均 ≤单核 5%，低频吞吐样本单独核算；超预算调低频率并复测，无 probe storm |

<a id="path-switch-073"></a>

### 6.4 0.7.3：Primary / Backup 与人工切换

**依据：** Master §9.4。**依赖：**两个已编译静态 Path、Path Health、Operation precondition。

实施顺序：

1. 定义 primary/backup route policy 与 readiness：capability、credential、config compilable、path health、egress reachable。
2. 实现 switch plan→approve→apply→verify。批准绑定用户、源与目标路径、revision、影响范围、执行方式及截止时间。故障恢复优先立即执行。计划内切换可等待目标用户空闲，继续采样直至观测到零连接，执行前复核新鲜度、目标 Entry、计划前置条件和 backup readiness。缺测继续等待，到期或取消结束等待。恢复后只续作仍有效的同一操作。
3. primary DEGRADED/UNAVAILABLE 且 backup HEALTHY 时生成 Recommendation/Plan，不自动 apply。
4. 只读计算 minimum improvement/duration、cooldown、stickiness 与 score explanation，为 0.8 预留；无无人值守 switch hook。
5. 实测目标用户旧会话及无关用户受影响范围、重复切换 NOOP、立即与等待执行、主路恢复和人工 switch-back。采样到执行之间的新连接仍可能中断。整实例重载使用显式维护计划。

| AC | 通过标准与测试方法 |
| --- | --- |
| AC-7.3-01 | readiness 每个缺失条件均拒绝 switch；unavailable/untrusted path 不可选择；plan 失效返回 PLAN_STALE；重复目标切换 NOOP |
| AC-7.3-02 | Live primary 故障只生成 recommendation，未 approve 时不变更；approve 后新连接走 backup，出口与 path 标识可证明 |
| AC-7.3-03 | 在双路健康时，证明已批准的等待计划在会话活跃或采样未知时保持等待，确认空闲后至多执行一次，新连接走目标路径。到期、取消、失效计划零写入，Controller 重启后按计划有效性恢复。允许目标用户旧会话中断，逐用户切换保持无关用户可用，并实测中断范围 |
| AC-7.3-04 | primary 恢复后不自动切回；人工 switch-back 正常；score/cooldown 仅用于解释/建议，不触发自动路由 |
| AC-7.3-05 | 执行默认至少 3 轮切换/切回，无配置漂移、credential 泄漏、silent direct fallback 或无人值守 flapping |

### 6.5 0.7.4：Path-aware Accounting 与容量可见性

**依据：** Master §9.5、§16.3；`0.5.5` Schema-5 独立日留存账本（`daily_contributions`）。**依赖：**Path 身份关系、transit 分类、事件实际路径与配置代次、差额贡献账本及人工切换。

实施顺序：

1. 复用 schema-5 `daily_contributions` 的差额记账机制，扩展 `traffic_class`（`user_ingress` / `transit` / `egress`）。Entry 是用户总量权威，中转独立列示，出口用于容量观测。事件按会话实际路径与配置代次归属。无法按 Path 区分的出口流量按 Link 统计，明确时间窗、重试和缺测。
2. 实现事件来源标记、事务级差额去重聚合、schema 迁移（复用 `staged_migrate` 机制适配 GB 级大库）、与 `0.5.5` 独立日留存及 `history_coverage` 缺口语义的全面兼容，继续保持 approximate accounting 定位。
3. 提供 per-path bytes/connections/active users/failure count；建立 Node/Path connections、network rate、CPU/RAM/path traffic 压力 Finding。
4. 验证切换前后按事件所属 path/time 归属，不将已结束 Path 历史流量归入新路径；不要求 Egress 得到原始用户 credential。
5. 用可控 1GB 数据集和真实大文件两跳核对 Entry/Egress/transit/Fleet；完成 capacity Finding、全链路 RC soak、H07 验收与文档收口。

| AC | 通过标准与测试方法 |
| --- | --- |
| AC-7.4-01 | fixture 精确证明 Entry 1GB + transit/egress 各自统计不会变成 user fleet-total 2GB/3GB；重放/重试不重复入账；rollup/retention/gap 正反例通过 |
| AC-7.4-02 | Live 单用户两跳大文件：Fleet user-total 等于同窗口 Entry user usage 聚合（允许已声明的展示舍入），不再叠加 transit/egress；原始文件大小与近似计量差异单独解释 |
| AC-7.4-03 | transit 可单独查询；path bytes/connections/active users/failures 可查；切换前后 usage 归属正确，旧路径历史不丢失/不改写 |
| AC-7.4-04 | Path usage 与接口流量量级可解释，协议封装/背景流量/采样间隔有记录；capacity pressure 可产生 Finding/Recommendation，零自动迁移 |
| AC-7.4-05 | export/cache/UI/evidence 无 transit secret，Egress 不掌握用户原始 credential；accounting 故障不停止转发 |
| AC-7.4-06 | 固定 RC ≥24h 完成静态两跳+Link/Path observation+人工 failover+accounting 综合 soak；无 P0/P1、双计、静默回退、未知断流；H07 材料完整 |

**人工关卡 H07：**按[专用清单](VCL_0.5-0.7_Human_Acceptance.md#h07-07x-programmable-data-plane)演示 User→Entry→Egress→Internet，并复核 ACL、真实协议流量、Controller 离线、人工切换和计量归属。签署后才可声明 0.5～0.7 总体实施完成；自动路由仍未在本范围实现。

## 7. 实施归属、证据与交接

### 7.1 代码与文档归属

| 现有落点 | 后续实施归属 |
| --- | --- |
| `lib/observation/`、`lib/telemetry_snapshot.py` | capability/telemetry 复用；新增 monitor/health/finding/inspect/link observation 的独立服务模块 |
| `lib/access.py`、`lib/ssh_transport.py`、`lib/trust.py` | typed transport、credential class、受限 observation/operator；不扩展 generic remote exec |
| `lib/workspace.py`、`lib/vincula-fleet.py` 内现有 journal/cache | 将 desired/reconcile/operations/policy/egress/path 服务逐步提取到独立模块，CLI 保持薄入口 |
| `lib/node_upgrade.py`、`vincula.sh`、`bin/` | 复用单节点 upgrade；事务/LKG、typed maintenance、Node capability/dispatcher 逐步扩展 |
| `lib/vincula-accountd.py`、`lib/vincula-accountd.service` | de-root、最小 mapping/credential、accounting health 与 traffic class；迁移保留历史 |
| `lib/vincula-ui/server.py`、`lib/vincula-ui/static/` | 读本地 cache 的健康、Finding、plan、拓扑与 capacity 展示；不在 GET 中发起 SSH |
| `schemas/`、`tests/fixtures/`、`tests/test.sh`、`tests/test-fleet.sh` | 每版 contract、反例、失败注入、并发/兼容回归；按功能拆小模块测试，保留全量入口 |
| `scripts/`、`.github/workflows/ci.yml` | 有界 Live driver/soak/benchmark、打包/digest 与 required CI；不得伪造 Live job 通过 |
| `docs/specs/`、`docs/evidence/<version>/`、手册/CHANGELOG | 子版本冻结规格、逐项证据、实际兼容矩阵、操作说明与版本状态 |

### 7.2 研究和合同决策的最晚时点

| 决策 | 最晚完成 | 必须交付的可审查结果 |
| --- | --- | --- |
| accountd 数据访问/Clash credential、observer 白名单 | 0.5.1 G0，遗留最晚 H05 关闭 | 权限矩阵、迁移/回退、无法读取 secret/无法越权的验证方案 |
| Health/Finding 阈值、冷启动、缺测与资源 cap | 各自 0.5.1/0.5.2 G0 | 状态转移表、固定正反例、store 的 retention/size/corruption 规则 |
| 用户身份、SNI、事务与备份 | 0.6.0 G0 | 作用域矩阵、能力清单、版本/文件清单、故障恢复表、客户端样本方案 |
| 兼容、维护、基础通知 | 0.6.1 G0 | 验证组合、迁移链、窗口、停止条件、中断测量与接收端授权 |
| 访问策略与计量 | 0.6.2 G0 | 规则优先级、未知动作、观测投影、拒绝证据、真实应用用例 |
| 用量和告警 | 0.6.3 G0 | 预算窗口、去抖、重试上限、去重、缺测与保留期 |
| 长期运行 | 0.6.4 G0 | 归档恢复、修剪及容量预算、Doctor 和 R-14 所有权判定 |
| 内部 transport 与 DNS/UDP/MTU/session 语义 | 0.7.1 Transport Decision Gate | VLESS/WireGuard 对照数据及 ADR；未完成不得冻结 production baseline |
| 双计防止与切换时计量归属 | 0.7.4 G0 | user/transit/egress invariant、1GB fixture、Live 对账表 |

新增决策记录归档到 `docs/specs/decisions/`，需要时创建；本方案不预造选型结论。

### 7.3 每个子版本交付包

```text
docs/specs/V0.x.y_Spec.md              # G0 时建立；0.5.0 已存在
docs/evidence/0.x.y/
  SUMMARY.md                         # 版本、SHA、制品 digest、G0～G5、AC、限制
  TESTS.md                           # 命令/环境/pass/fail/skip/失败注入/并发
  SECURITY.md                        # listener/权限/sandbox/secret/攻击面/偏差
  COMPATIBILITY.md                    # Controller × Node × capability，含方法
  LIVE.md                            # 前置/步骤/期望/实际/状态/证据
  SOAK.md                            # 候选、时长、负载、资源前后值、缺测、结论
  HUMAN_ACCEPTANCE.md                 # 仅大阶段收尾版本必须：0.5.5/0.6.4/0.7.4
```

每个 AC 必须映射到测试名称或 Live case ID，并注明适用 SHA/digest。SUMMARY 状态采用 `PLANNED`、`IN PROGRESS`、`PASS OFFLINE`、`PENDING LIVE`、`PASS LIVE`、`PENDING HUMAN`、`ACCEPTED`、`FAIL`、`BLOCKED`；`ACCEPTED` 仅可在所需人工关卡通过后使用。这些是计划/证据状态，不改变产品内 Operation/Health 枚举。

Live 每行必须含：目标匿名标识、Controller/Node 版本、capabilities、OS/arch、拓扑、候选 SHA/digest、前置条件、步骤、期望、实际、测量窗口、执行人、恢复结果和脱敏证据位置。不得写完整 URI、UUID、私钥、Clash secret、SOCKS password 或可直接登录凭证。secret 的前后比对在受限环境完成，文档只保存一致/不一致结论及非敏感证据引用。

### 7.4 验证命令与运行环境

沿用仓库现有全量入口，在隔离的 Linux/WSL 测试副本执行：

```bash
bash tests/test.sh
bash scripts/build-release.sh
bash scripts/build-controller.sh
git diff --check
```

`tests/test.sh` 已 source Fleet suite，不重复要求再独立全跑 `tests/test-fleet.sh`。制品按现有 CI 校验 sidecar、release.lock/controller.lock、payload manifest 与离开源码目录的 black-box Controller 包；保留 source commit 与 `SOURCE_DATE_EPOCH`，避免将不同构建输入的 digest 混比。

现有 required CI 包括 Ubuntu、Debian 12/13、concurrency、failure-injection、artifact；新增功能补入对应门禁。声明支持的其他 OS/arch 与 Windows Controller 通过兼容矩阵另外记录实际验证方式；不可从 Linux fixture 推断这些目标已 Live PASS。

自动测试运行在隔离 HOME/Workspace/known_hosts 下，禁止触及真实 credential/UI runtime。Live driver 只针对已明确选择的验收节点与测试身份；最终证据写入新记录，不为“统一状态”批量改写旧 evidence。

### 7.5 人工验收失败与候选变更

1. 实施者先完成代码、G0～G5、手册、回退步骤与脱敏证据包，再提交人工验收；不以“请确认是否继续”替代具体可验收成果。
2. 人工验收人执行或见证操作并逐项记录实际结果。自动化可以准备/采集证据，不能替人工填写签署结论。
3. 必需项 FAIL/PENDING LIVE/PENDING HUMAN、P0/P1、未解释的数据损坏/secret 泄漏均阻止通过；MUST 不得以风险接受豁免。
4. 失败项形成缺陷编号、修复范围和复验清单。修复后重跑直接影响项及共同不变量；变更影响全链路时重跑综合 soak，不无条件重复无关测试。
5. 签署绑定 RC commit/artifact digest；验收后有代码或打包内容变更则重新判断影响并取得补充签署。纯证据文档变更保留原 source/digest 的可追溯关系。
6. H05 未通过时允许本阶段修复和下一阶段只读设计。H06 通过前允许隔离两跳选型与会话原型，0.7.x 正式集成以 H06 通过为前置。H07 未通过时保持验收待定。非阻塞 SHOULD 偏差须有原因、期限和人工确认。

### 7.6 0.6.x 执行起始清单

- [x] 0.5.5 已签署 H05，PR #15 合入主线。开发分支 `codex/0.6.0` 的 `5b80407` 已有 [M0](../evidence/0.6.0/F06-01_SSH_OBSERVER_BATCH.md) 和 [事务骨架](../evidence/0.6.0/F06-02_DECLARATIVE_LKG_R03.md) 的历史离线报告。
- [ ] 按第二代修订重新完成 0.6.0 G0。确认正式候选标识、全局用户与部署模型、作用域、恢复期限、客户端矩阵和能力合同。
- [ ] 修复干净检出与制品、作用域、未支持策略、失败恢复和权限。完成默认 SNI 实现和全量回归。
- [ ] 独立安排旧 Fleet 归档与恢复演练，核对重置目标和服务替代方案。新环境做安装及恢复矩阵并留存原客户端样本。
- [ ] 以第二代基线进入 0.6.1 的混合版本升级和回退。H06 仍为 `PENDING HUMAN`。
