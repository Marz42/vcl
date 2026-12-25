# F06-03 · 0.6.0-dev.1 第二代部署、事务与新装入口

2026-12-24 · 基于 `codex/0.6.0` 的 `5b80407` 及本地未提交变更。开发快照已执行离线验证。无线上节点操作，无生产授权变更，G0、实机验收和 H06 仍开放。

[0.6.0 规格](../../specs/V0.6.0_Spec.md#ac-060) · [测试手册](../../operations/0.6.0-dev.md) · [前轮 F06-02](F06-02_DECLARATIVE_LKG_R03.md)

## 首次失败与修复边界

- 原始提交的 `bash tests/test.sh` 在 `release.lock hash mismatch for vincula.sh` 停止。历史构建会自动重写源码清单。此次将 21 项清单和安装器 sidecar 作为显式构建输入，在独立临时副本中修改安装器后，构建按预期拒绝。没有将该次失败计入通过数。
- 改实现前，[双节点、策略和恢复回归](../../../tests/test_declarative_lkg.py)的十个方法共报六处失败。限定 lax 停用时 tokyo 一同停用，四组未支持的输入未报错，中断后重启失败仍报 `RECOVERED` 并清掉标记。修复后保留负例。
- Shell 中间轮次曾报 23、2、8 个失败。包括换机成功路径引用不存在的 `observe_ref`、旧版本和旧 SNI 断言、旧代升级与旧 URI 测试语义冲突。增加恢复拒写后，八个 CLI 用例仍拿第一代归档验证成功路径。旧归档现用于拒绝测试，成功路径另建同代样本。第一代归档的只读验证和底层格式测试继续保留。
- 首次接入启动检查时还发现，安装器原先在首次启动后才复制 Python 辅助文件。已把复制步骤移到首次启动前。提交前切换目录期间的崩溃用例曾允许候选启动，已增加对当前代目录和标记的检查。

## 离线覆盖

| 验收项 | 已验证范围 | 仍需验证 |
| --- | --- | --- |
| 00 | M0 凭据、批采样、拒绝旧代回退、缓存与复用隔离。另有十节点调度检查 | 实际远端 OpenSSH 会话、受限账户和复用 socket 失效 |
| 01、02 | Workspace schema 2、`desired-state/v2`、旧代拒绝、缺失快照、六态差异、同代模拟恢复、重复规划及 NOOP | 从正式候选和独立机器恢复 |
| 03 | 一次性批准、600 秒过期、摘要篡改、凭据文件变化、实例和整组配置变更、锁竞争。Linux 调用旧 CLI 共用的注册表轮换函数后旧计划失效 | 多进程实机争锁及意外掉电 |
| 04 | 本地文件事务、候选检查、外部失败后撤销回滚、确认丢包查回执、模拟 120 秒超时、重启和健康失败、激活与提交前后崩溃、复验后解除阻塞 | 真实 systemd 定时器、开机恢复、服务账户可读性、accountd 运行时映射、外部代理 |
| 05 | R-03 与普通用户变更分开计划，生成刷新提示 | 两个真实用户、无关节点、长连接与新连接影响 |
| 06 | 21 项锁定、配套制品、内嵌 Node 字节一致、重复构建、隔离制品检查 | 新提交的干净检出和 CI、第二个不同构建的升级回退、首份真实客户端留样 |
| 07、08 | 双节点 Alice 同 ID、独立凭据，停用 lax 后 tokyo 与 Bob 保持原状。全局停用、撤销、局部启用冲突、元数据更新。拒绝未支持的策略、出口或未知字段 | 同名重建、标签改名的全链路账本连续性。真实流量不受影响 |
| 09 | 生产 Shell 渲染器与事务互通，覆盖默认 Apple、显式 AWS、Cisco 与存量 Cloudflare。根用户和 sudo 传参、非法输入、模拟目标失败 | 各目标从测试 VPS 解析、证书、REALITY 及外部客户端 HTTPS 实测 |

### 运行环境与复核

以 Git 索引记录的路径和执行位复制工作区内容，在 WSL Debian 的临时目录内使用 LF 文件。独立设置 `HOME`、`VCL_VAR_LIB_VINCULA`。Windows 将 `TEMP`、`TMP`、`TMPDIR` 指向仓库内 `tmp`，避免保留字符和长路径影响。当前结果针对工作区快照，不能替代提交后的干净检出验证。

| 命令 | 结果 |
| --- | --- |
| Windows Python 3.11 · `python -B -m unittest discover -s tests -p 'test_*.py'` | 270 项，238 通过，32 跳过 |
| Debian Python 3.13 · 同一 Python 套件 | 270 项，260 通过，10 跳过 |
| `bash tests/test.sh` | 1,981 项全部通过，含 1,000 轮模拟 SSH 遥测。单独运行的 Python 与 Shell 内调用的检查有重叠，数量不累加 |
| `python3 tests/check_monitor_cycle.py` | [十节点调度记录](F06-03_monitor_cycle.json)。单次慢采样 36.002 秒后超时。健康九节点各三次，18 个间隔 27.056～32.538 秒，中位数 29.685 秒，无缓存写入错误 |
| `python3 -B scripts/check-controller-artifact.py dist/vincula-controller-0.6.0.zip` | 普通用户离线通过，Node CLI 未执行。WSL root 在临时目录复核通过，覆盖 18 个 schema、5 个只读缓存入口和 Node inspect、verify |
| WSL 本地 OpenSSH Agent | 独立临时 HOME、Agent socket 与一次性 Ed25519 密钥。`access bind` 分别绑定 Identity File、Agent，`access verify --json` 首次两项均有效。仅移除测试 Agent 中的密钥后，Agent 返回 `AGENT_KEY_MISSING`，文件绑定仍有效。未连接远端 |
| `systemd-analyze verify` | 临时单元语法检查通过。使用测试路径和占位二进制，仅验证单元结构 |

调度测试以真实时钟运行，数据由模拟函数提供，采用 8 个工作线程和默认 30 秒周期（含 ±10% 抖动）。健康节点第二轮均在慢节点返回前完成。调度独立性不代表真实网络延迟可控。

测试中的远端 SSH、服务重启和外部 HTTPS 结果来自模拟或故障注入。Python 套件包含临时目录清理及部分 SQLite 连接的 ResourceWarning，未计为额外成功。日志中的故障注入输出不能作为实机异常或恢复证据。

## 配套开发制品

固定 `SOURCE_DATE_EPOCH=1795763272`，在相同 Linux 快照中依次执行 `bash scripts/build-release.sh` 与 `bash scripts/build-controller.sh`。两次构建的文件摘要一致。以下为本轮本地归档，无发布签名。

| 文件 | SHA-256 |
| --- | --- |
| `vincula-node-0.6.0.tar.gz` | `98cf3f028407d204d81730512c7d41f3928cd81e0c358c04f929e456d64e477b` |
| `vincula-controller-0.6.0.zip` | `3d49e9fc890e7499c341de0d9cfaa91c09c6b64c8c9493a25ca0cd822f1301ff` |

版本字段维持 `0.6.0`。`vcl-fleet version --json`、内嵌 `payload-manifest.json` 及节点事务状态另带 `0.6.0-dev.1`。这些开发制品不能用于第一代原地升级。当前没有批准的正式跨版组合，同版 `SKIPPED` 不计为升级成功。

## 下一次实机测试的停止条件

先取得两台独立空白测试机、专用测试账户和可控 HTTPS 目标。默认 SNI 不能通过真实客户端验证时暂停该环境，不换域名掩盖结果。审批范围扩大、无法保留旧客户端、回退后无法确认健康、计划出现明文凭据、节点身份或账本归属变化，均停止推进并保留失败证据。Steam 下载阻断属于 0.6.2，当前不接受非空强制策略。
