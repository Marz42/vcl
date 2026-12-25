# Vincula 0.6.0-dev.1 双节点现场测试

**给现场 Agent**　这轮要回答三个问题。两台空白 VPS 能否正常交付给同事，限定一个节点的操作有没有波及其他人，变更失败后原客户端能否恢复使用。两台机器足够，普通线路可作为对照。先完成 T00～T06 的测试，有维护授权再做 T07～T09。遇到阻塞也要提交已有结果。

[填写报告](REPORT.md) · [新连接采样脚本](sample.py) · [开发版操作手册](../0.6.0-dev.md) · [规格与验收项](../../specs/V0.6.0_Spec.md#ac-060) · [本地测试和摘要](../../evidence/0.6.0/F06-03_SECOND_GENERATION.md)

| 固定项 | 本轮约定 |
| --- | --- |
| 受测源码 | [`1cb76d57388525de1968e2ad421bf19edccb35d1`](https://github.com/Marz42/vcl/commit/1cb76d57388525de1968e2ad421bf19edccb35d1)。指南可用更新版本，受测代码固定在此提交 |
| A · `a-opt` | 优化线路。首台安装、变更和故障演练的目标 |
| B · `b-std` | 普通线路。A 变更时保持不动，之后在 B 做一次对称测试 |
| 现场工作站 | 在两台 VPS 之外。示例用 Linux / WSL、Bash、Python 3.10+、OpenSSH、curl、unzip、已验证的 sing-box 1.13.18。两台节点尽量同系统、同架构、同规格，差异记入报告 |
| 真实测试用户 | `alice`、`bob`，各有 A、B 两份独立配置。另设 `vcl-probe-health` 专用账户，不能代替两人的实测 |
| 限制 | 本轮没有第二个升级构建。不要做跨版升级、Steam 下载、压测、生产迁移或 H06 签署。`SKIPPED` 不能当升级通过 |

## 现场边界与交付规则

- 由负责人指定两台可变更的空白测试机，确认管理权限、带外控制台、已核对的 SSH 主机指纹、维护窗口和可控 HTTPS 目标。已有部署、未知归属、缺少备份或主机指纹冲突时停止该节点。禁止自动重置、卸载、覆盖旧环境、改防火墙、放宽 SSH 校验或复制同事的凭据。
- 可用状态有 `PASS`、`FAIL`、`BLOCKED`、`NOT_RUN`、`INCONCLUSIVE`。缺少前置条件用 `BLOCKED`，未获相应操作授权用 `NOT_RUN`，线路或目标同时异常导致无法归因用 `INCONCLUSIVE`。某一步确认失败后，即便复测成功仍保留原记录。
- 如果只有一台可用，先完成它的基线、新装、身份和单节点探针。双节点动作留空并写明原因。不要把 B 的失败转移到 A 上重跑后算作 B 通过。
- 不修改受测代码、测试阈值或默认 SNI。计划范围异常、身份变化、撤销后仍可访问、事务标记无法解释、秘密可能泄露时，停止后续写操作，保留只读证据并上报。不得反复重装或重试写命令。
- 每步记 UTC、耗时、退出码、返回文档的实际状态及脱敏证据编号。Agent 输出会被记录时，所有可能含凭据的命令先重定向到独立私有目录，禁止 `set -x`、原样打印或把目录打包上传。最终只回传第 6 节的白名单文件。

## 1. T00 · 固定制品与隔离工作区

在包含本指南的受信任仓库中运行。以下片段用同一 Bash 会话。不要依赖当前分支名或 `latest`。若现场只有 Windows，可在 WSL 的原生 Linux 文件系统内复现构建。已取得相同摘要的制品时，直接从校验两个归档开始。

```bash
set -euo pipefail
umask 077
REPO=$(git rev-parse --show-toplevel)
GUIDE="$REPO/docs/operations/0.6.0-field"
REV=1cb76d57388525de1968e2ad421bf19edccb35d1
git -C "$REPO" cat-file -e "$REV^{commit}"
LAB=$(mktemp -d "$HOME/vcl-field-060.XXXXXXXX")
PRIVATE="$LAB/private"
OUT="$LAB/report"
mkdir -p "$PRIVATE" "$OUT" "$LAB/src"
export VCL_FLEET_HOME="$LAB/workspace" VCL_FLEET_LOCAL_STATE="$LAB/local"
export XDG_CONFIG_HOME="$LAB/config" XDG_STATE_HOME="$LAB/state"
unset VCL_REALITY_HOST VCL_SERVER VCL_PORT VCL_NODE_ARCHIVE VCL_PAYLOAD_MANIFEST VCL_KNOWN_HOSTS_FILE
git -C "$REPO" archive "$REV" | tar xf - -C "$LAB/src"
cd "$LAB/src"
export SOURCE_DATE_EPOCH=1795763272 PYTHONDONTWRITEBYTECODE=1
sha256sum --quiet -c release.lock
sha256sum --quiet -c vincula.sh.sha256
bash scripts/build-release.sh
bash scripts/build-controller.sh
printf "%s  %s\n" \
  98cf3f028407d204d81730512c7d41f3928cd81e0c358c04f929e456d64e477b dist/vincula-node-0.6.0.tar.gz \
  3d49e9fc890e7499c341de0d9cfaa91c09c6b64c8c9493a25ca0cd822f1301ff dist/vincula-controller-0.6.0.zip | sha256sum -c -
python3 -B scripts/check-controller-artifact.py dist/vincula-controller-0.6.0.zip
unzip -q dist/vincula-controller-0.6.0.zip -d "$LAB"
CTRL="$LAB/vincula-controller-0.6.0"
(cd "$CTRL" && sha256sum --quiet -c controller.lock)
cmp "$CTRL/payload/vincula-node-0.6.0.tar.gz" dist/vincula-node-0.6.0.tar.gz
vclf() { python3 -I -B "$CTRL/bin/vcl-fleet" "$@"; }
vclf version --json
vclf workspace init
vclf workspace verify
```

预期两个校验均为 `OK`，Controller 报 `0.6.0-dev.1`，Workspace 为 schema 2。记录环境版本。构建不一致先检查提交、换行、执行位、时间戳与压缩工具，保存差异，禁止在现场重生成锁或覆盖预期摘要。缺提交时从受信任的 `origin/codex/0.6.0` 获取。

之后进入**逐步执行**模式。下文的 `vclf` 是上面定义的函数。执行预期失败的步骤前处理好非零返回码，避免 `set -e` 提前退出丢证据。以下助手只写入私有目录，每次使用不同编号，绝不重跑失败的写请求来采集输出。

```bash
capture() {
  local tag=$1 dir rc
  shift
  dir="$PRIVATE/$tag"
  mkdir "$dir" || return 1
  date -u +%FT%TZ >"$dir/start"
  if "$@" >"$dir/stdout" 2>"$dir/stderr"; then rc=0; else rc=$?; fi
  date -u +%FT%TZ >"$dir/end"
  printf '%s\n' "$rc" >"$dir/exit"
  printf '%s rc=%s\n' "$tag" "$rc"
  return "$rc"
}
```

现场私下填写 `A_IP/B_IP`、`A_FP/B_FP`、`A_ADMIN/B_ADMIN`、`A_OBS/B_OBS`、`SB`、`PROFILES`。前两类为真实 VPS 公网 IP 和已核验的主机指纹，后两类为各自管理密钥和独立的 Ed25519 观测密钥**文件路径**。`SB` 指向已校验的本地 sing-box，`PROFILES="$PRIVATE/profiles.json"`。使用干净的操作系统会话，排除历史 `VCL_*`、假 SSH、代理环境、透明代理和旧进程。核对 UTC 和本机可用磁盘。

## 2. T01～T03 · 把线路与服务分开测

### T01 · 写入前的线路基线

固定同一工作站、同一接入网络、同一时间窗和同一授权目标。目标为支持 HEAD、GET 的公开可达 HTTPS 小文件，证书有效，GET 返回 200 和固定的 1～65536 字节正文，无跳转、鉴权、查询串和动态内容。负责人给出文件的预期 SHA-256，不能用第一次经待测代理得到的响应作为真值。请控制请求频率，并确认目标可承受每秒合计约 5 次请求。

1. 工作站直连目标，A、B 各自在 VPS 上直连同一目标。每路至少 20 次独立 GET，记录成功/总数、超时数、成功样本 p50/p95、时钟偏差。在工作站同时记录两台机器的 SSH 连接或已授权的 TCP 握手样本。允许 ICMP 时可附 20 次 ping 的 RTT 与丢包。禁 ICMP 就填缺测。TCP/443 未启动前不以连接拒绝判定线路差。
2. 两台 VPS 各自检查 `www.apple.com`、`aws.amazon.com`、`www.cisco.com` 的 DNS、TCP/443、带正确 SNI 的 TLS 与证书验证。只测这三个主机。下列命令以单个主机为例，记录各自退出码。HTTP 403/404 与 TLS 验证失败分开记录。无相关工具时记录缺测，不跳过证书校验。
3. 安装后重复工作站到 VPS 的 TCP/443 观测，并保留 T04 的端到端用户基线。普通线路的高 RTT 和偶发超时不自动构成产品缺陷，也不能据此豁免错授权、错节点、数据丢失或假成功。

```bash
h=www.apple.com
getent ahosts "$h"
timeout 8 bash -c 'exec 3<>"/dev/tcp/$1/443"' _ "$h"
timeout 12 openssl s_client -connect "$h:443" -servername "$h" \
  -verify_hostname "$h" -verify_return_error -brief </dev/null
curl -q --proxy '' --noproxy '*' --proto '=https' --head --max-time 12 \
  --silent --show-error -o /dev/null -w '%{http_code} %{time_connect} %{time_appconnect}\n' "https://$h/"
```

工作站可用下列命令采直连基线。`FIELD_URL` 和 `FIELD_SHA256` 由现场设置并导出。采样工具只读这两个值，输出不含 URL、正文或节点地址。可将同一脚本单独复制到测试 VPS 的私有临时目录做直连对照。

```bash
export FIELD_URL FIELD_SHA256
python3 -I -B "$GUIDE/sample.py" --seconds 30 --out "$OUT/direct.jsonl" >"$OUT/direct-summary.json"
```

### T02 · 安装与 observer

**先 A 后 B**。主流程两台都走同一个 Controller、默认 Apple 和 TCP/443，降低安装路径造成的干扰。示例假设 Debian/Ubuntu 受支持版本、已授权 root SSH。若仅有非 root 管理权限，记录登录账户类型及 `sudo -n` 能力，使用 `--user` 参数。遇到权限失败保留证据，不改成 root 回退。

```bash
capture install-a vclf node provision a-opt --host "$A_IP" --host-key "$A_FP" \
  --identity-file "$A_ADMIN" --observe-identity-file "$A_OBS" --server "$A_IP" --json
```

核验 A 的安装、版本、身份和 observer 成功后再执行 B。若出现 `REMOTE_READY_LOCAL_UNCOMMITTED` 或 `PARTIAL`，先确认远端安装和本地登记状态，保留原失败。已安装的实例不能再次作为空机 provision。仅在身份与主机指纹核对一致且局部修复已获授权后，考虑 `node adopt` 或单独重试同步。

```bash
capture install-b vclf node provision b-std --host "$B_IP" --host-key "$B_FP" \
  --identity-file "$B_ADMIN" --observe-identity-file "$B_OBS" --server "$B_IP" --json
capture access vclf access verify --json
capture caps-a vclf capabilities a-opt --json
capture caps-b vclf capabilities b-std --json
capture tel-a vclf telemetry a-opt --json
capture tel-b vclf telemetry b-std --json
capture batch vclf monitor --once --timeout 30 --concurrency 2 --json
```

在两台节点的受控管理终端各运行一次下列只读检查。原始输出留在现场。后续每次变更前后，至少复核事务状态、服务启动时间、配置 mtime 和用户授权。`NRestarts` 单独使用无法判定手动服务重启。

```bash
vcl version
vcl verify --json
vcl config transaction status --json
systemctl is-active sing-box.service vincula-accountd.service
systemctl show sing-box.service -p MainPID -p NRestarts -p ExecMainStartTimestampMonotonic
stat -c '%U %G %a %Y' /etc/sing-box/config.json
runuser -u sing-box -- test -r /etc/sing-box/config.json
```

核对节点 ID 唯一、实例 ID 不同、`build_id` 匹配、无待处理事务。核对 `observer-batch/v1`、`declarative-apply/v1` 和 `reconfigure/v1`，observer 不得走 root 或 admin。观察单轮批采样请求数需要独立 SSH 记录，缺记录则该项未验证。期望配置为 `root:sing-box 0640`，服务账户可读。私下对照 settings、state、sing-box 握手目标和客户端 SNI 均为 `www.apple.com`，连接地址是所在 VPS 的 IP。运行 `vcl diagnose` 记录 REALITY 自测，不向仓库粘贴诊断原文。

### T03 · 专用探针与声明式初始化

以下第一条是**直接写入**，会生成认证信息。仅用于空白测试机的专用身份引导。确保两个标签绑定不同的节点并均已可用。

```bash
capture probe-add vclf user add vcl-probe-health --nodes a-opt,b-std --json
```

从私有结果读取两份专用凭据，按[探针格式](../monitoring-runbook.md)准备 `$PROFILES`。节点键必须为 `a-opt` 与 `b-std`。`server` 填各节点对外 IP，`server_name` 填 Apple，`url` 填控制目标。Linux 权限 0600，文件必须位于 Workspace 外。无权读取专用凭据时立即停止，不复用 owner 或 Alice。

```bash
capture verify-probes vclf verify --extended --timeout 45 --probe-profiles "$PROFILES" --probe-sing-box "$SB" --json
capture init-desired vclf desired migrate --refresh --json
capture baseline-plan vclf plan --refresh --json
```

逐条核对。两个节点必须各自满足 `snapshot.data_plane_source=EXPLICIT_CONTROLLER_PROBE` 且 `snapshot.checks.data_plane.state=PASS`。本检查只证明专用探针的 HTTPS 路径。第一次初始化应保留探针身份并得到 `NOOP`。以后只做刷新，不反复初始化。出现 `UNKNOWN`、`DEGRADED`、意外用户或入口漂移时先查原因。

## 3. T04～T06 · 真实用户与双向对照

### T04 · 签发与留样

```bash
capture alice vclf desired set-user alice --nodes a-opt,b-std --json
capture bob vclf desired set-user bob --nodes a-opt,b-std --json
capture users-plan vclf plan --refresh --json
```

**每次实际下发都要独立审阅。** 在私有文件中核对 `action=APPLY`、`blocked_nodes=[]`、`changes`、`affected_instances`、`precondition`、`risk`，核实每台受影响机器上的所有用户与重启风险。首次应只有 4 个 `add_user`。后续局部变更用全量 `plan`，不要通过过滤节点掩盖范围扩大。`target` 可能包含所有受检节点，以实际动作和受影响实例为准。没有对应的维护授权就停在计划阶段。

下列是每轮通用步骤。`STEP` 用本轮唯一短名，`PID_PLAN` 必须来自刚审阅的计划。不要自动串联批准与执行。批准后读取 `approval.attempt_id`，在私有对照表中关联计划与节点操作。批准有效期 600 秒，开始下发即消耗。

```bash
capture "$STEP-approve" vclf approve "$PID_PLAN" --json
# 复核批准绑定的摘要和范围，在采样窗口内执行以下一条
capture "$STEP-apply" vclf apply "$PID_PLAN" --yes --probe-profiles "$PROFILES" --probe-sing-box "$SB" --json
# 仅在已确认成功后执行
capture "$STEP-diff" vclf diff --refresh --json
capture "$STEP-noop" vclf plan --refresh --json
```

要求 `result.status=SUCCEEDED`、每个目标回执匹配、代理验证成功、事务标记清除，复核差异为 `MATCH`，重复计划 `action=NOOP`。失败或丢回执先按第 5 节处置。若第一台提交后第二台失败，记录两台实际结果，不假定全局回退。初次成功后分别留样。

```bash
for u in alice bob; do
  for n in a-opt b-std; do
    capture "original-$u-$n" vclf user link "$u" --node "$n" --json
  done
done
```

在私有环境比较 Alice 跨节点 `user_id` 相同、每个部署独立凭据、Bob 同理。把四份真实配置分别导入外部客户端，固定四个本地 SOCKS5 监听，仅允许各自单一节点，关闭连接复用、多路复用、自动选路、故障转移和直连回退。保留四份原配置和版本，后续不能重签、重新导入或用专用探针代替原样本。对照控制目标的来源记录和节点计量确认实际走 A 或 B。不得上传来源 IP。

示例端口为 18081～18084，可换成本机空闲端口。先在空闲状态连续采 90 秒，每路每秒一次。直连对照自动加入。为验证没有串线，先在无业务时停用其中一个本地测试监听，确认仅对应一路失败，恢复后再开始基线。不要关远端服务。

```bash
sample_window() {
  local name=$1
  mkdir "$OUT/$name" || return 1
  python3 -I -B "$GUIDE/sample.py" --seconds 90 --interval 1 --timeout 5 \
    --lane alice-a=18081 --lane bob-a=18082 --lane alice-b=18083 --lane bob-b=18084 \
    --out "$OUT/$name/samples.jsonl" >"$OUT/$name/summary.json"
}
sample_window baseline
```

脚本每次新建 curl 进程，使用 SOCKS5 远端解析。仅在 GET 200 且正文摘要一致时记 `OK`。脚本退出 0 表示完成采样，需另读各路成功数。`GAP` 表示上个请求占用了后续采样槽或调度延误，不能算成功或请求失败。保留超时和首尾缺测。若四路基线不成立，先排查第 4 节，再决定是否继续。

### T05 · 限定停用、恢复与反向复测

每行独立生成新计划，按 T04 审阅、批准、下发、核对、留证。每次只执行一行。**停用后必须验证拒绝，恢复后必须用原链接验证重新可用。**

| 窗口 | `vclf desired set-user alice` 后附参数 | 全量计划唯一动作 | 稳定后的新连接 |
| --- | --- | --- | --- |
| `disable-a` | `--disable --nodes a-opt` | `disable_user` @ A | 仅 Alice@A 被拒绝 |
| `enable-a` | `--enable --nodes a-opt` | `enable_user` @ A | 四路原配置可用 |
| `disable-b` | `--disable --nodes b-std` | `disable_user` @ B | 仅 Alice@B 被拒绝 |
| `enable-b` | `--enable --nodes b-std` | `enable_user` @ B | 四路原配置可用 |

例如第一行，先改工作区并生成全量计划。

```bash
STEP=disable-a
capture "$STEP-desired" vclf desired set-user alice --disable --nodes a-opt --json
capture "$STEP-plan" vclf plan --refresh --json
```

在审阅后、实际下发前启动 `sample_window "$STEP" &` 并保存 `SAMPLE_PID=$!`。同时保持 Bob@A 和 Bob@B 各一条独立的持续传输连接，例如受控低速 HTTPS 流。记录旧会话是否断开、恢复或重连。约 20 秒后按 T04 执行批准与下发，精确标记动作开始、结束及复验 UTC。等待 `wait "$SAMPLE_PID"` 完成。若下发太慢，追加新窗口覆盖恢复后至少 30 秒，不覆盖原样本。

验收时把以下三件事分开。

- **授权**。停用后至少 3 次独立新建连接被拒绝，同时有节点禁用状态、用户凭据映射和同节点 Bob 成功对照。只有超时或本地监听死亡时不能判定停用成功。已停用后仍能新建真实代理连接，立即停止并报错。
- **影响范围**。另一台节点配置、用户、代次、服务启动时间不变。受影响实例上 Bob 的授权和凭据不变。整实例重启可能打断 Bob 的旧连接，要报告实际中断，即使计划已提示也不能写成无影响。
- **原配置与计量**。恢复时原配置直接可用。对比稳定后两次 `NOOP`，核对配置摘要、mtime、凭据和服务状态。结束测试连接后执行 `vclf sync --full --json`，核对用户归属、游标与既有日汇总。尚未结束或未同步的事件记待确认。

### T06 · 过期计划与无写入验证

基线恢复后，仅对 A 的 Alice 生成一次限定停用计划并批准，**此时不执行**。改动 Bob 的显示名使 Workspace 修订变化，再用旧计划调用 `apply`。此步骤验证拒绝路径，须在可承受意外生效的维护窗口内完成。预期 `PLAN_STALE`、退出 20、两台节点无写入。若旧计划意外生效立即停止。核实拒绝后，在本地把 Alice@A 的期望改回 `--enable`，Bob 显示名恢复到原值，再验证全量 `NOOP`。可独立验证未知节点名被拒绝、只改显示名不会启用用户或导致重启。不要手改 `fleet.json`、计划文件或审批时间。

## 4. 普通线路的判读

| 观察 | 如何报告 |
| --- | --- |
| B 在无操作时也比 A 慢，B 的两位用户同时波动 | 按 B 自己的前、中、后窗口报告。对照工作站到 B、B 到目标、A 的用户和直连。标为线路或节点待定位，不能仅据“未优化”定因 |
| 操作 A 时 B 新增失败 | 即使 B 平时丢包也保留异常。核对 B 的配置、代次、重启和同时间直连。若 B 发生了未计划写入，直接 FAIL |
| 直连、A、B 同时失败 | 先核对共同工作站、DNS 和目标服务，标明共同故障窗口。保留原结果，恢复后另开窗口 |
| 仅某个用户失败 | 校对本地监听、实际出口、授权、凭据和同节点对照，按测试期望判断。网络超时不能替代拒绝证据 |
| 只有 SSH 或 observer 失败 | 分开记录控制面和数据面。真实用户仍能访问时不得宣称代理中断，反之亦然 |

每路分别报告成功次数/实际发出次数、超时、缺测、成功请求 p95 和最长连续失败。保守中断上界为最后一次成功请求的**发起**到下一次成功的**完成**。`bracketed_failure_ms` 只列两端都有成功且中间没有空槽的失败段。`incomplete=true` 时逐段复核，未闭合的窗口不可报上界。无失败时报告采样分辨率。计划停用期按预期拒绝单列。规格中 ≤3 秒约束的是常规原地升级，本轮用户操作、入口切换及故障回退各自实测，不能据此签署升级达标。

## 5. 故障处置与可选维护窗口

### 所有阶段共用

遇到响应丢失或失败，停止下一个写操作。先从各自节点读取 `vcl config transaction status --json`，比对实例、代次、`pending_transaction`、`last_operation` 和操作 ID。常用执行码见下表。务必同时读 JSON，其他命令的退出语义可能不同。

| 执行结果 | 现场动作 |
| --- | --- |
| `PLAN_STALE` / 20 | 核对零写入和修订差异。旧审批作废，刷新后重新审阅 |
| `ROLLED_BACK` / 21 | 记录原变更失败。再次使用原客户端核验并确认标记清除 |
| `PARTIAL` / 22、超时或无回执 | 分节点核对已提交、未执行、仍待确认或需恢复。禁止重发原 apply |
| `AWAITING_CONFIRMATION` | 保持独立观测。120 秒从激活前开始，实际服务恢复另计。不要手工 confirm |
| `RECOVERY_PROBE_REQUIRED` | 先用原入口、原配置检查，再在已授权的恢复流程中执行下方命令 |
| `ROLLBACK_FAILED`、代次无法确认、无可用备份 | 保留标记和现场，停止扩展。仅在明确授权的恢复处置中使用 `vcl config transaction recover --json`，禁止删除事务目录或覆盖状态 |

```bash
capture recovery-a vclf verify-recovery a-opt --operation-id "$ATTEMPT_ID" --yes \
  --probe-profiles "$ORIGINAL_PROFILES" --probe-sing-box "$SB" --json
```

`ATTEMPT_ID` 对应批准中的 `attempt_id`，不同于计划 ID。复验命令退出 0 可同时表示成功确认了回退，读取实际 `status`。恢复后刷新差异。若原期望仍要求已失败的变更，先核对并显式撤回该期望，禁止自动再执行。

### 只有现场负责人明确授权才执行 T07～T09

一次只在 A 上做一个实验，B 保持为对照和备用。每次开始前核对四路可用、原探针可用、独立控制台、可恢复备份、无待处理事务、已声明整实例维护窗口。未获授权就提交 T00～T06，不等待。每项结束后恢复四路基线，否则停止。

- **T07 服务已起但请求失败。** 只在 A 声明临时测试成员 `trial07`，生成并审阅仅含该用户的计划。保留原探针。用一份私有副本将 A 的检查 URL 指向负责人控制、稳定对 HEAD 返回 503 的测试路径。先验证原 URL 正常。使用副本执行这一次变更，记录失败、回退和复验。副本在旧入口也会失败，可能留下 `RECOVERY_PROBE_REQUIRED`，此时用原探针走上述复验。确认临时成员未生效、原用户与计量保留，再在本地撤回临时期望并检查 `NOOP`。
- **T08 Controller 失联。** 仅在能够可靠控制确认时机时，使用独立测试进程和受控延迟目标。观察到待确认且确认尚未发出时，停止本次 apply 的本地进程。保留另一个只读终端和用户采样，不切断 SSH、不开关防火墙、不杀远端服务。核对本地定时回退、复验要求、恢复耗时。错过时机记 `INCONCLUSIVE`，不能把已提交后断开当作失联回退。不得为复现而断电。
- **T09 R-03 入口。** 先验证受控备用入口和原客户端留样。一次只用一个显式候选，先 `vclf node reconfigure a-opt --sni aws.amazon.com --refresh --json`，保存候选探针副本，审阅仅含入口变化的计划并按 T04 执行。核对客户端更新提示和真实新配置，在独立计划中显式切回 Apple，使用最初保存的客户端重测。Cisco 另做一轮。R-03 会写本地期望，取消时也要检查期望。默认目标失败时不得以备选成功覆盖。只做 DNS/TLS 检查不能标为 REALITY 通过。

独立安装器新装、断电、回退重启失败、用户永久撤销和不同构建间升级回退均不在默认范围。这两台机器无需为了补这些项目重装。未测试项写 `NOT_RUN`。

## 6. 交付给开发者

1. 运行 `cp -n "$GUIDE/REPORT.md" "$OUT/REPORT.md"`，在副本中逐项填入真实结果。保留首次失败和每次复测，异常用新编号。不确定时交付证据和问题，不代签验收。
2. 仅可提交人工审阅过的报告、采样脚本生成的 `*.jsonl` 和汇总 `*.json`、必要的脱敏事件表。凡是可能包含 IP、域名、SSH 指纹、路径、UUID、密钥、URI、令牌、凭据、完整配置或原日志的字段留在现场。专用公开候选 SNI 与本指南固定 Git/制品摘要可写入报告。**不要上传 `$LAB`、`$PRIVATE`、整个 Workspace 或屏幕录制。**
3. 将审阅后的文件放入 `docs/evidence/0.6.0/live/<UTC时间>-<短代号>/`，另建 `field/060-<短代号>` 分支。仅显式暂存已审阅文件，检查 `git diff --cached --stat`、`git diff --cached --check` 和全部已暂存内容。获准推送时将结果分支推到本仓库，回传分支、提交 SHA、报告路径和最高优先级异常。不要直接推送开发分支或主分支。无写权限时交付同结构的脱敏文件包或报告正文即可。
4. 保持现场处于已授权的终态。明确两台机器是否仍可用、原客户端能否连接、是否仍有待处理事务、是否需人工处置。不要擅自销毁测试节点、私有留样或失败证据。
