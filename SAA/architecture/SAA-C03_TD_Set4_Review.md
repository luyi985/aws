# AWS SAA-C03 Set 4 · 架构知识复习手册

从一次请求、一次数据复制或一次故障开始，沿着链路判断每个服务**收到什么、做什么决定、把什么交给下一步**。先用下表找主题，再看流程图和条件变化。每个专题都可以独立阅读。

## SAA 关键词 → 服务与架构

| 英文线索 | 先确认的条件 | 服务或架构 |
|---|---|---|
| `known object key` / `only a prefix` | 是下载对象还是列出文件名？ | [S3](#s3) 下载用 `GetObject + object ARN`，列举用 `ListBucket + bucket ARN`，用 `s3:prefix` 限定列举 |
| `same account` / `cross-account using its own role` | S3 实际看到哪个账号的身份？ | [IAM + Bucket Policy](#s3) 同账号按有效授权判断，跨账号直连检查两边 |
| `assume a role in the bucket owner's account` | STS 签发的是哪个账号角色的会话？ | [STS AssumeRole](#identity) 先检查角色信任与调用权限，再用新身份判断 S3 |
| `publicly readable` / `allow all origins` | 是匿名授权，还是让网页脚本读跨源响应？ | [S3 公共访问与 CORS](#s3) |
| `private S3 origin` / `public website` | 谁可以直接向 S3 取对象？ | [CloudFront + OAC + Bucket Policy](#s3)，S3 REST origin |
| `existing SSE-KMS objects` / `external account` | 旧对象现在用哪把 key？外部角色能否对这把 key 解密？ | [S3 + customer managed KMS key](#s3)，现有对象按需重加密 |
| `SSE-KMS multipart upload` | 当前 S3 操作需要调用哪些 KMS API？ | [S3 + KMS](#s3)，`GenerateDataKey` 与 `Decrypt` |
| `shared dataset` / `requester pays for download` | 要改变付款方、同步数据，还是改变访问入口？ | [Requester Pays、CRR 与 MRAP](#s3) 分别处理 |
| `read-heavy` / `offload analytics` | 需要增加读吞吐或隔离查询，还是要自动接管？ | [Read Replica / Multi-AZ](#database)，先看是实例型还是集群型 |
| `OS processes` / `RDS child processes` | 指标要到实例总体还是 OS 进程？ | [RDS Enhanced Monitoring](#database) 看进程，CloudWatch Metrics 看常规指标 |
| `preconfigured RCU/WCU` / `throttling` | Provisioned 容量不足，还是某些 key 太热？ | [DynamoDB Auto Scaling](#database)，再与 On-Demand、分区设计比较 |
| `existing CSV in S3` / `standard SQL` | 只验证数据，还是需要长期维护数据仓库？ | [Athena](#database) 原地查询。复杂、持续的 OLAP 需求再看 Redshift |
| `vendor software` / `minimize data transfer` | 要在哪里运行代码，数据又已经在哪里？ | [同 Region EC2 + S3](#performance)，批量动作可由 Batch Operations 编排 |
| `data already replicated` / `highest I/O` | 是否已有应用级冗余，谁承担当机后的重建？ | [Storage Optimized + Instance Store](#performance)，持久卷场景比较 EBS |
| `io1 10 GiB` / `low latency` | 配置是否合法，还是延迟由并发与积压造成？ | [EBS io1 规格与队列](#performance) |
| `OS-bypass` / `inter-instance communication` | 两端都是 EC2，还是本地走专线进 VPC？ | [EFA 与 Direct Connect Private VIF](#performance) |
| `near users` / `real-time clickstream` | 边缘要执行代码，区域还要处理流吗？ | [CloudFront + Lambda@Edge + Kinesis + S3](#events) |
| `duplicate orders` / `ordered within a group` | 重复发生在生产者重发，还是消费者业务已经执行？ | [SQS FIFO + 消费端幂等](#events) |
| `entire Region outage` / `snapshot restore` | 整区故障后，哪个 Region 有可恢复数据？ | [Redshift Cross-Region Snapshot Copy](#events) |
| `upcoming AWS maintenance` / `status check failed` | 事件尚未发生，还是指标已经异常？ | [AWS Health / CloudWatch → SNS](#events) |
| `PDF` + `PHI` + `object-level API` | 要读文件内容、识别敏感内容，还是记录谁访问？ | [Textract 和 Comprehend Medical 处理内容，CloudTrail 记录 S3 数据事件](#events) |
| `LDAP incompatible with SAML` / `short-lived AWS credentials` | 谁验证目录用户，谁可以签 AWS 凭证？ | [自建 Identity Broker + STS](#identity) |
| `custom domain` / `third-party certificate` | TLS 握手在哪个服务终止，证书应该在哪个 Region？ | [ACM、ALB、CloudFront、API Gateway、Route 53](#identity) |
| `running VMs` / `SMB files` / `image already in S3` | 搬整台服务器、文件，还是把现成镜像变为 AMI？ | [MGN、DataSync、VM Import/Export](#migration) |
| `prevent launch` / `share with other accounts` / `discover installed software` | 要执行规则、共享规则，还是发现安装？ | [License Manager hard limit、RAM、SSM Inventory](#migration) |

## 专题目录

1. [S3 请求、加密、跨区复制与付费](#s3)
2. [数据库读取、监控、容量和分析](#database)
3. [企业身份、证书和请求入口](#identity)
4. [边缘计算、队列、灾备和事件](#events)
5. [数据转换、磁盘性能与 HPC](#performance)
6. [迁移路径与许可证治理](#migration)

[聊天练习与复测](#practice) · [TD 原题、原选与逐项解析](#td-questions) · [成绩与来源](#index)

<a id="s3"></a>

## 一、S3 请求、加密、跨区复制与付费

围绕同一个 `reports/may.csv` 按四个问题学：**谁能访问、谁能解密、访问哪个 Region、谁来付钱**。IAM、Bucket Policy 和 KMS 回答权限。CRR 与 MRAP 解决数据在哪儿和流量去哪里。Requester Pays 决定费用归属。改动其中一层，其他层依旧各自评估。

<a id="s3-request"></a>

### 从同一个 S3 对象走通授权、BPA 和 KMS

一直用账号 A 的私有桶 `media-prod` 和对象 `reports/may.csv`。先描述一次请求「谁，用哪一种凭证，通过哪条路径，要对什么对象做什么操作」。再查授权、适用限制、加密和浏览器行为。

```mermaid
flowchart TD
    I["身份、操作、资源和请求上下文"] --> S["S3 授权 · IAM、Bucket Policy、ACL 与适用限制"]
    S -->|"对象使用 SSE-KMS"| K["KMS key 权限"]
    S -->|"对象使用 SSE-S3"| O["S3 返回对象"]
    K -->|"允许解密"| O
    O -->|"跨源网页脚本"| C["浏览器根据 CORS 读取响应"]
```

#### 第一步 · 先匹配操作和资源

| 操作 | Action | Resource 或条件 |
|---|---|---|
| 下载已知 key | `s3:GetObject` | `arn:aws:s3:::media-prod/reports/may.csv` 或 `reports/*` 对象 ARN 模式 |
| 列出桶内文件 | `s3:ListBucket` | 桶 ARN `arn:aws:s3:::media-prod`，可用 `s3:prefix` 限定列出的范围 |
| 上传到前缀 | `s3:PutObject` | `arn:aws:s3:::media-prod/reports/*` |
| 读取指定版本 | `s3:GetObjectVersion` | 匹配对象 ARN，适用于指定版本的请求 |

知道完整 key，可以只授予 GetObject。ListBucket 控制列举路径，无法授予对象下载。Q57 之后的“只公开一个 prefix”也应把对象 ARN 写在 GetObject 的资源上。 [S3 Bucket 与 Object 操作](https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-with-s3-policy-actions.html) · [条件键](https://docs.aws.amazon.com/AmazonS3/latest/userguide/amazon-s3-policy-keys.html)

拿同一策略的两条 statement 来读。第一条是 `ListBucket`，资源指向桶，`s3:prefix` 只允许列出 `reports/*`。第二条是 `GetObject`，资源指向 `media-prod/reports/*`。列桶根目录时，第一条的 prefix 条件不匹配，第二条的 Action 也不匹配。读 `reports/may.csv` 时，匹配第二条就有这项 Allow，`ListBucket` 的 prefix 条件无需在这次下载上成立。若读的是 `finance/salary.csv`，第二条资源不匹配。**先逐条检查同一 statement 的 Action、Resource 和 Condition，再在适用的策略层合并结果。**

#### 第二步 · 同账号和跨账号分别谁来 Allow？

| 场景 | 如何判断 |
|---|---|
| **同账号**，A 的 AppRole 读 A 的桶 | 常规规则是 IAM identity policy 或 Bucket Policy 的有效 Allow 即可，随后检查适用限制。桶策略可以不写该角色的 Allow。 |
| **跨账号直连**，B 的 PartnerReadRole 用自己的凭证读 A 的桶 | B 的角色 IAM policy 要允许 GetObject，A 的 Bucket Policy 也要放行这个角色和对象范围。两侧缺任何一边都不够。 |
| **跨账号先 AssumeRole，再读取** | 先核对 B 的调用方能否调用 AssumeRole，以及 A 中目标角色的 trust policy。成功后 S3 看到的是 A 角色的临时会话，若桶也在 A，按同账号访问看该身份的权限。 |
| **Explicit Deny** | 任何适用的明确 Deny 优先。例如 bucket 限定 `aws:SourceVpce`，请求从公网端点来且没有这个上下文时，示例中的 `StringNotEquals` 命中 Deny。 |

权限边界、session policy、SCP/RCP 适用时也要评估。SAA 常规题用上表打底，实际故障要检查日志里的真实 principal、上下文、动作和资源。Dev 切到 Prod Role 后，以 Prod 会话访问，权限沿当前身份判断。 [IAM 策略评估](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic.html) · [跨账号策略评估](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic-cross-account.html) · [S3 VPC Endpoint 限制示例](https://docs.aws.amazon.com/AmazonS3/latest/userguide/example-bucket-policies-vpc-endpoint.html)

```mermaid
flowchart TD
    R["S3 收到签名 GET"] --> P{"签名来自哪个账号？"}
    P -->|"桶所在账号 A"| S["按同账号规则找有效 IAM 或资源授权"]
    P -->|"外部账号 B"| X["既查 B 的角色权限，也查 A 的 Bucket Policy"]
    P -->|"B 已 AssumeRole 到 A"| A["用 A 角色临时凭证签名，回到同账号规则"]
    S --> D["所有路径都检查适用的 Explicit Deny"]
    X --> D
    A --> S
```

思考顺序是先确定**签名身份**。同一个人用原来的 B 凭证访问，和换成 A 角色的 STS 凭证访问，会走两条不同的授权路径。跨账号共享时，**允许谁 AssumeRole** 写在目标角色的 trust policy，**该角色能做什么**由它的有效权限规定。这个区别也解释了为什么浏览器有签名或 URL，命中 bucket 的网络 Deny 时依旧会被拦住。

#### 第三步 · 四个 Block Public Access 开关

| 开关 | 作用 |
|---|---|
| `BlockPublicAcls` | 拒绝通过相关 API 写入新的公共 ACL。 |
| `IgnorePublicAcls` | 忽略已有或新设置的公共 ACL 授权。 |
| `BlockPublicPolicy` | 阻止存入把桶或 Access Point 公共化的策略。 |
| `RestrictPublicBuckets` | **整份策略被判为 public 时**，阻止公共访问并限制跨账号访问，授权的同账号主体和相关 AWS 服务主体是例外。 |

取适用桶、Access Point 和账号上最严格的组合，账号设置也可能继承组织级策略。**指定一个固定外部角色**本身通常可以是非 public 授权。若同一份 Bucket Policy 还有一条无条件 `Principal: "*"` 的 Allow，就可能让整个策略成为 public。启用 RestrictPublicBuckets 时，单独写在另一条 statement 的 partner Allow 也会受限。把公开语句移除后，剩下这些固定角色的规则可以重新按非 public 策略评估。 [Block Public Access 及混合授权示例](https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html) · [Object Ownership](https://docs.aws.amazon.com/AmazonS3/latest/userguide/about-object-ownership.html)

#### 用匿名 GET 单独验证公共访问

```mermaid
flowchart TD
    R["匿名 GET logo.png"] --> S{"S3 对象授权有效？"}
    S -->|"策略或 ACL 授权且未被 BPA 限制"| O["S3 返回对象"]
    S -->|"拒绝"| F["S3 返回 403"]
    O -->|"跨源网页脚本读取"| C["浏览器按 CORS 检查响应"]
```

`publicly readable` 要求没有 AWS 凭证的互联网访客可以直接向 S3 发送 GetObject 并读到对象。`public-facing application` 是背景。浏览器脚本跨源请求是否能看见响应，要另外考虑 CORS。两类判断可这样复现。私有对象的匿名 GET 仍然 403，即使 CORS 允许任意 origin。公开对象可能让 curl 下载成功，同时浏览器 fetch 因 CORS 不匹配而失败。 [S3 公共读取](https://docs.aws.amazon.com/AmazonS3/latest/userguide/granting-public-access.html) · [S3 CORS](https://docs.aws.amazon.com/AmazonS3/latest/userguide/cors.html)

允许匿名用户读取整个对象前缀时，Bucket Policy 把 `Principal: "*"` 对应到 `s3:GetObject` 和匹配的对象 ARN，未来写入的匹配对象也受该策略覆盖。历史题还给了上传时设置 `public-read` 对象 ACL 的方法。新桶默认使用 `Bucket owner enforced`，ACL 会被禁用。公共 ACL 路径要求启用 ACL、每个对象分别授权，而且相关 BPA 不拦截该授权。

#### 第四步 · SSE-KMS 需要同时通过 S3 和 KMS

```mermaid
sequenceDiagram
    participant C as 客户端角色
    participant S as S3
    participant K as KMS
    C->>S: PutObject
    S->>K: GenerateDataKey
    K-->>S: 明文 data key 与包裹后的 data key
    Note over S: 数据用 data key 加密，保存对象密文和包裹后的 data key
    C->>S: GetObject
    S->>K: Decrypt 包裹后的 data key
    K-->>S: 明文 data key
    S-->>C: 解密后的对象经连接返回
```

上图是典型信封加密路径。**KMS key 保护 data key，data key 加密文件数据**。S3 对普通 SSE-KMS PUT 需要有效 `kms:GenerateDataKey`，GET 需要 `kms:Decrypt`；multipart upload 两者都需要。读题看到 `kms:Encrypt` 不必机械匹配“上传”。题目操作实际调用的是 GenerateDataKey。S3 Bucket Keys 可优化部分 KMS 调用，权限判定仍需匹配配置的密钥。 [S3 SSE-KMS](https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingKMSEncryption.html)

跨账号读现有 SSE-KMS 对象时，按两层检查：

1. **S3 层**。外部角色的 IAM 权限和资源侧 Bucket Policy 都允许该对象的 GetObject。
2. **KMS 层**。用可跨账号授权的 customer managed key，密钥所在账号的 key policy 与外部账号的 IAM policy 都放行相应 `kms:Decrypt`。现有对象若用 AWS managed `aws/s3` 加密，先用新 key 重新加密对象。
3. **新旧对象的分界**。修改默认加密只影响后续写入。以前生成的密文不会因桶默认设置变化自动换 key。可以按对象重写或批量更新，操作后核对待访问的对象版本及其加密 key。 [跨账号 KMS 策略](https://docs.aws.amazon.com/kms/latest/developerguide/key-policy-modifying-external-accounts.html) · [S3 默认加密](https://docs.aws.amazon.com/AmazonS3/latest/userguide/default-bucket-encryption.html)

| 失败线索 | 下一步核对 |
|---|---|
| 指定外部角色有 S3 Allow，但旧对象用 `aws/s3` | 找该对象**当前**的 KMS key。要继续跨账号直连，给现有对象换用可授权的 customer managed key，再按账号分别核对 key policy 和 IAM policy。 |
| 相同角色可以下载，也有 S3 multipart 权限，上传却报 KMS 访问错误 | 下载验证了 `kms:Decrypt`。再检查上传能否调用 `kms:GenerateDataKey`。 |
| 新对象可读、旧对象不可读 | 逐个核对对象版本的 key。桶当前默认加密配置无法说明旧版本用了哪一把 key。 |

#### 第五步 · 什么时候想到 Presigned URL、Cognito、OAC 或 Endpoint？

| 题干要求 | 处理方法 |
|---|---|
| 短期下载或上传指定对象 | **Presigned URL**。请求用签发者权限，URL 有具体操作、key 和有效期。临时凭证先到期，签名 URL 也随之过期。 |
| 浏览器需要按用户权限直接多次调 S3 API | **Cognito Identity Pool** 换取临时 AWS 凭证，由关联 IAM Role 限制操作和前缀。User Pool 可作为登录身份来源。 |
| 公众访问网站，S3 bucket 保持私有 | **CloudFront + OAC**。访问者连 CloudFront，OAC 签名回源，Bucket Policy 只允许指定 distribution。回源使用普通 S3 REST endpoint。 |
| 使用老式 S3 website endpoint | CloudFront 会把它当 custom origin。若题目要求 OAC 和私有源桶，改用普通 S3 origin。 |
| 一个桶由多个团队通过不同入口访问 | **S3 Access Point** 按入口做访问策略，底层桶也必须授权或委托。 |
| 只能走指定 endpoint | **Bucket Policy** 限制请求来源 `aws:SourceVpce`。**VPC Endpoint Policy** 限制能通过该端点的请求。即使有预签名 URL，命中桶上的明确 Deny 仍会失败。 |
| 同一个预签名 PUT 用 curl 成功，浏览器的 OPTIONS 失败 | 看 **S3 CORS** 的 Origin、PUT 方法及请求 Header。保留现有的私有对象授权。 |

[Presigned URL](https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-presigned-url.html) · [Cognito Identity Pool](https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-identity.html) · [CloudFront OAC](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-restricting-access-to-s3.html) · [Access Point policies](https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-points-policies.html) · [Endpoint policies](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-access.html)

#### 把聊天里的权限问题串起来复述

用 `reports/may.csv` 做一个固定例子，每次只改一个条件。依次走过**同账号 IAM 允许 → 换外部角色 → 加 VPC Endpoint Deny → 加公共语句并启用 RestrictPublicBuckets → 把对象换成 SSE-KMS**。每一轮画请求路径并用自己的话说出「哪个 principal、哪条策略、哪一步失败」。最后再做读 Policy 判断题。该顺序来自本聊天决定在新 Chat 重学 S3 权限时定下的范围。

### 谁付下载费、谁复制数据、谁负责跨区路由

```mermaid
flowchart LR
    P["伙伴使用有权限的 AWS 身份"] -->|"签名 GET 并接受费用"| R["Requester Pays 源桶"]
    R -->|"返回对象"| P
    R -->|"存储计费"| O["桶所有者"]
    R -->|"请求及相应下载费用"| B["请求者账号"]
```

题干要最小化**数据所有者承担**的 S3 transfer costs，并关闭匿名访问。Requester Pays 把符合条件的请求和数据下载费用转给请求者，桶所有者仍承担存储。Requester Pays 要求已认证请求，客户端用 `x-amz-request-payer: requester` 或 CLI 等效参数确认付费。伙伴还要用 IAM 和 Bucket Policy 等拿到真正的读权限。 [Requester Pays](https://docs.aws.amazon.com/AmazonS3/latest/userguide/RequesterPaysBuckets.html) · [下载请求](https://docs.aws.amazon.com/AmazonS3/latest/userguide/ObjectsinRequesterPaysBuckets.html)

#### CRR、SSE-KMS 和 MRAP 怎样配合？

```mermaid
flowchart LR
    A["客户端"] -->|"MRAP 全局入口"| R["选择 active Region 桶"]
    R --> S["Sydney 桶"]
    R --> T["东京桶"]
    S -->|"异步复制 · 配目标 KMS key"| T
```

| 题干要求 | 机制与约束 |
|---|---|
| **共享原桶，桶主不想承担下载费** | Requester Pays 加私有授权。访问仍可直连源桶。 |
| **欧洲要有实际副本，或跨区灾备** | CRR。源桶、目标桶启用版本控制，S3 假设复制角色，按规则异步写入目标桶。新复制规则通常覆盖后续符合条件的对象。已经存在的 5 TB 用 **S3 Batch Replication** 补齐。 |
| **跨账号复制 SSE-KMS 对象** | 规则显式纳入 SSE-KMS 对象，指定目标 Region 的 KMS key。复制角色需读取源对象版本，获得源 key 的解密权限、目标 bucket 的复制权限与相应目标 key 的加密权限。跨账号还要检查目标 bucket policy 和目标 key policy 放行。 |
| **多 Region 桶给应用一个全局访问端点** | S3 **Multi-Region Access Point** 根据 active routing 状态路由。复制保持两边数据，MRAP 选择访问哪一边。 |
| **主备切换** | Active-passive 配置下主动执行 failover，把备用区域切为 active。Active-active 可以在某个 active 区域发生网络中断时重新路由到其他 active 区域。切流后能读到哪些对象仍取决于复制是否完成。 |

用一个对象推演。Sydney 写入 `reports/may.csv` 后，复制角色先能用**源 Region 的 key**读取受保护数据，再让副本在东京用**目标 Region 的 key**持久化。切流前若东京还没有这个对象，路由切过去也不会生成副本。跨账号时给目的地角色授权 bucket 的写入只放行了 S3 层，KMS key policy 还要允许密钥操作。两项分别核对。 [S3 加密对象复制](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-config-for-kms-objects.html) · [Batch Replication](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-batch-replication-batch.html) · [MRAP 路由状态与故障切换](https://docs.aws.amazon.com/AmazonS3/latest/userguide/FailoverConfiguration.html)

<a id="database"></a>

## 二、数据库读取、监控、容量和分析

数据库方案先定位压力来自哪里。**连接数、CPU、内存**是系统表现，从 CloudWatch 下钻到 RDS Enhanced Monitoring 和 SQL 等待。**读压到 writer**用副本分出一条读路径。**NoSQL 节流**要辨别容量模式和热分区。**数据已经是 S3 文件**，要做 SQL 验证时可以用 Athena 原地查，省去向 OLTP 主库或新仓库导入。

### 从 RDS 指标下钻到 OS 和数据库负载

```mermaid
flowchart LR
    I["RDS DB instance"] -->|"实例内部采样"| E["Enhanced Monitoring agent"]
    E --> L["CloudWatch Logs · RDSOSMetrics"]
    I -->|"RDS 发布标准指标"| M["CloudWatch Metrics"]
```

标准 RDS 指标回答总体 CPU 用量、连接数和可用内存。Enhanced Monitoring 的 agent 在 DB 实例 OS 内采样，可以下钻到 OS 与 RDS 子进程。前者看到 CPU 上升，后者可以继续查哪些进程变忙。要查 SQL、等待事件和 DB load，又是另一层数据库性能分析。 [RDS Enhanced Monitoring](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_Monitoring.OS.html)

### 用读副本分流，并判断何时需要 Multi-AZ

```mermaid
flowchart LR
    A["应用写入"] --> W["RDS MySQL 主库"]
    W -->|"异步复制"| R["一个或多个 Read Replica"]
    U["应用只读请求"] -->|"走副本端点"| R
```

在交易系统里，写入可以继续保留 ACID 事务，同时把允许短暂落后的读取分到副本。应用把写流量送到主库，读流量按所需的一致性选择端点。MySQL Read Replica 异步复制，写后必须立即看到新值的读应走 writer。事务遵循 ACID 与副本数据是否追上是两个问题。 [RDS Read Replicas](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ReadRepl.html)

**易混分支**　RDS **Multi-AZ DB cluster** 有 writer 和可读取的 standby，Aurora 也有 cluster/reader endpoints。看到 Multi-AZ 先确定是 **instance deployment** 还是 **cluster**。单独的异步 Read Replica 可以提升为独立数据库，传统 Multi-AZ standby 的接管由 RDS 自动完成。 [RDS Multi-AZ 部署形态](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/Concepts.MultiAZ.html)

#### 让报表读取与交易写入走不同端点

```mermaid
flowchart LR
    P["ECS Fargate 生产应用"] -->|"业务事务"| W["RDS writer"]
    W -->|"异步复制"| R["RDS Read Replica"]
    T["分析团队"] -->|"查询副本端点"| R
```

副本也可以作为分析团队的专用查询入口，把报表计算和 I/O 从交易应用的主库分出去。题库的 `must not impact` 强调把查询从生产 writer 移走。真实环境仍需关注复制开销和副本延迟。若题目增加跨来源聚合、数据仓库与独立保留需求，才考虑接入 Redshift 之类的 OLAP 系统。 [RDS Read Replicas](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ReadRepl.html)

排障时把两个目标分开问。**用户要写完马上读到自己的写入**，应用让这次读继续走 writer。**分析团队只想跑一批复杂 SQL**，可以连接副本，把可接受的延迟交代清楚。**主节点发生故障后要自动接管**，确认要求的 Multi-AZ 部署形态。只看到 “high availability” 或 “read-heavy” 其中一个词，先读清题目到底在问一次故障还是平时的流量。

### DynamoDB 高峰节流时扩容量还是改分区

```mermaid
flowchart LR
    A["流量经 API Gateway"] --> D["DynamoDB Provisioned 表"]
    D -->|"已消耗容量指标"| M["CloudWatch"]
    M --> S["Application Auto Scaling 目标跟踪"]
    S -->|"调整 provisioned RCU/WCU"| D
```

`preconfigured read and write capacity` 说明现在用 Provisioned。Auto Scaling 根据目标利用率，在最小和最大容量范围内调节。这个闭环有观测和执行延迟。如果流量难预测且想少管理容量，可以比较 On-Demand。它也有前次峰值、预热和配额条件。容量有余却仍有个别键被节流，先看访问模式、热分区、节流原因及 GSI，再决定增加总容量还是调整键。 [DynamoDB Auto Scaling](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/AutoScaling.html) · [On-Demand](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/on-demand-capacity-mode.html)

### S3 已有数据如何原地分析

```mermaid
flowchart LR
    U["提交标准 SQL"] --> A["Athena"]
    A --> C["根据表定义解释 CSV"]
    A -->|"扫描"| S["S3 中的文件"]
    A -->|"保存查询结果"| O["S3 结果位置"]
```

团队拿到一份已经保存到 S3 的 CSV，需要用标准 SQL 低成本验证。Athena 读取 S3 文件，按表定义解释列并执行 SQL，省掉导入数据库的步骤。若以后查询频繁，可结合 Parquet、压缩和分区，减少扫描列和分区。Redshift 更适合持续分析和数据仓库需求。 [Athena 概览](https://docs.aws.amazon.com/athena/latest/ug/what-is.html) · [查询优化](https://docs.aws.amazon.com/athena/latest/ug/performance-tuning.html)

<a id="identity"></a>

## 三、企业身份、证书和请求入口

这里有三种不同的“证明”。员工登录要证明**是谁**，IAM/STS 决定后续 AWS API **以哪个角色调用**。域名证书要让客户端确认**连的是哪个服务端**，DNS 则决定**请求先去哪儿**。从“员工在目录通过登录”到“浏览器建立 HTTPS”，分别沿各自的控制点走。

### 从 LDAP 身份换到可签 AWS 请求的临时凭证

```mermaid
flowchart LR
    U["企业用户"] --> B["自建身份 Broker"]
    B -->|"验证身份或组"| L["企业 LDAP 目录"]
    B -->|"按企业身份映射 IAM 权限"| S["AWS STS"]
    S -->|"临时 AWS 凭证"| B
    B -->|"交付会话所需凭证"| U
```

LDAP 提供企业目录和身份验证。Broker 验证用户、根据企业规则决定用户对应哪个 AWS 权限，再向 STS 请求短期 AWS 凭证，供用户调用 AWS。AWS 侧信任是通过 IAM/STS 建立的。把 LDAP 用户组当作业务映射输入，AWS 真正用于 API 签名的是 STS 凭证。 [IAM 临时凭证与自建 broker](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_temp_request.html)

| 名词 | 一句话角色 |
|---|---|
| LDAP | 查目录、用户组，也可用于验证企业目录身份。 |
| AD Connector | 把受支持 AWS 服务的目录请求转发给已有 Microsoft AD。题目若明确是 Microsoft AD，才走该服务的集成能力。 |
| SAML | IdP 向信任它的 AWS 应用或联邦入口提交身份断言。 |
| SCIM | 用户与组的预配、更新和删除。 |
| IAM Identity Center | 将已识别用户/组分配给 AWS 账号和 permission set，由对应账号的 IAM 角色承载权限。 |
| STS | 发临时 AWS 凭证，使客户端可以签 AWS API 请求。 |

**串起来看**　外部 IdP 可以用 SAML 做登录、SCIM 做用户/组同步。已经有受支持 Microsoft AD 的企业可以考虑 Directory Service 相关集成。题干明确只有不支持 SAML 的 LDAP，且选项给 broker + STS，按该路径判断。 [Identity Center 身份源](https://docs.aws.amazon.com/singlesignon/latest/userguide/manage-your-identity-source.html) · [AD Connector](https://docs.aws.amazon.com/directoryservice/latest/admin-guide/directory_ad_connector.html)

### 域名解析、TLS 握手与 API 路由

```mermaid
flowchart LR
    A["第三方 CA 的证书、私钥和证书链"] --> C["导入 ACM 或 IAM certificate store"]
    C -->|"引用证书 ARN"| L["ALB HTTPS Listener"]
    U["浏览器"] -->|"DNS 解析后 TLS 握手"| L
    L --> T["Target group → EC2"]
```

TLS 握手发生在客户端和 ALB listener。要导入 listener 能引用的证书管理服务。**ACM 优先，IAM certificate store 是原题给的可用方式。** 把证书文件加密存 S3 可以保存材料，ALB 不会从对象地址自动安装它。对于导入 ACM 的第三方证书，按外部 CA 的周期续签并重新导入。 [ALB HTTPS 证书](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/https-listener-certificates.html) · [ACM 导入证书](https://docs.aws.amazon.com/acm/latest/userguide/import-certificate.html)

```mermaid
sequenceDiagram
    participant U as 浏览器
    participant D as DNS
    participant T as TLS 入口
    participant A as 应用或 API stage
    U->>D: 查询 api.example.com
    D-->>U: 返回入口的解析结果
    U->>T: 建连并握手，按域名验证证书
    U->>T: 发送 HTTPS 请求
    T->>A: 按 listener 规则或 API Mapping 转发
```

出现证书题先画 **谁给谁出示证书**。浏览器到 CloudFront 和 CloudFront 到 HTTPS 源站是两条 TLS 连接。加一个 CDN 会多一段回源握手，源站证书与 viewer certificate 要分别满足各自的证书名称和服务规则。Route 53 答复 DNS 查询，ACM 管证书，ALB listener 或 API Gateway custom domain 接收实际请求。

#### 证书 Region 与域名链路

| TLS 终止位置 | 证书 Region | 域名链路 |
|---|---|---|
| ALB HTTPS listener | 与 ALB 相同 | Route 53 Alias → ALB DNS → listener 依 SNI 选对应证书。 |
| CloudFront viewer | `us-east-1` | 用户域名解析到 CloudFront。浏览器握手用 viewer certificate。 |
| CloudFront 向 HTTPS origin 回源 | 按源站所在服务的规则 | 源站给 CloudFront 出示证书。证书名要符合 CloudFront 的回源校验要求。 |
| API Gateway Regional custom domain | 与 API 相同 | DNS 指向 Regional custom domain 的目标。API Mapping 再关联 API / stage。 |
| API Gateway Edge-optimized custom domain | `us-east-1` | DNS 指向 API Gateway 为该域名创建的 CloudFront 目标。 |

**拿 Sydney 举例**　用户访问 `api.example.com`。Route 53 的 Alias 是**业务流量记录**，将名字解析到 ALB 或 API Gateway 的相应目标。ACM DNS 验证给的随机 CNAME 是**域名控制权记录**，供 ACM 验证和符合条件时续期。API Mapping 是 API Gateway 内部的路径到 API/stage 映射。默认的 `execute-api` 地址是另一条已提供的访问入口，设置自定义域名时才需为你自己的名字建相应 DNS 记录。 [CloudFront 证书 Region](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cnames-and-https-requirements.html) · [API Gateway 域名证书](https://docs.aws.amazon.com/apigateway/latest/developerguide/how-to-specify-certificate-for-custom-domain-name.html) · [ACM DNS 验证](https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html)

<a id="events"></a>

## 四、边缘计算、队列、灾备和事件

先找**什么时候、谁知道发生了什么**。客户端产生 clickstream，SQS 保存待消费的消息，AWS Health 发出计划事件，CloudTrail 记录 S3 API。处理链也有不同目标：Kinesis 处理流，FIFO 控制订单消息语义，Redshift 快照解决跨 Region 恢复，EventBridge/SNS 把事件送给运维。

### 按事件来源区分谁处理、谁持久化、谁通知

| 想回答的问题 | 谁最先知道 | 谁继续处理 |
|---|---|---|
| 用户刚点击了什么？ | 浏览器或应用事件采集入口 | Kinesis 和消费者处理流，S3 保存结果供 Athena 查询 |
| 订单状态已经推进了吗？ | 订单消费者或数据库 | 用业务幂等记录决定是否再执行，SQS 留存未确认消息 |
| AWS 下周会维护这台实例吗？ | AWS Health | EventBridge 过滤，SNS 通知 |
| 实例此刻过不了状态检查？ | CloudWatch Metrics | Alarm 触发 SNS 等已配置动作 |
| 谁调用了该 S3 对象 API？ | CloudTrail S3 data events | 查询审计记录 |
| PDF 文件里面有哪些 PHI？ | 文档内容处理链 | Textract 输出文本，Comprehend Medical 消费并识别 |

### 全球 Clickstream 从边缘进入区域流处理

```mermaid
flowchart LR
    U["全球浏览器或移动端"] --> C["CloudFront 边缘"]
    C --> F["Lambda@Edge 处理请求"]
    F -->|"经采集入口写入区域流"| K["Kinesis 与消费者"]
    K -->|"处理后落盘"| S["S3"]
```

题目要求**靠近用户执行逻辑**，也要求**持续处理点击事件流**。Lambda@Edge 可在边缘做请求检查、重写和附加上下文。事件进入区域 Kinesis，由消费者处理，需要时用 Data Firehose 等投递到 S3。Athena 适合查询落盘的数据。Route 53 的 Latency 和 Geoproximity 帮客户端选 DNS 目标，分别依据延迟表现、地理位置及偏移量。 [Lambda@Edge](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/lambda-at-the-edge.html) · [Kinesis](https://docs.aws.amazon.com/streams/latest/dev/introduction.html) · [Route 53 路由策略](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy.html)

**延伸**　CloudFront Functions 适合轻量 viewer request/response 逻辑。需要更多触发点和运行能力时比较 Lambda@Edge。流数据已经落到 S3 并需临时 SQL 时，Athena 可直接读取落盘文件和执行 SQL。 [边缘函数对比](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/edge-functions-choosing.html)

### FIFO 去重与业务幂等分别约束什么

```mermaid
flowchart LR
    A["订单服务发送 order-123"] --> F["SQS FIFO · 发送去重"]
    F --> C["消费者收到消息"]
    C -->|"以 order-123 幂等更新"| D["订单状态"]
    D -->|"处理成功后删除消息"| F
```

标准队列具备 at-least-once 语义。FIFO 提供发送去重和按 `MessageGroupId` 分组顺序。生产者在 5 分钟去重窗口内用相同 ID 重发，可以防止重复入队。消费端仍存在“已改订单状态但未删消息”的失败窗口，消息重新可见后可能再次被取到。业务上的一次性效果，用订单 ID 做唯一约束、条件写或幂等记录。 [SQS FIFO 去重](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/FIFO-queues-exactly-once-processing.html) · [可见性超时](https://docs.aws.amazon.com/AWSSimpleQueueService/latest/SQSDeveloperGuide/sqs-visibility-timeout.html)

### 用跨区快照恢复 Redshift

```mermaid
flowchart LR
    A["主 Region · Redshift 集群"] --> S["Redshift 托管快照"]
    S -->|"跨 Region 自动复制"| B["灾备 Region · 快照"]
    B -->|"故障时 restore"| C["灾备 Region · 新集群"]
```

**故障边界是整个 Region。** 另一 Region 必须有可恢复的快照。加密 Redshift 快照跨区复制时，典型做法是目标 Region 配 KMS key 和 snapshot copy grant。最后一个已经复制完成的恢复点影响 RPO，恢复集群、校验和切换应用连接影响 RTO。 [Redshift 跨区快照](https://docs.aws.amazon.com/redshift/latest/mgmt/cross-region-snapshot-copy.html) · [加密快照复制授权](https://docs.aws.amazon.com/redshift/latest/mgmt/xregioncopy-kms-encrypted-snapshot.html)

### 计划维护通知与当前状态告警

```mermaid
flowchart LR
    H["AWS Health · 计划维护或账号事件"] --> E["EventBridge · 匹配 EC2 Health 事件"]
    E --> S["SNS · 通知运维"]
    M["EC2 状态检查"] --> C["CloudWatch Alarm · 发现当前异常"]
    C --> S
```

提前感知 AWS 计划事件时，先找知道维护安排的服务。**AWS Health 知道计划活动，EventBridge 匹配事件，SNS 投递通知。** AWS Health 既有服务公开事件，也有账号特定事件。CloudWatch StatusCheckFailed 适合发现当前的实例或系统检查失败。 [AWS Health 与 EventBridge](https://docs.aws.amazon.com/health/latest/ug/cloudwatch-events-health.html) · [EC2 scheduled events](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/monitoring-instances-status-check_sched.html)

### 医疗 PDF 的内容识别与对象访问审计

```mermaid
flowchart LR
    P["医护上传 PDF"] --> L["API Gateway → Lambda"]
    L --> S["S3 存储对象"]
    S --> T["Textract 提取文字"]
    T --> M["Comprehend Medical 识别 PHI"]
    S -->|"记录启用的数据事件"| C["CloudTrail S3 data events"]
```

两条链各有职责。**内容链**用 Textract 从 PDF 提取文字，再用 Comprehend Medical 识别文本里的 PHI。PDF 可以走异步提取，完成后取回提取结果，再调用识别 API。**对象操作审计链**对相关桶启用 CloudTrail S3 data events，记录 GetObject、PutObject 等请求。**TD 选 D，但 D 只把内容识别写全了。** 完整架构还要启用对象数据事件。采用相关服务也不能单独证明整个应用符合法规要求。 [Textract 异步处理](https://docs.aws.amazon.com/textract/latest/dg/async.html) · [DetectPHI](https://docs.aws.amazon.com/comprehend-medical/latest/api/API_DetectPHI.html) · [S3 CloudTrail 日志](https://docs.aws.amazon.com/AmazonS3/latest/userguide/cloudtrail-logging-s3-info.html)

**关联选型**　文档文字提取用 Textract，语音转文本用 Transcribe，普通文本 NLP 用 Comprehend，医疗文本 PHI 用 Comprehend Medical。发现 S3 中敏感数据也可看 Macie，按服务支持的数据类型和发现目标选择。 [Amazon Macie](https://docs.aws.amazon.com/macie/latest/user/what-is-macie.html)

<a id="performance"></a>

## 五、数据转换、磁盘性能与 HPC

遇到 “high performance” 先看**哪段路径慢**。200 TB 文件转换强调计算靠近数据。数据库磁盘关注本地盘还是持久卷、单次 I/O 大小和排队。HPC 则关心 EC2 节点之间的通信。换一个瓶颈，对应的 AWS 服务就变了。

### 把文件转换算力放到数据所在 Region

```mermaid
flowchart LR
    S["同 Region S3 源文件"] -->|"读取对象"| E["EC2 安装厂商软件并转换"]
    E -->|"上传标准格式"| T["同 Region S3 目标位置"]
```

供应商程序需要可安装软件的计算环境。**把计算移到数据所在 Region**，避免先把 200 TB 拉到本地或另一区域。直接同 Region 的 S3↔EC2 传输通常无区域间传输费，EC2、S3 请求、存储和路径上其他计费服务另算。 [AWS 数据传输说明](https://aws.amazon.com/about-aws/global-infrastructure/global-network/faqs/)

**延伸**　S3 Batch Operations 常见关键词是 `millions of existing objects` / `manifest` / `job report`。可以批量复制、打标签或调用 Lambda。专用软件有大临时空间或长时间运行需求时，先衡量计算环境是否合适。 [Batch Operations 调用 Lambda](https://docs.aws.amazon.com/AmazonS3/latest/userguide/batch-ops-invoke-lambda.html)

### Instance Store 与 EBS 怎么选

```mermaid
flowchart LR
    D["NoSQL 节点 A"] -->|"本地 I/O"| A["Instance Store"]
    D -->|"应用层复制"| N["其他 NoSQL 节点"]
    N -->|"独立落盘"| B["其他节点的存储"]
```

数据库自行负责多副本、且 I/O 吞吐优先时，可以利用本地盘缩短数据路径。Storage Optimized 配本地 Instance Store 适合本地高 IOPS/带宽路径。实例 stop、hibernate、terminate 或底层盘丢失时，需要靠独立节点上的副本重建。普通 reboot 通常保留数据。若要求卷在实例生命周期之外保留、可重新挂载、定期快照，EBS 的持久块存储更符合需求。 [Instance Store 生命周期](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/instance-store-lifetime.html)

### 怎样一起看 EBS IOPS、吞吐、队列和延迟

```mermaid
flowchart LR
    A["应用发 I/O"] --> Q["Outstanding I/O · 队列"]
    Q --> V["10 GiB io1 · 最高 500 IOPS"]
    V --> R["EBS 返回完成确认"]
```

**先算配置是否合法**。io1 的比率上限是 50 IOPS/GiB，`10 × 50 = 500 IOPS`。然后看延迟。适量并发能让卷充分工作，持续超出卷和实例链路的服务能力时，队列积压会增加请求等待。题库的 “low queue length” 是低积压的事务场景。生产调优要结合 I/O 大小、实例 EBS 带宽、平均与尾延迟。 [io1 规格](https://docs.aws.amazon.com/ebs/latest/userguide/provisioned-iops.html) · [EBS I/O 特性](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-io-characteristics.html)

**读图和压测**　IOPS 是每秒次数。吞吐约等于 IOPS × 平均 I/O 大小，仍受两端带宽上限。用 fio 比较时固定其他条件，一次只改 block size 或 iodepth，同时读 MiB/s、IOPS 和 p95/p99。队列持续增长且吞吐已到平台时，继续加深队列通常主要增加等待。不同卷类型用各自配额，别把 io1 50:1 套给 gp3/io2。

### EFA、Placement Group 与 Direct Connect 的作用范围

```mermaid
flowchart LR
    A["节点 A 的 MPI 或训练进程"] --> E1["EFA · OS-bypass"]
    E1 --> N["EC2 节点间通信"]
    N --> E2["节点 B 的 EFA"]
    E2 --> B["节点 B 的应用"]
```

同时看到 **inter-instance communication、低延迟高吞吐和 OS-bypass**，选 EFA。兼容 HPC/ML 软件利用 EFA 做紧耦合通信。Cluster Placement Group 可把实例在同一 AZ 放得更近，优化物理拓扑，可与 EFA 搭配。 [EFA](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/efa.html) · [Placement Groups](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/placement-groups.html)

**关键词**　`on-premises → private VPC` → private VIF。 `OS-bypass / tightly coupled` → EFA。 `physically close / same AZ` → Cluster Placement Group。Spread 倾向隔离少量关键实例，Partition 倾向让大型分布式系统按分区隔离故障域。 [Direct Connect VIF](https://docs.aws.amazon.com/directconnect/latest/UserGuide/WorkingWithVirtualInterfaces.html)

<a id="migration"></a>

## 六、迁移路径与许可证治理

迁移选型先看**迁移单元**和**何时切换**。整机、文件和镜像有不同起点。迁移完后，EC2 启动还可能受许可证约束。把许可配置关联到批准的 AMI，License Manager 才能在这条启动路径核算。跨账号共享规则和发现旧机器上的软件是另外两个动作。

### 按迁移单元选 MGN、DataSync 或 VM Import/Export

```mermaid
flowchart LR
    A["仍在运行的本地 VM"] -->|"Replication Agent 块级复制"| S["AWS staging area"]
    S -->|"启动测试实例"| T["测试 EC2"]
    S -->|"确认复制追平并切换"| P["正式 EC2"]
```

已有 Linux 和 Windows VM 要用 **lift-and-shift** 保留 OS 和已安装的应用，并在低停机窗口切换。AWS Transform MGN（旧材料称 AWS Application Migration Service）对源盘做块级复制。初始同步后，源机照常运行，变更继续进 staging。先启动测试实例，确认操作系统、已装应用和网络正常。到切换窗口，停止或冻结源端业务写入、确认同步追平、启动 cutover instance，再切流和确认正式迁移。测试实例验证的是启动时复制下来的状态，之后源主机的新变更会继续写入 staging。 [MGN 迁移流程](https://docs.aws.amazon.com/mgn/latest/ug/migration-workflow-gs.html) · [测试实例](https://docs.aws.amazon.com/mgn/latest/ug/launching-test-servers.html)

| 起点和目标 | 选型 |
|---|---|
| 正在运行的服务器 → 持续复制 → 测试 EC2 → 切换 | MGN |
| 本地 SMB/NFS 文件 → FSx/S3 等，切换前再同步变化 | DataSync |
| 已导出的兼容 VM image 在 S3 → 导入 AMI → EC2 | VM Import/Export |
| 本地数据库 → AWS 目标库，持续同步数据变化 | DMS，按引擎需求考虑 full load + CDC |
| 大批服务器该按什么顺序搬，先要资产与依赖 | 先做应用发现/迁移规划 |

[DataSync 迁移文件到 FSx](https://docs.aws.amazon.com/fsx/latest/WindowsGuide/migrate-files-to-fsx-datasync.html) · [VM Import/Export](https://docs.aws.amazon.com/vm-import/latest/userguide/image-import.html)

### 从 AMI 启动到许可证计量、告警和发现

```mermaid
flowchart TD
    A["开发者从关联许可的 AMI 启动 EC2"] --> L["License Manager 按 vCPU 核算"]
    L -->|"总用量不超过 50"| O["允许启动"]
    L -->|"超出 hard limit"| N["拒绝启动"]
    L -->|"指标达到配置阈值"| C["CloudWatch Alarm → SNS"]
```

题目有三项硬信息。**按 CPU 数计量** → self-managed license 的类型选 vCPU。**用完须拦住新启动** → Enforce license limit。**用满要通知** → 配出用量告警，比如 `LicenseConfigurationUsagePercentage` 达到 100% 时通过 SNS 通知。已经使用 46、再开 4，结果 50，启动可以成功。已经使用 48、再开 4，结果 52，拦截。 [License Manager 硬限额](https://docs.aws.amazon.com/license-manager/latest/userguide/create-license-configuration.html) · [CloudWatch 指标](https://docs.aws.amazon.com/license-manager/latest/userguide/monitoring-cloudwatch.html)

**为什么关联 AMI？** 自建 license 规则说明什么资源消耗多少额度。AMI 关联说明**哪一批 EC2 启动要应用这条规则**。题目强调开发者都从 approved AMI 启动，挂在 AMI 上就有明确生效范围。也可通过受管 Launch Template 等机制关联。Soft limit 允许继续消耗并发通知，hard limit 才会拦截超过上限的启动。物理 cores/sockets 与 vCPU 是不同的计量模型，EC2 上物理核心或插槽计量需要关注 Dedicated Hosts。 [AMI 与许可规则](https://docs.aws.amazon.com/license-manager/latest/userguide/license-rules.html) · [许可参数](https://docs.aws.amazon.com/license-manager/latest/userguide/config-overview.html)

把许可证的两个阈值放到启动时间线上。假如许可上限是 100 vCPU，已经用了 78，再开 4 就是 82。启动符合 hard limit，之后达到 80% 的用量告警可经 SNS 通知。已经用了 98，再开 4 会超额，License Manager 会在启动路径拒绝。**想让这次启动进入核算，就要让它关联许可规则，例如要求从批准 AMI 启动。** 聊天里纠结的选项 “Associate a vCPU-based self-managed license with the AMI” 说的是这条生效路径。

#### 哪个服务共享规则，哪个服务发现安装？

```mermaid
flowchart TD
    L["中央账号已有许可证配置"] -->|"AWS RAM 分享"| A["两个目标 AWS 账号"]
    S["已运行的 EC2 和本地服务器"] -->|"采集已安装软件"| I["Systems Manager Inventory"]
    I -->|"按声明的产品匹配"| D["License Manager Automated Discovery"]
```

- `make that configuration available to two accounts`。动词 **share**，对象是**一条已存在的配置**，接收方是 **AWS 账号**，用 RAM。规则被共享以后，许可的计量和执行仍由 License Manager 负责。
- `discover existing installations`。动词 **discover**，对象是**已经安装的软件**，靠受管设备上的 Inventory 给出软件清单，再由 License Manager 按产品匹配并追踪。组织级跨账号搜索还要核对 Organizations 集成。Fleet Manager 可以查看和管理机器，题目需要的是 Inventory 采集和 License Manager 发现。
- `associate a new AMI` 适合以后从该 AMI 启动的实例。机器已经运行并装好软件时，要找其现有的安装记录，匹配 Inventory。 [RAM 共享许可证](https://docs.aws.amazon.com/license-manager/latest/userguide/share-license-configuration.html) · [自动发现](https://docs.aws.amazon.com/license-manager/latest/userguide/automated-discovery.html)

<a id="practice"></a>

## 附录 A · 聊天里的练习、作答与纠错

把代码题当作同一次请求来走。先写调用角色、操作、对象和来源，再依次勾选有权的一侧及所有适用的限制。原题题号和课堂题号是独立的。

### A.1 Q37 · EFA 小练习

检索到的作答是 **1C、2A、3D**，已有批改记录为 **3/3**。能核对选项顺序，完整英文题干未恢复，下面是知识点定位。 

| 题 | A | B | C | D | 选型线索 |
|---|---|---|---|---|---|
| 1 | ENI | Direct Connect private VIF | **EFA** | NAT Gateway | EC2 节点之间做紧耦合 HPC，OS-bypass。 |
| 2 | **Direct Connect private VIF** | EFA | Cluster Placement Group | Public VIF | 本地网络经 AWS 专线访问 VPC 私有地址。 |
| 3 | Spread | Partition | Private VIF | **Cluster Placement Group** | 需要把 EC2 节点在同一 AZ 靠近放置。 |

### A.2 Q53 · VM 迁移三道题

**作答 1B、2C、3A，复核 3/3。** 这串答案最初误配给另一个聊天里的 SQS 练习，用户发迁移练习截图后已经按本组重新判分。

**1.** A company needs to rehost 60 running Windows and Linux VMs on Amazon EC2. The team wants to preserve their installed applications, continue operating the source VMs during replication, and test the migrated servers before cutover. Which service should it use?

- A. AWS DataSync
- B. AWS Transform MGN
- C. AWS Application Discovery Service
- D. Amazon S3 Batch Operations

**2.** A company has 40 TB of documents in an on-premises SMB file share. Its application already runs in AWS. The team needs to transfer the documents to Amazon FSx for Windows File Server and synchronize changes before switching users to the new share. Which service should it use?

- A. AWS Transform MGN
- B. VM Import/Export
- C. AWS DataSync
- D. AWS Database Migration Service

**3.** An administrator has already exported a powered-off VM as a supported image and uploaded it to Amazon S3. The administrator wants to create an AMI from this image and launch an EC2 instance. Which service should the administrator use?

- A. VM Import/Export
- B. AWS DataSync
- C. AWS Application Discovery Service
- D. AWS Database Migration Service

<details>
<summary>答案与判断条件</summary>

1. **B**。还在运行的 VM，要保留已装应用并先测试再切换，走 MGN。
2. **C**。应用已在 AWS，迁移对象是 SMB 文件，DataSync 先全量后同步变化再切换。
3. **A**。兼容的镜像已经在 S3，用 VM Import/Export 导入 AMI，再从 AMI 启动 EC2。第 1 和第 3 题都到 EC2，真正的区别是源端正在运行并需要持续复制，还是已有镜像文件。

</details>

### A.3 Q57 与 Q59 联合强化 · 第一组五题

**作答 1AC（猜）、2C、3B、4DA（猜）、5DA，整题 4/5。** 第 1、4 题要补的是为何两个配置都需要。第 5 题 D 正确，A 应换成 B。

**1. Public website with a private origin · Select TWO**

A company serves public static assets through CloudFront. Users must not be able to download the assets directly from Amazon S3. S3 Block Public Access must remain enabled. Which actions meet these requirements?

- **A.** Configure CloudFront with the S3 REST endpoint as the origin and enable Origin Access Control.
- **B.** Configure CloudFront with the S3 website endpoint as the origin and enable Origin Access Control.
- **C.** Add a bucket policy that allows the CloudFront service principal to read objects and restricts the permission to the specific distribution.
- **D.** Set `AllowedOrigins` to the CloudFront domain in the S3 CORS configuration.
- **E.** Grant the CloudFront distribution access by applying a `public-read` ACL to each object.

**2. Presigned upload works in curl but fails in the browser · Select ONE**

An application generates a presigned S3 URL for uploading a file with `PUT`. The upload succeeds with `curl` using the same URL and required request headers. In the browser, the developer tools show that the cross-origin `OPTIONS` preflight fails before the browser sends the `PUT`. The bucket must remain private. What should the company do?

- **A.** Grant `s3:PutObject` to `Principal: "*"` for the upload prefix.
- **B.** Set `public-read` on uploaded objects.
- **C.** Configure S3 CORS to allow the application’s origin, the `PUT` method, and the request headers used by the browser.
- **D.** Extend the expiration period of the presigned URL.

**3. Publish one prefix without per-object changes · Select ONE**

A company uploads files to `public-assets/` and `internal/` in the same S3 bucket. The company must allow anonymous downloads directly from S3 only for objects under `public-assets/`, including future uploads. The bucket has ACLs disabled. The company permits the necessary public-policy configuration for this bucket. Which solution meets the requirements with the least ongoing administration?

- **A.** Enable ACLs and have the uploader apply `public-read` to each new asset.
- **B.** Configure a bucket policy that grants anonymous `s3:GetObject` only on `arn:aws:s3:::bucket-name/public-assets/*`.
- **C.** Allow `GET` from any origin in the bucket’s CORS configuration.
- **D.** Grant anonymous `s3:ListBucket` with an `s3:prefix` condition for `public-assets/`.

**4. Warn at 80% and stop launches above the cap · Select TWO**

A company has a license entitlement for 100 vCPUs. All developers launch the licensed workload from an approved AMI. The company wants an email at 80% utilization and must prevent launches that would exceed 100 vCPUs. Which actions meet the requirements?

- **A.** Associate a vCPU-based self-managed license with the AMI and enable a hard limit of 100.
- **B.** Configure a soft limit of 80 so that License Manager blocks the next launch.
- **C.** Configure an SNS subscription to the AWS RAM resource share.
- **D.** Create a CloudWatch alarm on `LicenseConfigurationUsagePercentage` at 80% and send the alarm to an SNS topic.
- **E.** Use Systems Manager Inventory to discover the software after each launch and use the inventory as the launch-time quota.

**5. Share rules across accounts and discover existing installations · Select TWO**

A central AWS account already has a self-managed license configuration. The company wants to make that configuration available to two AWS accounts in its organization. It also wants to discover existing installations of the licensed software on EC2 instances and on-premises servers that are already managed by Systems Manager. Which actions meet these requirements?

- **A.** Use Systems Manager Fleet Manager to distribute copies of the license configuration to each server.
- **B.** Use AWS RAM to share the self-managed license configuration with the target accounts.
- **C.** Use Amazon Inspector findings to attach license rules to the existing servers.
- **D.** Configure License Manager automated discovery using Systems Manager Inventory.
- **E.** Associate the license configuration with a new AMI to discover software already installed on existing servers.

<details>
<summary>答案与聊天中的追问</summary>

| 题 | 作答 | 正解 | 错因或验证方法 |
|---|---|---|---|
| 1 | AC，猜 | **AC** | A 让 CloudFront 用 OAC 签名回源，C 让桶只授权指定 distribution。D 是浏览器 CORS，E 会公开对象。 |
| 2 | C | **C** | curl 证明签名 PUT 能成功。浏览器还没发 PUT 就卡在 OPTIONS，排查 CORS 的 origin、method 和 headers。 |
| 3 | B | **B** | 要 **download** 所以授权 GetObject，资源限定到 public-assets/*，自动覆盖后续符合路径的对象。D 只能列举。 |
| 4 | DA，猜 | **AD** | 78 + 4 = 82，允许启动并在指标触发时发 SNS。98 + 4 = 102，License Manager 当场拦截。关联批准的 AMI 把启动请求接进这个规则。 |
| 5 | DA | **BD** | D 正确找到现有安装。A 把资源发往每台服务器的描述抓错了对象，题目第一段要把规则共享给两个 AWS **账号**，由 RAM 完成。 |

</details>

### A.4 S3 Access 五道综合强化 · 第二组五题

**作答 1B、2BE、3A、4CAD、5A，按整题 1/5。** 第 2 题漏调用方授权。第 3 题把 public 判断范围缩小到一条 statement。第 4 题已经选齐 AC，多选 D。第 5 题按字面选择 kms:Encrypt，实际要补 GenerateDataKey。

**1. Two routes to the same object · Select ONE**

An EC2 application in account `111122223333` uses `AppRole` to read a known object, `reports/may.csv`, from a general-purpose S3 bucket in the **same account**. The bucket has all four Block Public Access settings enabled. The object uses SSE-S3.

`AppRole` has this IAM policy statement.

```json
{
  "Effect": "Allow",
  "Action": "s3:GetObject",
  "Resource": "arn:aws:s3:::saa-quiz-reports/reports/*"
}
```

The bucket policy contains this statement.

```json
{
  "Effect": "Deny",
  "Principal": "*",
  "Action": "s3:GetObject",
  "Resource": "arn:aws:s3:::saa-quiz-reports/reports/*",
  "Condition": {
    "StringNotEquals": {
      "aws:SourceVpce": "vpce-0123456789abcdef0"
    }
  }
}
```

The application makes one signed `GetObject` request **through the specified VPC endpoint** and another signed `GetObject` request **through the public S3 endpoint without using a VPC endpoint**. The VPC endpoint policy permits the first request. No other policies apply. What happens?

- **A.** Both requests succeed because the role and bucket belong to the same account.
- **B.** The request through the specified VPC endpoint succeeds. The request that does not use the endpoint is denied.
- **C.** Both requests are denied because the bucket policy contains no explicit `Allow`.
- **D.** The request without the VPC endpoint succeeds. Block Public Access denies the request through the VPC endpoint.

**2. Partner downloads from a private bucket · Select TWO**

Account A owns a private S3 bucket with **Bucket owner enforced** and all four **Block Public Access** settings enabled. A partner application in account B runs as `PartnerReadRole`. It must download known objects under `exports/` directly using that role’s credentials. The objects use SSE-S3. The partner must not assume a role in account A or receive bucket listing permissions.

Which actions meet the requirements?

- **A.** In account B, grant `PartnerReadRole` `s3:GetObject` on the object ARN pattern for `exports/*` in account A’s bucket.
- **B.** In account A, add a bucket policy that grants `s3:GetObject` on `exports/*` to the ARN of `PartnerReadRole`.
- **C.** In account A, grant `s3:ListBucket` to `PartnerReadRole` with an `s3:prefix` condition for `exports/`.
- **D.** Grant `s3:GetObject` on `exports/*` to `Principal: "*"` and use CORS to restrict downloads to the partner’s website.
- **E.** Enable object ACLs and grant account B `FULL_CONTROL` on each export.

**3. Existing bucket policy after a settings change · Select ONE**

Account `111122223333` owns `saa-quiz-assets`. Before it enabled additional Block Public Access settings, the bucket already had this policy.

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": "*",
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::saa-quiz-assets/public/*"
    },
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::444455556666:role/PartnerReadRole"
      },
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::saa-quiz-assets/partner/*"
    }
  ]
}
```

The owner now enables **`RestrictPublicBuckets`** without editing the policy. All objects use SSE-S3. The partner role’s IAM policy allows `GetObject` on `partner/*`. A role in the bucket owner’s account also has an IAM policy allowing `GetObject` on `partner/*`. No other controls apply.

Which requests succeed?

| Option | Anonymous GET `public/logo.png` | Partner role GET `partner/report.csv` | Bucket owner’s role GET `partner/report.csv` |
|---|---|---|---|
| **A** | Denied | Succeeds | Succeeds |
| **B** | Succeeds | Denied | Succeeds |
| **C** | Denied | Denied | Succeeds |
| **D** | Denied | Denied | Denied |

**4. Share existing SSE-KMS reports across accounts · Select TWO**

Account A keeps reports in a private S3 bucket. **The existing objects** under `reports/` are encrypted with the AWS managed KMS key `aws/s3`. A reporting role in account B must read these existing objects directly using its own credentials. The role’s IAM policy and the bucket policy already allow `s3:GetObject` for the required prefix. The objects must remain encrypted with SSE-KMS.

Which additional actions meet the requirements?

- **A.** Create a customer managed KMS key in account A in the bucket’s Region. Re-encrypt the existing reports using the new key.
- **B.** Update the key policy of the AWS managed `aws/s3` key to allow the role in account B to decrypt the reports.
- **C.** Allow the role to use `kms:Decrypt` in the customer managed key’s policy and grant the role `kms:Decrypt` on that key in account B’s IAM policy.
- **D.** Change the bucket’s default encryption to use a customer managed key and leave the existing objects as they are.
- **E.** Add `s3:GetObjectVersion` to the role’s existing S3 permissions to allow S3 to use the original KMS key.

**5. Downloads work but multipart uploads fail · Select ONE**

A service in account A uses `ExportRole` to read and write objects under `exports/` in a private S3 bucket in the same account. Its IAM policy already allows all S3 operations needed for the multipart upload workflow. The bucket’s default encryption uses a customer managed KMS key. The key policy allows account A to delegate key usage through IAM.

The role can download existing SSE-KMS objects. Its IAM policy allows `kms:Decrypt` on the key, but it has no other KMS permissions. New multipart uploads fail with a KMS access error. What is the least-privilege change?

- **A.** Keep `kms:Decrypt` and add `kms:Encrypt` on the key.
- **B.** Keep `kms:Decrypt` and add `kms:GenerateDataKey` on the key.
- **C.** Replace `kms:Decrypt` with `kms:GenerateDataKey` on the key.
- **D.** Keep the KMS permissions and add `s3:PutObjectAcl` for `exports/*`.

<details>
<summary>答案、错因和命题修正</summary>

| 题 | 作答 | 正解 | 逐项判断 |
|---|---|---|---|
| 1 | B | **B** | 经过指定 endpoint，Deny 条件不命中，同账号的 IAM Allow 成立。经过公网路径时，缺少 SourceVpce，否定条件成立。A 漏了 Deny，C 误以为同账号还必须写 bucket Allow，D 把拒绝方向判反。 |
| 2 | BE | **AB** | A、B 分别给调用方与资源侧授权。C 是列举。D 同时触碰公开权限与 CORS 混淆。E 还要改掉 Bucket owner enforced 并给过宽权限。命题若要彻底排除替代 ACL 方案，应明写“保留 Bucket owner enforced，并且最小权限”。原作答 B、E 都改资源侧，仍缺调用方 A。 |
| 3 | A | **C** | 匿名语句使整份 policy 成为 public，RestrictPublicBuckets 同时拦匿名和已在单独语句被授权的外部角色。桶主账号里的角色有有效 IAM Allow，保留访问。 |
| 4 | CAD | **AC** | A 重加密现有对象，C 在两侧授权 key 使用。B 无法修改 AWS managed key policy 来共享。D 默认加密只管新写入。E 改的是 S3 操作权限，无法改变密钥。 |
| 5 | A | **B** | S3 multipart SSE-KMS 需要 GenerateDataKey 与 Decrypt。A 的 Encrypt 未补上 GenerateDataKey。C 删除了仍需要的 Decrypt，D 增加对象 ACL 不会放行 KMS。 |

</details>

<a id="td-questions"></a>

## 附录 B · TD 原题、完整选项与逐项解析

按 TD 原卷题号排列。点开任意一题，可查看英文题干、所有选项、当时作答、正解和逐项解析。

<a id="q05"></a>

<details>
<summary>Q5 · RDS Enhanced Monitoring 看哪一层？</summary>

**TD 英文原题**

> A company deployed an online enrollment system database on a prestigious university, which is hosted in RDS. The Solutions Architect is required to monitor the database metrics in Amazon CloudWatch to ensure the availability of the enrollment system.
>
> What are the enhanced monitoring metrics that Amazon CloudWatch gathers from Amazon RDS DB instances which provide more accurate information? (Select TWO.)

**原选项（按答题页面显示顺序）**

- **A.** RDS child processes
- **B.** Database Connections
- **C.** CPU Utilization
- **D.** OS processes
- **E.** Freeable Memory

**原选 C　｜　TD 正解 A、D**

| 选项 | 逐项判断 |
|---|---|
| **A ✓** | RDS child processes 命中进程级监控。 |
| B | Database Connections 是常规 RDS 指标。 |
| C | CPU Utilization 是常规 RDS CloudWatch 指标。Enhanced Monitoring 也有 OS CPU 明细，题目要选能区分两层的进程项。 |
| **D ✓** | OS processes 属于 Enhanced Monitoring 的主机视角。 |
| E | Freeable Memory 是常规 RDS 指标。想追哪个进程占用内存再用增强监控。 |

</details>

<a id="q07"></a>

<details>
<summary>Q7 · 医疗 PDF 找 PHI，如何补齐对象级审计？</summary>

**TD 英文原题**

> A hospital has a mission-critical application that uses a RESTful API powered by Amazon API Gateway and AWS Lambda. The medical officers upload PDF reports to the system which are then stored as static media content in an Amazon S3 bucket.
>
> The security team wants to improve its visibility when it comes to cyber-attacks and ensure HIPAA (Health Insurance Portability and Accountability Act) compliance. The company is searching for a solution that continuously monitors object-level S3 API operations and identifies protected health information (PHI) in the reports, with minimal changes in the existing Lambda function.
>
> Which of the following solutions will meet these requirements with the LEAST operational overhead?

**原选项（按答题页面显示顺序）**

- **A.** Use Amazon Textract Medical with PII redaction turned on to extract and filter sensitive text from the PDF reports. Create a new Lambda function that calls the regular Amazon Comprehend API to identify the PHI from the extracted text.
- **B.** Use Amazon Transcribe to read and analyze the PDF reports using the StartTranscriptionJob API operation. Use Amazon CloudWatch Logs to detect protected health information (PHI) content by tracking access logs and security events.
- **C.** Use Amazon Textract with the StartDocumentTextDetection API operation to extract text from PDF reports. Analyze the extracted data with a custom-built PHI detection algorithm within the Lambda function.
- **D.** Use Amazon Textract to extract the text from the PDF reports. Integrate Amazon Comprehend Medical with the existing Lambda function to identify the PHI from the extracted text.

**原选 C　｜　TD 正解 D**

| 选项 | 逐项判断 |
|---|---|
| A | “Textract Medical” 混淆文档提取和医疗文本分析；用普通 Comprehend 也没有匹配医疗 PHI 专门需求。 |
| B | Transcribe 处理语音。CloudWatch Logs 不是 PDF 内容提取或 PHI 识别工具。 |
| C | Textract 选对了，自写 PHI 算法增加开发、维护和验证成本。 |
| **D ✓** | Textract 提取文字，Comprehend Medical 识别 PHI。对象级审计另启用 CloudTrail data events。 |

</details>

<a id="q11"></a>

<details>
<summary>Q11 · 200 TB 专有格式文件，转换程序放哪？</summary>

**TD 英文原题**

> A company has stored 200 TB of backup files in Amazon S3. The files are in a vendor-proprietary format. The Solutions Architect needs to use the vendor’s proprietary file conversion software to retrieve files from an S3 bucket, convert the files to an industry-standard format, and re-upload the converted files to S3. The solution must minimize the data transfer costs.

**原选项（按答题页面显示顺序）**

- **A.** Use AWS DataSync to copy the data to an on-premises server. Install the file conversion software on the server. Transform the data and re-upload it to S3.
- **B.** Install the file conversion software in S3. Use S3 Batch Operations to perform data transformation.
- **C.** Deploy the Amazon EC2 instance in a different Region. Install the file conversion software on the instance. Perform data transformation and re-upload it to S3.
- **D.** Deploy the Amazon EC2 instance in the same Region as S3. Install the file conversion software on the instance. Perform data transformation and re-upload it to S3.

**原选 B　｜　TD 正解 D**

| 选项 | 逐项判断 |
|---|---|
| A | DataSync 能搬文件，转换可在本地执行，但把大量数据传出 AWS 再写回。 |
| B | S3 存对象。Batch Operations 可以按 manifest 调 Lambda 执行自定义处理，计算仍由 Lambda 执行。题目的“在 S3 安装软件”不可行。 |
| C | EC2 能跑软件，跨 Region 增加传输开销。 |
| **D ✓** | 同 Region EC2 具备计算环境，并控制数据传输成本。 |

</details>

<a id="q15"></a>

<details>
<summary>Q15 · 什么时候可以用 Instance Store 放 NoSQL 数据？</summary>

**TD 英文原题**

> A company plans to migrate a NoSQL database to an EC2 instance. The database is configured to replicate the data automatically to keep multiple copies of data for redundancy. The Solutions Architect needs to launch an instance that has a high IOPS and sequential read/write access.
>
> Which of the following options fulfills the requirement if I/O throughput is the highest priority?

**原选项（按答题页面显示顺序）**

- **A.** Use Storage optimized instances with instance store volume.
- **B.** Use General purpose instances with EBS volume.
- **C.** Use Compute optimized instance with instance store volume.
- **D.** Use Memory optimized instances with EBS volume.

**原选 D　｜　TD 正解 A**

| 选项 | 逐项判断 |
|---|---|
| **A ✓** | Storage Optimized + Instance Store 命中本地 I/O 和应用冗余两个条件。 |
| B | General purpose + EBS 适合均衡、持久化工作负载，题干更看重本地 I/O。 |
| C | Compute Optimized 优先解 CPU 密度，题目主要在选存储性能。 |
| D | Memory Optimized 优先解内存容量或缓存瓶颈。 |

</details>

<a id="q16"></a>

<details>
<summary>Q16 · RDS MySQL 怎样增加总读吞吐？</summary>

**TD 英文原题**

> A company launched a global news website that is deployed to AWS and is using MySQL RDS. The website has millions of viewers from all over the world, which means that the website has a read-heavy database workload. All database transactions must be ACID compliant to ensure data integrity.
>
> In this scenario, which of the following is the best option to use to increase the read-throughput on the MySQL database?

**原选项（按答题页面显示顺序）**

- **A.** Enable Multi-AZ deployments
- **B.** Enable Amazon RDS Standby Replicas
- **C.** Use SQS to queue up the requests
- **D.** Enable Amazon RDS Read Replicas

**原选 A　｜　TD 正解 D**

| 选项 | 逐项判断 |
|---|---|
| A | 传统 Multi-AZ **DB instance** 提供同步备用实例和自动故障转移，备用实例不承载应用读取。 |
| B | 题目的 standby 指上述接管资源，无法承担 read scaling。 |
| C | SQS 能缓冲异步工作，现有数据库的读吞吐不会由队列扩大。 |
| **D ✓** | Read Replica 有单独读取路径，可以分散读负载。 |

</details>

<a id="q21"></a>

<details>
<summary>Q21 · LDAP 目录不支持 SAML，怎样给用户 AWS 权限？</summary>

**TD 英文原题**

> A company must integrate the Lightweight Directory Access Protocol (LDAP) directory service from the on-premises data center to the AWS VPC using IAM. The identity store which is currently being used is not compatible with SAML.
>
> Which of the following provides the most valid approach to implement the integration?

**原选项（按答题页面显示顺序）**

- **A.** Use AWS IAM Identity Center to manage access between AWS and your LDAP.
- **B.** Develop an on-premises custom identity broker application and use STS to issue short-lived AWS credentials.
- **C.** Use IAM roles to rotate the IAM credentials whenever LDAP credentials are updated.
- **D.** Use an IAM policy that references the LDAP identifiers and AWS credentials.

**原选 A　｜　TD 正解 B**

| 选项 | 逐项判断 |
|---|---|
| A | 题目只有普通 LDAP 目录、没有可用 SAML。IAM Identity Center 需要受支持的身份源或经 AD/受支持 IdP 集成，不能把普通 LDAP 直接填进去。 |
| **B ✓** | Broker 与 LDAP 对接，STS 为 AWS API 提供短期凭证。 |
| C | LDAP 密码轮换和 AWS 临时凭证签发是不同生命周期。 |
| D | IAM policy 负责 AWS 授权，LDAP 标识写进策略本身无法完成认证、联邦和发证。 |

</details>

<a id="q24"></a>

<details>
<summary>Q24 · 全球 clickstream，边缘算力与流处理分别放哪？</summary>

**TD 英文原题**

> A company needs to implement a solution that will process real-time streaming data of its users across the globe. This will enable them to track and analyze globally-distributed user activity on their website and mobile applications, including clickstream analysis. The solution should process the data in close geographical proximity to their users and respond to user requests at low latencies.
>
> Which of the following is the most suitable solution for this scenario?

**原选项（按答题页面显示顺序）**

- **A.** Use a CloudFront web distribution and Route 53 with a latency-based routing policy, in order to process the data in close geographical proximity to users and respond to user requests at low latencies. Process real-time streaming data using Kinesis and durably store the results to an Amazon S3 bucket.
- **B.** Integrate CloudFront with Lambda@Edge in order to process the data in close geographical proximity to users and respond to user requests at low latencies. Process real-time streaming data using Kinesis and durably store the results to an Amazon S3 bucket.
- **C.** Integrate CloudFront with Lambda@Edge in order to process the data in close geographical proximity to users and respond to user requests at low latencies. Process real-time streaming data using Amazon Athena and durably store the results to an Amazon S3 bucket.
- **D.** Use a CloudFront web distribution and Route 53 with a Geoproximity routing policy in order to process the data in close geographical proximity to users and respond to user requests at low latencies. Process real-time streaming data using Kinesis and durably store the results to an Amazon S3 bucket.

**原选 D　｜　TD 正解 B**

| 选项 | 逐项判断 |
|---|---|
| A | Kinesis 部分合理，Latency DNS 只选目标，选项缺少边缘执行组件。 |
| **B ✓** | Lambda@Edge 执行近端逻辑，Kinesis 处理流，S3 持久保存结果。 |
| C | Lambda@Edge 正确。Athena 负责 SQL 查询落盘数据，不能顶替实时流处理。 |
| D | Geoproximity 路由也只改变 DNS 选目标的方式，没有补边缘计算。 |

</details>

<a id="q27"></a>

<details>
<summary>Q27 · 订单重复处理，FIFO 应放在什么位置？</summary>

**TD 英文原题**

> A company has a web-based order processing system that is currently using a standard queue in Amazon SQS. The IT Manager noticed that there are a lot of cases where an order was processed twice. This issue has caused a lot of trouble in processing and made the customers very unhappy. The goal is to ensure that this issue will not recur.
>
> What solution should be implemented to prevent this from happening again in the future?

**原选项（按答题页面显示顺序）**

- **A.** Alter the visibility timeout of SQS.
- **B.** Change the message size in SQS.
- **C.** Alter the retention period in SQS.
- **D.** Use an Amazon SQS FIFO Queue instead.

**原选 A　｜　TD 正解 D**

| 选项 | 逐项判断 |
|---|---|
| A | 延长 visibility timeout 可缓解处理太慢导致的重新投递，仍有标准队列的重复交付可能。 |
| B | Message size 控制载荷大小，与去重无关。 |
| C | Retention 控制未删除消息能保存多久。 |
| **D ✓** | FIFO 改变队列发送去重和顺序能力，是题目给定的最佳项。业务端继续靠幂等守住副作用。 |

</details>

<a id="q32"></a>

<details>
<summary>Q32 · Redshift 如何覆盖整 Region 故障？</summary>

**TD 英文原题**

> A data analytics company, which uses machine learning to collect and analyze consumer data, is using Redshift cluster as their data warehouse. You are instructed to implement a disaster recovery plan for their systems to ensure business continuity even in the event of an AWS region outage.
>
> Which of the following is the best approach to meet this requirement?

**原选项（按答题页面显示顺序）**

- **A.** Do nothing because Amazon Redshift is a highly available, fully-managed data warehouse which can withstand an outage of an entire AWS region.
- **B.** Create a scheduled job that will automatically take the snapshot of your Redshift Cluster and store it to an S3 bucket. Restore the snapshot in case of an AWS region outage.
- **C.** Use Automated snapshots of your Redshift Cluster.
- **D.** Enable Cross-Region Snapshots Copy in your Amazon Redshift Cluster.

**原选 A　｜　TD 正解 D**

| 选项 | 逐项判断 |
|---|---|
| A | 主 Region 内的高可用应对局部故障，题目要为整区故障准备异地副本。 |
| B | Redshift 快照由其服务管理。自行把业务数据导出到 S3 是另一类备份，题目给了原生的跨区快照路径。 |
| C | 自动快照能提供恢复点，留在主 Region 仍有同一故障边界。 |
| **D ✓** | 跨区复制快照，在目标 Region 恢复。 |

</details>

<a id="q36"></a>

<details>
<summary>Q36 · DynamoDB 已配置 RCU/WCU，高峰仍节流</summary>

**TD 英文原题**

> A popular augmented reality (AR) mobile game is heavily using a RESTful API which is hosted in AWS. The API uses Amazon API Gateway and a DynamoDB table with a preconfigured read and write capacity. Based on your systems monitoring, the DynamoDB table begins to throttle requests during high peak loads which causes the slow performance of the game.
>
> Which of the following can you do to improve the performance of your app?

**原选项（按答题页面显示顺序）**

- **A.** Add the DynamoDB table to an Auto Scaling Group.
- **B.** Integrate an Application Load Balancer with your DynamoDB table.
- **C.** Use DynamoDB Auto Scaling
- **D.** Create an SQS queue in front of the DynamoDB table.

**原选 A　｜　TD 正解 C**

| 选项 | 逐项判断 |
|---|---|
| A | EC2 Auto Scaling Group 扩的是 EC2 实例，表的 RCU/WCU 由 DynamoDB 配置。 |
| B | ALB 分发流量，不能扩表容量。 |
| **C ✓** | 现有 Provisioned 表可用 DynamoDB Auto Scaling。 |
| D | SQS 可平滑能异步处理的写入，持续容量缺口和直接读请求还需要分别处理。 |

</details>

<a id="q37"></a>

<details>
<summary>Q37 · EFA 的 OS-bypass 优化哪一段？</summary>

**TD 英文原题**

> An automotive company is working on an autonomous vehicle development and deployment project using AWS. The solution requires High Performance Computing (HPC) in order to collect, store and manage massive amounts of data as well as to support deep learning frameworks. The Linux EC2 instances that will be used should have a lower latency and higher throughput than the TCP transport traditionally used in cloud-based HPC systems. It should also enhance the performance of inter-instance communication and must include an OS-bypass functionality to allow the HPC to communicate directly with the network interface hardware to provide low-latency, reliable transport functionality.
>
> Which of the following is the MOST suitable solution that you should implement to achieve the above requirements?

**原选项（按答题页面显示顺序）**

- **A.** Attach an Elastic Network Adapter (ENA) on each Amazon EC2 instance to accelerate High Performance Computing (HPC).
- **B.** Attach a Private Virtual Interface (VIF) on each Amazon EC2 instance to accelerate High Performance Computing (HPC).
- **C.** Attach an Elastic Network Interface (ENI) on each Amazon EC2 instance to accelerate High Performance Computing (HPC).
- **D.** Attach an Elastic Fabric Adapter (EFA) on each Amazon EC2 instance to accelerate High Performance Computing (HPC).

**原选 B　｜　TD 正解 D**

| 选项 | 逐项判断 |
|---|---|
| A | ENA 提供常规增强网络。题目专门要求 HPC 的 OS-bypass，进一步指向 EFA。 |
| B | Private VIF 是 Direct Connect 的逻辑接口，用于本地网络经专线访问私有 VPC。题目两端都在 EC2。 |
| C | ENI 提供 VPC 网络接口、IP 和安全组等。题干还需要专门的 HPC 传输能力。 |
| **D ✓** | 给支持的集群节点配置 EFA，并使用兼容的通信栈。 |

</details>

<a id="q39"></a>

<details>
<summary>Q39 · 怎么让分析查询避开生产主库？</summary>

**TD 英文原题**

> A company has an OLTP (Online Transactional Processing) application that is hosted in an Amazon ECS cluster using the Fargate launch type. It has an Amazon RDS database that stores data of its production website. The Data Analytics team needs to run queries against the database to track and audit all user transactions. These query operations against the production database must not impact application performance in any way.
>
> Which of the following is the MOST suitable and cost-effective solution that you should implement?

**原选项（按答题页面显示顺序）**

- **A.** Set up a new Amazon RDS Read Replica of the production database. Direct the Data Analytics team to query the production data from the replica.
- **B.** Set up a new Amazon Redshift database cluster. Migrate the product database into Redshift and allow the Data Analytics team to fetch data from it.
- **C.** Set up a Multi-AZ deployments configuration of your production database in RDS. Direct the Data Analytics team to query the production data from the standby instance.
- **D.** Upgrade the instance type of the RDS database to a large instance.

**原选 B　｜　TD 正解 A**

| 选项 | 逐项判断 |
|---|---|
| **A ✓** | 分析团队读副本，生产业务保留现有连接和读写路径。 |
| B | Redshift 能做分析，建仓与迁移并不满足当前的最低成本和最少改动。 |
| C | 传统 Multi-AZ 实例的 standby 用于接管，不能把分析团队连接过去。 |
| D | 主库升配后仍共用资源，无法隔离争用。 |

</details>

<a id="q40"></a>

<details>
<summary>Q40 · 让欧洲伙伴读 5 TB 数据，谁付下载费用？</summary>

**TD 英文原题**

> An online survey startup is collecting real estate data in the United States for several years. The startup already has a total of 5 TB of data stored in an Amazon S3 bucket located in the us-east-1 Region. All real estate data must be shared with a European AWS Managed Service Provider (MSP) Partner which also uses Amazon S3 for storage. Due to budget constraints, the startup must keep its data transfer costs in S3 as low as possible and disable anonymous access.
>
> Which solution meets this requirement MOST cost-effectively?

**原选项（按答题页面显示顺序）**

- **A.** Enable the Requester Pays feature on the Amazon S3 bucket to lower data transfer costs and disable anonymous access
- **B.** Enable S3 Object Lock in governance mode to lower data transfer costs and set a Legal Hold for each object to disable anonymous access
- **C.** Enable Cross-Region Replication(CRR) on the startup’s S3 bucket to automatically copy the S3 content to the partner’s S3 bucket in Europe.
- **D.** Enable cross-account access of the startup’s S3 bucket to allow the data downloads and exclusive access from the partner’s AWS account

**原选 C　｜　TD 正解 A**

| 选项 | 逐项判断 |
|---|---|
| **A ✓** | 改变请求和下载的付费方，并要求认证。对原题是最直接的成本模型。 |
| B | Object Lock、governance mode 和 legal hold 管保留、防删除和防篡改。它们不会改变下载费用或授予读权限。 |
| C | CRR 在欧洲保留另一份副本，会增加复制传输、目标存储等成本。题目也有 5 TB 既有数据，需另外处理既有对象。 |
| D | 跨账号私有访问能控制谁可读，默认付款归属没有随策略改变。 |

</details>

<a id="q41"></a>

<details>
<summary>Q41 · 第三方证书要给 ALB 的 HTTPS Listener 用</summary>

**TD 英文原题**

> A web application runs on an Auto Scaling group of Amazon EC2 instances deployed across multiple Availability Zones and is fronted by an Application Load Balancer. To enhance security, an SSL/TLS solution is required, and a certificate has been obtained from a third-party certificate authority (CA).
>
> Which services can the SSL/TLS certificate be securely imported into for use with the application? (Select TWO.)

**原选项（按答题页面显示顺序）**

- **A.** An Amazon S3 bucket configured with server-side encryption with customer-provided encryption keys (SSE-C)
- **B.** AWS Certificate Manager
- **C.** AWS IAM certificate store
- **D.** A private Amazon S3 bucket with versioning enabled
- **E.** Use a custom client-side root key (CSE-C) encryption to securely store the SSL/TLS certificate

**原选 B、E　｜　TD 正解 B、C**

| 选项 | 逐项判断 |
|---|---|
| A | SSE-C 加密 S3 对象，未把证书绑定至 listener。 |
| **B ✓** | 证书导入 ACM 后，可在对应 Region 关联 ALB listener。 |
| **C ✓** | IAM server certificate store 也能存导入的供 ELB 使用的服务器证书。 |
| D | S3 版本控制用于文件版本和恢复，未形成 listener 证书引用。 |
| E | 客户端加密提供静态文件保护，证书仍需进入服务可引用的证书库。 |

</details>

<a id="q43"></a>

<details>
<summary>Q43 · 用 SQL 验证 S3 上已有的 CSV</summary>

**TD 英文原题**

> A company decided to change its third-party data analytics tool to a cheaper solution. They sent a full data export on a CSV file which contains all of their analytics information. You then save the CSV file to an S3 bucket for storage. Your manager asked you to do some validation on the provided data export.
>
> In this scenario, what is the most cost-effective and easiest way to analyze export data using standard SQL?

**原选项（按答题页面显示顺序）**

- **A.** Create a migration tool to load the CSV export file from S3 to a DynamoDB instance. Once the data has been loaded, run queries using DynamoDB.
- **B.** To be able to run SQL queries, use Amazon Athena to analyze the export data file in S3.
- **C.** Use a migration tool to load the CSV export file from S3 to a database that is designed for online analytic processing (OLAP) such as AWS RedShift. Run some queries once the data has been loaded to complete your validation.
- **D.** Use mysqldump client utility to load the CSV export file from S3 to a MySQL RDS instance. Run some SQL queries once the data has been loaded to complete your validation.

**原选 D　｜　TD 正解 B**

| 选项 | 逐项判断 |
|---|---|
| A | DynamoDB 适合已知键的低延迟访问，先迁移 CSV 增加工作，也没有选中 SQL 原地查询。 |
| **B ✓** | 在 S3 上直接跑 Athena SQL。 |
| C | Redshift 能做 OLAP，但建仓和导入对一次验证偏重。 |
| D | `mysqldump` 用于 MySQL 逻辑导出，题目给的是 CSV。即便换成合适的 CSV 导入工具，仍多一套 RDS 和导入步骤。 |

</details>

<a id="q48"></a>

<details>
<summary>Q48 · 10 GiB io1 的 IOPS 上限与队列</summary>

**TD 英文原题**

> A company has a High Performance Computing (HPC) cluster that is composed of EC2 Instances with Provisioned IOPS (io1) volume to process transaction-intensive, low-latency workloads. The Solutions Architect must maintain high IOPS while keeping the latency down by setting the optimal queue length for the volume. The size of each volume is 10 GiB.
>
> Which of the following is the MOST suitable configuration that the Architect should set up?

**原选项（按答题页面显示顺序）**

- **A.** Set the IOPS to 400 then maintain a low queue length.
- **B.** Set the IOPS to 800 then maintain a low queue length.
- **C.** Set the IOPS to 500 then maintain a low queue length.
- **D.** Set the IOPS to 600 then maintain a high queue length.

**原选 B　｜　TD 正解 C**

| 选项 | 逐项判断 |
|---|---|
| A | 400 合法，低于这个卷大小下可用的最大 IOPS。 |
| B | 800 超过合法上限。 |
| **C ✓** | 500 达到上限，维持低积压符合低延迟事务。 |
| D | 600 已越界，高队列深度也不符合题目重视延迟的条件。 |

</details>

<a id="q49"></a>

<details>
<summary>Q49 · 提前获悉 EC2 将受 AWS 事件影响</summary>

**TD 英文原题**

> A company has a fixed set of Amazon EC2 instances inside a VPC in the AWS cloud. The instances run a mission-critical application. In a recent incident, one of the EC2 instances suddenly powered down which affected the availability of the application. To avoid this incident in the future, the management wants to get notified of any upcoming AWS events that may affect these EC2 instances.
>
> Which of the following options is the recommended action to meet the above requirements?

**原选项（按答题页面显示顺序）**

- **A.** Create an Amazon EventBridge rule that is scheduled to run every 24 hours. Set the target to an AWS Lambda function that will check AWS Health Dashboard and send notifications for any events that may affect EC2 instances.
- **B.** Set up an Amazon EventBridge rule to check for any status change for EC2 instances. Set the target to an AWS Lambda function that will send a notification and restart the affected EC2 instances.
- **C.** Create an Amazon EventBridge rule to check for AWS Health Dashboard events that are related to EC2 instances. To send notifications, set an Amazon SNS topic as a target for the rule.
- **D.** Configure an Amazon CloudWatch alarm to monitor the status check metrics of the EC2 instances. Set an Amazon SNS topic as the alarm action to notify the operations team when an instance fails a status check.

**原选 D　｜　TD 正解 C**

| 选项 | 逐项判断 |
|---|---|
| A | 每 24 小时轮询增加延迟和 Lambda 运维，Health 原生可经 EventBridge 通知。 |
| B | 检测实例状态改变是事后响应，重启也不属于本题要求。 |
| **C ✓** | 订阅 AWS Health 的 EC2 事件并用 SNS 发通知。 |
| D | CloudWatch 状态检查在故障发生后报告，题目要提前知道 AWS 事件。 |

</details>

<a id="q53"></a>

<details>
<summary>Q53 · Linux 和 Windows 的整机迁往 EC2，如何缩短停机？</summary>

**TD 英文原题**

> A company hosts all its applications on its data center on the US East Coast. Most of the workloads are legacy applications that are hosted on individual virtual machines running in Linux and Windows operating systems. The company plans to migrate all of its VM workloads to the AWS cloud. To minimize changes in the applications during the migration process, it has been decided that the company will use a “lift-and-shift” strategy. The company also wants to minimize downtime during the migration process.
>
> Which of the following options should the Solutions Architect implement for this scenario?

**原选项（按答题页面显示顺序）**

- **A.** Install the AWS Replication Agent on each of the on-premises VMs to continuously replicate the servers to AWS. Use AWS Migration Service (AWS MGN) to launch test instances and perform cutover once testing is completed.
- **B.** Utilize AWS DataSync to migrate the application workloads to AWS. Deploy the AWS DataSync VM on the on-premises data center. Once replication is completed, launch Amazon EC2 instances based on the created AMIs.
- **C.** Use the AWS Application Discovery Service for lift-and-shift migrations. Deploy the AWS Application Discovery Agent to the on-premises data center to start the replication process. After the replication task is completed, launch Amazon EC2 instances based on the created AMIs.
- **D.** Export the on-premises VMs and upload the images to an Amazon S3 bucket. Use VM Import/Export service to import the images and launch them as Amazon EC2 instances.

**原选 B　｜　TD 正解 A**

| 选项 | 逐项判断 |
|---|---|
| **A ✓** | 持续复制整台服务器，切换前可测试，符合最低改造与缩短停机。 |
| B | DataSync 搬 SMB、NFS、对象或文件系统里的数据。该路径不会生成可启动 AMI 来迁整台 VM。 |
| C | Application Discovery Service 发现资产和依赖，帮助规划迁移。用它生成 AMI 并执行持续迁移不符合服务职责。 |
| D | VM Import/Export 能把已有的兼容虚拟机镜像导入 AMI，适合从导出镜像出发。题意要求持续复制与 cutover，A 更合适。 |

</details>

<a id="q57"></a>

<details>
<summary>Q57 · 静态网站中的对象怎样允许匿名下载？</summary>

**TD 英文原题**

> A media company needs to configure an Amazon S3 bucket to serve static assets for the public-facing web application. Which methods ensure that all of the objects uploaded to the S3 bucket can be read publicly all over the Internet? (Select TWO.)

**原选项（按答题页面显示顺序）**

- **A.** Configure the S3 bucket policy to set all objects to public read.
- **B.** Configure the cross-origin resource sharing (CORS) of the S3 bucket to allow objects to be publicly accessible from all domains.
- **C.** Create an IAM role to set the objects inside the S3 bucket to public read.
- **D.** Grant public read access to the object when uploading it using the S3 Console.
- **E.** Do nothing. Amazon S3 objects are already public by default.

**原选 B、E　｜　TD 正解 A、D**

| 选项 | 逐项判断 |
|---|---|
| **A ✓** | Bucket Policy 的 `Principal: "*"` 对 `bucket/*` 授予 `s3:GetObject`，有效的公共访问配置须允许它。未来对象也受匹配的规则覆盖。 |
| B | CORS 许可匹配的网页来源、方法和请求头，无法给匿名访客增加 S3 授权。 |
| C | IAM Role 授权有相应凭证的调用方，例如应用角色。匿名访客不使用角色凭证。 |
| **D ✓（有条件）** | 上传时给各个对象设 `public-read` ACL。旧题认这个机制。新桶默认 `Bucket owner enforced`，须启用 ACL，且公共 ACL 未被有效 BPA 拒绝或忽略。每个要公开的对象都需应用。 |
| E | S3 对象默认私有，新桶默认启用 Block Public Access。 |

</details>

<a id="q59"></a>

<details>
<summary>Q59 · 软硬限额、AMI 关联、RAM 分享各负责什么？</summary>

**TD 英文原题**

> A food company bought 50 licenses of Windows Server to be used by developers when launching Amazon EC2 instances to deploy and test applications. The company recently adopted AWS Systems Manager Application Manager to group and monitor EC2-based workloads by team.
>
> The developers are free to provision EC2 instances as long as a license is available. The licenses are tied to the total CPU count of each virtual machine. The company wants to ensure that developers won’t be able to launch new instances once the licenses are exhausted, and wants to receive notifications when all licenses are in use.
>
> Which of the following options is the recommended solution to meet the company’s requirements?

**原选项（按答题页面显示顺序）**

- **A.** Define license configuration rules on AWS Certificate Manager to track and control license usage. Enable the option to “Enforce certificate limit” to prevent going over the number of allocated licenses. Add an Amazon SQS queue with ChangeVisibility Timeout configured to send notifications and alerts.
- **B.** Upload the licenses on AWS Systems Manager Fleet Manager to be encrypted and distributed to EC2 instances. Attach an IAM role on the EC2 instances to request a license from the Fleet Manager. Set up an Amazon SNS to send notifications and alerts once all licenses are used.
- **C.** Define licensing rules on AWS License Manager to track and control license usage. Enable the option to “Enforce license limit” to prevent going over the number of allocated licenses. Add an Amazon SNS topic to send notifications and alerts.
- **D.** Configure AWS Resource Access Manager (AWS RAM) to track and control the licenses used by AWS resources. Configure AWS RAM to provide available licenses for EC2 instances. Set up an Amazon SNS to send notifications and alerts once all licenses are used.

**原选 D　｜　TD 正解 C**

| 选项 | 逐项判断 |
|---|---|
| A | ACM 管 TLS 证书，SQS 的 ChangeMessageVisibility 调整消息临时不可见时长，缺少软件许可证治理。 |
| B | Fleet Manager 管节点运维，IAM Role 给节点调用 API 的权限，SNS 可以通知。这组无法实现按许可数拦 EC2 启动。 |
| **C ✓** | License Manager 建规则并开启强制限额，SNS 承接告警。实际把规则关联受管启动流程。 |
| D | RAM 可以跨账号共享已有许可证配置，但具体计量和启动拦截由 License Manager 执行。 |

</details>

<a id="index"></a>

## 附录 C · 原卷索引、成绩与来源

| 原卷 | 场景 | 当时作答 | TD 正解 |
|---|---|---|---|
| [Q5](#q05) | RDS Enhanced Monitoring 看哪一层？ | C | **A、D** |
| [Q7](#q07) | 医疗 PDF 找 PHI，如何补齐对象级审计？ | C | **D** |
| [Q11](#q11) | 200 TB 专有格式文件，转换程序放哪？ | B | **D** |
| [Q15](#q15) | 什么时候可以用 Instance Store 放 NoSQL 数据？ | D | **A** |
| [Q16](#q16) | RDS MySQL 怎样增加总读吞吐？ | A | **D** |
| [Q21](#q21) | LDAP 目录不支持 SAML，怎样给用户 AWS 权限？ | A | **B** |
| [Q24](#q24) | 全球 clickstream，边缘算力与流处理分别放哪？ | D | **B** |
| [Q27](#q27) | 订单重复处理，FIFO 应放在什么位置？ | A | **D** |
| [Q32](#q32) | Redshift 如何覆盖整 Region 故障？ | A | **D** |
| [Q36](#q36) | DynamoDB 已配置 RCU/WCU，高峰仍节流 | A | **C** |
| [Q37](#q37) | EFA 的 OS-bypass 优化哪一段？ | B | **D** |
| [Q39](#q39) | 怎么让分析查询避开生产主库？ | B | **A** |
| [Q40](#q40) | 让欧洲伙伴读 5 TB 数据，谁付下载费用？ | C | **A** |
| [Q41](#q41) | 第三方证书要给 ALB 的 HTTPS Listener 用 | B、E | **B、C** |
| [Q43](#q43) | 用 SQL 验证 S3 上已有的 CSV | D | **B** |
| [Q48](#q48) | 10 GiB io1 的 IOPS 上限与队列 | B | **C** |
| [Q49](#q49) | 提前获悉 EC2 将受 AWS 事件影响 | D | **C** |
| [Q53](#q53) | Linux 和 Windows 的整机迁往 EC2，如何缩短停机？ | B | **A** |
| [Q57](#q57) | 静态网站中的对象怎样允许匿名下载？ | B、E | **A、D** |
| [Q59](#q59) | 软硬限额、AMI 关联、RAM 分享各负责什么？ | D | **C** |

| TD Domain | 正确数 | 得分率 |
|---|---:|---:|
| Design High-Performing Architectures | 13/22 | 59.09% |
| Design Secure Architectures | 12/18 | 66.67% |
| Design Resilient Architectures | 14/17 | 82.35% |
| Design Cost-Optimized Architectures | 6/8 | 75% |
| **总计** | **45/65** | **69.23%** |

记录作答用时 **01:04:58**。再对 4 道等于 **49/65 ≈ 75.38%**，这是这套练习的算术比例。读取稳定性、延迟、可用性、成本等关键词时，应把题干的主目标和次要背景分别圈出来。

**来源与范围**　[TD Timed Mode Set 4](https://portal.tutorialsdojo.com/courses/aws-certified-solutions-architect-associate-practice-exams/lessons/practice-exams-timed-mode-4/) · [用户保存的 Set 4 答题导出](https://chatgpt.com/library?file_id=libfile_eb1a498faa4c8191975d7faf890c43a7&account_id=8ed1973a-58cb-47f5-921c-1e7d4dd0e67b)。原题附录的“原选”和“TD 正解”按答题时**页面显示顺序**编字母，题库内部选项 ID 的顺序不一样。20 道原题全部核对。聊天部分包含当前可见讨论和检索能确认的早期追问、练习与批改。Q37 的三道强化仅恢复到选项、主题和批改，完整英文题干没有出处可核对。所用来纠正题库边界的 AWS 官方资料已放在对应章节。
