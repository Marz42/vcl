# VCL 0.5.x～0.7.x 大阶段人工验收


> 2026-12-24 修订。[H06](#h06-06x-declarative-controller) 采用第二代长期维护范围，状态为 `PENDING HUMAN`。旧编号按各自候选版本解释，不继承验收结论。以下 H05 记录按历史日期保留。

**2026-11-19 当前 0.5.5 状态（PR #15 / `f05fab8`）：**PR #15 已完成 T01–T09 实机与连续 24h 跑测，**Marz** 于 `2026-11-19T09:55Z` 正式签署 H05 `ACCEPTED (PASS)` 并准予合并入 `main`。入口：[旧 RC 中止与迭代记录](../evidence/0.5.5/RC_FREEZE_21ABA22.md) · [实机前清单](../evidence/0.5.5/LIVE_PREFLIGHT_CHECKLIST.md) · [0.5.5 总结](../evidence/0.5.5/SUMMARY.md) · [H05 实录](../evidence/0.5.5/HUMAN_ACCEPTANCE.md) · [实机执行序列](../evidence/0.5.5/LIVE_FOLLOWUP.md)。以下早期条目为历史记录，H06/H07 为后续阶段模板。

**2026-11-08 当前 H05 范围修订：**最低支持 Node 为 0.5.5；七台实机统一 0.5.5，保留 OS/角色差异。旧版本仅验证现场必要的一次性迁入与恢复，不再要求旧 Node 兼容矩阵或两个任意历史来源。H05-07 按此修订执行；其余权限、真实代理、Inspect/Drift、24h soak 和人工签署门禁保留。Traffic Policy v0.1 纳入 0.6.x。以下旧范围为历史记录。
**2026-11-03 用户批准的 H05 规模修订：**当前候选为 0.5.5；采用七台混合版本实机 + 至少十个模拟节点持续两小时替代旧十台实机默认。所有结果分别标实机/模拟，最终签署记录该偏差；仍需新 RC 连续 24h、真实代理和 Inspect/Drift。见 [0.5.5 SPEC](../specs/V0.5.5_Closeout.md)。


**2026-10-07 当前范围：**0.5.x本地开发收口到0.5.3，按用户指令停在0.6.x实现之前。H05仍PENDING HUMAN，实机/24h soak PENDING LIVE；`a9655e2`远端CI #86七项通过，后续本地修复的CI需重新绑定。当前候选见[阶段收口](../evidence/0.5.3/PHASE_05_CLOSEOUT.md)。下文H06/H07为未来验收模板，不代表本轮已进入后续开发。

**2026-10-05 更新：**0.5.3 Inspect/cache/显式baseline/七类Drift/八项Verify本地实现完成，Node/Controller/payload stamp0.5.3。固定输入、自动化和制品见[0.5.3 RC](../evidence/0.5.3/RC.md)。Human Gate H05/H06/H07仍PENDING HUMAN，实机/24h soak PENDING LIVE，remote required CI NOT RUN；按用户指令跳过人工等待，未代签或发布。

2026-10-04 用户要求持续开发并跳过/记录所有手工验证；本轮开发等待依[延期记录](MANUAL_VALIDATION_DEFERRED.md)跳过。H05/H06/H07 仍为 PENDING HUMAN，原签署条件不变，不代签、不标通过。

> 对应方案：[实施与验收方案](VCL_0.5-0.7_Implementation_Plan.md)。本文件是待执行清单与签署模板，不是已经通过的验收证据。
>
> 三个关卡初始状态均为 **PENDING HUMAN**。只有指定人工验收人检查具体候选与证据后，才能填写 PASS；工具、CI、实施代理不能代签。

**2026-10-04 Human Gate 标注：**本轮在 `codex/0.5.1` 完成0.5.2候选实现/离线收口，继续0.5.3；[交付与实际验证](../evidence/0.5.2/M4.md)独立记录。H05/H06/H07未签署，为 **PENDING HUMAN**；0.5.1/0.5.2实机与soak为 **PENDING LIVE**。开发等待依用户指令跳过，本地回归不构成正式人工签署。

## 1. 验收安排与入口条件

| 关卡 | 候选版本 | 人工验收目标 | 实际记录落点（执行时建立） | 初始状态 |
| --- | --- | --- | --- | --- |
| H05 | 0.5.5 / 0.5.x RC | 可信 Observation，schema-5/凭据/容量收口 | `docs/evidence/0.5.5/HUMAN_ACCEPTANCE.md` | ACCEPTED (PASS, Marz, 2026-11-19T09:55Z) |
| H06 | 0.6.4 / 0.6.x RC | 原客户端、升级恢复、用户和策略隔离、用量告警、长期运行 | `docs/evidence/0.6.4/HUMAN_ACCEPTANCE.md` | PENDING HUMAN |
| H07 | 0.7.4 / 0.7.x RC | 静态两跳、人工切换、计量与容量 | `docs/evidence/0.7.4/HUMAN_ACCEPTANCE.md` | PENDING HUMAN |

每次提交人工验收前，实施者应完成：

- 固定候选 commit、Controller/Node 制品 digest、配置 revision、兼容矩阵，提供版本安装/升级/回滚说明。
- 完成该大阶段所有子版本的 G0～G5 必需项；必需 Live 项不能处于 PENDING；没有 P0/P1、未解释数据损坏或 secret 泄漏。
- 提供固定候选的 ≥24h 综合 soak 报告。历史/fixture/真实现场/保存快照复核分别标注；复用证据必须说明当前候选与原候选的关系及影响分析。
- 准备具体演示步骤、匿名节点与用户标识、可恢复的测试资源、维护窗口、前后状态、每个故障的恢复办法。
- 交付一页验收摘要：交付范围、关键风险、已知限制、未完成可选项、逐项证据链接以及建议结论；留空人工签署栏。

实施者负责准备与技术解释；现场执行者负责按步骤操作并恢复；人工验收人负责判断预期是否满足、用户工作流是否可用及最终签署。现场执行者与验收人可以是同一人，但自动化成功不能取代人工判断。

Live 只在明确选择的节点和测试身份上进行；通知测试使用已明确授权的测试接收端。H05 已签署，H06/H07 待执行。计划文档不授权重置、发布或发送通知。

## 2. 共同操作与记录规则

1. 开始前记录候选、拓扑、用户/Node/Path 匿名标识、时间窗口、baseline。敏感 profile/密钥只在受限环境比对，文档记录一致性结果，不粘贴 secret。
2. 健康类场景同时检查 CLI/UI 与真实代理流量；mutation 场景先审 plan，再显式批准执行；不只凭“命令返回成功”判断通过。
3. 故障注入后观察原始事实、状态迁移、Finding/通知、用户影响、journal；执行恢复并验证恢复态。不能恢复时停止后续受影响用例，记录 FAIL/BLOCKED。
4. 每行填写实际步骤、结果、时间、证据路径/digest、执行人及验收人结论；`PASS OFFLINE` 不填作 `PASS LIVE`，未操作不填 PASS。
5. 对 ≥24h soak、跨版本升级、benchmark 等长场景，人工可检查并见证已完成的合格记录，无需为了签署机械重跑；有候选/环境差异或证据缺口则补测。
6. Human case 与实施方案 AC 互相映射。这里是综合人工验收，不能替代子版本的全部 Live Matrix。

<a id="h05-05x-observation-plane"></a>

## H05：0.5.x Observation Plane

**前置环境：**至少一台可恢复的真实 0.5.x Node、独立 observe/admin identity、专用代理测试身份、真实 HTTPS 目标；旧 Node 0.3.1/0.3.2 的兼容/升级记录；七台实机及 ≥10 模拟节点/2h 矩阵、固定 RC 的 24h soak。

| ID | 人工操作或见证步骤 | 通过标准 | 证据/AC |
| --- | --- | --- | --- |
| H05-01 正常事实层 | 同时打开 Fleet/Node 视图与 CLI；现场比对资源、服务、telemetry age、真实代理 probe；检查七台实机、≥10 模拟节点/2h 和 RC 24h 记录 | 各健康维度、时间和缺测可解释；采样不拖垮整轮；代理可用由真实连接证明 | AC-5.1-01～03、05～06；monitor/soak/CLI/UI 记录 |
| H05-02 凭据与权限 | 独立 observer 读取；尝试其 shell/sudo/mutation/转发；撤销 observe 后再读，恢复后重试；核对 accountd 进程身份与文件访问边界 | 合法读取成功，越权拒绝；AUTH_FAILED 无 admin fallback；accountd 非 root 且无 secret 越权；SEC-050-01/02 已关闭 | AC-5.1-04；SECURITY、脱敏 SSH 拒绝结果 |
| H05-03 代理与审计分离 | 受控停止 sing-box，观察 Proxy Health；恢复后停止 accountd，同时持续真实用户流量；最后恢复 accountd | 代理故障被准确识别；accounting 降级/AUDIT_STALLED，但代理继续；恢复后 Health/Finding 正确恢复 | AC-5.1-02、05；AC-5.2-02、05 |
| H05-04 不可达与 Controller 离线 | 阻断测试 SSH 后恢复；再停止 Controller ≥5 分钟，同时持续真实用户代理 | SSH 故障按 SUSPECT→UNREACHABLE，恢复 RECOVERING→HEALTHY；Controller 离线不改变策略或中断既有代理服务 | 0.5.0 L5；AC-5.1-05～06；状态时间线、真实连接记录 |
| H05-05 Finding 与 Timeline | 注入流量/连接异常与正常波动对照；核对一次真实 service disruption；审阅 export gap/DB corrupt 用例 | 异常有证据和解释，正常波动无持续误报；去重/恢复正确；Timeline 能关联事件；无自动修复 | AC-5.2-01～06；Finding/Timeline/注入记录 |
| H05-06 Drift 与只读 | 显式新增测试 listener、修改受管非 secret unit/config，再 inspect/verify；恢复；比较前后文件与 restart count | 非预期 listener/drift 检出，恢复 MATCH；verify 与人工核对一致；观察过程零服务重启/配置写入 | AC-5.3-01～04；人工 inventory、指纹/mtime/重启计数 |
| H05-07 兼容与升级连续性 | 检查旧 Node 缺 capability 的行为；见证两来源版本的升级记录、身份/URI/accounting 对照及可用性时间序列 | 旧节点 UNSUPPORTED 不误报故障；原客户端 profile 可用；新连接不可用上界 ≤3s。只有“一秒轮询未见失败”不能代替精确补证 | 原 AC-5.0-03/13；实施方案 §4.1；补充 Live 数据 |
| H05-08 综合收口 | 审阅 1000 次 telemetry、各版本 gate、RC 24h soak、store 清理/损坏策略、手册；检查 release evidence 脱敏 | 必需项全通过，无 P0/P1/未知断流/状态无界增长；schema、能力、兼容与用户文档一致 | 原 AC-5.0-10；AC-5.3-05；各版本 SUMMARY/SECURITY |

**通过后：**可进入 0.6.0 的 G0/实现。未通过时先修复 0.5.x，H05 保持 PENDING/FAIL；不要代填“基本通过”。

<a id="h06-06x-declarative-controller"></a>

## H06 · 0.6.x 第二代长期维护

**前置条件**　H05 已签署，第二代全部必需 G0～G5 有证据。固定 0.6.4 候选、至少两个隔离节点 A/B、两个独立身份 Alice/Bob、升级前导入的客户端、授权的 Steam 测试账户、可控 HTTPS 目标、备份、通知接收端与维护窗口。保存 0.6.0 及上一正式版本的制品和受控样本。现场不得复用同事的私人凭据。高风险故障注入只在可恢复测试资源执行。

本表按 [0.6.x 规格](../specs/V0.6.x_SPEC.md) 和[实施计划 §5](VCL_0.5-0.7_Implementation_Plan.md#phase-06) 解释。保留历史编号 H06-00～04、05A、07～08，另列 09～10。执行时逐项填入 §3 模板。表内为通过条件，尚无第二代签署结果。

| ID | 现场演示或见证 | 通过条件 | AC |
| --- | --- | --- | --- |
| H06-00 | 核验新装、旧代拒写、Node 与 Controller 标识、批量采样与撤销凭据 | 包、锁和版本一致。observer 不回退至 admin。确认慢节点不拖垮健康节点 | AC-6.0-00、01、06 |
| H06-01 | A、B 同时启用 Alice，仅停用 A，再恢复、轮换、改名。另测全局停用 | 计划和实际一致。单节点操作保留 Alice@B、Bob@A 授权。记录长连接和实例级影响。撤销凭据不能随恢复重新有效 | AC-6.0-02、05、07 |
| H06-02 | 改变实例、代次或 Workspace，重用旧审批。构造缺测及不支持的强制策略 | 旧计划零写入，缺测保持未知，缺能力明确拒绝。已满足时重复协调不重启 | AC-6.0-01～03、08 |
| H06-03 | 激活中断电、失联、代理检查失败，再注入回退重启失败 | 正确恢复完整代次并真实验证。失败保留标记和恢复指引，不报已恢复。服务账户可读 | AC-6.0-04～06 |
| H06-04 | 维护窗口内制造相关和无关故障，检查预算、去抖、重试与到期 | 无关故障仍可见，提醒可恢复，缺测不作零，超量不自动停号。投递异常不影响代理 | AC-6.1-05、AC-6.3-01～03 |
| H06-05A | 同目标双用户对照。Alice 的游戏安装或更新经代理受限，Bob 正常。核验商店、登录、办公和规则撤销 | 可控目标与真实 Steam 分开记录，验证请求确经该节点，规则版本和用户归属正确。重启、升级、Controller 离线后再测，附漏拦与误伤边界 | AC-6.2-00～03、AC-6.3-01 |
| H06-07 | 升级和恢复 Controller。A 先升，故障时核对 B，恢复后再升。见证第一次正式跨版及当前候选升级 | Controller 迁移无远端写入。原配置真实可用，常规升级新连接不可用上界 ≤3 秒，长连接单列。试升失败即停，恢复身份、策略和历史 | AC-6.1-01～05、AC-6.4-04 |
| H06-08 | 固定候选持续 ≥24h，核对完整窗口、授权、权限、秘密扫描、代理和计量记录 | 兼容表和用户影响可核查，无未结 P0/P1、泄漏或不可恢复损坏。缺测、异常和重跑独立保留 | AC-6.4-04 |
| H06-09 | 分别从独立安装器与 Controller 新装，核对默认和指定备选。模拟不可用目标，演示保留旧 SNI 和 R-03 回退 | 默认 `www.apple.com`，备选 `aws.amazon.com` 和 `www.cisco.com` 分列实际结果。禁止静默替换。预检、服务、原客户端三方一致 | AC-6.0-05、09 |
| H06-10 | 见证大库导入、归档隔离恢复、修剪中断、Doctor、受限维护和 R-14 | 汇总与游标对账，异常不误删，保留可恢复副本。拒绝越权命令，Doctor 默认无写入及 SSH | AC-6.1-05、AC-6.4-01～03 |

**本轮明确延期**　原 H06-05B 逐用户硬限速与 H06-06 外部 SOCKS5 出口均记 `DEFERRED`。不要求相关供应商、性能比较或出口矩阵。必须检查未发布能力不会接受强制绑定，不能将延期计入通过数。后续重开需独立规格和证据。

**签署后**　可进入 0.7.x 正式集成。签署记录附受支持客户端、实际拓扑、候选摘要、策略可见性边界和中断测量。

<a id="h07-07x-programmable-data-plane"></a>

## H07：0.7.x Programmable Data Plane

**前置环境：**H06 已签署；具备对应 capability 的 Entry、主 Egress、备 Egress（执行默认至少 3 个真实节点）、direct/两跳两个测试用户、可控 TCP/UDP/HTTP3 目标、DNS/MTU 测试条件、Node credential/ACL；transport ADR、≥24h 综合 soak 和 accounting 对账已完成。

| ID | 人工操作或见证步骤 | 通过标准 | 证据/AC |
| --- | --- | --- | --- |
| H07-01 Node 身份与授权 | 检查默认 transit 关闭；未授权 A→B、授权、rotate、revoke；尝试普通用户 credential 作为 transit | 默认关闭、未授权拒绝；授权后成功；撤销后新连接失败；用户 credential 不可当 Node credential，普通用户仍正常 | AC-7.0-01～05；ACL/credential 生命周期、listener、安全审阅 |
| H07-02 编译与静态路径 | 先提交超 2-hop/loop/缺 capability/无 credential 的 Path，再编译合法 A→B；检查 direct 用户；移除/重复 apply | 非法输入拒绝；合法两跳真实可用，direct 用户仍单跳；plan deterministic/NOOP；移除仅转到显式指定出口 | AC-7.1-02～03；plan、出口、服务配置摘要 |
| H07-03 协议与传输选择 | 审阅 transport ADR 和 0/1/3% loss 数据；见证 TCP/UDP/QUIC/HTTP3、DNS leak/CDN、MTU/MSS/PMTU/大文件 | 各协议与冻结范围一致；无静默降级/出口泄漏；核心要求无未解决缺口；性能/运维选型证据完整 | AC-7.1-01、04；benchmark/协议矩阵/ADR |
| H07-04 故障与离线 | 重启 Entry/Egress；注入单侧 apply 失败；停止 Controller ≥5 分钟；检查新连接、既有静态路径与恢复 | 故障如实呈现；PARTIAL 有可执行恢复，零未知半配置/静默 direct；Controller 离线静态路径继续 | AC-7.1-03、05～06；代理时间序列、恢复/journal |
| H07-05 链路观测 | 注入 link loss、停 Egress、恢复；停止 measurement；查看拓扑；审阅 100 节点调度和开销记录 | DEGRADED/UNAVAILABLE/HEALTHY 迁移正确，缺测 UNKNOWN；拓扑只读 cache；无 full mesh/gossip/probe storm，测量故障不改转发 | AC-7.2-01～05；调度计数、Health、CPU/网络对照 |
| H07-06 人工主备切换 | 见证主路故障建议与批准后立即切换。用健康双路测试活跃/未知时等待、确认空闲、到期/取消、Controller 恢复和人工切回。检查同 Entry 的无关用户 | 未批准、等待条件未满足和过期时零变更，符合条件时至多执行一次，新连接走指定路径。记录目标用户旧连接的中断范围，逐用户操作保持无关用户可用。备用未就绪拒绝，恢复后仍须批准切回 | AC-7.3-01～05；逐用户连接/路径证据、plan、journal |
| H07-07 计量与容量 | 运行已知大小单用户两跳流量；核对 Entry/transit/egress/Fleet；中途切换后查旧/新 path；制造 capacity pressure | Fleet user-total 只计 Entry；transit 独立；switch 前后归属正确；近似计量差异有解释；压力仅 Finding/recommendation，不迁移用户 | AC-7.4-01～05；对账表、rollup、Finding |
| H07-08 总体完成审阅 | 审阅固定 RC ≥24h 全链路 soak、三阶段 evidence、运行/回退手册、兼容表、限制和 secret scan | 无 P0/P1、双计、泄漏、未知断流、静默 fallback；User→Entry→Egress→Internet 可操作可解释；未实现自动路由如实说明 | AC-7.4-06；SUMMARY/SECURITY/COMPATIBILITY/SOAK |

**通过后：**可以声明本方案 0.5.x～0.7.x 范围验收完成。发布/tag/推送仍需按实际授权执行并记录其真实结果；不得因验收通过而虚报已发布。

## 3. 单项执行记录模板

在实际候选的 `HUMAN_ACCEPTANCE.md` 为每项追加以下信息；原始失败记录保留，复验另加记录。

```markdown
### Hxx-yy：<场景>
- 候选：Controller / Node 版本；source commit；artifact SHA256；Workspace revision
- 环境：匿名节点、OS/arch、capabilities、拓扑、测试用户/路径标识
- 执行人 / 人工验收人：待填写
- 执行时间和测量窗口：待填写（含时区）
- 前置检查与恢复方案：待填写
- 实际操作：待填写
- 预期结果：引用本清单及对应 AC
- 实际结果与测量值：待填写，不填推测
- 恢复后状态：待填写
- 脱敏证据：文件/记录链接、digest、原始数据保存位置
- 结论：PENDING HUMAN / PASS / FAIL / BLOCKED
- 缺陷及复验范围：待填写
- 复验记录：时间、候选、变化、结果；保留原结果
```

## 4. 大阶段签署模板与放行规则

| 字段 | 待填写内容 |
| --- | --- |
| 关卡 | H05 / H06 / H07 |
| 候选版本 | Controller / Node；source commit；artifact digest；配置 revision |
| 门禁材料 | G0～G5、required CI、AC 映射、COMPATIBILITY、SECURITY、LIVE、SOAK 链接 |
| 单项结果 | PASS 数 / FAIL 数 / PENDING 数 / BLOCKED 数；必需项列表 |
| 缺陷 | P0/P1 必须为 0；其他缺陷编号、影响和处置 |
| 非阻塞限制 | 仅限 SPEC 允许的 SHOULD/MAY 偏差；理由、期限、后续版本、验收人确认 |
| 人工结论 | 初始 `PENDING HUMAN`；实际签署为 `PASS` / `FAIL` / `BLOCKED` |
| 人工验收人 | 待用户或指定验收人填写 |
| 签署时间 | 待填写，含时区 |
| 放行范围 | 仅下一大阶段实现 / 本范围验收完成；另列明确授权的发布动作 |
| 实际发布状态 | 未执行 / 已执行及结果；与人工验收结论分开记录 |

判定规则：

- 所有必需单项 PASS、G0～G5 完整、P0/P1 为零，且人工明确签署，才可把大阶段状态改为 `ACCEPTED`。
- 任何必需项 FAIL、PENDING LIVE、PENDING HUMAN、BLOCKED 均不能放行；不使用“有条件通过”掩盖未满足的 MUST。
- H05 未通过时允许本阶段修复和下一阶段只读设计。H06 前允许隔离两跳选型与会话原型，0.7.x 正式集成须等待 H06 通过。
- 修复后按影响范围复验并取得补充签署；更换候选或改变打包内容时，重新核对原签署是否仍适用。
- 不要求验收人重新手工执行全部单元测试；要求其核对证据适用性，执行/见证关键业务、安全和故障恢复流程。
