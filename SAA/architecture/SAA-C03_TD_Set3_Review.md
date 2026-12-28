# AWS SAA-C03 ｜ TD Set 3 全程复习笔记

**从哪开始读**　[原始成绩与讨论路线](#start) · [四道早期题与延伸](#early) · [读题方法和速查](#fast) · [你追问过的问题](#questions) · [逐组练习与纠错](#practice) · [原题索引](#index) · [数据分析完整专题和十道英文题](#deep)

<a id="start"></a>
## 本次成绩与讨论路线

Timed Mode Set 3 成绩页记录 **36/65，55.38%，用时 1:22:43，错 29 题**。分项为成本优化 77.78%、高性能 52.38%、弹性架构 50%、安全架构 52.94%。这些是本次练习的结果，不能直接换算认证考试分数。

这份笔记按问题还原讨论，保留有依据的原选项、追问和练习结果，技术解释已合并纠正。手头能核对 22 个有题号的错题场景，其中专线题按单独截图上的 8 保留，不能确认它是否属于该成绩页。同一题重复截图只算一次。Q49 只露出开头。未出现的原题、没有记录的选项和缺失的对话不补写成历史事实。

| 聊天进度 | 当时容易混在一起的判断 | 直接跳转 |
|---|---|---|
| Q3、11、12、16 | AI 服务输入输出、单机 SSH、磁盘容量、加密配置 | [早期四题](#early) |
| Q18、20、27 | 启动配额、机器模板、计算费与承诺费 | [EC2](#compute) |
| Q21、23 | 改 DNS 应答、改变接入路径、加速 S3 上传 | [入口](#edge) · [追问 1](#questions) |
| Q30、31 | 定位 CSV、读时过滤、直播投票推送 | [读取](#storage) · [投票](#votes) |
| 专线题、流量镜像 | 谁拥有网络、如何共享、在哪里抓包 | [专线](#dx) · [追问 4](#owner) |
| Q33、37 | 握手与路由、去程和回程、规则顺序 | [TLS](#edge) · [端口](#network) |
| Q39、41、42 | 恢复容量、文件协议、数据库迁移、流消费与元数据 | [存储](#storage) · [流](#stream) · [完整分析专题](#deep) |
| Q47、48、50 | 关联基数、权限边界、资源顺序与软件就绪 | [VPC](#network) · [IAM](#iam) · [CloudFormation](#cfn) |
| Q58、65 | 调整算力和迁移数据、临时授权和上传方式 | [Aurora](#aurora) · [上传](#upload) |

**你这轮反复遇到的坑。** 一道题里经常同时出现两个技术上成立的动作。比如增加磁盘能解眼前之急，自动扩容才减少今后的介入。把软件装好是运行任务，给 CloudFormation 回报成功是通知编排器。拿到上传授权也不会自动突破单 PUT 的限制。下面每一节都回答“所选服务完成之后，还缺哪一步”。

<a id="early"></a>
## 00　开头四道错题与衍生问题

### Q3　英语、印地语通话录音，如何自动出英文情感报告？

**当时 A，正确 D。** 第一反应把 Lex 和语音联系在一起，又把 Clarify 和分析联系在一起。先把四种数据形态写清楚，服务就能接起来。

```mermaid
flowchart TD
    A[S3 中的一段录音] --> B[Transcribe 转写]
    B --> C{转写语言是英文吗}
    C -->|否| D[Translate 翻译为英文]
    C -->|是| E[英文文本]
    D --> E
    E --> F[Comprehend 判断情感]
    F --> G[业务程序按录音 ID 保存结果]
```

同一通电话从音频变成文字，再统一语言，最后把英文文本交给自然语言处理服务。Comprehend 返回情感类别和分数，应用把它们组织成报告。新增语言时先验证各服务的语言、区域和模式支持。长录音需按输入限制分段，保留说话人和时间，否则客服的客套话可能稀释客户的不满。

| 英文动作 | 服务 | 排除逻辑 |
|---|---|---|
| speech to text / transcript | Transcribe | Polly 是把文字读出来，方向相反 |
| conversational bot / intent / slots | Lex | 接收语音也可以是为识别对话意图，题目要整段录音转写 |
| translate Hindi into English | Translate | Kendra 面向企业搜索，Rekognition 面向图像和视频 |
| sentiment / entities / key phrases | Comprehend | Clarify 面向模型偏差与解释。Detective 面向安全调查 |

**改变条件。** 如果要用户对机器人说“改签明天航班”，再追问日期和目的地，Lex 的对话状态才有价值。若只求从现有录音中得到报告，托管 API 已能串完流程，无需自己训练维护分类模型。

### Q11　家里能连其他 EC2，为什么新机器 SSH 不通？

**当时 D，题库 B。** 同一 VPC 里的其他实例正常，先查新实例 ENI 实际挂的 SG 是否允许当前家庭出口公网地址 /32 到 TCP 22。3389 通常是 Windows RDP。Data Lifecycle Manager 管快照或 AMI 生命周期，与握手无关。

```mermaid
flowchart TD
    A[家庭电脑发起 SSH] --> B{目标是否有可达路径}
    B -->|公有地址和 IGW 路径| C[核对该子网 NACL 入站 22]
    B -->|只有私有地址| D[经 VPN 或堡垒机等私网入口]
    D --> C
    C --> E[核对实例 SG 来源和 TCP 22]
    E --> F[主机防火墙与 sshd]
    F --> G[回程路由和 NACL 临时端口]
```

**为什么 D 仍值得查？** 同 VPC 不代表同子网。若只有新机器在另一子网，那里的 NACL 也可能有问题。题库让选最有针对性的检查项，题面证据不足以唯一证明根因。若已出现 Permission denied (publickey)，说明已经到了认证环节，优先查用户名、密钥和 authorized_keys。若一直超时，再按路由、过滤及服务监听定位。若不希望开放入站 22，可考虑配置好代理、实例权限和出站服务连接的 Systems Manager Session Manager。

### Q12　MySQL 存储快满，为什么手动加盘没拿分？

**当时 D，正确 A。** 手动增加 allocated storage 确实能缓解这一次。题目用 LEAST operational overhead 决胜，持续增长的 RDS MySQL 应启用 Storage Autoscaling 并给出最大存储阈值。

```mermaid
flowchart TD
    A[观察 FreeStorageSpace] --> B{空间低且满足持续时间和间隔吗}
    B -->|是| C{还有允许的扩容空间吗}
    C -->|是| D[自动增加已分配存储]
    C -->|否| E[告警并调整上限或清理数据]
    B -->|否| F[继续监控增长速度]
    D --> F
```

正常 RDS 存储自动扩容触发条件包括可用空间不超过已分配量 10%、持续至少 5 分钟，且距上次存储修改至少 6 小时或已结束存储优化，以较晚者为准。例如分配 100 GiB、还剩 9 GiB 只满足了第一个条件。它不会在数据删除后自动缩回去，短时间大量导入可能比扩容更快，仍需监控最大阈值和增长率。

| 告警或约束 | 对应动作 |
|---|---|
| running out of disk space | GB 容量问题，预留余量或配置自动增加 |
| IOPS bottleneck | 先核对 I/O 指标，Provisioned IOPS 解决每秒 I/O 需求 |
| CPU / memory pressure | 看实例规格、查询和锁。Aurora 单实例弹性另见第 11 章 |
| read traffic grows | 先确定能否把读流量发给副本，磁盘加大不等于增加读实例 |

修改默认存储引擎为 MyISAM 还会改变数据库行为，无法自动应对空间增长。记清本题是传统 RDS MySQL 的已分配存储。Aurora 集群卷、Aurora Reader 数量和 Serverless ACU 又是三个不同对象。

### Q16　EC2 应用如何保存主机名、环境变量、产品密钥和数据库密码？

**当时 B，正确 A。** Secrets Manager 能加密保存秘密。这里要求所有应用变量加密、按需读取并控制成本，没有要求自动轮换。标准参数能满足容量和吞吐时，Systems Manager Parameter Store 的 SecureString 配合 KMS 更贴合。

```mermaid
sequenceDiagram
    participant E as EC2 应用
    participant I as 实例角色
    participant P as Parameter Store
    participant K as KMS
    E->>I: SDK 获取角色临时凭证
    E->>P: 按环境路径读取并请求解密
    P->>K: 使用获准的密钥解密
    K-->>P: 返回解密结果
    P-->>E: 通过 TLS 返回参数
    E->>E: 受控缓存并连接 Aurora
```

使用 /app/prod/db/host 与 /app/prod/db/password 分开管理。题目要求全部加密就都用 SecureString。读取时需要允许相应 SSM 读取操作，使用客户管理密钥时也要让调用者具有合适的 KMS 解密权限。能看到参数名却取不到值，分别查参数路径权限、WithDecryption 和密钥授权。不要把明文写入启动日志。

| 约束改变 | 如何选 |
|---|---|
| encrypted configuration, cost-effective | Parameter Store。标准参数、较高吞吐、高级参数与 KMS 的计费要分开看 |
| automatically rotate database password | Secrets Manager 能协调轮换流程。应用也要处理缓存刷新和连接重建 |
| batch read | BatchGetSecretValue 可减少调用次数，不能据此断定秘密存储总成本最低 |
| 配置文件放加密 S3 | 能加密，但文件粒度、按参数授权、版本更新和读取逻辑需额外管理。OpsCenter 负责运维事项 |

**与 Q48 串起来。** 操作 KMS 的权限、读取参数的权限、连接数据库的网络路径和数据库本身的登录凭据，任何一处都可能失败。AccessDenied 先看调用身份与策略，连接超时看网络，数据库拒绝登录看实际密码、轮换和缓存。

<a id="fast"></a>
**复习顺序**　先用下表做判断，犹豫时点进对应章节。每章先沿图走一次请求，再看失败发生在哪一步，最后用英文题干对照表排除相近选项。题号与原选项集中在末尾。

## 读题时先划出三个信息

1. **动作作用在什么对象上？** 看到 scale 继续找宾语。number of replicas 是数量，capacity of the writer 是一台实例的计算能力。两题都可以提到 CPU。
2. **哪个条件绝对不能破坏？** 例如 existing dedicated connection、without changing the endpoint、must use SMB。违反其中一条就先排除，哪怕那个服务常用于类似场景。
3. **剩下的方案按什么比较？** MINIMIZE downtime 就比较切换时还剩几步。LEAST operational overhead 看长期要维护多少连接、脚本和同步任务。MOST cost-effective 先满足功能，再比较固定费用、数据处理费和传输费。

**做多选时，把每个选项写成一个动作。** 例如 under 15 minutes 和 capacity available under high demand 分别约束速度和可用容量。选两种取回速度仍然漏掉容量保障。碰到选项里有 and，两个动作都必须成立。

## 考前速查

| 英文线索 | 真正约束 | 优先选择 | 哪个条件会改变答案 |
|---|---|---|---|
| all resources active, unhealthy | 正常时多区都接流量 | Route 53 Weighted + 健康检查 | 备用区平时闲置才用主备 |
| different domains, same listener | 不重签已有证书 | ALB + SNI | 同一父域的一层子域可共用 wildcard |
| new AMI / launch failed | 新机配置 / 区域额度 | Launch Template 版本 / vCPU quota | 旧机更新另做 Instance Refresh |
| stopping | 看停止原因 | Hibernate 过渡期计费 | 普通 Stop 过渡期不计计算费 |
| subnet / deny IP | AZ 边界 / 拒绝顺序 | 单 AZ / NACL 小编号优先 | 路由表选最长前缀 |
| existing DX, new accounts | 复用专线 | Transit VIF + DXGW + TGW | 仅两 VPC 直连可用 Peering |
| departments, MFA | 同账号批量授权 | Group + IAM Policy | 多账号限制才考虑 SCP |
| ready before proceeding | 软件就绪 | CreationPolicy + cfn-signal | 只要求顺序看引用或 DependsOn |
| 1 TB / worldwide / 15 minutes | 大小 / 距离 / 授权 | Multipart / Transfer Acceleration / Presigned URL | 三者可组合 |
| audit, 150 MB/s | 紧急取回且要预留容量 | Expedited + Provisioned Capacity | 允许等几小时可 Standard |
| backups via file protocols | 持续挂载文件共享 | S3 File Gateway | 定时搬文件用 DataSync，迁移数据库记录用 DMS |
| read records in batches | 消费实时流 | Kinesis Data Streams + Lambda | 持续投递到 S3 用 Firehose |
| RCU, live rankings | 弹性读取与订阅 | DynamoDB + AppSync | 窗口计算另看 Flink |
| compatible engine, minimal downtime | 保留 Aurora 集群 | 新增 Serverless reader 后切换 | 独立目标库持续同步才考虑 DMS |

**主题导航**　[入口](#edge) · [计算](#compute) · [子网](#network) · [混合网络](#dx) · [身份](#iam) · [部署](#cfn) · [上传](#upload) · [备份与读取](#storage) · [流分析](#stream) · [投票](#votes) · [Aurora](#aurora) · [错题索引](#index)

**按请求走一遍**　用户打开网站 → 入口选区域与证书 → 子网判断能否到达 → 计算层补机。用户提交视频 → 身份校验 → 分片直传 → 归档与恢复。排查 503 → 日志进流 → 实时统计与历史查询。这些路径用于串联考点，各题的公司架构相互独立。

## 用同一个故障串起整套知识

假设抢购网站出现 503。先确定错误出现在哪一层，随后再选择扩容或修复方式。下面是诊断分支，各分支可以同时发生。

```mermaid
flowchart TD
    A[用户访问抢购站点] --> B{收到 HTTP 响应了吗}
    B -->|没有| C[检查 DNS、TCP 路由和 TLS]
    B -->|收到 503| D{ALB 日志中有目标状态码吗}
    D -->|没有| E[查监听规则及目标是否注册可用]
    D -->|目标返回 503| F[按请求 ID 查应用日志]
    E --> G[查 ASG 启动活动和初始化结果]
    F --> H{哪一层先饱和}
    H -->|应用| I[看并发、队列和实例容量]
    H -->|数据库| J[区分连接、读压力和写压力]
```

已收到 HTTPS 503，说明这次请求已完成了某次 TLS 握手。若 ALB 访问日志里 target_status_code 是 503，表示目标确实返回了这个状态。若是横线，说明没有拿到目标响应，需结合转发动作和目标注册状态查证。看到 503 不能直接断定要加 EC2。题目若问如何分析日志，答案还要转向第 09 章的数据链路。

<a id="edge"></a>
## 01　用户访问多域名网站，谁决定区域、证书和后端？

```mermaid
sequenceDiagram
    participant U as Browser
    participant D as Route 53
    participant L as Regional ALB
    participant T as Target Group
    U->>D: DNS 查询站点域名
    D-->>U: 按健康与权重返回区域入口
    U->>L: TLS ClientHello 携带 SNI
    L-->>U: 返回匹配证书
    U->>L: HTTPS 请求携带 Host
    L->>T: 按 Host 规则选择健康目标
    T-->>L: 应用响应
    L-->>U: 返回页面
```

**DNS 层。** 假设 Sydney 和 Tokyo 权重都是 50，且各自配置健康检查或适用的 Alias 目标健康评估。两边健康时均可被选中，权重影响 DNS 应答比例，客户端缓存会使实际请求量偏离 50/50。Sydney 故障且 Tokyo 健康时，新查询选 Tokyo。旧 DNS 缓存和已有连接不会瞬间迁移。所有目标均不健康时不能假设 Route 53 一定返回空答案。

| 题目约束 | 选型理由 |
|---|---|
| all resources available most of the time | Active-Active。题中 Weighted 合适，Latency 配合健康检查也可实现双活 |
| primary and standby | Active-Passive。即便有多个备用资源，平时也不承担正常流量 |
| static entry IP, fast regional failover | Global Accelerator 用固定入口 IP，按健康状态和流量策略选择区域，业务流经加速网络 |

**TLS 层。** 访问 manila.example.com 与 cebu.example.com 可共用一张 *.example.com。它不覆盖 example.com、a.b.example.com 或其他独立域名。只有这一张合适的默认证书时，浏览器仍可发送 SNI，ALB 无需在多张证书中挑选。解密后照常按 Host 分发到不同 Target Group。

**SAN 是证书里列出的名称，SNI 是客户端握手时传的名称。** 一张证书可以同时有多个 SAN 和通配符。改变证书覆盖的名称列表要重签。新增独立站点时，给同一 HTTPS listener 添加新证书即可保留旧证书。新域名仍需证明控制权。无匹配或客户端不提供 SNI 时返回默认证书，浏览器可能报告域名不匹配。证书报错先查 listener，页面进错站查 Host rule，区域选错查 DNS 健康与缓存。

### 把一个域名拆成三个独立决定

假设两家旅行品牌共享一个 ALB。请求到达时先做 TLS 握手，客户端在 ClientHello 带上 Server Name Indication（SNI）。此时 HTTP 请求还没有解密，ALB 必须先选证书。握手完成后才读取 Host 和 Path。于是证书选对了，页面仍然可能进错服务。

| 看到的英文 | 先锁定哪一步 | 如何排除 |
|---|---|---|
| same IP, multiple certificates | 同一 HTTPS listener 的证书列表 + SNI | Host rule 处理得太晚，无法修复证书不匹配 |
| /booking 与 /payment，同一域名 | Path-based routing | 域名相同，新增证书不改变路径分发 |
| existing certificate must remain unchanged | 新域名单独申请证书并加入 listener | 改旧证书 SAN 列表会引入重签工作 |
| lowest latency vs percentage rollout | 前者 Latency，后者 Weighted | 健康检查负责剔除故障目标，不决定正常时的流量比例 |

**代价与边界。** 双活可以利用两地容量，也要求两地应用和数据都能服务。若两个区域都依赖 Sydney 唯一的写库，Sydney 整区中断后 Tokyo 能接请求却无法完成付款。只有 DNS 切换无法兑现业务级容灾。主备平时可减少备用计算资源，代价是接管时可能还要扩容或提升数据库。

<a id="compute"></a>
## 02　扩容失败、AMI 更新与停机费用

```mermaid
flowchart TD
    A[ASG 需要补机] --> B[读取指定的 Launch Template 版本]
    B --> C{区域对应 vCPU 配额够吗}
    C -->|否| D[检查 Scaling activities 并申请增额]
    C -->|是| E[EC2 按 AMI 启动并初始化]
    E --> F{目标健康检查}
    F -->|通过| G[ALB 开始转发]
    F -->|失败| H[检查启动脚本和健康检查路径]
```

**Launch Template 决定怎么启动，Target Group 决定请求发给谁。** 模板版本里有 AMI、实例类型、安全组和卷配置。新建模板可行。实际也能给原模板创建新版本，再让 ASG 使用该版本。若固定引用 v1，单独发布 v2 不会切换。已有实例保留原镜像，想分批替换用 Instance Refresh。ALB 会绕开不健康目标，ASG 要启用 ELB 健康检查才能据此替换实例。

**容量判断。** 12 台每台 2 vCPU 需要 24 vCPU。若对应区域、对应 On-Demand 实例类别只剩 16，换同区域 AZ 不会增加额度。查看具体错误，配额不足申请增额，InsufficientInstanceCapacity 才考虑换 AZ 或实例类型。不要背每个 AZ 固定 20 台。

| 生命周期 | On-Demand 实例计算费 | 原因 |
|---|---|---|
| pending | 不收 | 准备启动 |
| running | 收 | 包括普通重启期间 |
| stopping，普通 Stop | 不收 | Spot 普通停止也不能据此选计费 |
| stopping，Hibernate | 收 | 正在把内存状态写入加密的根 EBS 卷 |
| stopped | 不收 | 持久 EBS 卷仍收费 |
| shutting-down / terminated | 不收 | 留存卷、快照等另算 |

**两笔账分开记。** 实例使用费看状态，也要考虑最低计费时长。Reserved Instances 与 Savings Plans 是合同承诺，停机或终止不会自动撤销承诺。全预付时可能没有新增小时账单，原先已付款也不会因终止实例而自动退回。

### 先判断扩容卡在哪个阶段

假设期望容量从 4 提到 8。期望值已经是 8、实际只有 4，查启动活动、实例规格、配额和子网剩余 IP。若有 8 台 running、仅 4 台 healthy，继续加容量容易重复同一个初始化错误，先看用户数据脚本、健康检查端口和应用依赖。若 8 台都健康但等待数据库连接，先确认连接池和数据库压力。

| 题干线索 | 机制 | 权衡 |
|---|---|---|
| maintain average CPU at 50% | Target tracking 自动调整期望容量 | 适合随实例增加而下降的指标，累计请求总量通常不适合 |
| larger breach, add more instances | Step scaling 按越界程度分档 | 对突发可给出更大步长，阈值和步长需要调优 |
| fixed adjustment then cooldown | Simple scaling 一次调整后等待冷却 | 简单，连续突增时反应可能慢 |
| every Friday before sale | Scheduled scaling 提前调容量 | 有固定日历时可覆盖启动延迟，额外容量会提前收费 |
| replace existing instances in batches | Instance Refresh 分批替换 | 先确认新版本启动正常，再逐步淘汰旧实例 |

**三个计时器。** Health check grace period 避免刚启动就因应用未就绪而被过早替换。Instance warmup 让动态扩容考虑新实例尚未稳定的阶段。Cooldown 主要约束简单扩缩容动作的间隔。它们都不能验证 SQL 已经能执行查询。

<a id="network"></a>
## 03　一条 HTTPS 请求怎样穿过 VPC？

```mermaid
flowchart TD
    subgraph VPC
      subgraph AZ_A
        A[Private A] -->|默认路由 A| N1[Public NAT A]
      end
      subgraph AZ_B
        B[Private B] -->|默认路由 B| N2[Public NAT B]
      end
      N1 -->|公有子网路由| I[Internet Gateway]
      N2 -->|公有子网路由| I
    end
    I --> Web[外部 HTTPS 服务]
```

**作用域。** 一个 AWS Account 可以拥有多个 VPC。VPC 在一个 Region 内跨 AZ，每个 Subnet 只在一个 AZ。一个 AZ 能放多个子网。ENI 是虚拟网卡，属于一个子网。EBS 卷和 EC2 也有 AZ 归属。Subnet CIDR 必须在 VPC 的地址段内，同一 VPC 的子网不能重叠。

| 对象 | 关联方向 | 决策规则 |
|---|---|---|
| Route Table | 每子网一张，多子网可共享 | 按目标地址最长前缀匹配 |
| Network ACL | 每子网一个，多个子网可共享 | 入出分开，编号小的先匹配，命中即停 |
| Security Group | ENI 可挂多个，组也可复用 | 仅 Allow，取并集，有状态放行回包 |

**Main 与 Custom。** 新子网未显式关联就用 Main。Main 可以改，名称不代表它是公有还是私有。截图里子网 1 有到 IGW 的默认路由，属于公有子网，EC2 直接 IPv4 上网还需公网地址。子网 2 只有 local，属于隔离子网。子网 3 默认指向 VGW，流量去企业网络，能否上网由后续路径决定。私有实例可经公有 NAT 出网，EIP 在 NAT 上。

**两张私有路由表的原因。** 图中采用每 AZ 一个 zonal NAT。A 和 B 的默认目标不同，所以各有一张表。两个公有子网同指 IGW，可共用一张。不能在同一张表用两条相同的静态 0.0.0.0/0 分别指向两个 NAT，让 VPC 按来源 AZ 自动选路。

| 同一张表中的目标 | 下一跳 | 命中例子 |
|---|---|---|
| 192.168.1.50/32 | ENI | 192.168.1.50 |
| 192.168.1.0/24 | VPC Peering | 192.168.1.51 |
| 192.168.0.0/16 | TGW | 192.168.2.50 |
| 0.0.0.0/0 | NAT | 8.8.8.8 |

**规则顺序。** 100 放行全部 IPv4，101 拒绝一个 /32 的 TCP 4000。即使目的端口是 4000，也先命中 100。要拦截就把拒绝放在例如 90。只证明 NACL 入站放行，不能证明外网能直接访问私有 EC2。截图末尾声称 101 先拒绝的文字与规则表矛盾。

### 443 和 5300 到底开在哪边？

假设 TCP 客户端选了临时端口 5300，服务端监听 443，流量跨子网边界。每个方向的 NACL 规则都看该包的**目的端口**。

```mermaid
sequenceDiagram
    participant C as Client
    participant N as Server subnet NACL
    participant S as EC2 HTTPS server
    C->>N: 5300 发往 443
    N->>S: Inbound 允许 443
    S->>N: 443 回到 5300
    N->>C: Outbound 允许 5300
```

| EC2 角色 | 本子网 NACL 入站 | 本子网 NACL 出站 | SG 需要主动放行 |
|---|---|---|---|
| HTTPS 服务端 | 443 | 客户端临时端口 | 入站 443 |
| HTTPS 客户端 | 本机临时端口 | 443 | 出站 443 |
| 两种角色都承担 | 两类端口 | 两类端口 | 入站 443 和出站 443 |

5300 是举例，实际按客户端系统和 NAT 的临时端口范围配置。双向都要考虑回包的是 NACL。排查超时先看去回程路由，再看 NACL、SG 和服务监听。Flow Logs 看连接元数据及 ACCEPT/REJECT，Traffic Mirroring 从受支持的 ENI 复制筛选后的数据包给分析设备，适合深度检查，镜像本身不会阻断流量或自动解密 TLS。

**IPv4 计算。** VPC 与普通子网允许 /16 到 /28。普通子网可用数为 2^(32−前缀长度) − 5，每个子网各减一次。前四个和最后一个保留。/28 有 11 个可用，/27 有 27 个，28 台各需一个地址就得选 /26 的 59 个。一个 /24 有 251 个，拆成两个 /25 共 246 个。

### 如何区分路由问题、过滤问题与抓包需求

以 10.0.1.8 访问外部 API 为例。先确定发包端所在子网的路由表，再找实际目的 IP 的最长匹配。下一跳是 NAT 时，还要检查 NAT 所在公有子网的路由表能否到 IGW。安全组限制此 ENI 可以主动发起什么连接，NACL 在各子网边界独立检查每个方向。排查时逐层验证，这个顺序不是数据包在 AWS 内部的实现顺序。

| 只改一个条件 | 直接后果 |
|---|---|
| 把拒绝规则从 101 移到 90 | 只拦指定来源的 TCP 4000。该 IP 访问 443 仍命中 100 |
| SG 删除所有出站规则，入站允许 443 | 对已跟踪入站连接的响应仍可返回，主动访问外部 API 受限 |
| 回包被子网 NACL 拒绝 | SG 的有状态放行无法绕过 NACL。客户端可能只看到超时 |
| 只需来源、目的、端口、字节、拒绝结果 | 先看 VPC Flow Logs，REJECT 本身通常不足以定位具体哪条规则 |
| 需要 packet payload 或第三方 IDS | Traffic Mirroring 设源 ENI、过滤器、目标和会话，考虑复制带宽与分析费用 |

**容易误读的 default。** VPC 自带默认 NACL 初始放行进出流量，自建 NACL 初始拒绝进出。新建普通 SG 初始无入站许可、通常允许全部出站。VPC 自带的默认 SG 初始允许来自同组资源的入站。看到 default 先找它修饰的是哪种资源。

<a id="dx"></a>
## 04　新账号怎样复用现有专线访问本地 AD 和 DNS？

```mermaid
flowchart TD
    A[账号 A 的 VPC] --> T[共享 Transit Gateway]
    B[账号 B 的 VPC] --> T
    T --> G[Direct Connect Gateway]
    G --> V[Transit VIF]
    V --> D[现有 Direct Connect 专线]
    D --> O[本地路由器]
    O --> S[企业 DNS 和 Active Directory]
```

**所有权和使用权。** 网络账号创建 Transit Gateway（TGW），拥有它并管理其路由表。通过 AWS Resource Access Manager（RAM）共享后，业务账号可以把自己的 VPC 接入，原 VPC 和 TGW 的所有权都不转移。每次增加账号，只需接入相应 VPC 并配置路由，无需每个账号都租新专线。

**一次查询。** 业务 VPC 通过 Route 53 Resolver outbound endpoint 和转发规则把企业域名查询发给本地 DNS。数据包经 TGW、DX Gateway 和现有专线到本地，响应依赖本地回程路由。网络连通后还要配 DNS。若 IP 直连正常但域名失败，优先查规则、VPC 关联、DNS 端口及回程。反向由本地查 AWS 私有域名时考虑 inbound endpoint。

| 约束 | 判断 |
|---|---|
| existing dedicated link + many VPCs | 复用 DX，Transit VIF 接 DXGW，再关联 TGW |
| VPC A 经 Peering 借 VPC B 的 DX | 不支持这种传递访问。Peering 本身也不能关联 DXGW |
| VPN CloudHub | 适合多个远端站点互联，单独新增公网 VPN 不满足复用专线要求 |

截图里的 Public VIF + IPsec 是另一种叠加 VPN 的做法。这里按正确选项画原生 Transit VIF 路径。若直连少量 VPC 且无需中转，可评估 DXGW 与 VGW 的组合，不能由本题推导 TGW 永远最便宜。

### 为什么网络打通了，域名仍然不通？

```mermaid
sequenceDiagram
    participant E as EC2
    participant R as VPC Resolver
    participant O as Outbound endpoint
    participant D as On-prem DNS
    E->>R: 查询 db.corp.example
    R->>O: 匹配企业域转发规则
    O->>D: 经现有专线查询
    D-->>E: 经 Resolver 链路返回私有 IP
    E->>E: 按返回地址另建业务连接
```

DNS 先给 IP，应用再用这个 IP 建连接。DNS 查得到但连不上时查业务端口和双向路由。跨 VPC 能按 IP 互通，也不会自动共享 Route 53 私有托管区。若域名由 AWS 私有托管区管理，需要关联使用它的 VPC 或设计相应解析路径。

| 题干怎样变化 | 首选方向与代价 |
|---|---|
| two VPCs, direct connectivity | Peering 简单，但没有传递路由。全网互联 n 个 VPC 可能需要 n(n−1)/2 条对等连接 |
| centrally control routing across accounts | TGW 集中控制路由，可用不同路由表隔离生产与开发。要考虑 attachment 和数据处理费用 |
| access only one service | PrivateLink 通过 Interface Endpoint 暴露特定服务，适合不希望打通整张网络的场景 |
| share subnets | VPC 所有者共享子网，参与账号在共享子网部署自己的资源。这与共享 TGW 后各自保留独立 VPC 的边界不同 |

**VIF 是专线上的逻辑接口。** Private VIF 常接 VGW 或经 DXGW 接 VGW，Transit VIF 经 DXGW 接 TGW，Public VIF 用于 AWS 公有服务前缀。复用一条 DX 能降低新增账号的边际运维量，单条线路本身仍是潜在故障点。

<a id="iam"></a>
## 05　同账号分部门授权与跨账号扮演角色

```mermaid
flowchart TD
    U[新员工 IAM User] -->|加入| G[部门 Group]
    G --> P[只读授权和 MFA 条件]
    P --> D{本次请求满足条件吗}
    D -->|否| X[拒绝业务访问]
    D -->|是| R[在授权范围内读取]
    U -->|另有 AssumeRole 权限时| STS[AWS STS]
    T[目标 Role 的 Trust Policy] -->|信任检查| STS
    STS --> C[返回角色临时凭证]
```

**题设是已有 IAM Users。** 每部门一个组，组上挂最小只读权限及 MFA 限制。新员工加入组即可继承权限。MFA 条件检查请求上下文，仅登记设备仍可能没用 MFA。常见写法在显式 Deny 中使用 BoolIfExists 检查 aws:MultiFactorAuthPresent 为 false 或缺失。保留注册设备和取得 MFA 会话所需的入口。生产中还要区分人员、自动化和联邦身份，避免一条规则误封。

| 谁管什么 | 可关联对象 | 易混项 |
|---|---|---|
| Identity policy 授权或拒绝 | User、Group、Role | Group 不能直接挂 Role，也不能充当受信任 Principal |
| Permissions boundary 限制身份策略的上限 | User、Role | 给开发者创建的角色设上限，不能单独授权 |
| Service Control Policy 限制成员账号 | 组织根、OU、账号 | 不能挂 IAM User，无 Trust Relationship |
| Trust policy 决定谁能扮演 | 目标 Role | 角色能读哪些资源由权限策略等决定 |

**跨账号 A → B。** A 的开发者获准对 B 的角色调用 sts:AssumeRole，B 的信任策略接受 A 的主体。STS 返回短期凭证。用这组凭证发请求时按 B 的角色会话评估，原开发者权限不会叠加。原凭证仍有效时可切回。只考虑身份策略、已配置的 boundary 和适用 SCP 时取允许范围交集，显式拒绝优先。另有资源策略时须按主体和账号重新判断。

### 用一次真实权限判断串起策略

假设开发者组允许 GetObject 和 PutObject，用户的 boundary 只允许 GetObject，适用 SCP 没有进一步限制。访问同账号普通对象，且没有其他授权路径时，MFA 满足后能读不能写。若组策略显式拒绝未通过 MFA 的业务请求，另加一个允许读取的组也不能把这次读取救回来。

| 题干中最有区分度的词 | 实际动作 | 排除哪个常见答案 |
|---|---|---|
| frequently added by department | 新人加入配好权限的组 | 每个人一个角色，生命周期管理成本高 |
| developers create roles, maximum permissions | 创建角色时强制指定批准的 boundary，并限制移除或篡改它 | 仅给开发者本人加 boundary 不会自动传给他创建的所有角色 |
| even administrators in member accounts | 在 OU 对受管账号施加 SCP 限制 | 只改某个管理员组无法约束其他角色 |
| who may assume vs what can they do | 前者看目标角色信任策略，后者看会话权限 | 把允许读 S3 写入信任策略无法获得读权限 |

**从登录到资源访问。** 员工跨账号统一登录还可用 IAM Identity Center，把目录组和 permission set 分配到目标账号。应用用户登录常用 Cognito User Pool。两者面对的人群和授权目标不同。看到 authenticated users 还要问他们接下来是管理 AWS 账号、调用业务 API，还是只上传一次文件。

<a id="cfn"></a>
## 06　EC2 已启动，为什么 SharePoint 还连不上 SQL Server？

```mermaid
sequenceDiagram
    participant C as CloudFormation
    participant D as SQL Server EC2
    participant A as SharePoint EC2
    C->>D: 启动实例并等待 CreationPolicy
    D->>D: User Data 调用 cfn-init 安装和配置
    D->>D: 测试数据库接受连接
    alt 检查通过
        D-->>C: cfn-signal SUCCESS
        C->>A: SQL 资源完成后创建依赖方
    else 失败或超时
        C->>C: 资源失败，默认回滚
    end
```

**先找依赖，再定义完成。** AD 域服务就绪后 SQL Server 才能完成依赖域的配置，SharePoint 又依赖 SQL。用资源引用或 DependsOn 建立顺序。仅等待 EC2 创建，SQL 可能还在安装，应用会看到 Connection refused。给 SQL 资源设置 CreationPolicy，例如 Count 为 1、Timeout 为 PT15M。脚本实际检查连接后再报告结果。若只设等待信号而 SharePoint 没有依赖 SQL，二者仍可能并行创建。

| 关键词 | 工具与边界 |
|---|---|
| reference another resource | 同模板 !Ref、!GetAtt 或 !Sub 引用资源可形成隐式依赖。EC2 已引用 SG 时无需再写 DependsOn |
| only after, no implicit reference | DependsOn，例如先创建 NAT Gateway |
| install / signal / watch metadata | cfn-init 执行初始化，cfn-signal 回报结果，cfn-hup 监听元数据变更，cfn-get-metadata 读取元数据 |
| creation / rolling update | CreationPolicy 定义创建完成条件，UpdatePolicy 控制支持资源的更新，例如 ASG 滚动更新 |
| delete stack / replacement | DeletionPolicy 控制删除栈或移除资源时的处置，UpdateReplacePolicy 管更新替换下来的旧实体 |
| external completion | WaitCondition 可协调外部步骤。支持 CreationPolicy 的 EC2 场景优先直接等信号 |

失败时先查 Stack Events 有无信号，再查初始化日志、退出码、实例能否访问 CloudFormation API。延长超时只能解决初始化确实太慢的情况。

### 修改哪一处，才会改变创建顺序？

下面是同一模板中的关键片段，省略镜像、网络和回报信号的启动脚本，不能单独部署。SQLServer 上的策略规定何时完成，SharePoint 上的依赖规定谁等它。

```yaml
Resources:
  SQLServer:
    Type: AWS::EC2::Instance
    CreationPolicy:
      ResourceSignal:
        Count: 1
        Timeout: PT15M
  SharePoint:
    Type: AWS::EC2::Instance
    DependsOn: SQLServer
```

| 变更 | 能观察到的结果 |
|---|---|
| 删除 DependsOn，且两台机器无其他引用 | SharePoint 可能先开始安装，即使 SQLServer 仍在等信号 |
| 删除 CreationPolicy，只保留 DependsOn | 等到了资源创建完成，依然可能碰到 SQL 安装未结束 |
| 两者都保留，却在下载安装包后就发 SUCCESS | 编排逻辑严格执行了错误的就绪定义，应用仍会连不上 |
| 已经有 !GetAtt SQLServer.PrivateIp | 形成隐式依赖，额外 DependsOn 通常冗余。就绪信号仍有意义 |

**做题顺序。** 先找模板有没有引用，再找题目要求资源存在还是服务可用，最后分清创建、更新和删除。保留旧数据库并不等于把新写入同步过去，Retain 只决定旧资源留下来，费用继续产生。

<a id="upload"></a>
## 07　全球用户如何把 1 TB 文件直传私有 S3？

```mermaid
sequenceDiagram
    participant U as Browser
    participant B as API Gateway 与 Lambda
    participant E as S3 Accelerate 边缘入口
    participant S as S3
    U->>B: 用登录令牌申请上传
    B->>S: CreateMultipartUpload
    S-->>B: UploadId
    B-->>U: 各分片的预签名 URL
    U->>E: 并行 PUT 分片
    E->>S: 优化路径传输
    S-->>U: 各分片返回 ETag
    U->>B: 提交 PartNumber 与 ETag
    B->>S: CompleteMultipartUpload
    S-->>B: 单个对象可用
```

**把三个条件拆开。** 1 TB 超过单次 PUT 的 5 GB，选 Multipart Upload。全球用户到单一远端桶，选 Transfer Acceleration，启用后用加速端点签名和上传。用户无 AWS 密钥、只许传指定对象，选 Presigned URL。文件字节绕过应用后端。OAC 约束 CloudFront 对源站的访问，不能解决单次 PUT 上限或上传距离。

| 决策点 | 复习结论 |
|---|---|
| 100 MB 与 5 GB | 前者是建议分片的量级，后者是单 PUT 上限。SDK 可替你分片 |
| 5 TB 与 50 TB | TD 截图沿用旧单对象上限。AWS 上传指南现写 50 TB，配额表精确值 48.8 TiB |
| 10,000 parts | 每片 5 MiB 到 5 GiB，最后一片可更小。1 TiB 用 128 MiB 每片，共 8192 片 |
| interrupted upload | 保存 UploadId、分片编号及 ETag，重传失败片。完成后得到一个对象 |
| abandoned uploads | 未完成分片继续收费。Lifecycle 的 AbortIncompleteMultipartUpload 可设启动后 7 天清理，7 天是示例，不会删除已完成对象 |

**15 分钟到底限制什么？** 10:00 后端用角色凭证为指定 key 的 PUT 签名，expiresIn 为 900 秒。10:14 发起且验证通过的请求可以继续。10:16 新请求或重试须重新签名。多分片每个 PUT 独立验证，可以为未完成的片重新签名。角色凭证提前到期会缩短 URL 有效期。

**JWT、预签名 URL 和临时凭证。** JWT 向应用证明登录身份。后端先检查对象归属，再给出签名 URL。它能包含访问密钥标识和临时令牌参数，不暴露 Secret Access Key，持有者不能靠它为其他操作重新签名。URL 泄露后别人可在有效期内复用，普通 PUT 也可能覆盖同名对象。需要客户端按角色权限自行访问多个 AWS 资源时，可用 Cognito Identity Pool 获取临时凭证。User Pool 管用户登录和令牌。

### 从 Node.js 后端的职责判断上传架构

以用户 123 上传视频为例。后端验证 JWT 后，自己决定对象路径 users/123/video.mp4，记录 UploadId 和用户的关系。给每片签发对应 UploadId 和 PartNumber 的 PUT URL。前端把签名 URL 当作短时通行证，直接发送二进制内容。最后后端再次核对归属，按片号提交 ETag 列表。这样后端主要处理小请求，文件越大，绕开后端转发的收益越明显。

| 新约束 | 应改变什么 | 保持什么 |
|---|---|---|
| 1 TB 文件换成 2 MB 头像 | 可用单次预签名 PUT | 私有桶、登录验证、按用户限制 key |
| 全球用户变为同一区域内的服务 | 先测普通端点，未必值得付加速费 | 大文件照样分片 |
| 第 73 片网络超时 | 保留 UploadId，重新上传该片，必要时重新签 URL | 已确认的分片无需全传 |
| 需要浏览器跨域读取 ETag | 设置 S3 CORS 允许对应来源、方法，暴露 ETag 响应头 | CORS 不授予 S3 权限，签名仍要有效 |
| 要求链接只能使用一次 | 增加应用侧控制和条件写入等约束 | 到期时间独自无法保证一次性使用 |

**两个方向不要混记。** 全球用户写到单个桶，优先看 Transfer Acceleration。全球用户反复读取相同静态内容，CloudFront 可利用缓存。若还要求不能绕过分发访问桶，再看 OAC 和 bucket policy。缓存命中率、距离和请求方向比 worldwide 这个词更有判断力。

<a id="storage"></a>
## 08　备份文件、迁移数据库、归档取回与按需读取

```mermaid
flowchart TD
    A[本地数据库生成备份文件] -->|NFS 或 SMB| B[S3 File Gateway]
    B -->|异步上传| C[S3 热数据]
    C -->|生命周期转换| D[Glacier Flexible Retrieval]
    D -->|RestoreObject| E[临时可读副本]
    C -->|活跃文件读取| F[文件共享或对象 API]
    E -->|恢复完成后读取| F
```

**看备份的交付方式。** 数据库已经生成 .bak 文件，应用希望像用共享目录那样持续存取。S3 File Gateway 暴露 NFS/SMB，缓存热点文件并把数据写成 S3 对象。要快速恢复，保留足够热数据并确认上传完成。归档后的对象先恢复再读，不能把网关缓存当成全量恢复保证。

| 条件变化 | 改选与原因 |
|---|---|
| 挂载磁盘，块级 I/O | Volume Gateway 通过 iSCSI 提供块设备，后台数据不能直接当普通 S3 对象 GET |
| 原有磁带备份软件 | Tape Gateway 模拟虚拟磁带库 |
| 百万文件，定时增量搬运和验证 | DataSync 负责传输任务，不提供持续挂载入口 |
| 数据库仍在写，要把记录同步到独立目标库 | DMS 全量加载 + CDC 捕获增量，异构引擎还要评估结构转换 |

**将速度和容量分开选。** 对 S3 Glacier Flexible Retrieval，Expedited 常见小对象约 1–5 分钟，Standard 通常 3–5 小时，Bulk 通常 5–12 小时。题目给出突击审计和 150 MB/s，再加 Provisioned Capacity。每单位每 5 分钟至少支持 3 次加急取回，吞吐最高 150 MB/s。它预留的是加急请求能力，不承诺任意大小数据都能在 15 分钟内下载完。若业务真有硬性时限，应按数据量和并发验证，必要时保留即时可读副本。Deep Archive 不支持 Expedited。

### GET 一个 CSV，如何只返回需要的行？

```mermaid
sequenceDiagram
    participant A as Web App
    participant L as Object Lambda Access Point
    participant F as Lambda
    participant S as S3
    A->>L: GET 指定对象
    L->>F: 传入请求和读取 URL
    F->>S: 读取源 CSV
    F->>F: 过滤列或行
    F-->>L: 写入转换后的响应
    L-->>A: 仅返回需要的数据
```

Bucket 和完整 Key（例如 reports/dec.csv）定位当前对象，指定历史版本再加 VersionId。Tags 可分类，Metadata 可描述文件或辅助业务逻辑，两者不能替代 Key。客户端只下载结果，Lambda 仍可能要扫描整个源对象。生产选型注意 AWS 自 2025-11-07 起把 S3 Object Lambda 限于原有使用客户和部分 APN 合作伙伴。新应用可按场景选择后端流式过滤或 Athena 查询 S3 数据集。
### 同一份备份在三个时间点的决策

假设企业数据库每晚输出一个备份文件。当天运维要按共享路径找回，保留在可直接读取的 S3 存储类。三个月后只需偶尔审计，若能等数小时可通过生命周期转到 Flexible Retrieval。若合规要求任何时刻立即随机读取，就应评估 Glacier Instant Retrieval 等即时读取存储类，同时计算取回费用和最低存储期。

| 出题人改变的词 | 决策原因 |
|---|---|
| live database, minimal downtime | 从数据库日志捕获变更，先全量再追增量，切换前确认延迟与一致性 |
| database backup files, mount | 应用处理的是文件。File Gateway 让现有 NFS/SMB 工作流继续使用 |
| recurring transfer, verify integrity | 文件需要按计划复制和验证，DataSync 的任务模型更合适 |
| restore within minutes, guaranteed expedited capacity | 指定加急层级，同时购买容量。只取部分字节不能预留服务能力 |

**用数字验证承诺。** 假设必须在 15 分钟内把全部 200 GB 数据传到审计机。即使始终跑满 150 MB/s，900 秒也只能传约 135 GB，还未计算恢复等待和其他瓶颈。原题说的是取回容量与数据可用时间。题干如果改成下载完成，就必须重新算，不能照搬答案。

<a id="stream"></a>
## 09　从 503 日志到实时指标和历史 SQL

```mermaid
flowchart TD
    APP[应用日志] --> K[Kinesis Data Streams]
    K -->|分批消费| L[Lambda]
    K -->|窗口统计| F[Managed Service for Apache Flink]
    F --> O[OpenSearch 索引]
    O --> V[Dashboards]
    K --> H[Amazon Data Firehose]
    H --> S[S3 Data Lake]
    S -->|发现结构与分区| G[Glue Crawler]
    G --> C[Glue Data Catalog]
    C -.表定义.-> A[Athena]
    C -.外部表定义.-> R[Redshift Spectrum]
    A -->|读取文件| S
    R -->|读取文件| S
```

**题目结尾的 read records in batches 决定答案。** 日志进入 Kinesis Data Streams，Lambda 事件源映射从 shard 取一批记录调用函数。类比 Kafka 的批量消费，实时流也能分批处理，一批甚至可以只有一条。函数失败可能触发重复处理，按 eventId 做幂等，观察 IteratorAge 判断消费是否落后。收集日志能帮助分析 503，不能直接恢复 EC2 容量。同时检查 ALB 健康目标、应用响应与 ASG 扩容活动。

| 如果要求改成 | 如何改架构 |
|---|---|
| 持续缓冲并交付到 S3 | Firehose 可调用 Lambda 转换一批数据，Lambda 返回结果给 Firehose，后者负责投递。与 Lambda 作为 Kinesis 消费者不同 |
| 过去 5 分钟按 API 统计错误率 | Flink 保存跨事件窗口状态，结果写入 OpenSearch 后做检索和看板 |
| 推断日志字段，登记分区 | Glue Crawler 扫描样本，Data Catalog 存表结构和 S3 位置，不存原始日志 |
| 清洗、去重、把 JSON 转 Parquet | Glue ETL Job 读写数据，Catalog 本身不转换文件 |
| 临时 SQL 分析 S3 日志 | Athena 直接查 S3，按日期分区和列式格式减少扫描 |
| 已有 Redshift，要联查数仓表与 S3 | Spectrum 读外部表，可与本地表 Join |

**排查助手示例。** 用 traceId 关联前端操作和 API 日志。最近 5 分钟看窗口聚合，定位某次失败查索引，回溯上月查 S3。三个分支按需选用，不需要为了做一次 Lambda 消费而部署整张图。

### 同样是 batch，谁在调用谁？

```mermaid
sequenceDiagram
    participant K as Kinesis Data Streams
    participant P as Lambda 事件源映射
    participant L as 业务函数
    participant H as Firehose
    participant S as S3
    P->>K: 读取分片记录
    K-->>P: 返回一批记录
    P->>L: 调用消费函数
    L-->>P: 本批处理结果
    H->>L: 另一种场景，调用转换函数
    L-->>H: 返回转换后的记录
    H->>S: 缓冲并投递
```

上图两段是独立选型。用 Kafka 类比，Kinesis Data Streams 提供可保留、可重读的有序分片。多个消费者可独立推进读取位置。相同分区键有利于保序，所有请求都用一个键却可能形成热点。消费失败后能重放也意味着下游写入要幂等。

| 题目最后问什么 | 关键判据 |
|---|---|
| read records from the stream in batches | Lambda 作为消费方读 Kinesis，失败后可重试 |
| transform before delivery | Firehose 主动调用 Lambda，转换结果回到 Firehose |
| decouple workers, remove after success | 考虑 SQS。成功删除后不适合作为多个独立消费者随时回放的日志 |
| sliding window, late events | Flink 能保持跨批状态并按事件时间计算。仅把每批错误率做平均可能错误 |
| managed Spark ETL vs control Hadoop ecosystem | 偏少运维的标准清洗看 Glue。需要自定义大数据框架、运行环境和集群配置看 EMR |

**示例。** 第一批 10 次请求错 1 次，第二批 990 次错 9 次。全窗口是 10/1000 = 1%，两批错误率简单平均约 5.45%。窗口聚合要保留总次数和错误次数。若只是查上个月的数据，S3 分区加 Athena 即可，不必持续运行流计算。

<a id="votes"></a>
## 10　百万移动用户投票，谁存数据、谁推送排名？

```mermaid
sequenceDiagram
    participant M as Mobile App
    participant A as AppSync
    participant D as DynamoDB
    participant W as 订阅客户端
    W->>A: 订阅排名更新
    M->>A: 提交投票 mutation
    A->>D: Resolver 写入或更新
    D-->>A: 返回计票结果
    A-->>W: 发布关联 mutation 的更新
```

**RCU（Read Capacity Unit）是最强线索。** DynamoDB 的预置容量可用 Auto Scaling 调整 RCU/WCU。按需模式让服务管理吞吐。非键属性灵活，主键和索引仍需设计。AppSync 提供 GraphQL 查询、写入和订阅，客户端不必不停轮询。AppFlow 用于 SaaS 数据集成，Cognito 管身份，MQ 提供消息代理，都无法单独补齐实时排名接口。

**生产补充。** 单个热门选手的计数项可能成为热点。可分片计数，再由 DynamoDB Streams + Lambda 聚合排行榜并显式发布更新。直接改表不会自动触发 GraphQL mutation 订阅。先看限流、键分布，再判断是不是需要加总容量。排名计算也需要业务逻辑。

### 投票、计票和推送怎样分别扩展？

假设瞬间有 10 万人给同一位歌手投票。以 contestantId 作为唯一计数键，即使整张表还有容量，大量写入仍可能集中在一个键。给每票稳定 voteId 并做条件写入可以防止同一请求重试产生重复记录。若要求每个用户每轮只有一票，还要用轮次和用户构造唯一性约束。仅给请求换随机 ID 会绕开这条业务规则。

| 问题 | 优先检查 | 付出的代价 |
|---|---|---|
| 单个选手过热 | 分散写入多个计数分片 | 读取总数需要合并，可能增加读取成本 |
| 几十万客户端不断查榜 | 预聚合榜单，通过 AppSync 订阅发布 | 多维护一份派生状态，允许短暂延迟 |
| schema changes frequently | DynamoDB 非键字段可变 | 仍需预先设计查询路径，GraphQL schema 也要维护兼容性 |

**应试落点。** 单独出现 flexible schema，DocumentDB 仍可能合适。叠加 read capacity units 和 live updates，再选 DynamoDB 与 AppSync。看到 authentication 才把 Cognito 放到身份层，用户登录成功不会自动得到实时排名。

<a id="aurora"></a>
## 11　抢购写入突增，怎样把 Aurora Writer 换成 Serverless v2？

```mermaid
flowchart TD
    A[EKS 应用] --> E[Cluster Writer Endpoint]
    E -->|切换前| W[Provisioned Writer]
    E -.切换后.-> R[Serverless Reader 提升为 Writer]
    W --> S[(同一 Cluster Volume)]
    R --> S
    F[计划内 Failover] -->|提升指定实例| R
```

**先确定能不能复用存储。** 已有引擎兼容 Serverless v2，Provisioned 和 Serverless 实例可混用，共享集群卷。配置集群最小与最大 ACU，添加 db.serverless Reader，确认健康后定向 Failover。新实例接管写入，再决定保留、转换或删除旧实例。图中两条 Writer 路径对应不同时间。

**切换时客户端会看到什么？** Cluster Endpoint 主机名保持不变，解析目标会变。旧连接可能中断，连接池需更新解析并重连，写入重试要避免重复注册。若写死旧实例地址，就无法靠集群地址自动跟随。直接改 Writer 规格可行，但会直接影响在用实例。DMS 另建目标、同步和切换，快照恢复还要处理快照后的新数据。

| 你练习时互换的答案 | 变化量 | 用 K8s 作类比 |
|---|---|---|
| Aurora Auto Scaling | 按目标指标调整 Reader 数量，例如 2 到 10 | HPA，多副本 |
| Aurora Serverless v2 | 单个 Writer 或 Reader 的计算容量，以 ACU 衡量 | 类似 VPA，单实例算力 |
| Aurora 存储自动增长 | 集群卷可用空间随数据增长 | 与读副本数量无关 |

**CPU 高只是信号。** 题干要 number of replicas 就水平扩读，要求 writer compute capacity 就选弹性算力。加 Reader 只有在可卸载读负载时才可能间接帮助 Writer，无法让新 Reader 直接分担普通单写集群的写入。

### 比较四条迁移路径真正花时间的地方

| 路线 | 切换前能做完什么 | 切换窗口内还要承受什么 |
|---|---|---|
| 直接改当前 Writer | 准备新规格 | 正在服务写入的实例发生变更，可能中断 |
| 先加 Serverless Reader | 在原集群提前完成实例准备、健康检查 | 提升为 Writer，客户端重连 |
| Snapshot Restore | 从过去某个时间点重建独立集群 | 补齐快照之后的写入，切换地址或连接配置 |
| DMS + CDC | 对独立目标库预载和持续追平 | 确认复制延迟、停写或协调切换、验证目标库 |

**把题干换成生产排查。** 抢购开始时，先对照连接数、数据库负载、锁等待和慢查询。如果大量短连接耗尽数据库连接，RDS Proxy 可复用后端连接，但不会增加数据库执行 SQL 的 CPU。若所有交易争抢同一行锁，增加算力也未必解决。若确认是突增计算需求，Serverless v2 的最小容量影响平时成本与突发起点，最大容量限制可扩展上限。已知整点大促时可提前提高下限，接受一段时间的额外费用。

**读写分离的后续影响。** 写注册结果走集群 Writer Endpoint。允许短暂延迟的排行榜查询走 Reader Endpoint。Reader Endpoint 在建立连接时分配读实例，长期复用同一连接不会让每条 SQL 自动均摊。如果刚提交就必须立即查到结果，关键的写后读优先走 Writer。

<a id="questions"></a>
## 12　把追问连起来读，为什么当时那个答案看起来也对？

### 1　“Sydney 挂了，Route 53 把流量切去 Tokyo。GA 也有健康检查吗？会随机转发吗？”

你抓住了 Global Accelerator 的固定 IP。再补上两个判断，**谁拿到健康状态，谁实际转发业务包**。

```mermaid
sequenceDiagram
    participant U as 客户端
    participant D as Route 53
    participant G as Global Accelerator
    participant S as Sydney ALB
    participant T as Tokyo ALB
    U->>D: 路径一，查询业务域名
    D-->>U: 返回健康区域入口
    U->>S: 直接连接 Sydney
    U->>D: 故障后缓存到期重新查询
    D-->>U: 返回 Tokyo
    U->>T: 新连接到 Tokyo
    U->>G: 路径二，连接固定 Anycast IP
    G->>T: 按区域策略和健康状态转发新流量
```

两条是可比较的路径，也可以让域名指向 GA。GA 用客户端位置、网络路径、端点健康及配置选择后端。ALB/NLB 端点利用负载均衡健康信息，EC2/EIP 可配置 GA 健康检查。固定 IP 解决客户防火墙白名单和切换时等待域名重新解析的问题，已有 TCP 会话中断仍可能需要重连。

**每个 Region 两个 AZ 时怎样判断？** 应用实现 /health，ALB 的 Target Group 定期探测各个目标。Sydney 的一台 EC2 不健康而其他健康目标足够，先由 ALB 区域内调整。Route 53 Alias 可用 Evaluate Target Health，ALB 的相关目标组健康状态会影响它。一个挂载的目标组完全无健康目标可能牵连区域入口，不能简单把 AZ 当成被探测对象。只测进程存活可能漏掉数据库故障，反过来把非关键依赖也放进强制检查可能放大故障。

| 题干第二个条件 | 优先方向 |
|---|---|
| 按国家指定内容，未匹配用默认记录 | Geolocation |
| 按地理距离并通过 bias 扩大覆盖 | Geoproximity |
| 延迟最低，两个区域都可以服务 | Latency |
| 按百分比分配 DNS 应答 | Weighted |
| 备用环境仅主站失效时使用 | Failover |
| fixed public IP、TCP/UDP、快速区域切换 | Global Accelerator |
| cacheable HTTP content | CloudFront |
| 远距离直写同一个 S3 桶 | S3 Transfer Acceleration |

### 2　“EC2 大多 running 收费，例外是 Savings Plans、RI 和休眠？”

一台机器运行到 10:00，选择 Hibernate，10:02 进入 stopped。保存 RAM 到根 EBS 的两分钟仍算实例使用。若换普通 Stop，进入 stopping 就停止普通实例计算计费。到 12:00 即使都没启动，卷仍在保存数据。若持有 RI 或 Savings Plans，合约账单也不因这一台停止而撤销。它们可能覆盖其他符合条件的工作负载。看到 terminated，先判断题目问 instance usage、未履行的承诺，还是保留的卷、快照、公共 IPv4 等独立资源费用。

### 3　“为什么对象的 metadata 不够？S3 里有变化，AppSync 会自己推吗？”

设两个对象分别是 reports/au.csv 和 reports/us.csv，大小、Content-Type 和标签都相同。告诉 S3 “给我 CSV”不能唯一定位文件，完整 key 才能指定要读哪一个。GET 触发的转换决定这次返回的视图，不会自动覆盖源文件。相反，上传成功触发的通知适合在写入后异步加工。若要求客户端即时收到“报告准备好了”，可让对象事件触发处理函数，再由获授权的函数发起 AppSync mutation 并触发对应订阅。只把文件放进 S3 没有建立这条发布链路。

<a id="owner"></a>
### 4　“一个 AWS account 对应一个 VPC？所有权到底是什么？”

**一家公司可以有多个账号，一个账号可以有零个或多个 VPC。** 即使某个 Region 初始有默认 VPC，也不是一对一。例子中网络团队想控制公共专线和哪些网络能互访，应用团队想自己创建 EC2。

```mermaid
flowchart TD
    subgraph N[网络账号]
      T[TGW 与 TGW 路由表]
      D[DX Gateway] --- T
    end
    subgraph A[应用账号]
      V1[生产 VPC 与自己的路由表]
      V2[测试 VPC 与自己的路由表]
    end
    T -.经 RAM 共享使用权.-> A1[允许建立附件]
    V1 -->|attachment| T
    V2 -->|attachment| T
    A1 -.授权.-> V1
    A1 -.授权.-> V2
```

| 操作 | 谁控制 | 容易漏掉什么 |
|---|---|---|
| 在应用 VPC 内创建 EC2 | 应用账号中获授权的身份 | 仍需权限、子网地址和安全组 |
| 把自己的 VPC 接到共享 TGW | 参与账号申请附件，按 TGW 设置接受 | RAM 分享本身不自动创建附件 |
| 使流量可以去机房并回来 | 双方分别配置 VPC 路由、TGW 路由与本地回程 | 能建立附件不代表已经互通 |
| 改 TGW 核心路由表或删除 TGW | 所有者账号内获授权的身份 | 分享使用权没有转移管理权 |

若 A 共享的是子网，B 可以把自己的实例放到 A 拥有的网络里。若 A 共享的是 TGW，B 保留自己的 VPC 并接入中转网络。读题先找 **shared subnet** 还是 **shared transit gateway**。

### 5　“Traffic Mirroring 有什么考点？”

```mermaid
flowchart TD
    C[客户端] --> E[受支持的源 ENI]
    E --> A[应用照常收包]
    E -.复制匹配的数据包.-> F[镜像会话过滤与截断]
    F --> T[镜像目标]
    T --> I[分析设备或 IDS]
```

Source 通常选受支持实例的 ENI。Filter 用方向、源和目的网段、协议和端口挑数据。Session 将 source、filter 与 target 关联，也能限制复制长度。目标可为 ENI、Network Load Balancer 或 Gateway Load Balancer Endpoint。目标是 ENI 时也能直接交给采集机，这是当时多选漏掉的选项。收到镜像副本的设备需能处理 VXLAN 封装。截断减少字节量，也可能丢掉要分析的内容。

| 需求 | 工具 | 边界 |
|---|---|---|
| 追查哪个源 IP、端口、接受或拒绝 | VPC Flow Logs | 连接元数据，无法还原 HTTP 请求体 |
| 复制流量给 IDS，尽量不改应用路径 | Traffic Mirroring | 原流量照常走。分析器掉线不等于原连接被阻断 |
| 阻断符合条件的网络流量 | Network Firewall 或串联防火墙设备 | 需把实际流量路由经过检查点，评估回程和跨 AZ 路径 |
| 针对 HTTP 路径或应用攻击做防护 | WAF 配合受支持入口 | 先识别协议与检查位置 |

### 6　“Wildcard 共用一张证书后，直接 Host-based Routing 对吗？”

对，前提是这张证书覆盖所有请求主机名且监听器已正确配置。以 api.shop.example 和 admin.shop.example 为例，*.shop.example 可以验证两者。浏览器通常仍发送 SNI。ALB 使用同一张合适证书完成两次握手，再把两个 Host 分发到不同目标组。换成 shop.example 或 v2.api.shop.example，原通配符不能覆盖。必须先补上匹配名称，再谈转发。

你总结的“SNI 多张证书自动选择，SAN 一张证书多个域名”适合快速识别题目。再精确一步，SNI 是客户端告诉服务器自己要找谁的协议扩展，SAN 是证书里可验证的名称列表。两者可以一起用。停止一个站点的转发可删路由或 DNS，只有想从证书本身移除该名称才涉及重新签发。

### 7　“Outbound 要同时开放 443 和 5300 吗？两者都要指 SG 吗？”

写出两个连接，不要把同一条连接的源端口和目的端口混在一条出站规则里。下例端口纯为展示，真实操作系统可能选择其他范围。

| 相对于同一台 EC2 | 源 → 目的 | 本子网 NACL 看哪个端口 |
|---|---|---|
| 外部请求进入 | 客户端 5300 → EC2 443 | Inbound 443 |
| 响应返回外部 | EC2 443 → 客户端 5300 | Outbound 5300 |
| EC2 主动请求第三方 | EC2 49160 → API 443 | Outbound 443 |
| 第三方回包 | API 443 → EC2 49160 | Inbound 49160 |

只承担服务端角色时，出站 5300 是这次回包的目标。**两者都要**指 EC2 同时作为 HTTPS 客户端和服务端时，子网 NACL 两个方向各自会出现服务端口和临时端口。SG 对这两条新建连接分别允许入站 443、出站 443，已跟踪的响应自动通过。NACL 建在 VPC 中、关联到子网，在子网边界生效。同子网通信不会因为两台机器共享某个 NACL 就额外经过该边界。

### 8　“Q5 的 A 看起来也对。能否一张路由表放两条默认 NAT 路由？”

设 A 区和 B 区两台机器都访问 8.8.8.8，目标地址完全相同。要求本 AZ 出口，决定性差别是来源子网。用两张子网路由表表达这件事，一张表指向 NAT A，另一张表指向 NAT B。静态路由中重复的 0.0.0.0/0 不能靠最长前缀决定胜者。若目标确实相同，例如公有子网都走同一个 IGW，跨 AZ 共享表完全可行。

**你要求举的最长前缀例子。** 表中 172.16.1.0/24 指 Peering，172.16.0.0/16 指 TGW，0.0.0.0/0 指 NAT。172.16.1.100 三条都匹配，选 /24。172.16.2.100 不属于 /24，改选 /16。8.8.8.8 仅匹配 /0。把 NACL 的规则号、路由表的前缀长度、SG 的允许集合分开，具体程度不能覆盖 NACL 已经做出的决定。

### 9　“数据库迁移用 DMS，对吗？”

先确认拿到的是文件、在线记录，还是已有集群的计算实例。数据库每天生成一个 .bak，应用挂载该目录做恢复，对应 File Gateway。把文件服务器现有备份定时同步到 S3，对应 DataSync。目标要接管在线数据库，源库还在持续更新，才考虑 DMS 全量与 CDC。更换同一 Aurora 集群的计算方式，优先复用集群存储。

```mermaid
flowchart TD
    A[源数据库继续服务] -->|全量加载| B[独立目标库]
    A -->|事务日志| C[DMS CDC]
    C -->|应用增量| B
    B --> D{结构、数据和延迟达到切换要求吗}
    D -->|未达到| C
    D -->|达到| E[协调停止旧写入并确认追平]
    E --> F[切换应用连接并验证]
```

源端需要满足日志和权限要求。跨引擎时还要核对类型、表结构、索引、存储过程及应用 SQL 的兼容性。全量完成不能证明最后一次提交已经复制。已有连接、未提交事务、切换失败后谁是写入源，都要在演练中确定。

**Volume Gateway 的两种模式。** Cached volumes 主要数据保存在 AWS，常用块缓存在本地，适合节省机房容量。Stored volumes 本地保留整卷，异步把备份送到 AWS，适合低延迟访问全部本地数据。二者向主机暴露 iSCSI 卷。需要直接用 S3 API 读文件时回到 File Gateway。

### 10　“15 分钟和 without exposing AWS credentials 到底是什么关系？”

平台给免费用户总额度 5 GB、付费用户总额度 5 TB，单文件可达 1 TB。**用户套餐额度、单次请求上限、单对象上限、授权期限是四种独立限制。** 应用自己做配额预留和完成后的大小核对。签名只能授权请求，不会替你核算用户用量，也不会把 1 TB 自动拆片。

以下示例说明后一组 15 分钟练习中普通小文件 PUT 的签名过程。真实环境从已验证的用户身份构造 key，后端使用角色凭证。示例只展示核心语句。

```typescript
// Node.js 后端，AWS SDK v3
const command = new PutObjectCommand({
  Bucket: "private-uploads",
  Key: "users/123/video.mp4"
})
const url = await getSignedUrl(s3Client, command, { expiresIn: 900 })

// 以下在浏览器执行，url 由后端返回
await fetch(url, { method: "PUT", body: file })
```

1 TB 情况换成 CreateMultipartUpload。后端记录 UploadId，再对每个 UploadPartCommand 签名，签名参数还包括 PartNumber 和 UploadId。浏览器可以直接 PUT 每片，最后由后端校验并完成。对大文件按需补发 URL，可避免最后一片尚未开始就已过期。

| 摘取的题干 | 如何理解 |
|---|---|
| authenticated users | 业务系统确认“你是谁”，JWT 本身没有授予任意 S3 API 权限 |
| without exposing AWS credentials | 前端不需要持有一套可自行签署其他请求的 AWS 凭证。签名 URL 自身敏感，不应记入明文日志 |
| for 15 minutes | 由签发时间开始算。10:14 已被接受的 PUT 可以继续，10:16 新发起的 PUT 或重试需新链接 |
| without backend transfer | 后端签名和校验，数据直接传 S3。浏览器跨域还需配置 CORS |

**何时改用 Identity Pool？** 若一个移动用户需要在受限前缀上传许多对象，也要按自己的身份请求 DynamoDB，短期角色凭证更灵活。多对象并不意味着一定要换方案，后端同样可以发多个独立 URL。决定条件是前端是否需要自行签署一组 AWS 请求。

<a id="practice"></a>
## 13　课堂练习还原与错因

以下编号在每组重新开始，不能和 TD 原题编号混用。题干保留能决定答案的条件，缺少完整原文的早期组只记录可核对的部分。多选按集合核对，漏选也不能算全对。

### 前半程小组练习

| 题组 | 你的作答 | 复习时要重新做出的判断 |
|---|---|---|
| 启动模板 | 1C 2B，2/2 | 镜像决定启动内容，Target Group 不存 AMI |
| Route 53 | 1C 2B 3C，3/3 | 双活让健康资源持续处理请求。主备等待主站失败 |
| 全球传输相关分支 | 1AD 2B 3D / 4B 5D / 6A 7C | 该分支记录的参考答案依次 AC、B、C、B、C、B、A。缺完整题面，按第 12 章第 1 问复习入口、健康检查和缓存差异 |
| EC2 计费 | 1C 2AC，2/2 | Hibernate 的 stopping 和合约承诺分开记 |
| Object Lambda | 1B 2C 3D，3/3 | Key 定位，Metadata 描述，Tags 分类 |
| DynamoDB / AppSync | 1B 2C 3B 4C，4/4 | 表可扩缩，订阅需发布动作 |
| 跨账号网络 | 1BC 2B 3C 4B（猜）5C | 旧批改摘要把前两题记作 B、C，与原始答案串不一致，不据此重算分。复查 RAM 共享是否改变所有权 |
| 流量镜像 | 1C 2B 3D 4B，3/4 | 第 4 题应 BD，漏掉 ENI 也能当接收目标 |
| TLS 与路由 | 1B 2C 3A 4BD 5C，4/5 | 第 3 题应 B。握手已完成，按域名选择 Target Group 用 Host-based Routing |
| NACL | 1A 2B 3B 4C 5A 6A 7C 8C（猜） | 未恢复整组逐题评分。第 8 题的疑问用第 12 章双连接表重算，只有回包时不用再开放出站目的 443 |
| Glacier | 1B 2BD 3C 4C，4/4 | 依次为 Instant Retrieval、加急并预留容量、Deep Archive Bulk、临时恢复副本过期后原归档仍保留 |
| Gateway | 1B 2C 3B 4D 5A，5/5 | 依次为文件共享、云端主存本地缓存、本地全量卷、文件传输作业、虚拟磁带 |
| Analytics | 1AB 2B 3C 4D 5CA 6B 7C 8A 9A 10D，9/10 | 第 1 题漏 Catalog。文末保留整套英文题和答案解释 |

### 子网与路由｜第一轮 2/3，第二轮 2/2，最长匹配 4/4

| 题意 | 你的选择 → 正解 | 推理 |
|---|---|---|
| 1. 最小子网容纳 28 台各一个私有 IP | C → C | /27 总计 32 却只能用 27。/26 可用 59 |
| 2. 三个 AZ 中三个子网路由完全相同 | B（猜）→ B | 共用一张表，修改一次即可，AZ 不限制同 VPC 表的共享 |
| 3. 子网与 ENI 关联关系，多选 | CD → BC | NACL 可供多个子网使用，ENI 可挂多个 SG。一个子网不能同时挂多张路由表 |
| 4. 四个子网跨两 AZ 共享什么 | AC → AC | 可共用一张表和一个 NACL。共享配置不改变各自 AZ 归属 |
| 5. 每 AZ 各自有 zonal NAT，要求走本区 | B → B | 默认下一跳已不同，分别配表。你追问的 A 无法在同表重复静态默认目标 |

**最长前缀实测题。** 192.168.1.50 → /32 ENI，.51 → /24 Peering，192.168.2.50 → /16 TGW，8.8.8.8 → /0 NAT。四个都对。遇到 /32 先确认完整地址是否相等，不相等再退到较短前缀。

### IAM｜5/5

| 题意 | 作答与正确答案 | 排除法 |
|---|---|---|
| 1. 常招开发者，需要相同 S3 只读权限 | B | Group 批量继承。Boundary 不能单独授权 |
| 2. 开发者给 Lambda 创建角色，不能超出批准权限 | C | 限制新角色的权限边界，同时约束创建者不能移除它 |
| 3. 哪些身份可直接挂 boundary | AC | 用户与角色，排除用户组、OU、账号 |
| 4. 整个 Production OU 连管理员也不准停 CloudTrail | D | 针对成员账号用 SCP 显式限制 |
| 5. A 的开发者扮演 B 的角色 | AB | A 允许调用 sts:AssumeRole，B 的角色信任来源。角色执行权限另判 |

### CloudFormation｜第一轮 4/5，第二轮一题漏选、一题选错

| 题意 | 作答 → 正解 | 复盘 |
|---|---|---|
| 1. 程序安装十分钟且通过检查才算成功 | B → B | CreationPolicy 等待，cfn-signal 报告 |
| 2. 无隐式引用，必须等 NAT Gateway 创建 | A → C | 只要顺序，DependsOn。没有软件检查或回调要求 |
| 3. 按 Init 元数据装包、建文件、启动服务 | B → B | cfn-init 执行工作 |
| 4. 删栈后保留原 RDS 实例 | C → C | DeletionPolicy Retain。Snapshot 留备份，不保证原实例仍在运行 |
| 5. 更新替换物理资源时保留旧资源 | D → D | UpdateReplacePolicy Retain，注意 replacement |
| 6. 应用必须等 MySQL 装好并启动 | B → AB | 题设按无其他依赖理解。给数据库定义就绪，再给应用建立依赖。只选 B 时应用可能并行启动 |
| 7. EC2 已对安全组使用 !Ref | A → D | 已有隐式依赖，问的是 additional configuration，所以无需增加配置 |

**这三次失误其实是同一组判断。** 没有依赖且要排序，补顺序。已有依赖且只要排序，不必再加。顺序和业务就绪都要，分别验证两件事。

### Aurora｜第一轮 3/5，第二轮 3/3

| 题意 | 作答 → 正解 | 推理 |
|---|---|---|
| 1. 引擎兼容，最小停机切 Writer | C → C | 同集群先增 Reader 再 Failover |
| 2. Writer CPU 和内存随需求变化 | A → B | Serverless v2 改单实例算力 |
| 3. 自动增加或删除只读实例 | A → C | Aurora Auto Scaling 改副本数 |
| 4. 两种计算类型能否共存、能否提升 | CA → AC | 共享存储，Serverless Reader 可成为 Writer |
| 5. 原来使用 cluster endpoint | C → C | 连接地址保持，旧连接失效需重连 |
| 6. 单个 Reader 自动调整内存，数量不变 | B → B | 角色是 Reader，但目标仍是单实例容量 |
| 7. 按平均 CPU 把 Reader 从 2 加至 10 | C → C | CPU 只是触发指标，数量是要改变的变量 |
| 8. 突发写事务，自动调整 Writer | C → C | 增加只读副本不能接管这批写入 |

### S3｜6/6，区分答对基础题与能处理综合题

| 题意 | 作答与正确答案 | 为什么 |
|---|---|---|
| 1. 10–500 GB 单文件，失败后局部重试 | B | Multipart 按 Part 重试 |
| 2. 全球用户传 100 GB，兼顾距离与重试 | AC | Transfer Acceleration 优化路径，Multipart 拆分 |
| 3. 放弃上传导致费用增长 | D | AbortIncompleteMultipartUpload，普通对象过期规则不管未完成片 |
| 4. 登录后 15 分钟内直接 PUT 到私有桶 | A | 限时、限定操作的 Presigned URL |
| 5. 大量 NFS 文件，增量传输和完整性验证 | C | DataSync 运行传输任务 |
| 6. 全球手机用户传 50 GB，临时授权、加速、并发 | BDA → ABD | 每个限制对应一个机制，顺序无关 |

**当时你问“这些题目是 SAA 级别的难度吗？”** 这六题紧接讲解，干扰项较弱，更多测试能否认出概念。6/6 不能换算通过概率。讨论中提出后续练习按约 20% 基础、50% 综合场景、30% 高干扰选项安排。这是学习建议，非 AWS 考纲权重。做混合题时先遮住选项，复述题目必须保留的条件，再找能同时满足条件的方案。

例如“全球用户上传 1 TB 文件”已提示距离和大小。若只让选一项，且原系统已有预签名 URL，先解决单次请求无法完成的硬限制。若已启用分片，只问跨洲吞吐才把加速放在前面。若再问不提供前端 AWS 凭证，才加入签名授权。三个答案都可能出现在同一生产系统里，题目只要求补足缺失的那一段。

<a id="index"></a>
## 原题索引｜截图与复习入口

以下按截图显示的选项顺序编号。前半段找回了成绩页、Q3、Q11、Q12、Q16，以及 Q18 和 Q65 的题面。

| TD 题号 | 截图选择 → 正解 | 下一次先看什么 |
|---|---|---|
| Q3 | A → D | Transcribe、Translate、Comprehend 依次改变什么 |
| Q8 | C → D | 复用 DX 专线，多账号经 TGW |
| Q11 | D → B | 新实例的 TCP 22 与来源地址 |
| Q12 | D → A | 磁盘可用空间不足与长期低运维 |
| Q16 | B → A | 加密配置按参数取值，是否需要轮换 |
| Q18 | B → A | 区域内对应实例类别的 vCPU 配额 |
| Q20 | B → A | AMI 在启动模板 |
| Q21 | C → B | 所有健康区域平时都工作 |
| Q23 | A → D | 跨洲优化传输路径 |
| Q27 | CE → DE | stopping 后面接 stop 还是 hibernate |
| Q30 | D → B | 哪个字段定位对象 |
| Q31 | A → D | RCU 和实时订阅 |
| Q33 | A → B | 独立域名，多张证书同一 listener |
| Q37 | C → D | 100 已命中，101 无机会 |
| Q39 | CD → AC | 加急速度和容量保障分开选 |
| Q41 | D → A | 文件共享协议 NFS/SMB |
| Q42 | D → C | Lambda 分批消费流 |
| Q47 | AD → AB | 子网单 AZ，最小 /28 |
| Q48 | D → C | 策略挂在哪里，能否授权 |
| Q50 | C → B | 初始化完成后发送信号 |
| Q58 | B → C | 原集群共享存储，受控切换 |
| Q65 | C → B | 1 TB 单文件，已有签名授权仍需分片 |

### 再看一次当时落选的方案，什么情况下才值得选？

| 题目 | 当时的想法 | 加上什么条件，这个方向才合理 |
|---|---|---|
| Q3 | 语音就用 Lex | 希望通过对话识别意图、收集参数、调用业务动作时才以 Lex 为入口 |
| Q8 | 需要多条连接就用 VPN CloudHub | 多个分支站点借已有 VPN 互通，业务允许相应网络路径时再考虑 |
| Q11 | SSH 连接失败就改 NACL | 若同子网多台实例同一端口都失败，且已有实例级允许规则，子网边界更值得排查 |
| Q12 | 手工把盘加大 | 即将一次性导入大量数据，需要预先留出已知空间时，主动扩容有意义 |
| Q16 | 密码就放 Secrets Manager | 必须自动更新数据库用户密码、管理轮换生命周期时，额外能力可以抵消成本 |
| Q18 | 换另一个 AZ | 若明确是指定 AZ 缺少该机型容量，而非区域配额耗尽，换区才可能解决 |
| Q20 | 新 AMI 要建新 Target Group | 若做蓝绿发布，要独立验证新版本或分配两组流量，可新建目标组，但新机器仍需正确镜像 |
| Q21 | 更多主备资源意味着更高可用 | 若平时只让主组服务，全部主资源不可用再启用备用组，才符合原先选择 |
| Q23 | CloudFront OAC | 防止用户绕过 CloudFront 读取私有 S3 时再考虑 |
| Q27 | stopping 都收费 | 必须看到 preparing to hibernate。普通停止没有这个过渡期计算费 |
| Q30 | Metadata 决定如何加工 | 对象已定位，且自定义元数据包含处理规则时可辅助判断，仍不能替代 Key |
| Q31 | DocumentDB + AppFlow | 文档模型和 SaaS 搬运是两类独立需求，不能据此推定二者能构成实时计票链路 |
| Q33 | 一个 wildcard 覆盖多个站点 | 全部主机名处于同一父域的同一层级，且证书已覆盖它们 |
| Q37 | 对应地址有 DENY 就拦截 | 先让 DENY 编号更小，并核对协议和端口 |
| Q39 | Expedited 与 Standard 一起选 | 两档速度可以分别服务紧急和普通恢复，不能为同一次加急请求预留容量 |
| Q41 | Volume Gateway | 应用要 iSCSI 块设备时适用，仍不能通过 S3 GET 读取其中的普通卷文件 |
| Q42 | 先落 S3，用 Spectrum 读 | 已有 Redshift，做历史日志和仓库业务表联合分析时合适 |
| Q47 | 最小子网是 /27 | /27 可以满足例如 20 个普通可用地址的需求，平台允许更小的 /28 |
| Q48 | 用 SCP 强制部门权限 | 部门已按成员账号或 OU 组织、需要统一限制时可用 SCP。直接挂到用户并加信任关系始终无效 |
| Q50 | DependsOn + cfn-init | 这两者能排序、能初始化。若还要等待并确认成功，必须补齐可观察的完成条件与回报 |
| Q58 | DMS | 需要独立目标库并追平业务增量时，额外复制工作才有必要 |
| Q65 | DataSync | 若源是受支持的文件存储、有成批持久文件要定时同步，服务端任务才更合适 |

## AWS 官方核对入口

- [S3 上传方式](https://docs.aws.amazon.com/AmazonS3/latest/userguide/upload-objects.html) · [分片配额](https://docs.aws.amazon.com/AmazonS3/latest/userguide/qfacts.html) · [预签名有效期](https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-presigned-url.html) · [归档恢复](https://docs.aws.amazon.com/AmazonS3/latest/userguide/restoring-objects-retrieval-options.html)
- [子网地址](https://docs.aws.amazon.com/vpc/latest/userguide/subnet-sizing.html) · [路由表](https://docs.aws.amazon.com/vpc/latest/userguide/subnet-route-tables.html) · [SCP](https://docs.aws.amazon.com/organizations/latest/userguide/orgs_manage_policies_scps.html)
- [CreationPolicy](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-attribute-creationpolicy.html) · [DependsOn](https://docs.aws.amazon.com/AWSCloudFormation/latest/TemplateReference/aws-attribute-dependson.html) · [Aurora 转换](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/aurora-serverless-v2-administration.html) · [共享卷](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Aurora.Overview.StorageReliability.html)
- [Object Lambda](https://docs.aws.amazon.com/AmazonS3/latest/userguide/transforming-objects.html) · [Glacier](https://docs.aws.amazon.com/amazonglacier/latest/dev/downloading-an-archive-two-steps.html) · [EC2 生命周期](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/ec2-instance-lifecycle.html) · [Route 53](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-failover-types.html) · [NACL](https://docs.aws.amazon.com/vpc/latest/userguide/nacl-rules.html) · [DXGW](https://docs.aws.amazon.com/directconnect/latest/UserGuide/direct-connect-transit-gateways.html) · [Kinesis 与 Lambda](https://docs.aws.amazon.com/lambda/latest/dg/with-kinesis.html) · [ASG](https://docs.aws.amazon.com/autoscaling/ec2/userguide/update-auto-scaling-group.html) · [ALB 证书](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/https-listener-certificates.html)

- [RDS 存储自动扩容](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_PIOPS.Autoscaling.html) · [Parameter Store](https://docs.aws.amazon.com/systems-manager/latest/userguide/systems-manager-parameter-store.html) · [镜像目标](https://docs.aws.amazon.com/vpc/latest/mirroring/traffic-mirroring-targets.html) · [GA endpoints](https://docs.aws.amazon.com/global-accelerator/latest/dg/about-endpoints.html)

<a id="deep"></a>
## 14　数据分析展开阅读｜从一笔交易到管理报表

这一部分保留当时另存的分析专题、数据实例、SQL 和题目。各条路径是可组合的选项。先读第 09 章可以快速判断 Q42，再读这里补全 Glue、Flink、数据湖和 BI 的细节。

## 一、AWS Data Analytics 全景架构

假设我们要为一个全球交易平台建立数据分析系统，同时满足

- 实时检测503错误。
- 实时计算过去5分钟的交易量。
- 存储所有历史交易记录。
- 每晚清洗和转换数据。
- 支持历史数据的 SQL 查询。
- 为管理层提供 BI Dashboard。
- 控制不同部门的数据访问权限。

```mermaid
flowchart TD
    subgraph Sources[1. Data Sources 数据来源]
        A[EC2 / Applications]
        B[RDS / Aurora]
        C[On-Premises]
        D[SaaS Applications]
    end

    subgraph Ingestion[2. Data Ingestion 数据采集]
        E[Kinesis Data Streams / MSK]
        F[DMS]
        G[DataSync]
        H[AppFlow]
    end

    A --> E
    B --> F
    C --> G
    D --> H

    subgraph Streaming[3. Real-time Processing 实时处理]
        I[Lambda]
        J[Apache Flink]
        K[Data Firehose]
    end

    E --> I
    E --> J
    E --> K

    I --> L[CloudWatch / DynamoDB]
    J --> M[OpenSearch]

    subgraph Lake[4. Data Lake 数据湖]
        N[S3 Raw Data]
        O[Glue ETL / EMR]
        P[S3 Processed Data · Parquet]
        N --> O --> P
    end

    K --> N
    F --> N
    G --> N
    H --> N

    subgraph Metadata[5. Metadata and Governance]
        Q[Glue Crawler]
        R[Glue Data Catalog]
        S[Lake Formation]
        Q --> R
        S -.-> R
    end

    P -.-> Q

    subgraph Analytics[6. Data Analytics 数据分析]
        T[Athena]
        U[Redshift Spectrum]
        V[Redshift Data Warehouse]
    end

    R -.-> T
    R -.-> U
    P --> T
    P --> U
    P -->|COPY| V
    U --- V

    T --> W[QuickSight BI Dashboard]
    V --> W
    M --> X[OpenSearch Dashboards]

    style E fill:#d6eaf8
    style K fill:#fff2cc
    style N fill:#d5f5e3
    style P fill:#d5f5e3
    style O fill:#ffe0b2
    style R fill:#e8daef
```

这张图是整个专题的核心。你可以把它理解为七个职责。

| 阶段 | 英文 | AWS 服务 |
|---|---|---|
| 1. 数据来源 | Data Sources | EC2、RDS、SaaS |
| 2. 数据采集 | Data Ingestion | Kinesis、MSK、DMS、DataSync、AppFlow |
| 3. 实时处理 | Stream Processing | Lambda、Flink |
| 4. 数据投递 | Data Delivery | Firehose |
| 5. 存储与转换 | Storage & ETL | S3、Glue、EMR |
| 6. 数据分析 | Analytics | Athena、Redshift、Spectrum、OpenSearch |
| 7. 治理与可视化 | Governance & Visualization | Lake Formation、QuickSight |

---

## 二、数据采集层：Ingestion

首先要解决的问题是，数据从哪里来，怎么进入 AWS 数据分析系统。

```mermaid
flowchart TD
    A[Application Events] --> F[Kinesis / MSK]
    B[Database Records] --> G[DMS]
    C[Files / NAS] --> H[DataSync]
    D[Salesforce / SaaS] --> I[AppFlow]

    F --> J[Firehose]
    J --> K[S3 Data Lake]
    G --> K
    H --> K
    I --> K
```

| 数据源 | AWS 服务 | 选择原因 |
|---|---|---|
| 实时应用事件 | Kinesis Data Streams | 持续接收事件 |
| 现有 Kafka 应用 | Amazon MSK | Kafka 兼容 |
| 数据库增量变化 | DMS CDC | 捕获数据库变更 |
| 现有文件服务器 | DataSync | 文件迁移、增量复制 |
| Salesforce 等 SaaS | AppFlow | SaaS 数据集成 |
| 数据流自动写入 S3 | Firehose | 托管数据投递 |

这就与刚刚 Q41 的内容联系起来了。

---

## 三、实时处理层：Kinesis、Lambda、Flink、Firehose

假设我们的应用每秒产生10万条交易事件。

```json
{
  "transactionId": "TX10001",
  "userId": "U123",
  "country": "AU",
  "amount": 150,
  "status": "SUCCESS",
  "timestamp": "2026-12-28T10:00:00Z"
}
```

这些事件可以同时被不同的消费者处理。

```mermaid
flowchart TD
    A[100,000 Events / Second] --> B[Kinesis Data Streams]

    B --> C[Lambda]
    B --> D[Apache Flink]
    B --> E[Data Firehose]

    C --> F[检查单笔异常交易]
    D --> G[计算过去5分钟交易总额]
    E --> H[批量写入 S3]

    F --> I[SNS Alert]
    G --> J[OpenSearch]
    H --> K[S3 Data Lake]

    style B fill:#d6eaf8
    style C fill:#fff2cc
    style D fill:#ffe0b2
    style E fill:#d5f5e3
```

### 3.1 Kinesis Data Streams

核心职责是**接收、保留、分发实时事件流**。

类似 Kafka。

考试关键词

- Real-time streaming
- Multiple independent consumers
- Replay records
- Shards
- Partition key
- Ordered processing

### 3.2 Lambda

适合简单、自定义的事件处理。

例如

```typescript
if (transaction.amount > 10000) {
  await sendAlert(transaction);
}
```

也可以一次性处理一批 Records。

主要特点

- Event-driven
- Serverless
- Batch processing
- 自定义业务逻辑

### 3.3 Amazon Managed Service for Apache Flink

以前课件中可能叫 **Kinesis Data Analytics for Apache Flink**。

它尤其适合需要持续维护计算状态的实时分析。

例如

> 如果一个用户在过去5分钟内连续执行20笔交易，触发告警。

这时候不能只看当前这一条 Event，还需要之前发生的事件。

```mermaid
flowchart TD
    A[Event Stream] --> B[Apache Flink]

    B --> C[Maintain State]
    B --> D[Event Time]
    B --> E[Window Aggregation]

    C --> F[过去5分钟的交易统计]
    D --> F
    E --> F
    F --> G{"超过阈值?"}
    G -->|Yes| H[Alert]
    G -->|No| I[Continue Processing]
```

#### 三种常见 Window

假设每分钟产生一批数据。

| 类型 | 计算区间示例 | 特点 |
|---|---|---|
| Tumbling Window | 00–05、05–10、10–15 | 固定且不重叠 |
| Sliding Window | 00–05、01–06、02–07 | 时间窗口重叠 |
| Session Window | 用户连续活跃期间 | 根据不活跃间隔分组 |

Flink 还能够处理事件时间、乱序事件以及迟到数据。[Managed Service for Apache Flink](https://docs.aws.amazon.com/managed-flink/latest/java/best-practices.html)

#### Lambda vs Flink

| 需求 | Lambda | Flink |
|---|---|---|
| 单条事件处理 | ✅ | ✅ |
| 批量事件处理 | ✅ | ✅ |
| 简单格式转换 | ✅ | ✅ |
| 持续维护大量计算状态 | 需要额外设计 | ✅ |
| 复杂 Sliding Window | 实现成本较高 | ✅ |
| 多个 Stream Join | 需要额外设计 | ✅ |
| 复杂实时聚合 | 可以实现 | 优先考虑 |

Lambda 同样支持部分窗口处理能力，尤其是 Tumbling Window，但复杂有状态流计算优先考虑 Flink。

### 3.4 Amazon Data Firehose

核心职责是**自动投递数据到目的地**。

```mermaid
flowchart TD
    A[Kinesis Data Streams] --> B[Firehose]
    B --> C[Buffering]
    C --> D[Optional Lambda Transform]
    D --> E[Format Conversion]
    E --> F[S3 / Redshift / OpenSearch]
```

Firehose 支持

- Buffering
- Compression
- Lambda Transformation
- JSON → Parquet / ORC
- 自动投递和重试

这里已经开始与 Glue 发生联系了。

---

## 四、AWS Glue：这个专题的核心

Glue 是一个 Serverless Data Integration Service。

你不能只把 Glue 理解成 ETL，它包含多个不同的功能。

```mermaid
flowchart TD
    A[AWS Glue] --> B[Glue Crawler]
    A --> C[Glue Data Catalog]
    A --> D[Glue ETL Jobs]
    A --> E[Glue Workflow]
    A --> F[Glue Schema Registry]
    A --> G[Glue DataBrew]

    B --> B1[发现 Schema]
    C --> C1[存储 Metadata]
    D --> D1[清洗转换数据]
    E --> E1[编排处理任务]
    F --> F1[管理流消息 Schema]
    G --> G1[可视化数据清洗]

    style B fill:#d5f5e3
    style C fill:#fff2cc
    style D fill:#d6eaf8
```

SAA 重点掌握前三个。

---

### 4.1 Glue Crawler：自动发现 Schema

假设 S3 中存在如下数据

```text
s3://company-data/raw/transactions/
    year=2026/
        month=11/
            transaction-001.json
        month=12/
            transaction-002.json
```

文件内容

```json
{
  "transactionId": "TX10001",
  "customerId": "C001",
  "amount": 120.50,
  "country": "AU"
}
```

此时 S3 里只有文件。

Athena 要执行 SQL，怎么知道

- 这是什么格式？
- 有哪些字段？
- 哪些字段是数字？
- 数据存放在哪个路径？
- 如何分区？

这就是 Glue Crawler 的作用。

```mermaid
flowchart TD
    A[S3 JSON / CSV / Parquet] --> B[Glue Crawler]
    B --> C[Inspect Data]
    C --> D[Infer Schema]
    D --> E[Glue Data Catalog]

    style B fill:#d5f5e3
    style E fill:#fff2cc
```

Crawler 自动发现数据结构，并将结果注册为 Data Catalog 中的表。[Amazon Athena](https://docs.aws.amazon.com/us_en/athena/latest/ug/schema-crawlers.html)

例如推断出

| Column | Type |
|---|---|
| transactionId | string |
| customerId | string |
| amount | double |
| country | string |
| year | partition key |
| month | partition key |

**Crawler 负责发现数据结构，不负责清洗业务数据。**

---

### 4.2 Glue Data Catalog：集中式元数据仓库

这是支持多个 AWS 数据分析服务共享 Schema 的重要组件。

```mermaid
flowchart TD
    A[Glue Crawler] --> B[Glue Data Catalog]

    B --> C[Database Name]
    B --> D[Table Schema]
    B --> E[Column Types]
    B --> F[S3 Location]
    B --> G[Partition Information]

    H[Athena] -.->|Read Metadata| B
    I[Redshift Spectrum] -.->|Read Metadata| B
    J[Glue ETL] -.->|Read Metadata| B
    K[EMR] -.->|Read Metadata| B

    style B fill:#fff2cc
```

你可以把 Data Catalog 类比为共享的 Hive Metastore。

里面保存类似以下内容

```json
{
  "database": "trading",
  "table": "transactions",
  "location": "s3://company-data/raw/transactions/",
  "format": "JSON",
  "columns": [
    { "name": "transactionId", "type": "string" },
    { "name": "amount", "type": "double" },
    { "name": "country", "type": "string" }
  ]
}
```

**Data Catalog 存储的是 Metadata，实际交易数据仍然在 S3 中。**

Athena 可以直接使用 Glue Data Catalog 中的数据库和表定义。也可以通过 Athena 创建这些表，因此 Glue Crawler 并非必需。[Amazon Athena](https://docs.aws.amazon.com/athena/latest/ug/data-sources-glue.html)

---

### 4.3 Glue ETL Jobs：真正处理数据

ETL 的全称

- Extract：提取。
- Transform：转换。
- Load：加载。

```mermaid
flowchart TD
    A[S3 Raw JSON] --> B[Extract]
    B --> C[Transform]
    C --> D[Load]
    D --> E[S3 Processed Parquet]

    C --> F[Remove Duplicates]
    C --> G[Mask PII]
    C --> H[Convert Data Types]
    C --> I[Join Datasets]

    style C fill:#d5f5e3
```

例如原始数据

```json
{
  "userId": "123",
  "email": "alice@example.com",
  "amount": "100.50",
  "country": "au"
}
```

经过 ETL

```json
{
  "userId": "123",
  "email": "a***@example.com",
  "amount": 100.50,
  "country": "AU"
}
```

最终转换为 Parquet 存入 S3。

Glue ETL 通常可以使用 Spark、PySpark 等执行分布式数据转换。

#### Glue 三大核心组件总结

| 组件 | 职责 | 是否改变业务数据 |
|---|---|---|
| Glue Crawler | 自动发现 Schema | ❌ |
| Glue Data Catalog | 存储 Schema、Location 等 Metadata | ❌ |
| Glue ETL Job | 清洗、转换、聚合、加载 | ✅ |

---

## 五、Glue、Firehose、Flink 有什么关系？

这三个都能转换数据，所以需要根据转换复杂度和业务目的选择。

| 对比 | Firehose | Glue ETL | Flink |
|---|---|---|---|
| 核心目的 | 数据投递 | 数据集成与转换 | 实时流计算 |
| 批量 ETL | 有限 | ✅ | 支持 |
| 流式处理 | ✅ | ✅ | ✅ |
| JSON 转 Parquet | 原生支持 | ✅ | 可以实现 |
| 多张表 Join | 非主要用途 | ✅ | ✅ |
| 持续状态计算 | 非主要用途 | 可以实现 | ✅ |
| 自动投递 S3 | ✅ | 通过 Job | 通过 Sink |
| 典型场景 | 日志落盘 | 每晚清洗数据 | 实时交易统计 |

Glue 也支持 Streaming ETL，默认的一种执行模式是 Micro-batch。因此不能简单记成 Glue 只能做离线处理。[AWS Glue](https://docs.aws.amazon.com/us_en/glue/latest/dg/glue-streaming-execution-models.html)

### 一个重要组合：Firehose + Glue Data Catalog

假设题目要求

> Automatically convert JSON streaming records into Apache Parquet before delivering them to Amazon S3, with the least operational overhead.

正确架构

```mermaid
flowchart TD
    A[JSON Events] --> B[Amazon Data Firehose]
    C[Glue Data Catalog · Table Schema] -.->|Provide Schema| B
    B --> D[JSON to Parquet Conversion]
    D --> E[S3 Data Lake]
    E --> F[Athena]

    style B fill:#d5f5e3
    style C fill:#fff2cc
```

这里不需要额外运行 Glue ETL Job 或 Lambda。

Firehose 可以利用 Glue Data Catalog 的表结构，原生执行 JSON 到 Parquet 或 ORC 的转换。[Amazon Data Firehose](https://docs.aws.amazon.com/firehose/latest/APIReference/API_DataFormatConversionConfiguration.html)

这是非常值得记住的服务组合。

---

## 六、为什么大家都要把 JSON / CSV 转换为 Parquet？

这与 Athena 的查询性能和成本直接相关。

### CSV：Row-based Storage

| ID | Country | Amount | Email |
|---|---|---:|---|
| 1 | AU | 100 | a@example.com |
| 2 | US | 200 | b@example.com |
| 3 | AU | 300 | c@example.com |

假设执行

```sql
SELECT SUM(amount)
FROM transactions
WHERE country = 'AU';
```

实际只需要两个字段

- country
- amount

Parquet 使用列式存储，可以减少不必要的列读取。

```mermaid
flowchart TD
    A[SQL Query] --> B{Storage Format}

    B --> C[CSV Row-based]
    B --> D[Parquet Column-based]

    C --> E[Read ID Country Amount Email]
    D --> F[Read Country Amount]

    E --> G[More Data Scanned]
    F --> H[Less Data Scanned]

    style G fill:#fadbd8
    style H fill:#d5f5e3
```

#### 再加上 Partitioning

```text
s3://data/transactions/
    year=2026/
        month=11/
        month=12/
    year=2027/
        month=01/
```

查询

```sql
SELECT SUM(amount)
FROM transactions
WHERE year = '2026'
  AND month = '12';
```

如果表正确配置了分区，查询可以跳过其他月份。

#### Athena 成本优化四件套

| 技术 | 作用 |
|---|---|
| Parquet / ORC | 减少不需要的列读取 |
| Partitioning | 跳过不相关数据分区 |
| Compression | 减少扫描的数据量 |
| File Compaction | 减少大量小文件带来的开销 |

考试看到

**Reduce Athena query costs / Reduce data scanned / Improve query performance**

优先想到这些技术。

---

## 七、Athena vs Redshift vs Redshift Spectrum

这三个都能使用 SQL，是 SAA 很容易混淆的部分。

### 7.1 Athena

```mermaid
flowchart TD
    A[Analyst] -->|SQL| B[Athena]
    B -.->|Schema| C[Glue Data Catalog]
    B -->|Scan Data| D[S3 Data Lake]
    B --> E[Query Results]
```

适合

- 临时查询。
- 分析历史日志。
- 查询 S3 中的 CloudTrail Logs。
- 查询 VPC Flow Logs。
- 无须管理数据库服务器。

典型关键词

**Serverless + Ad hoc SQL + S3**

### 7.2 Amazon Redshift

Redshift 是 OLAP 数据仓库。

```mermaid
flowchart TD
    A[S3] -->|COPY| D[Redshift]
    B[RDS] -->|ETL| D
    C[Other Sources] --> D

    D --> E[Complex SQL]
    D --> F[BI Reports]
    D --> G[Business Analytics]
```

适合

- 大规模数据仓库。
- 复杂 SQL Join。
- 重复执行的分析查询。
- 企业级 BI 报表。
- 多个业务系统的数据汇总。

Redshift 同时提供 Provisioned 和 Serverless 选择。

### 7.3 Redshift Spectrum

允许 Redshift 查询仍然存储在 S3 中的数据。

```mermaid
flowchart TD
    A[Redshift SQL Query] --> B[Redshift Query Engine]

    B --> C[Internal Redshift Tables]
    B --> D[Redshift Spectrum]

    D -.-> E[Glue Data Catalog]
    D --> F[S3 External Tables]

    C --> G[Joined Results]
    F --> G

    style D fill:#d5f5e3
```

假设

- 最近三个月的交易保存在 Redshift。
- 过去七年的交易保存在 S3。

可以直接将两者联合查询，而不需要提前将所有历史数据导入 Redshift。

```sql
SELECT customer_id, SUM(amount)
FROM (
    SELECT customer_id, amount
    FROM recent_transactions

    UNION ALL

    SELECT customer_id, amount
    FROM spectrum.historical_transactions
) t
GROUP BY customer_id;
```

### 三者对比

| 特性 | Athena | Redshift | Redshift Spectrum |
|---|---|---|---|
| 主要定位 | Serverless SQL | Data Warehouse | Redshift 外部数据查询 |
| 查询 S3 | ✅ | 可加载及外部查询 | ✅ |
| 数据需要提前导入 | ❌ | 内部表需要 | ❌ |
| 依赖 Redshift 环境 | ❌ | 自身 | ✅ |
| 临时查询 | 非常适合 | 支持 | 支持 |
| 企业数据仓库 | 非主要定位 | ✅ | 扩展现有仓库 |
| 关键词 | Ad hoc | OLAP / MPP | External tables |

特别注意

**Athena 和 Spectrum 都可以查询 S3，看到已有 Redshift 并要求 Join 本地表与 S3 外部表时，优先考虑 Spectrum。**

---

## 八、EMR vs Glue

你之前也问过 EMR 是做什么的。

EMR 是 AWS 的大数据处理平台，支持 Apache Spark、Hadoop、Hive 等生态。

```mermaid
flowchart TD
    A[S3 Data Lake] --> B[Amazon EMR]

    B --> C[Apache Spark]
    B --> D[Hadoop]
    B --> E[Hive]
    B --> F[Other Big Data Frameworks]

    C --> G[Large-scale Data Processing]
    D --> G
    E --> G
    F --> G
    G --> H[S3 / Redshift]
```

#### Glue 和 EMR 为什么容易混淆？

因为它们都可以运行 Spark。

| 对比 | Glue | EMR |
|---|---|---|
| 定位 | 托管数据集成和 ETL | 大数据计算平台 |
| Spark | ✅ | ✅ |
| Serverless | ✅ | ✅ EMR Serverless |
| Hadoop 生态控制 | 较有限 | 更灵活 |
| 自动发现 Schema | Glue Crawler | 可集成 Glue |
| 自定义运行环境 | 有一定支持 | 通常更灵活 |
| 已有 Hadoop 工作负载迁移 | 非首选 | ✅ |
| 简单托管 ETL | ✅ | 可以实现 |

AWS 的分析服务选型指南也指出，Glue、EMR 和 Athena 的计算能力有所重叠，需要根据实际工作流选择。[AWS Decision Guides](https://docs.aws.amazon.com/decision-guides/latest/decision-guides/analytics-on-aws-how-to-choose.html)

#### 考试判断

- Existing Hadoop Cluster → **EMR**
- Migrate existing Spark workloads with custom dependencies → **EMR**
- Serverless ETL with minimal administration → **Glue**
- Automatically discover schema → **Glue Crawler**

---

## 九、Lake Formation：Data Lake 权限治理

假设公司不同部门使用同一个 S3 Data Lake。

| 部门 | 允许访问 |
|---|---|
| Finance | 所有交易金额 |
| Marketing | 用户所在国家 |
| Customer Support | 部分客户字段 |
| Analyst | 脱敏后的数据 |

如果只使用 S3 Bucket Policy，要处理列级、行级权限会很困难。

这时候考虑 **AWS Lake Formation**。

```mermaid
flowchart TD
    A[Finance Team] --> D[Athena]
    B[Marketing Team] --> D
    C[Analyst Team] --> D

    D --> E[Lake Formation Permissions]
    E --> F[Glue Data Catalog]
    E --> G[Data Filters]

    D -->|获准后读取| H[S3 Data Lake]
    G -.-> D

    style E fill:#fff2cc
    style F fill:#d6eaf8
```

#### 各组件关系

| 服务 | 管理内容 |
|---|---|
| S3 | 实际数据 |
| Glue Data Catalog | 数据结构和位置 |
| Lake Formation | 集中式数据湖权限及细粒度访问控制 |
| Athena | 执行 SQL |
| QuickSight | 可视化结果 |
| KMS | 加密密钥 |
| IAM | AWS 身份和服务权限 |

Lake Formation 可以对受其治理、通过兼容分析服务访问的数据配置表级、列级、行级等权限。

考试关键词

- Centralized data lake governance
- Fine-grained access control
- Column-level permissions
- Row-level filtering
- Cross-account data sharing

---

## 十、OpenSearch vs QuickSight

这两个都可以提供 Dashboard，但使用目的不同。

| 对比 | OpenSearch | QuickSight |
|---|---|---|
| 核心能力 | 搜索与日志分析 | 商业智能 BI |
| 类似产品 | Elasticsearch + Kibana | Power BI / Tableau |
| Full-text search | ✅ | 非主要用途 |
| 实时错误日志分析 | ✅ | 非主要用途 |
| 企业经营报表 | 可以 | ✅ |
| 查询 Athena / Redshift 数据制作报表 | 非主要定位 | ✅ |

```mermaid
flowchart TD
    A[Application Logs] --> B[Firehose]
    B --> C[OpenSearch]
    C --> D[OpenSearch Dashboards]
    D --> E[Engineering Team]

    F[Business Transactions] --> G[S3 / Redshift]
    G --> H[Athena / Redshift SQL]
    H --> I[QuickSight]
    I --> J[Management Team]
```

结合你的工作经历

- 查询某个 `traceId` 对应的所有日志 → OpenSearch。
- 分析本月不同市场的交易金额 → QuickSight + Athena / Redshift。
- 统计最近5分钟的错误趋势 → Flink / Lambda + OpenSearch。

---

## 十一、最终 SAA 考点关键词速查表

| AWS 服务 | 核心职责 | 英文关键词 |
|---|---|---|
| **Kinesis Data Streams** | 实时事件流 | Real-time, replay, multiple consumers |
| **Amazon MSK** | 托管 Kafka | Existing Kafka workloads |
| **Data Firehose** | 自动投递数据 | Near real-time, deliver, buffer |
| **Lambda** | 自定义事件处理 | Event-driven, batch processing |
| **Apache Flink** | 有状态实时计算 | Stateful, sliding window, stream join |
| **Glue Crawler** | 自动发现数据结构 | Automatically discover schema |
| **Glue Data Catalog** | 集中元数据管理 | Central metadata repository |
| **Glue ETL** | 数据清洗转换 | Serverless ETL, transform |
| **Glue Schema Registry** | 管理流消息结构 | Schema evolution, compatibility |
| **Glue DataBrew** | 可视化数据准备 | Visual data preparation, no code |
| **EMR** | 大数据计算 | Hadoop, Spark, Hive |
| **Athena** | S3 SQL 查询 | Serverless, ad hoc SQL |
| **Redshift** | 数据仓库 | OLAP, MPP, data warehouse |
| **Redshift Spectrum** | 查询 S3 外部表 | External tables, without loading |
| **Lake Formation** | 数据湖治理 | Fine-grained permissions |
| **OpenSearch** | 搜索日志分析 | Full-text search, log analytics |
| **QuickSight** | 商业智能 | BI, visualization, business dashboard |
| **AppFlow** | SaaS 数据集成 | Salesforce, SaaS integration |
| **DMS** | 数据库迁移 | CDC, minimal downtime |
| **DataSync** | 文件数据迁移 | NFS, SMB, scheduled transfer |

---

## 十二、综合测试

保留当时讨论的英文题面，题后按原编号给出选项依据。

#### Q1

A company stores several terabytes of JSON files in Amazon S3. New datasets with different schemas are added every day. The company wants to automatically identify the schemas and make the datasets available for SQL queries without manually defining tables. Which combination should be used? **(Select TWO)**

A. AWS Glue Crawler  
B. Amazon Data Firehose  
C. AWS Glue Data Catalog  
D. Amazon Redshift provisioned cluster  
E. Amazon MSK

#### Q2

A company wants to continuously deliver JSON application events to Amazon S3 in Apache Parquet format. The company wants to minimize custom code and operational overhead.

A. Kinesis Data Streams with an EC2 consumer running Spark.  
B. Amazon Data Firehose with built-in format conversion using AWS Glue Data Catalog.  
C. Amazon Athena with scheduled SELECT queries.  
D. Amazon SQS with an Amazon EMR cluster.

#### Q3

A financial institution needs to detect suspicious transactions by calculating the total transaction amount for each customer over a continuously updated five-minute window. The solution must handle out-of-order events.

A. Amazon Data Firehose  
B. AWS Glue Crawler  
C. Amazon Managed Service for Apache Flink  
D. Amazon Redshift Spectrum

#### Q4

A company maintains an existing Amazon Redshift data warehouse. Historical data is stored in Amazon S3. Analysts need to join historical records with existing warehouse tables without importing historical data.

A. Amazon Athena  
B. AWS Glue ETL  
C. Amazon EMR  
D. Amazon Redshift Spectrum

#### Q5

A company wants to reduce the cost of Athena queries against 100 TB of uncompressed CSV files. Most queries retrieve only three columns and filter records by transaction date.

Which TWO actions should be taken?

A. Convert the files to Apache Parquet.  
B. Enable S3 Transfer Acceleration.  
C. Partition the dataset by transaction date.  
D. Enable S3 Cross-Region Replication.  
E. Increase the number of Glue Crawlers.

#### Q6

A company operates an S3 data lake shared by multiple business units. The finance department must access all columns, while the marketing department must be prevented from accessing salary and personal identification columns. The company wants centralized permissions management.

A. AWS IAM Access Analyzer  
B. AWS Lake Formation  
C. Amazon Macie  
D. AWS Glue Crawler

#### Q7

A company wants to migrate an existing on-premises Hadoop and Spark processing platform to AWS. The applications use custom libraries, Hive, and existing distributed processing scripts. The company wants to minimize application changes.

A. AWS Glue Data Catalog  
B. Amazon Athena  
C. Amazon EMR  
D. Amazon Data Firehose

#### Q8

A company needs to clean, deduplicate, and join several datasets in S3 every night. The transformed data must be written back to S3 in Parquet format. The company does not want to manage compute infrastructure.

A. AWS Glue ETL  
B. Amazon OpenSearch Service  
C. AWS Glue Crawler  
D. Amazon Kinesis Data Streams

#### Q9

A company wants to ingest application logs continuously and enable engineers to search for specific error messages and request IDs within seconds through a dashboard.

A. Amazon Data Firehose + Amazon OpenSearch Service  
B. AWS Glue Crawler + Amazon QuickSight  
C. Amazon DataSync + Amazon Athena  
D. Amazon Redshift Spectrum + Amazon S3 Glacier

#### Q10

A company needs three independent applications to process the same real-time event stream. One application performs fraud detection, another updates a dashboard, and the third archives events. Each application must be able to replay previously processed events independently.

A. Amazon Data Firehose  
B. Amazon SQS Standard  
C. Amazon SNS alone  
D. Amazon Kinesis Data Streams

---

**这10道题覆盖了整个 Analytics 专题的主要选型逻辑。** 特别留意 Q1、Q2、Q5、Q6、Q8，它们涉及 Glue、Athena 和 Lake Formation 之间的关系。
### 逐题批改与排除理由

| 练习 | 作答 → 正解 | 推理 |
|---|---|---|
| 1 | AB → AC | 文件已在 S3，缺少自动识别和登记。Crawler 做发现，Catalog 保存可共享的表定义。Firehose 没有待投递的流 |
| 2 | B → B | 这次数据正在流入，Firehose 借 Catalog 的结构转换格式，少写转换代码 |
| 3 | C → C | 持续滑动窗口、乱序与按客户维护状态共同指向 Flink |
| 4 | D → D | 已有 Redshift 内表，要在同一仓库查询外部历史数据，Spectrum 省去重新装载 |
| 5 | CA → AC | 少列用 Parquet，按日期筛选用分区。上传加速不降低 SQL 扫描量 |
| 6 | B → B | Lake Formation 在集成的数据访问路径上执行列权限。Macie 发现敏感信息，单独使用不能做列级授权 |
| 7 | C → C | Hive、自有依赖和原 Hadoop 脚本使运行时兼容性优先于新写 ETL |
| 8 | A → A | 去重、Join 和输出新文件要真正读写数据。Crawler 只更新元数据 |
| 9 | A → A | Firehose 投递，OpenSearch 索引并让工程师检索。秒级可见性还需验证缓冲与索引刷新时间 |
| 10 | D → D | 三个应用需独立重放，Kinesis 在保留期内允许各自读取。单一队列的竞争消费不符合要求 |

**最后记住三种 schema。** Glue Crawler 从已有文件推断结构，Catalog 让不同引擎共用表定义，Schema Registry 管生产者与消费者之间的消息结构兼容性。是否需要 ETL 取决于要不要改变数据本身。回看 [讨论路线](#start) 或 [选型速查](#fast)。
