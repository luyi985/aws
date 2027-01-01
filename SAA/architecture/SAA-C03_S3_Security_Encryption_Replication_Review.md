# SAA-C03 专题复习手册：S3 Security、Encryption、Access 与 Replication

> 适用：SAA 考前复习。以一个私有文件 `reports/may.csv` 为主线，覆盖本聊天从 ACL/BPA、IAM/KMS、STS、默认加密到 Web 分发、Endpoint、CSE 和 CRR/SRR 的可见讨论，并整合用户贴出的新版加密笔记和 CRR 专题笔记。核心是架构机制和判断链，不是背题。示例为普通 General Purpose S3 Bucket，除非特别说明，假设无额外 Explicit Deny、SCP、Boundary、Session Policy、KMS Grant、资源所有权问题；基础 SSE-KMS 图不启用 Bucket Key。所有示例 ARN、账号、Key ID 为占位教学值。

## 0. 考前速查：先识别约束，再选架构

| SAA 英文关键词 | 真正约束 | 首选服务 / 组合 | 容易混淆的方案 |
|---|---|---|---|
| List objects under a prefix | 限制列出结果的请求 Prefix | `s3:ListBucket` + bucket ARN + `s3:prefix` | GetObject 用 object ARN，不是 ListBucket |
| Cross-account S3 access | 外部身份直接读写 | 外部 IAM + Bucket Policy | 跨账号不等于必须 AssumeRole |
| Temporary security credentials / trust relationship | 切换为指定 Role Session | STS AssumeRole + Trust Policy | 原 Role 和新 Role 权限不会合并 |
| Prevent public access / public ACL | 避免意外公开 | S3 Block Public Access (BPA) + Object Ownership | CORS 不会授予公开权限 |
| Detect external access / unintended sharing | 发现资源策略外部暴露 | IAM Access Analyzer | 不等于运行时授权拦截 |
| Encryption at rest / lowest overhead | 存储加密，最少密钥管理 | SSE-S3 | HTTPS 是传输加密，不代替静态加密 |
| Control key access / audit key usage | 独立密钥授权、审计 | SSE-KMS + Customer managed key | AWS managed key 无法修改 Key Policy |
| Encrypt before upload / never expose plaintext to S3 | 原文不进入 S3 | Client-side encryption (CSE) | DSSE-KMS 仍在服务端加密 |
| Dual-layer server-side encryption | 服务端两层加密合规 | DSSE-KMS | 不是 CSE-KMS + SSE-KMS |
| Upload SSE-KMS / download SSE-KMS | 生成新 Data Key / 恢复已有 Data Key | PutObject + GenerateDataKey / GetObject + Decrypt | 普通 Put 不需要 kms:Encrypt |
| Multipart / small files success, large files fail | 分段上传需读加密 Parts | GenerateDataKey + Decrypt | 不假设每 Part 一次 KMS 调用 |
| Reduce KMS request costs / throttling | 减少多对象的 KMS 调用 | S3 Bucket Key | 不能用于 DSSE-KMS 或 CSE 内层 |
| Default encryption / enforce encryption | 默认值 / 强制安全规则 | Bucket Default Encryption / Bucket Policy Deny | 改默认配置不会重加密旧对象 |
| Existing objects must use new encryption | 重新写入存量对象 | CopyObject / S3 Batch Operations | 与 S3 Batch Replication 不同 |
| Cross-origin / browser fetch | 浏览器跨域限制 | S3 CORS | 不等于访问授权 |
| Time-limited direct S3 access without AWS credentials | 用户临时直连私有 S3 | S3 Presigned URL | 用户不用拿 AWS Key；签名者需授权 |
| Individual restricted CDN file | 限制 Viewer 访问单一文件 | CloudFront Signed URL | 不是 S3 Presigned URL |
| Multiple restricted files / HLS / unchanged URL | 多资源、保持 URL | CloudFront Signed Cookie | 不用对每个分片预签名 |
| Prevent bypassing CloudFront | 只让指定 CloudFront 回源 | OAC + Bucket Policy；SSE-KMS 再加 Key Policy | OAC 与 Viewer 签名不是一回事 |
| Restrict ALB origin to CloudFront | 限制网络来源与具体分发 | CloudFront origin-facing Managed Prefix List + 自定义 Header / Listener Rule | S3 Bucket 没有 SG；SG Source 不是 DNS |
| Private S3 connectivity / no NAT | 走 VPC 私有路由 | S3 Gateway Endpoint | Endpoint Policy 不是资源授权 |
| Only via specified endpoint | 强制请求来源 | Bucket Policy Deny + aws:SourceVpce | 只配 Endpoint Policy 无法管绕路 |
| Cross-Region replication / same-region replication | Region 不同 / 相同 | CRR / SRR；两端 Versioning + Rule + Role | Cross-account 是另一个维度 |
| KMS-encrypted objects not replicated | 选择 KMS 对象并指定目标 Key | SseKmsEncryptedObjects + ReplicaKmsKeyID | 默认加密不能代替复制规则 |
| Replication of encrypted objects | 已有密钥保护转换 | 源 kms:Decrypt，目标 kms:Encrypt | 不要把普通上传 GenerateDataKey 套进来 |
| Replication to another account | 目标资源允许外部 Role | 目标 Bucket Policy + 目标 Customer managed KMS Key Policy | 不需要目标 Role Trust Policy |
| Existing objects need replication | 对既有对象补复制 | S3 Batch Replication | Live replication 通常处理新对象/版本 |
| 99.99% within 15 minutes / SLA | 可监控复制时效 | S3 Replication Time Control (RTC) | 普通 CRR 异步，无该时效保证 |
| Same key material in multiple Regions | KMS 多区域密钥材料一致 | KMS Multi-Region Key (MRK) | CRR 复制对象，不会自动复制 KMS Key |
| Two-way replication / sync replica metadata | 双向新写入复制 / 副本元数据变更 | 双方 Rule + Role / Replica Modification Sync | 给目标 Key 增加 Decrypt 不会自动反向复制 |

### 主题目录

- [场景 1：S3 权限、ACL、BPA 与 Policy 逻辑](#scene1)
- [场景 2：SSE-S3、SSE-KMS、信封加密、Multipart 与 Bucket Key](#scene2)
- [场景 3：Client-Side Encryption、自管密钥、两层加密](#scene3)
- [场景 4：默认加密、强制加密与历史对象迁移](#scene4)
- [场景 5：同账号、直接跨账号、AssumeRole 与 KMS 授权](#scene5)
- [场景 6：Browser、CORS、S3 Presigned URL 与 CloudFront](#scene6)
- [场景 7：VPC Endpoint Policy 与限制访问路径](#scene7)
- [场景 8：SRR/CRR、SSE-KMS 与跨账号复制](#scene8)
- [综合判断树及复习优先级](#decision)
- [已有练习、错因与回查记录](#practice)
- [覆盖、核验边界与 AWS 官方文档](#sources)

### 按聊天进程回忆

ACL/BPA → AssumeRole/SCP → Key Policy 的 Account Principal → SSE-KMS 上传/下载 → 默认加密 → CORS/Presigned URL → OAC/Viewer Cookies → VPC Endpoint Condition → 五道英文综合题 → SSE-S3/CSE/DEK/KEK → CRR、Region、KMS 权限及跨账号 Replication Role。两份 Markdown 中的 Multipart、Bucket Key、MRK 和双向复制讨论分别合并入场景 2、8。

```mermaid
flowchart TD
    Q[业务目标和请求] --> I[Identity: 当前使用谁的凭证]
    I --> Auth[Authorization: S3有效权限]
    Auth --> Net[路径: Endpoint / CDN / Direct]
    Net --> Enc[实际Object加密方式]
    Enc --> K{是否需要KMS有效授权}
    K -->|SSE-S3| Done[获取或保存对象]
    K -->|SSE-KMS| Key[Key Policy / IAM / Key状态]
    Key --> Done
    Done --> Rep[可选: 异步Replication]
    Rep --> Dest[目标Region和账号的授权及密钥]
```

这是逻辑判断图，不是 AWS 内部固定的检查顺序。CSE 的客户端解密、CloudFront Cache Hit 等分支在各自场景单独说明。

<a id="scene1"></a>
## 场景 1 — 谁能访问 S3？ACL、Bucket Policy、BPA 与权限逻辑

**业务场景：** Account A (`111111111111`) 的 `yi-private-reports` 是私有 Bucket；AppRole 只应访问 `reports/` 前缀。Account B (`222222222222`) 可按明确授权访问。需要防止误公开，同时理解 List、Get、Put 的边界。

```mermaid
flowchart TD
    R[请求: 当前Principal + Action + Resource + Context] --> P{S3有效授权}
    IAM[IAM identity policy] --> P
    BP[S3 bucket policy] --> P
    ACL[ACL: 仅当启用] --> P
    Guard[BPA和其他适用权限限制] --> P
    P -->|Allow且无适用拒绝| Obj[访问Bucket或Object]
    P -->|Implicit或Explicit Deny| F[AccessDenied]
```

### 1.1 IAM Policy、Bucket Policy 和 ARN

Identity-based Policy 附在 User/Role/Group，描述该身份可执行什么；Resource-based Policy 附在资源本身，写 `Principal` 指定谁能访问。Bucket Policy 是后一种。`Action`、`Resource`、`Condition` 必须同时满足当前 Statement；没有匹配的 Allow 是隐式拒绝。适用的 Explicit Deny 优先于任何 Allow。

| 业务动作 | IAM Action | Resource 类型 | Prefix 限制 |
|---|---|---|---|
| ListObjectsV2 | `s3:ListBucket` | `arn:aws:s3:::yi-private-reports` | `s3:prefix` 条件检查请求 Prefix |
| 下载 | `s3:GetObject` | `arn:aws:s3:::yi-private-reports/reports/*` | Object ARN 的路径范围 |
| 上传 | `s3:PutObject` | 同上 | Object ARN；也可限制上传头 |
| 删除 | `s3:DeleteObject` | Object ARN | 没授予 Delete 就不能删除 |
| 读取指定历史版本 | `s3:GetObjectVersion` | Object ARN | 需要对应版本读取 Action |

示例：Role 自己的 IAM 权限（无需 Principal）。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "s3:ListBucket",
      "Resource": "arn:aws:s3:::yi-private-reports",
      "Condition": {"StringLike": {"s3:prefix": "reports/*"}}
    },
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject"],
      "Resource": "arn:aws:s3:::yi-private-reports/reports/*"
    }
  ]
}
```

`ListObjectsV2(Prefix=reports/)` 命中 `reports/*`（`*` 可匹配空字符串），`Prefix=other/` 或未传 Prefix 不命中此 Allow。List 权限并不自动允许获取对象内容，Get 也不代表有权 List。有多个 Allow Statement 时独立判断，任何匹配 Allow 都可能有效，不要求每条 Statement 同时成立。一个 Statement 内多个条件则需要按 Condition 逻辑同时满足。

同账号的普通 S3 授权，可把 IAM Allow 与 Bucket Policy Allow 看成 OR，但前提是不受适用边界/SCP/显式拒绝等限制，且资源归属正常。在常规直接跨账号授权，则要调用者账号 IAM Allow **AND** 资源账号 Bucket Policy Allow。Policy 中 `Principal` 写固定 Role ARN 是明确授权，不是向公众开放。

### 1.2 ACL 不会覆盖 Bucket Policy

ACL (Access Control List) 是历史资源授权机制：Bucket 可有自己的 ACL，每个 Object 可以有各自的 ACL，每份 ACL 可有多个 Grant（账号或组）。不是一对一用户映射，也不是拿 ACL 覆盖 Bucket Policy。ACL 只提供允许，不替代适用的显式拒绝和其他约束。

新建普通 Bucket 默认 Object Ownership 为 **Bucket owner enforced**，禁用 ACL；访问通过 Policy 管理，桶所有者拥有对象。若采用旧的 Object writer 等所有权模式，还需考虑跨账号上传对象的实际归属。考试默认优先 Policy，而非开启 ACL。Bucket owner preferred 是仍允许 ACL 的另一模式，配合 bucket-owner-full-control 等机制处理所有权。

### 1.3 BPA 四开关：两个写入限制，两个实际访问限制

| 开关真实名称 | 作用对象 | 新配置/已有配置 | 核心记法 |
|---|---|---|---|
| BlockPublicAcls | 公共 ACL | 阻止写入新的公共 ACL（包括修改已有 Object ACL、带公共 ACL 的 PutObject）；不删除已有 ACL | Block 写入 |
| IgnorePublicAcls | 公共 ACL | 忽略公共 ACL 的授权，不改变已有 ACL，也不禁用所有私有 ACL | Ignore 授权 |
| BlockPublicPolicy | 公共 Bucket/Access Point Policy | 阻止设置被判定为公开的策略；不删除之前的策略 | Block 写入 |
| RestrictPublicBuckets | 已具有公开策略的桶/访问点 | 限制公开策略下的访问，阻挡匿名与普通跨账号授权；仍可能允许被授权的本账号身份和 AWS 服务主体 | Restrict 访问 |

适用的组织/账号/桶/Access Point 设置以更严格限制为准。BPA 是对公开授权的保护层，不会自动授予访问。禁用 ACL 由 Object Ownership 决定；IgnorePublicAcls 只忽略公开 ACL。"Public Bucket Policy" 不是独立 Policy 类型，而是对策略是否公开的判定。`Principal: "*"` 在 Deny 里并不意味着公共 Allow；固定可信条件还可能使 Allow 不被视作公开。BPA 并不阻止所有跨账号访问。

```mermaid
flowchart TD
    P[现有Bucket Policy] --> A[Statement 1: 明确Allow account B]
    P --> B[Statement 2: 公开Allow匿名所有人]
    A --> C{整份策略被判定为public}
    B --> C
    C -->|开启RestrictPublicBuckets| D[阻挡普通跨账号B及匿名]
    C -->|删除公开Allow,仅固定B| E[恢复正常跨账号授权判断]
```

这一点是最容易答错的 BPA 细节：如果同一份策略既明确点名 B，又有公共 Allow，启用 RestrictPublicBuckets 可能连 B 的访问也阻挡；移除公共 Allow 使策略不再公开后，不必关闭 BPA 就能按跨账号规则访问 B。昨天上传照片依赖 Public ACL，今天开启 IgnorePublicAcls，昨天照片也不再通过该 ACL 授权；并非只影响新对象。关闭开关也不是删除了风险配置，原有 ACL/Policy 可能重新生效。

| 英文线索 | 决断 |
|---|---|
| Reject new public ACL | BlockPublicAcls |
| Ignore existing public ACL | IgnorePublicAcls |
| Prevent new public bucket policy | BlockPublicPolicy |
| Already has public policy, restrict access | RestrictPublicBuckets |
| Disable ACL / bucket owns all objects | Bucket owner enforced |
| Allow a specified external AWS role | IAM + Bucket Policy，保留 BPA |
| Find unintentionally shared buckets | IAM Access Analyzer（发现问题，不是请求网关） |

**快速回忆：** ACL 不是 Override；BPA 不是权限来源；同账号和跨账号分别判断；Deny 优先。考题的 Action、Resource、Condition 不要混淆。

<a id="scene2"></a>
## 场景 2 — S3 如何加密文件？SSE-S3、SSE-KMS、Envelope Encryption、Multipart 与 Bucket Key

### 2.1 SSE-S3（Server-Side Encryption with S3 managed keys）

当目标只是保护静态数据且希望最低额外加密管理成本，SSE-S3 通常已经足够。S3 管理密钥，使用每个对象独有的密钥加密数据，并用定期轮换的密钥保护该对象密钥。AWS 文档说明使用 AES-256-GCM；不需要客户直接调用 KMS，也无独立的 KMS Key Policy。S3 内部密钥存储实现不向应用暴露。

```mermaid
sequenceDiagram
    participant C as Client
    participant S as S3
    participant K as S3内部密钥体系
    C->>S: PutObject 原始文件（HTTPS）
    S->>S: 验证PutObject授权
    S->>K: 使用内部管理的对象密钥保护机制
    K-->>S: 供S3完成加密
    Note over S: 保存加密对象和必要加密信息
    S-->>C: Upload success
    C->>S: GetObject（HTTPS）
    S->>S: 验证GetObject授权
    Note over S: 自动解密
    S-->>C: 原始明文内容（TLS保护）
```

跨账号直接访问 SSE-S3：调用者 IAM 允许 GetObject，资源方 Bucket Policy 允许外部角色即可（无其他限制时）。不需要额外 KMS 解密权限，下载结果是原始文件。自 2023-01-05 起新上传对象至少有 SSE-S3 默认服务端保护。服务端加密保护对象内容的静态存储，不能代替 HTTPS 传输加密，也不能被理解为所有 Object metadata 都加密。

### 2.2 Envelope Encryption：KMS Key、Master Key 和 Data Key

```mermaid
flowchart TD
    M[Master Key / KEK: SSE-KMS中是KMS Key] -->|保护Data Key| D1[Data Key 1]
    M -->|保护Data Key| D2[Data Key 2]
    D1 -->|加密大文件| O1[may.csv]
    D2 -->|加密大文件| O2[june.csv]
```

| 概念 | Master Key / Key Encryption Key (KEK) | Data Encryption Key (DEK) |
|---|---|---|
| 职责 | 加密/保护 Data Key | 加密真正的大文件内容 |
| 范围 | 一个 Key 可保护大量 DEK | 通常每文件独立（视实现） |
| 生命周期 | 长期管理、轮换 | 使用时进入内存，完成后清除明文 |
| 丢失的影响 | 所有依赖它且没有备用授权路径的数据可能无法恢复 | 该 DEK 对应的数据 |

KMS Key 是现行名称，旧资料常叫 CMK (Customer Master Key)。Customer managed key 仍然由 KMS 服务管理，不等于企业自行保管的 Master Key。KMS 对称 Encrypt API 直接输入上限 4 KiB，无法直接拿它加密 100 MB 或 10 GB 文件。用 DEK 在 S3 或客户端高效加密文件，把密钥保护交给 KMS，可分离密钥管理、权限、审计与高吞吐数据加密。

### 2.3 SSE-KMS 普通上传：GenerateDataKey

假设上传 100 MB `report.pdf`，直接使用普通 PutObject，不是 Multipart，也没有 Bucket Key。

```mermaid
sequenceDiagram
    participant C as Client / IAM Role
    participant S as S3
    participant K as AWS KMS
    C->>S: PutObject report.pdf over HTTPS
    S->>S: 检查s3:PutObject
    S->>K: GenerateDataKey (代表调用者)
    K->>K: 检查Key使用权限并生成Data Key
    K-->>S: Plaintext DEK + Encrypted DEK
    Note over S: 明文DEK加密Object；丢弃明文DEK
    Note over S: 保存Encrypted Object + Encrypted DEK等必要信息
    S-->>C: Success
```

KMS GenerateDataKey 一次返回明文 DEK 和由 KMS Key 保护的 DEK。明文 DEK 用来完成文件加密，但不会作为持久化对象元数据保存；KMS Key 密钥材料不会交给 S3。S3 负责文件加密而不是调用 KMS Encrypt API 把整个文件加密。因此普通上传的主要权限是 `s3:PutObject` + `kms:GenerateDataKey`，不需要额外 `kms:Encrypt`。

### 2.4 SSE-KMS 下载：Decrypt

```mermaid
sequenceDiagram
    participant C as Client / IAM Role
    participant S as S3
    participant K as AWS KMS
    C->>S: GetObject report.pdf
    S->>S: 检查s3:GetObject
    S->>K: Decrypt Encrypted DEK
    alt KMS授权有效
        K-->>S: Plaintext DEK
        Note over S: DEK解密Object并清除明文DEK
        S-->>C: 明文文件 over HTTPS
    else 无有效kms:Decrypt或Key不可用
        K-->>S: 失败
        S-->>C: 请求失败
    end
```

这里不需要新 Data Key，也不需要重新加密已有文件，因此主要权限是 `s3:GetObject` + `kms:Decrypt`。S3 代表调用者请求 KMS，并按照调用者相关授权判断。缺少 KMS 授权时，原始 GetObject 不会退化成下载 SSE-KMS 密文；这是与 CSE 最关键的区别。

| S3 持久化逻辑内容 | 是否保留 |
|---|---|
| Encrypted Object | 是 |
| Encrypted Data Key / 加密所需信息 | 是 |
| 明文文件 | 否（指静态持久化内容） |
| Plaintext Data Key | 否 |
| KMS Key 密钥材料 | 否 |

### 2.5 Multipart Upload：为什么上传也需要 Decrypt？

```mermaid
flowchart TD
    C[Client] --> M[CreateMultipartUpload]
    M -->|GenerateDataKey| K[KMS]
    K --> U[初始化加密上传]
    U --> P1[UploadPart 1]
    U --> P2[UploadPart 2]
    U --> PN[UploadPart N]
    P1 --> F[CompleteMultipartUpload]
    P2 --> F
    PN --> F
    F --> O[完整加密对象]
    P1 -. 需要Decrypt权限 .-> K
    P2 -. 需要Decrypt权限 .-> K
```

AWS 要求完整的 SSE-KMS multipart 上传具备 `kms:GenerateDataKey` 与 `kms:Decrypt`。原因是 S3 在处理分段/完成上传时必须能够读取和解开加密 Parts；可用“多个独立请求、后续需要恢复 DEK”的模型理解，但不是保证每个 UploadPart 都有一次独立 KMS Decrypt 调用。不能根据分段数直接推导 KMS 账单。

| API / 流程 | S3 主权限 | 对应 KMS 权限 |
|---|---|---|
| PutObject | s3:PutObject | GenerateDataKey |
| GetObject | s3:GetObject | Decrypt |
| CreateMultipartUpload | s3:PutObject | GenerateDataKey |
| UploadPart | s3:PutObject | Decrypt |
| 完整 Multipart | s3:PutObject | GenerateDataKey + Decrypt |
| UploadPartCopy / CopyObject | 源读取 + 目标写入 | 视源与目标加密而定（源解密、目标新加密等） |
| Abort / List Parts | 对应 Abort/List 权限 | 按所用 API 的条件 |

部分 checksum 操作也需要 kms:Decrypt 或额外 GenerateDataKey 等相关权限；缺失可能导致失败或特定 API 不返回校验信息。考前不必背诵所有 checksum 细节，真实部署按 API 文档。AWS CLI 高级 S3 命令默认 multipart threshold 通常 8 MiB，可配置，SDK/工具不同。若小文件成功、大文件 AccessDenied，先确认是否切换 Multipart，再查 Decrypt、Key Policy 和其他限制。

分段约束：最多 10,000 Parts；典型 Part 5 MiB–5 GiB，最后一段可小于 5 MiB。100 GiB / 8 MiB = 12,800 段，超过限制；16 MiB 则为 6,400 段。工具可自动扩大分段大小。6,400 Parts ≠ 6,400 KMS API 请求。

### 2.6 S3 Bucket Key：多对象加密的成本优化

```mermaid
flowchart LR
    subgraph A[未启用Bucket Key]
      K1[KMS Key] --> D1[DEK1]
      K1 --> D2[DEK2]
      K1 --> D3[DEK3]
      D1 --> O1[Object1]
      D2 --> O2[Object2]
      D3 --> O3[Object3]
    end
    subgraph B[启用Bucket Key]
      K2[KMS Key] --> B1[短期S3 Bucket-level Key]
      B1 --> E1[DEK1]
      B1 --> E2[DEK2]
      B1 --> E3[DEK3]
      E1 --> Q1[Object1]
      E2 --> Q2[Object2]
      E3 --> Q3[Object3]
    end
```

SSE-KMS 的 KMS 请求产生配额压力和费用。Bucket Key 由 AWS KMS 生成短期 bucket-level key 并在 S3 内暂时使用，对使用同一 KMS Key 的新对象生成各自 DEK。**不是所有 Object 用同一个 DEK**。可最多降低 99% KMS 请求费用，不是总 S3 成本减少 99% 或必然达到 99%；节省取决于 requester、访问模式、对象年龄等。Bucket Key 本身没有额外费用，应用主要读写接口无需改动。DSSE-KMS 不支持 S3 Bucket Key，CSE Encryption Client 也不使用它优化客户端内层加密。

| 行为 | 需要记住的边界 |
|---|---|
| IAM/KMS 权限 | 仍按实际业务操作配权限；不会自动授权无权限身份 |
| KMS API / Key Policy | 当使用已缓存 Bucket Key 时，后续请求可能不调用 KMS、不重新检查 Key Policy；不能假设每次 Get 都立即检查最新 Key Policy |
| Requester | 不同账号/Role/不同 scoping policies 等可被视为不同 requester；不是全桶永久共用一个 key |
| Encryption Context | 无 Bucket Key 时 S3 通常用 Object ARN；有 Bucket Key 时用 Bucket ARN |
| 已有对象 | 启用不会自动改旧对象；CopyObject/S3 Batch Operations 可重写 |
| 请求级配置 | 可用 `x-amz-server-side-encryption-bucket-key-enabled` 覆盖默认 |
| SRR/CRR | 支持；复制目标启用 Bucket Key 时需要额外考虑目标 Key Decrypt 及 Encryption Context |
| Directory Bucket | 特殊规则，不套用这里的 General Purpose Bucket 模型 |

例如 `kms:EncryptionContext:aws:s3:arn` 从 `arn:aws:s3:::production-bucket/report.pdf` 改为 `arn:aws:s3:::production-bucket`。若原 Key Policy、IAM Policy 按对象 ARN 过滤，启用后必须检查并调整条件。KMS 事件次数减少，独立审计每次对象访问应启用 S3 CloudTrail Data Events（按需付费）；CloudTrail KMS events 记录实际 KMS API，不能拿它当所有 S3 读写记录。CloudWatch、实际账单、Service Quotas 可用于分析节流/费用。IAM 权限正确但 Key Disabled、Pending Deletion、已删除等情况下，依赖 KMS 的操作仍可能失败。

`kms:ViaService` 可将允许的 Key 用途限定为通过某 AWS 服务，例如 `StringEquals: {"kms:ViaService":"s3.ap-southeast-2.amazonaws.com"}`。它只是条件，需结合完整 Allow Statement，不能自己授予权限。不要把这个仅允许 S3 代理调用的条件直接套到 CSE 的客户端 KMS API 调用。

KMS 成本：Customer managed key 通常按 Key/密钥材料存储计费，前两次轮换的额外材料存储收费、后续不无限累增（价格随服务条款变化）；AWS managed key 没有 Key 月租但使用请求可能收费；调用类型、区域及用量决定 API 费用。SAA 无需背价格。普通 SSE-S3 无额外加密费用。

| 英文线索 | SAA 决断 |
|---|---|
| No additional encryption charges / simple encryption | SSE-S3 |
| Independent key access / audit / control key | SSE-KMS、必要时 Customer managed key |
| Generate a new data key | kms:GenerateDataKey |
| Recover existing encrypted data key | kms:Decrypt |
| Multipart + SSE-KMS / large upload access denied | 同时查 GenerateDataKey 和 Decrypt |
| Reduce KMS API calls / cost / throttling | S3 Bucket Key；必要时请求配额增加 |
| Restrict key usage via S3 | kms:ViaService |
| Audit individual object reads | CloudTrail S3 Data Events |

**快速回忆：** KMS Key 保护 DEK，DEK 保护 Object。普通 Put 是 GenerateDataKey，不是 Encrypt；Get 是 Decrypt；Multipart 两个都需要。Bucket Key 是额外层级和优化，不是另一种加密模式。

<a id="scene3"></a>
## 场景 3 — Client-Side Encryption：谁看到明文？如何组合两层加密？

**业务场景：** 客户要求文件在到达 AWS S3 之前就已经是密文，S3 不能接触原始文件内容。服务端 SSE-S3、SSE-KMS、DSSE-KMS 都不满足这个硬约束，需 CSE。

```mermaid
flowchart LR
    subgraph A[Server-side]
        P1[Client原文] -->|HTTPS内承载原文| S1[S3加密]
        S1 --> O1[静态密文]
    end
    subgraph B[Client-side]
        P2[Client原文] --> C[Client加密]
        C -->|HTTPS内承载密文| S2[S3接收密文]
        S2 --> O2[S3保存并可再进行SSE]
    end
```

### 3.1 CSE + KMS（典型 Envelope Encryption）

```mermaid
sequenceDiagram
    participant C as Client / Encryption SDK
    participant K as KMS Key A
    participant S as S3
    C->>K: GenerateDataKey
    K-->>C: Plaintext DEK + Encrypted DEK
    Note over C: 在本地加密may.csv并清除明文DEK
    C->>S: PutObject 客户端密文+加密元数据
    S-->>C: Success
    C->>S: GetObject
    S-->>C: 客户端密文+Encrypted DEK
    C->>K: Decrypt Encrypted DEK
    K-->>C: Plaintext DEK
    Note over C: 在客户端解密文件, 恢复原文
```

典型加密客户端负责与 KMS 交互、生成/保存加密信息、恢复 DEK、实际加解密。这里展示 GenerateDataKey 的常见模型，不声称所有 Encryption Client 默认算法、存储格式和 SDK 版本均一样。KMS 仅用来保护 DEK，S3 无须理解客户端密文。普通 S3 GetObject 只是获取客户端密文；使用自动解密的库时，GetObject 调用可能先下载再在本地因解密失败报错。CSE 与 S3 默认 SSE 可以叠加。

### 3.2 CSE + 自管 Master Key（KEK）

```mermaid
flowchart TD
    P[明文Object] --> C[Client生成随机DEK并加密数据]
    K[企业密钥系统或自管KEK] --> W[Client保护DEK]
    C --> S[S3保存密文]
    W --> S
    S --> D[下载密文与加密元数据]
    K --> U[解除DEK保护]
    D --> U
    U --> X[Client解密原始文件]
```

自管 Master Key 指由客户控制的 wrapping key（KEK），而不是普通 IAM 密码。可以是适合的对称或非对称 wrapping key，由支持的安全密钥系统/库管理。典型流程下 Client 生成 DEK、用 DEK 加密 Object、用 KEK 加密 DEK；持久化的是密文及加密 DEK。若没有备份、替代 wrapping key 或明文 DEK，Master Key 丢失，Versioning/IAM 管理权限/S3 SSE-S3 都不能恢复客户端原文。不要为了省 KMS 成本把明文 Master Key 与密文一起存进 S3。CSE 自管密钥更灵活，但密钥生成、存放、轮换、备份和安全性由企业承担。

### 3.3 CSE-KMS + SSE-S3，以及 CSE-KMS + SSE-KMS

CSE 文件仍会受 S3 服务端默认加密，因此可以有两层保护。如果 CSE 用 Key A，SSE 用 Key B（通常可独立管理），上传是先客户端密文 C1，随后 S3 加密成 C2；下载顺序相反。

```mermaid
flowchart TD
    P[原始明文 P] -->|客户端DEK A 加密| C1[CSE密文 C1]
    KA[KMS Key A] -. 保护DEK A .-> C1
    C1 -->|S3 DEK B 加密| C2[S3外层密文 C2]
    KB[KMS Key B] -. 保护DEK B .-> C2
    C2 -->|GetObject时S3先解外层: Decrypt B| R1[返回C1]
    R1 -->|客户端调用Decrypt A| R2[原始明文P]
```

假设 S3 GetObject 权限具备，无其他限制且没有 Bucket Key 缓存等特殊情况：

| Client Key A Decrypt | S3 Key B Decrypt | 原始 S3 GetObject | 能恢复原文？ |
|---|---|---|---|
| 无 | 无 | 失败 | 否 |
| 有 | 无 | 失败（SSE-KMS 外层） | 否 |
| 无 | 有 | 返回 CSE 密文 C1 | 否 |
| 有 | 有 | 返回 C1 | 客户端解密成功 |

如果外层是 SSE-S3，则不需要 Key B 权限；缺少 A Decrypt 时 GetObject 本身仍成功，返回 CSE 密文，但 Encryption SDK 自动解密环节可能失败。用户当时担心 GetObject 也失败，关键要分清失败的是服务端 API 还是客户端整体读取流程。给 Role 增加 A 的 Decrypt 只有在 Key Policy 等有效授权也满足时才有效。

### 3.4 各加密模式总对比（含相邻易混项）

| 模式 | 加密/解密位置 | Key 管理者 | S3 是否接触原始明文 | 原始 GetObject 行为 |
|---|---|---|---|---|
| SSE-S3 | S3 | S3 | 是 | 有效 S3 权限即可返回明文 |
| SSE-KMS | S3 | KMS（AWS managed 或 Customer managed） | 是 | 还需有效 KMS 解密授权 |
| SSE-C | S3 | 客户提供对称 Key；S3 不保存该明文 Key | 是 | 客户提供相同密钥才能读取；非 CSE |
| DSSE-KMS | S3 两层服务端加密 | KMS 与服务端加密机制 | 是 | S3 解外层等服务端保护后返回原文；无 Bucket Key 支持 |
| CSE-KMS | Client | KMS wrapping key | 否（原始内容） | 返回客户端密文，需本地解密 |
| CSE 自管 | Client | 客户/企业密钥系统 | 否 | 返回客户端密文，需本地密钥 |

SSE-C 的“C”是 customer-provided key，而不是 client-side encryption；请求必须走 HTTPS，S3 接收 Key 并在服务端加解密，不能满足 never expose plaintext to S3。新/现有 Bucket 的 SSE-C 允许配置可能随版本改变，实际启用按当前官方文档；本课不深入其 API 限制。DSSE-KMS 是 AWS 正式服务端模式；聊天中说的“双层 KMS”只是 CSE-KMS 与 SSE-KMS 组合的教学场景，**不是 DSSE-KMS**。

| 英文线索 | 首选方案 |
|---|---|
| Encrypt on arrival / server-managed encryption | SSE |
| Never send plaintext to S3 / encrypt before uploading | CSE |
| Customer-provided key, S3 performs encryption | SSE-C |
| Key managed outside AWS; encryption locally | CSE 自管 Master Key |
| Client-side encryption with managed KMS key | CSE-KMS |
| Dual layers of server-side encryption | DSSE-KMS |

**快速回忆：** 主密钥保护 Data Key；CSE 在 Client 解密，SSE 在 S3 解密。CSE + SSE 可叠加，但只对外层应用 S3 Bucket Key 的优化。

<a id="scene4"></a>
## 场景 4 — Default Encryption 与 Enforced Encryption 并不是一回事

```mermaid
flowchart TD
    U[PutObject] --> C{请求中有指定加密方式?}
    C -->|没有| D[使用Bucket默认加密]
    C -->|有| E[使用请求指定的支持方式]
    D --> S[前提: 请求通过适用Policy]
    E --> S
    S --> O[Object记录实际加密方式]
    Old[旧对象] -. 改默认配置不影响 .-> Old
```

Default Encryption 是桶级默认配置，不是独立加密类型，也不是强制规则。普通 Bucket 默认 SSE-S3，可设 SSE-KMS 或 DSSE-KMS。请求明确指定支持的其他方式时可以覆盖默认（假设无 Policy 阻止）。在 9:00 默认 SSE-S3 上传 A.pdf；10:00 将桶默认改 SSE-KMS；11:00 无头上传 B.pdf。A.pdf 仍 SSE-S3，B.pdf 才 SSE-KMS。一个 Bucket 可同时存多种实际加密类型。下载时按 Object 的实际类型解密；若身份只有 GetObject，A 可读，B 缺 KMS Decrypt 不可读。

若安全团队要求每次上传请求必须明确 SSE-KMS，而不是任意客户端覆盖默认配置：

```json
{
  "Effect": "Deny",
  "Principal": "*",
  "Action": "s3:PutObject",
  "Resource": "arn:aws:s3:::yi-private-reports/*",
  "Condition": {
    "StringNotEquals": {"s3:x-amz-server-side-encryption": "aws:kms"}
  }
}
```

此处检查的是请求头，不是最终对象状态。`StringNotEquals` 在条件键缺失时也为真。因此即便默认配置 SSE-KMS，不带 Header 也会被这份 Deny 拒绝。要允许未指定 Header 的请求使用默认 KMS，又阻止显式 SSE-S3 等其他方式，需要按“键存在且值不符合”设计适当条件（如同 Statement 加 `Null` 检查），还需检查 SSE-C 专用 Header 及目标 Key ID / 其它写入 API，不可直接将示例视为完整强制模板。强制具体 Customer managed Key 时，需对适当 KMS Key ID 条件与默认行为一起设计。特定服务日志投递、复制等请求不一定携带相同 Header，生产要验证兼容性。

| 上传请求 | 默认 SSE-KMS | 上面 Deny（要求显式 aws:kms） |
|---|---|---|
| Header aws:kms | SSE-KMS | 不触发此 Deny（仍要有效权限） |
| Header AES256 | SSE-S3 | 拒绝 |
| 无 Header | SSE-KMS 默认行为本可使用 | 拒绝 |

100 万已有 SSE-S3 Object 要重新加密：使用 S3 Batch Operations Copy 或适合的 CopyObject，指定 SSE-KMS 和 Key（版本控制开启时注意新的版本，历史版本不会被默认重写；如要求所有历史版本加密要制定额外迁移/清理方案）。仅修改 Default Encryption、Key Policy 或开启 Bucket Key 都不会转换旧对象。用 S3 Inventory 等确认实际对象加密状态。

**SAA：** default encryption → 新写入默认；enforce encryption → Bucket Policy；existing objects → Batch Operations Copy；existing objects need replica → Batch Replication（另一个需求）。

<a id="scene5"></a>
## 场景 5 — 同账号、跨账号直接访问、AssumeRole：S3 与 KMS 两道权限门

**业务场景：** Account A 持有 S3 `yi-private-reports` 和 Customer managed KMS Key A；Account B 的 EC2 持有 AppRole。B 要读 A 的 `reports/may.csv`，我们比较三条路径：A 本地 Role 直接访问、B 直接访问、B 先 Assume A 的 ProductionRole。判断每次请求究竟使用哪个身份；不是按人的原始归属判断。

```mermaid
flowchart LR
    subgraph B[Account B]
        BR[AppRole B]
    end
    subgraph A[Account A]
        AR[ProductionRole A]
        S[Private S3]
        K[KMS Key A]
        S -->|代表调用者Decrypt| K
        AR -->|同账号GetObject| S
    end
    BR -->|直接跨账号GetObject| S
    BR -->|STS AssumeRole| STS[STS]
    STS -->|签发A Role临时凭证| BR
    BR -. 使用A凭证的请求对应A Role Session .-> AR
```

### 5.1 各种 Policy 的分工

| Policy | 所属位置 | 负责什么 |
|---|---|---|
| IAM Identity Policy | User/Role/Group | 这个身份可执行哪些 Action |
| Role Trust Policy | 目标 Role | 谁可以 Assume 该 Role（资源侧授权） |
| Bucket Policy | S3 Bucket | 谁有权访问 S3 资源 |
| KMS Key Policy | KMS Key | 谁可用/管密钥，是否允许 IAM 委派 |
| SCP (Service Control Policy) | Organizations 账号/OU 层级 | 受约束账号内身份的最大权限；不授予权限 |
| Permissions Boundary | User/Role | Identity-based 权限边界；不授予权限 |
| Session Policy | STS Session | 限制本次临时会话中的身份权限 |
| Endpoint Policy | VPC Endpoint | 限制可经过 Endpoint 的访问，不创造资源权限 |
| Explicit Deny | 任何适用策略 | 优先拒绝 |

Trust、Bucket、Key policy 都是资源策略，但作用资源不同。Boundary/Session Policy 和资源策略的交互存在主体类型（Role ARN vs Session ARN 等）例外；本手册采用常规 Role ARN 与受约束身份权限模型，不能把所有 Policy 都机械解释为 AND/OR。SCP 并不直接控制外部账号主体对本账号资源的全部访问；应确定当前请求身份所属账号，再判断其适用限制（还可有资源控制策略等）。

### 5.2 KMS Key Policy 的 Account Principal：不是继承 root 权限

用户特别疑惑：Key Policy 没点名 Role ARN，只写本账号的 root 时，Role 能不能 Decrypt？

```json
{
  "Sid": "Enable IAM User Permissions",
  "Effect": "Allow",
  "Principal": {"AWS": "arn:aws:iam::111111111111:root"},
  "Action": "kms:*",
  "Resource": "*"
}
```

这是常见的 KMS 默认策略 statement（程序化创建未指定 policy 时的默认主体；Console 还可能添加管理员和密钥用户 statements）。`arn:aws:iam::111111111111:root` 在这里是 Account Principal，代表账号及其管理员，允许 Account A 通过 IAM Policy 委派相应密钥权限。绝不是所有 A 的 User/Role 自动获得 root 权限。KMS Key Policy 中 `Resource: "*"` 指本策略关联的当前 Key；在 IAM identity Policy 中，则必须谨慎限制具体 Key ARN，两者语义不同。

```mermaid
flowchart TD
    KP[Key Policy] -->|方式一: 允许Account A委派| A[Account A IAM授权]
    A -->|Role有kms:Decrypt Allow| R[Role有效授权]
    KP -->|方式二: 同账号直接授权Role Decrypt| R
    R --> K[可调用Key Decrypt]
    Deny[适用显式拒绝等限制] -. 阻断 .-> K
```

| 同账号 Key Policy | Role IAM Decrypt | 可以解密？ |
|---|---|---|
| 允许 Account A 委派 | Allow | 是 |
| 允许 Account A 委派 | 无 Allow | 否 |
| 既不允许委派，也不直接授权 Role | Allow | 否 |
| 直接授权 Role Decrypt | 无 IAM Allow | 是（满足适用约束时） |
| Allow | Explicit Deny | 否 |

假设没有其它有效 Grant；Grant 也是 KMS 授权机制，不要把默认学习模型当唯一可能路径。在同账号 S3 访问时，普通 IAM Allow 或 Bucket Policy Allow 可以之一满足；KMS 特殊之处在于 Key Policy 要允许 IAM 委派，或建立直接授权/Grant 等有效路径。Key Policy 只给管理权限并不自动代表有 `kms:Decrypt` 数据使用权限。

### 5.3 场景一：Account A 同账号读 SSE-KMS 文件

```mermaid
flowchart TD
    A[Account A Role] --> S{有效s3:GetObject?}
    S -->|No| F[失败]
    S -->|Yes| K{有效kms:Decrypt?}
    K -->|No| F
    K -->|Yes| O[解出DEK与文件明文]
```

假设 Role IAM 有 `s3:GetObject`、`kms:Decrypt`，但 Key Policy 仅授权管理员且未允许 IAM 委派，仍不能下载。若加入上面的 Account Principal 委派 statement，则不必单独列出 Role ARN，IAM Decrypt 可生效。对同一个 Role Session，应评估同一份有效授权，不因原来的人是 A 用户还是 B 用户而直接改变结论；若 SourceIdentity、session tags、条件等不同则另行判断。

### 5.4 场景二：B 直接跨账号读 A S3 + SSE-KMS

```mermaid
flowchart LR
    subgraph B[Account B]
        R[EC2 AppRole B]
        I[IAM: GetObject + Decrypt] --> R
    end
    subgraph A[Account A]
        P[Bucket Policy允许Role B] --> S[S3 Object]
        Kp[Key Policy允许Role B] --> K[KMS Key A]
        S -->|Decrypt DEK,代表B| K
    end
    R -->|GetObject| S
    K -->|返回DEK给S3| S
    S -->|原文| R
```

常规 Policy 模型下四项都要有：

| 位置 | 核心授权 |
|---|---|
| B 的 IAM Role | `s3:GetObject`，目标 Object ARN |
| A 的 S3 Bucket Policy | Principal B Role，`s3:GetObject`，目标 Object ARN |
| B 的 IAM Role | `kms:Decrypt`，A Key ARN |
| A 的 Key Policy | 允许 B Role/账号使用 `kms:Decrypt` |

Bucket Policy 示例（添加到 A 桶）：

```json
{
  "Effect": "Allow",
  "Principal": {"AWS": "arn:aws:iam::222222222222:role/PartnerReadRole"},
  "Action": "s3:GetObject",
  "Resource": "arn:aws:s3:::yi-private-reports/reports/*"
}
```

Key Policy 示例（添加到 A 的 Customer managed key，不是替换现有管理 statements）：

```json
{
  "Effect": "Allow",
  "Principal": {"AWS": "arn:aws:iam::222222222222:role/PartnerReadRole"},
  "Action": "kms:Decrypt",
  "Resource": "*"
}
```

即使 Key Policy 点名外部 Role，跨账号常规模式仍要求外部身份 IAM 上匹配 Allow；如果 Key Policy 写 B 的账号 root ARN，则仅授权 B 账号在其 IAM 中进一步委派。Key Policy 只允许 A root 并不能委派给 B。**AWS managed key `aws/s3` 不能供外部账号身份直接使用；跨账号直接共享 SSE-KMS Object 需 Customer managed key。** 跨账号指定 Key 应用完整 Key ARN，避免 alias 在调用者账号中错误解析。

SSE-S3 对照：没有独立 KMS 两项授权，只需两个 S3 Allow。BPA 全开可以允许指定的非公共跨账号 Role，不必为跨账号开放桶。

### 5.5 场景三：B 先 Assume A 的 ProductionRole

```mermaid
sequenceDiagram
    participant B as Account B AppRole
    participant T as STS
    participant R as Account A ProductionRole
    participant S as A private S3
    participant K as A KMS key
    B->>T: sts:AssumeRole (目标Role ARN)
    T->>R: 检查目标Trust Policy + 调用者权限
    T-->>B: AccessKeyId / Secret / SessionToken / Expiration
    Note over B: 后续SDK使用A ProductionRole Session凭证
    B->>S: GetObject signed as A Role Session
    S->>K: Decrypt (A Role授权)
    K-->>S: Plaintext DEK
    S-->>B: 解密后的文件
```

第一阶段（跨账号获取身份）：B Role IAM 上允许 `sts:AssumeRole`；目标 A Role 的 Trust Policy 允许 B Role。STS 成功后返临时 Access Key ID、Secret、Session Token、Expiration。第二阶段（同账号资源访问）：使用 A Role 的**有效**权限（通常 IAM GetObject + Decrypt，且 Key Policy 支持 IAM 委派，或对 A Role 直接授权）。B 原来的 GetObject/Decrypt 不需要；A Bucket Policy 和 A Key Policy 不需要额外授权 B。

Trust Policy 片段：

```json
{
  "Effect": "Allow",
  "Principal": {"AWS": "arn:aws:iam::222222222222:role/PartnerReadRole"},
  "Action": "sts:AssumeRole"
}
```

身份切换不是合并，也不使原凭证自动失效；应用可同时拥有两套凭证，每次签名选用哪一套就以该身份评估。B 的 SCP 拒绝 `s3:GetObject`，但允许 B 执行 AssumeRole；A 的 ProductionRole IAM 有 GetObject，A 的适用 SCP 等不限制，使用 A 临时凭证访问 A 的 SSE-S3 Object 可以成功。因为 B 的 SCP 不跟随会话进入 A。B 的 SCP 若拒绝 `sts:AssumeRole`，则第一步就失败。

假设 A Bucket 使用 `aws/s3`，B 按上述方式使用 A Role 去读取 A 文件，属于 A 身份访问 A Key，可正常使用其支持的同账号 S3 集成授权；并不是把 aws/s3 直接共享给 B。前提是对象、实际 Key、身份都在相同账号及合适 Region。

| 权限条件 | B 直接跨账号访问 | B Assume A Role |
|---|---|---|
| B IAM S3 GetObject | 需要 | 不需要 |
| B IAM KMS Decrypt | 需要 | 不需要 |
| A Bucket Policy 对 B 授权 | 需要 | 不需要 |
| A Key Policy 对 B 授权 | 需要 | 不需要 |
| B IAM AssumeRole | 不需要 | 需要 |
| A Role Trust Policy | 不需要 | 需要 |
| A Role 有效 S3/KMS 权限 | 不需要 | 需要 |

**SAA 关键词：** temporary credentials → STS；trust relationship → Role Trust Policy；cross-account direct sharing → IAM + resource policy；GetObject access denied for encrypted object → 查 KMS；Enable IAM User Permissions → 允许 IAM 委派；explicit deny → 优先；AWS managed key cannot be shared → Customer managed key（或改为目标账号身份访问）。

**快速回忆：** 先确定“用哪套凭证、谁才是当前 Principal”，再逐个资源判断账号关系，最后分别判断 S3 和 Key。

<a id="scene6"></a>
## 场景 6 — 浏览器安全访问与 CDN：CORS、Presigned URL、CloudFront OAC、Signed URL/Cookie

同样是私有文件，可以按业务要求选择**直接 S3**或**经过 CDN**。它们是不同的请求路径，不要把所有签名机制强行拼成同一条链。

```mermaid
flowchart LR
    U[Browser] -->|登录/业务授权| B[React + Node.js Backend]
    B -->|预签名URL| U
    U -->|直接S3: SigV4 URL| S[Private S3]
    B -->|CloudFront URL或Cookie| U
    U -->|Viewer请求| C[CloudFront]
    C -->|Cache Miss: OAC签名| S
    S -->|SSE-KMS时需要解密| K[KMS]
```

### 6.1 CORS：浏览器允许跨 Origin，不授予资源权限

Origin 是 scheme + host + port。例：`https://app.example.com` 的 JS fetch `https://yi-private-reports.s3.amazonaws.com/reports/may.csv`。S3 可按 CORS AllowedOrigins、AllowedMethods、AllowedHeaders、ExposeHeaders 等配置响应；非简单请求可能有 OPTIONS Preflight。浏览器根据响应的相应 CORS Header 决定是否允许跨域 fetch 或 JS 读取响应。不同类型请求有不同浏览器行为：不符合 CORS 可能在 preflight 阶段被拦截，也可能 HTTP 请求已发生但 JS 无法读取结果；不是后端数据访问授权。Node.js/CLI 等非浏览器客户端没有浏览器 CORS 约束。

| 场景 | 结果 |
|---|---|
| Private S3 + BPA 全开 + CORS AllowOrigins `*` + GET，但无凭证/签名 | 匿名 GET 未获得资源授权，不能下载 |
| IAM/Presigned 已授权，但 fetch 的 CORS 不匹配 | 浏览器脚本可能无法读取；不是 IAM 授权错误 |
| 合法授权的 CLI 请求 | 不因浏览器 CORS 规则拦截 |

用户曾将 CORS 的所有源理解为允许所有 Principal。两者完全不同：*Origin* 是 Web 来源、*Principal* 是 AWS 访问主体；匿名访问需要有效公开授权，而开了 CORS 不会把私有桶变成公开桶。

### 6.2 S3 Presigned URL：临时直达 S3，不给客户 AWS 凭证

```mermaid
sequenceDiagram
    participant U as Browser
    participant B as Node.js Backend
    participant S as Private S3
    participant K as KMS
    U->>B: 业务登录 + 请求may.csv
    B->>B: 校验业务访问权限并用自己的Role凭证签名
    B-->>U: 15分钟S3 Presigned URL
    U->>S: 发送含签名查询参数的GET
    S->>S: 校验签名、过期时间及签名身份的有效权限
    opt SSE-KMS
        S->>K: 代表签名者解密DEK
        K-->>S: DEK或拒绝
    end
    S-->>U: 文件或AccessDenied
```

生成 URL 通常在 SDK 本地签名（需要有效签名凭证，不会先验证资源是否可读）；它是签好的 HTTP 方法、资源、时间等请求信息，并不是权限快照。真正访问 S3 时才判断签名者的有效权限。Backend 只负责授权、生成签名，不转发文件；浏览器不持有 AWS Credentials，不需要把 S3 改为 public。BPA 可全开。跨域 fetch 额外需匹配 CORS。

权限与时间：如果 Backend Role 有 GetObject 但无有效 Decrypt，其可生成 SSE-KMS 文件的 URL，但实际下载失败。有效期由 URL 设置、签名凭证寿命及其他适用限制共同决定；IAM User SigV4 的 CLI/SDK 预签名通常最长 7 天，临时 STS 凭证过期更早则 URL 也提前失效。例：URL 60 min、STS 剩 20 min，最大有效期是 20 min。已开始的连续下载通常可继续，过期后的新请求/重连会失败。URL 不是默认一次性，持有人在有效期内可重复使用，须像 bearer token 一样保护；若要单次使用需额外业务机制。

| 时间 | 请求情况 |
|---|---|
| 00:00 生成 URL | 签名有效、Role 有 GetObject |
| 00:05 第一次下载 | 成功 |
| 00:10 Bucket Policy 加入针对签名 Role 的显式 Deny，生效 | 之后请求被禁止 |
| 00:15 使用原 URL 再下载 | 即使签名和凭证尚未过期，仍拒绝 |

签名有效 ≠ 有效资源授权。URL 本身不自动授予签名者不具备的权限。上传可签 PUT（可能覆盖同 key 对象，Versioning 另行处理），也要符合加密头和上传权限；与 CORS 仍独立。

### 6.3 CloudFront OAC：回源身份认证，Bucket Policy 授权

**关键疑问：为什么已经在 Bucket Policy 写 CloudFront SourceArn，还需要 OAC？** 因为授权规则不能创造可信身份。普通未签名 GET 不是经 AWS 认证的 CloudFront 服务请求；OAC (Origin Access Control) 让 CloudFront 对 S3 回源请求签名，S3 才能识别服务身份、按 Bucket Policy 授权。

```mermaid
sequenceDiagram
    participant U as Browser
    participant C as CloudFront Distribution A
    participant S as Private S3 REST origin
    U->>C: GET /reports/may.csv
    C->>C: Viewer access策略 / Cache lookup
    alt Cache Hit且Viewer授权通过
        C-->>U: 返回缓存
    else Cache Miss且Viewer授权通过
        Note over C: OAC使用AWS管理凭证执行SigV4签名
        C->>S: Signed GET via HTTPS
        S->>S: Authentication: 校验签名认出服务身份
        S->>S: Authorization: Bucket Policy Principal + SourceArn
        alt Allow
            S-->>C: 文件
            C-->>U: 返回并按缓存策略处理
        else 无Allow或适用Deny
            S-->>C: 403
            C-->>U: 请求失败
        end
    end
```

OAC 通常使用 Sign requests (always)；AWS 管理服务凭证，CloudFront 使用 AWS SigV4 签回源请求（Canonical Request、String to Sign、Credential Scope、派生密钥和 HMAC 签名等；签名覆盖的 Method、Path/Headers 等被改动会导致验证失败）。Authorization Header 例如 `AWS4-HMAC-SHA256 ...`，是签名，不是客户明文 Secret。应用不用创建并 Attach IAM Role 给 CloudFront，不必自行轮换 OAC 的内部凭证。AWS 提供的 `AWS:SourceArn` 是可信授权上下文，不是 Viewer 可随意伪造的普通 HTTP Header。这里采用普通 S3 REST origin；S3 静态网站 endpoint 必须作自定义 origin，不能用 OAC/OAI。OAC 是 AWS 推荐的 S3 私有回源方案，支持 SSE-KMS 等场景；OAI 是旧方案。

S3 Bucket Policy（只读回源示例）：

```json
{
  "Effect": "Allow",
  "Principal": {"Service": "cloudfront.amazonaws.com"},
  "Action": "s3:GetObject",
  "Resource": "arn:aws:s3:::yi-private-reports/*",
  "Condition": {
    "StringEquals": {
      "AWS:SourceArn": "arn:aws:cloudfront::111111111111:distribution/E123456"
    }
  }
}
```

| 配置 | 职责 |
|---|---|
| OAC | 证明 CloudFront 服务身份（Authentication） |
| Principal cloudfront.amazonaws.com | 资源授权的服务主体 |
| AWS:SourceArn | 限定指定 Distribution，不授权所有 CloudFront |
| Action/Resource | 指定只读 Object 等最小权限 |
| BPA | 可保持全开，无需开放匿名访问 |

反事实：只有上面的 Bucket Policy，CloudFront 未配置 OAC 或其他回源认证时，请求无法被认证为获授权服务主体，Cache Miss 回源失败。有 OAC 但无 Bucket Policy Allow（且无其它授权），身份认证通过，资源授权失败。另一个 CloudFront Distribution B 也配置 OAC：它是合法服务身份，认证可以通过，但 SourceArn 不匹配，授权不通过。移除 SourceArn 限制，则可能让其他 Distribution 也具备回源授权；应保留固定 ARN，不能把服务主体授权泛化。这就是为什么 OAC 不是冗余的：类似 Node.js API 的身份签名验证与 RBAC 权限检查，两者都需要。

**SSE-KMS 加密文件：** OAC + Bucket Policy 还不够，需要允许 CloudFront 服务主体使用目标 Customer managed KMS Key；只读回源的核心需求是 `kms:Decrypt`，若通过 CloudFront 写入则需相应额外权限。Key Policy 中添加（不覆盖原 Key Policy）：

```json
{
  "Effect": "Allow",
  "Principal": {"Service": "cloudfront.amazonaws.com"},
  "Action": "kms:Decrypt",
  "Resource": "*",
  "Condition": {"StringEquals": {
    "AWS:SourceArn": "arn:aws:cloudfront::111111111111:distribution/E123456"
  }}
}
```

AWS 完整示例也可能包含 Encrypt、GenerateDataKey* 等，取决于需要的读写操作。两份 Resource Policy 都是服务主体 + 指定 Distribution 条件，不必人为创建 CloudFront Execution Role。EC2 Instance Role、Lambda Execution Role、ECS Task Role 则是服务持有客户指定角色凭证的另一类模式；SNS → SQS 也可以通过服务主体 + Queue Policy 授权，体现资源策略的价值。

### 6.4 CloudFront + ALB 与 CloudFront + S3 的区别

```mermaid
flowchart LR
    U[Internet User] --> CF[CloudFront]
    CF -->|回源IP| SG[ALB Security Group: CloudFront managed prefix list]
    SG --> L[ALB listener检查自定义Header]
    L --> EC2[EC2 targets]
    CF -->|OAC SigV4| BP[S3 Bucket Policy]
    BP --> S[Private S3]
```

ALB 是 VPC 网络资源，SG source 不是 CloudFront DNS，而可使用 AWS managed origin-facing prefix list `com.amazonaws.global.cloudfront.origin-facing`，限定 CloudFront 回源 IP；该列表不区分 Distribution，可配 CloudFront 自定义秘密 Header、ALB Listener rule 来进一步限制（并注意秘密保护/轮换）。S3 Bucket 没有 SG，通过 OAC 与 Bucket Policy 实现资源授权。不要把 ALB 的 IP 限制和 S3 的身份授权当同一种机制。

### 6.5 Viewer Signed URL 与 Signed Cookie：不是 OAC

```mermaid
sequenceDiagram
    participant U as User
    participant B as Backend
    participant C as CloudFront
    participant S as Private S3
    U->>B: 登录和付费资格验证
    B-->>U: 用可信私钥签发Viewer URL/Cookie
    U->>C: 请求资源,带签名
    C->>C: 用可信公钥验证签名、期限、资源范围等
    alt Viewer授权通过且Cache Hit
        C-->>U: 返回缓存
    else Viewer授权通过且Cache Miss
        C->>S: OAC签名回源
        S-->>C: 对象（需有效S3/KMS授权）
        C-->>U: 内容
    else Viewer签名无效或缺失且要求签名
        C-->>U: 403（即使内容已缓存）
    end
```

Private S3 ≠ Private CloudFront。如果 Cache Behavior 没要求 Viewer 签名或其他限制，匿名用户可以通过 **Public CloudFront + Private S3** 获取内容；它不能直连 S3 只是因为 S3 未授权匿名访问（不是 OAC 主动拦截所有匿名请求）。如果 Cache Behavior 要求限制 Viewer access，缺少或无效/过期的签名会被拒绝，即便 CloudFront Cache Hit。OAC 不会替你检查终端用户是否付费。

Backend 按业务系统验证登录和会员资格，然后用可信签名者私钥生成 CloudFront 签名（Distribution 通过 trusted key group 等配置公钥验证）；签名策略可以按类型限制有效期、资源范围及来源 IP。Signed URL 将签名放查询参数，例如 `https://cdn.example.com/report.pdf?Expires=...&Signature=...&Key-Pair-Id=...`。适合单个 PDF/安装包或不支持 Cookie 的客户端。Signed Cookie 将签名放 Cookie，支持自定义策略覆盖 `https://cdn.example.com/movies/movie1/*`，浏览器随符合 Cookie 域/路径条件的请求自动发送。适合 HLS 视频分片、课程目录、多个受限内容且不改 URL。三条 Cookie 通常是 Policy 或 Expires、Signature、Key-Pair-Id（依策略）。签名本身可被持有者使用，并非每次都调用业务鉴权系统；后端控制发放、期限等。若同时提供 Signed URL 与 Cookie，CloudFront 对带签名 URL 的请求依据该 URL 判断。

| 对比维度 | S3 Presigned URL | CloudFront Signed URL | CloudFront Signed Cookie | OAC |
|---|---|---|---|---|
| 控制链路 | User → S3 | User → CloudFront | User → CloudFront | CloudFront → S3 |
| 签名者 | Backend IAM/STS凭证 | 可信签名者私钥 | 可信签名者私钥 | CloudFront AWS管理凭证 |
| 验证者 | S3 | CloudFront | CloudFront | S3 |
| 用户需 AWS Credentials | 否 | 否 | 否 | 否 |
| 使用场景 | 临时直接上传/下载 | 一个/指定资源，或无Cookie客户端 | 多个内容且URL不变 | 私有源站、禁止绕过 |
| 是否使 S3 public | 否 | 否（需另外正确配置源站） | 否 | 否 |
| KMS | 签名身份需有效KMS授权 | Viewer无需KMS凭证，Origin授权另判 | 同左 | 加密源站需Key Policy允许 |

**SAA 快速决策：** 付费 HLS + 不改 URL + 不能绕过 CDN + SSE-KMS → Signed Cookie（Viewer）、OAC+Bucket Policy（Origin）、Key Policy（KMS）。S3 Presigned URL 是临时直连 S3，会违背必须经过 CloudFront 的硬性条件。CORS 是跨域限制，与这三套签名都不等价。

<a id="scene7"></a>
## 场景 7 — VPC Endpoint 与强制专用访问路径

**业务场景：** Private Subnet 的 EC2 不借助 NAT Gateway 即可访问 S3；安全团队希望进一步限定“只有指定 Endpoint（以及指定 CloudFront）才能访问私有桶”。

```mermaid
flowchart TD
    E[EC2 + IAM Role] --> RT[Route Table]
    RT -->|匹配S3 Prefix List| EP[S3 Gateway Endpoint]
    EP --> EPp[Endpoint Policy]
    EPp --> BP[Bucket Policy]
    BP --> S[Private S3]
    RT -. 示例:确实绕开Endpoint的可用路径 .-> N[NAT Gateway]
    N --> IGW[Internet Gateway]
    IGW --> BP
```

Gateway Endpoint 为 S3/DynamoDB 提供私有连接，通过 Route Table 的服务 Prefix List 路由，不需要为了 S3 而建 NAT Gateway；Gateway Endpoint 没有 ENI/SG，EC2 本身仍受 SG/NACL 等网络限制。S3 Endpoint DNS/API 用法仍可使用常见区域服务地址；走公共服务 endpoint 的 DNS 名不等于公网流量。Endpoint Policy 是通过此 Endpoint 的授权过滤器（默认 Full Access，不会因此赋予 S3 访问权限）。Interface Endpoint 是另一种基于 ENI/PrivateLink 的方式，可考虑跨 VPC/混合网络等需求，通常按时长与流量计费，这里不展开。

同账号、桶无额外资源授权/限制的教学例：IAM Allow GetObject、Endpoint Policy Allow PutObject，Get 被 Endpoint 拒绝，Put 缺有效 S3 权限，也被拒绝。不能将两边 Allow OR 合并。若 IAM 允许 Get/Put，但 Endpoint 只允许 Put，Get 经 Endpoint 失败；请求真的绕过 Endpoint 走可用 NAT/IGW 时，Endpoint Policy 不参与，有效 IAM 与 Bucket Policy 等满足则 Get 成功。正常 Route Table 中 Endpoint 路由更具体，优于 `0.0.0.0/0` NAT 默认路由；Endpoint Policy 拒绝不会触发自动 fallback。检查 NAT 所在子网的 IGW 路由、EC2 网络与 IAM 是合理分析，但题目已假设路径可用时不必额外假设网络故障。

### 7.1 Bucket Policy 用 SourceVpce 强制经指定 Endpoint

```json
{
  "Effect": "Deny",
  "Principal": "*",
  "Action": "s3:*",
  "Resource": ["arn:aws:s3:::yi-private-reports", "arn:aws:s3:::yi-private-reports/*"],
  "Condition": {"StringNotEquals": {"aws:SourceVpce": "vpce-123456"}}
}
```

这是教学用强制来源示例，不是直接用于生产的全桶模板。`aws:SourceVpce` 是 Endpoint ID，不是 VPC ID 或 ARN；`aws:SourceVpc` 是限制 VPC 的另一条件。`StringNotEquals` 对不存在的条件键为真，因此 NAT 请求无 `aws:SourceVpce` 也会触发显式 Deny。若其他授权都满足：

| 请求路径 | aws:SourceVpce | Deny 匹配 | 结果 |
|---|---|---|---|
| 指定 Endpoint | vpce-123456 | False | 通过此限制；有效Allow才成功 |
| 其它 Endpoint | vpce-999999 | True | 拒绝 |
| NAT/公网 | 缺失 | True | 拒绝 |
| CloudFront OAC | 通常没有此 Endpoint ID | True | 即便 OAC/Bucket Allow 也拒绝 |

生产风险：`s3:*` Deny 可能同时堵住 Console、其他 AWS 服务、复制、运维操作，务必限制范围、保留必要服务例外并先验证。Policy 不会把流量自动路由进 Endpoint；它拒绝非合规来源。不要默认将“来自 VPC”与“经过指定 VPC Endpoint”画等号。

### 7.2 同一 Deny 中的两个条件：允许指定 Endpoint 或指定 CloudFront

目标：普通请求必须经指定 Endpoint，或者由指定 CloudFront 发起。需要保留原来单独的 Allow（同账号 IAM、CloudFront Bucket Policy 等），仅改变 Deny 的适用范围。

```json
{
  "Effect": "Deny",
  "Principal": "*",
  "Action": "s3:GetObject",
  "Resource": "arn:aws:s3:::yi-private-reports/*",
  "Condition": {
    "StringNotEquals": {
      "aws:SourceVpce": "vpce-123456",
      "aws:SourceArn": "arn:aws:cloudfront::111111111111:distribution/E123456"
    }
  }
}
```

这里将聊天中 `s3:*` 示例收窄为 GetObject，避免给不相关操作造成不必要的限制；若业务要限制所有操作，需单独设计并验证。`SourceArn` 必须是实际可信的服务请求上下文，不是用户传的 Header。各 Condition Key 在同一个 Operator 内以 AND 组合，因此如下逻辑（缺失也认为不匹配）：

```typescript
if (sourceVpce !== allowedVpce && sourceArn !== allowedCloudFrontArn) {
  explicitDeny();
}
```

| 请求 | Endpoint 不匹配 | SourceArn 不匹配 | 是否触发该 Deny |
|---|---|---|---|
| A 指定 Endpoint，无 SourceArn | False | True | 否 |
| B 无 Endpoint，指定 CloudFront ARN | True | False | 否 |
| C 无 Endpoint，其他 CloudFront ARN | True | True | 是 |
| D 两个 Context Key 都不存在 | True | True | 是 |
| E 其他 Endpoint，无 SourceArn | True | True | 是 |

多个键 AND，不等于多个 statement 一起 AND；多个 Deny Statement 任一个匹配即拒绝。A/B 不触发该 Deny 不代表获得 Allow。这个与场景 4 的加密 Header 缺失触发 StringNotEquals 是同一机制。完整生产策略可考虑 `aws:PrincipalIsAWSService`、`aws:ViaAWSService` 等有明确用途的例外，但不应为省事放开任意服务主体；要按具体服务调用链验证。

| SAA 关键词 | 决断 |
|---|---|
| Access S3 from private subnet without NAT | Gateway Endpoint + Route Table |
| Restrict who can use the endpoint | Endpoint Policy |
| Restrict bucket to requests via a specific endpoint | Bucket Policy with aws:SourceVpce |
| Deny access from public network, including assumed role direct access | 检查实际 request context 与显式 Deny |
| CloudFront 403 after enforcing VPCE-only | CloudFront 回源不匹配 SourceVpce；设计有限例外 |

**快速回忆：** Endpoint Policy 管经过此门的请求，Bucket Policy 可要求访问者必须从指定门进来；权限和网络路由是两个独立维度。

<a id="scene8"></a>
## 场景 8 — S3 SRR/CRR：Region、Account、Replication Role 与 KMS 的完整协作

### 8.1 基础架构：同账号 CRR + SSE-S3

业务目标：Source Bucket 在 Sydney（ap-southeast-2），Destination Bucket 在 Tokyo（ap-northeast-1），异步复制新报告用于异地灾备。两桶都属于 Account A；对象使用 SSE-S3。CRR 与 SRR 分别指不同 Region/同 Region；是否跨 Account 是独立维度。同 Region 不代表权限自动通过，跨 Region 同账号也不等于跨账号访问。

```mermaid
sequenceDiagram
    participant C as Client
    participant S as Sydney Source Bucket
    participant R as S3 Replication Service
    participant T as STS
    participant D as Tokyo Destination Bucket
    C->>S: PutObject may.csv (SSE-S3)
    S-->>C: 写入成功（不等待复制）
    S-->>R: 符合Replication Rule的新Object Version
    R->>T: Assume源账号Replication Role
    T-->>R: 临时凭证
    R->>S: GetObjectVersionForReplication
    R->>D: ReplicateObject
    Note over D: 保存Replica (SSE-S3)
```

| 基本条件 | 为什么需要 |
|---|---|
| Source 与 Destination Versioning 均启用 | Replication 基于对象版本跟踪及复制 |
| 源 Bucket Replication Rule | 决定复制方向、Filter、目标和复制选项 |
| Replication IAM Role | 授权 S3 代表源账号读取并复制 |
| Region 可用 | 相应账号启用所需 Region |
| 跨账号目标 Bucket Policy | 资源所有者授权源账号 Role |
| SSE-S3 | 不需要额外 KMS 权限 |

Live Replication 异步，通常自动复制规则生效后的符合条件的新对象/版本；已有对象、之前失败需要补复制等场景可使用 S3 Batch Replication（不是 Batch Operations Copy 重加密）。SRR 可用于同区域集中日志/多个账号副本，CRR 用于跨区域灾备、跨地理位置需求。RTC (Replication Time Control) 提供 15 分钟复制的时效 SLA（99.99% 新对象在 15 分钟内复制，结合 SLA 与监控），不是普通 CRR 保证所有对象即时同步。目标开启 Object Lock 时另需检查双方锁定配置及相应 GetObjectRetention、GetObjectLegalHold 权限；目标桶不能是 Requester Pays（跨账号复制限制）；复制 DELETE marker 有独立设置，非所有删除操作都会同步。生产中检查 replica 所有权（推荐 Bucket owner enforced；旧 ownership override 场景还需对应 `s3:ObjectOwnerOverrideToBucketOwner` 等）。

### 8.2 目标 Default Encryption 不会覆盖已加密源 Object 的类型

```mermaid
flowchart LR
    S[Source Object SSE-S3] -->|Live Replication| R[Destination Replica SSE-S3]
    Def[Destination Default SSE-KMS] -->|普通新上传未指定加密| N[新上传Object SSE-KMS]
    Def -. 不覆盖已加密源对象类型 .-> R
```

| 源实际加密类型 | 目标默认加密 | Replica 实际类型 |
|---|---|---|
| SSE-S3 | SSE-S3 | SSE-S3 |
| SSE-S3 | SSE-KMS | SSE-S3 |
| SSE-KMS | SSE-S3 | SSE-KMS（opt-in、目标Key、权限满足） |
| SSE-KMS | SSE-KMS | SSE-KMS（同上） |
| DSSE-KMS | SSE-S3 | DSSE-KMS（opt-in、目标Key、权限满足） |
| 历史未加密对象 | SSE-KMS/DSSE-KMS | 目标默认加密；需目标 GenerateDataKey 授权 |

这是 Replication 特定行为，不能把普通上传 Default Encryption 的逻辑直接套上去。Bucket Policy 强制条件可能另行影响复制，保留类型并不意味着可以绕过 Deny。CSE 密文对 S3 只是普通数据；复制外层对象不会自动恢复或改动 CSE 内层的 wrapping key。

### 8.3 SSE-KMS CRR：Replication Rule 不创建 KMS Key

假设 Sydney 的 Source Key AA、Tokyo 的 Destination Key BB 已存在。KMS Key 是区域资源，源/目标 S3 服务端加密使用对应 Region 的 Key。两个独立 KMS Key 即可，不要求相同 Key ID 或密钥材料。以下是标准单 Region Key 方案，不启用 Bucket Key。

```mermaid
flowchart LR
    subgraph A[Account A - Sydney]
        S[Source Bucket Versioning ON]
        KA[KMS Key AA]
        RR[Replication Rule]
        RR -. 匹配源对象 .-> S
        KA -. 保护源DEK .-> S
    end
    subgraph B[Tokyo]
        D[Destination Bucket Versioning ON]
        KB[KMS Key BB]
        KB -. 保护Replica DEK .-> D
    end
    R[源账号Replication Role] -->|GetObjectVersionForReplication| S
    R -->|kms:Decrypt| KA
    R -->|s3:ReplicateObject| D
    R -->|kms:Encrypt| KB
    RR -. ReplicaKmsKeyID指定BB ARN .-> KB
    S == 异步复制对象 ==> D
```

默认 live replication 不复制 SSE-KMS/DSSE-KMS 对象，须显式 opt-in；在源桶设置 Rule：

```json
{
  "SourceSelectionCriteria": {
    "SseKmsEncryptedObjects": {"Status": "Enabled"}
  },
  "Destination": {
    "Bucket": "arn:aws:s3:::tokyo-reports",
    "EncryptionConfiguration": {
      "ReplicaKmsKeyID": "arn:aws:kms:ap-northeast-1:222222222222:key/BB-KEY-ID"
    }
  }
}
```

这里只是 Rule 的加密/目标相关片段，不是完整 PutBucketReplication 请求；`Role` ARN、Rules、Status、Filter、Priority 等按实际需要配置。`SseKmsEncryptedObjects` 决定资格，`ReplicaKmsKeyID` 决定保护**对象副本**的 Key（已存在、有效、同目标 Region），Role 决定实际权限。三个配置不能替代。ReplicaKmsKeyID 不是“KMS Key 的副本 ID”，不是 AA 的复制操作，不会创建 BB，也不会自动授予访问。即使 API 保存规则成功，也不能推断每个副本复制成功：错误 Key、权限或状态可能使异步复制失败。

### 8.4 为什么源 Decrypt、目标 Encrypt，而不是 GenerateDataKey？

普通上传没有已存在 DEK，需要 GenerateDataKey。复制已有 SSE-KMS Object 时，AWS 明确要求解开源 Key 保护，再用目标 Key 建立保护。用 Key Rewrapping 的概念模型帮助理解：

```mermaid
flowchart TD
    A[Encrypted DEK under AA] -->|kms:Decrypt AA| DK[Plaintext DEK - 概念]
    DK -->|kms:Encrypt BB| B[Encrypted DEK under BB]
    O[源Object密文] -. 概念性数据复制 .-> D[目标Object密文]
    B --> D
```

**技术边界：** 图用于解释权限为何不同，不是 AWS 内部实现承诺。不能断言一定复用同一个 DEK、一定只重包装而不重新加密 Object、一定原样传输密文，或跨 Region 传输明文 DEK。确定结论是目标副本受目标 KMS Key 保护，标准 SSE-KMS→SSE-KMS 复制需要源 `kms:Decrypt`、目标 `kms:Encrypt`。不能仅根据 IAM Action 推断底层算法。若目标只授予 `kms:Decrypt` 而缺 `Encrypt`，即使源可 Decrypt、所有 S3 权限正确，复制仍失败。

| 操作 | 核心 KMS 权限（基线） |
|---|---|
| 普通 PutObject | GenerateDataKey |
| 普通 GetObject | Decrypt |
| Multipart | GenerateDataKey + Decrypt |
| 已加密源 SSE-KMS → 目标 SSE-KMS | 源 Decrypt + 目标 Encrypt |
| 历史未加密源 → 默认 SSE-KMS/DSSE-KMS | 目标 GenerateDataKey |
| SSE-S3 源 → SSE-S3 副本 | 无 KMS |
| 目标使用 S3 Bucket Key | 基线之外还需目标 Key Decrypt（用于验证 Bucket Key完整性）及相应 Key Policy；调整 context |
| S3 Batch Replication 曾将源加密类型由 SSE-S3 改为 KMS | AWS 文档说明可能额外需要目标 Decrypt 与 Encrypt |
| 使用 Multi-Region key resolution | 源 MRK Decrypt；各目标相关 MRK Encrypt + GenerateDataKey；跨账号目标 Key Policy 同时授权 |

### 8.5 跨账号 CRR/SRR：源 Role 不切换成目标 Role

同一个流程：Account A (111111111111) 持有 Source Bucket、Key AA、Replication Role A；Account B (222222222222) 持有 Destination Bucket、Key BB。无论同 Region (SRR) 或跨 Region (CRR)，这里的核心是 S3 服务 Assume **源账号 Role A**，随后以 Role A 的身份直接访问 B 的 S3 和 KMS，整个复制过程不再 Assume 目标 Role。

```mermaid
flowchart LR
    subgraph A[Account A - source]
        SS[S3 Service] -->|sts:AssumeRole| R[Role A]
        R -->|GetObjectVersionForReplication| SB[Source S3]
        R -->|kms:Decrypt| AA[Source KMS Key AA]
    end
    subgraph B[Account B - destination]
        P[Destination Bucket Policy] --> DB[Destination S3]
        K[Destination Key Policy] --> BB[Destination KMS Key BB]
    end
    R -->|s3:ReplicateObject| P
    R -->|kms:Encrypt| K
```

**五个授权位置及控制面：**

| 所在位置 | 关键授权 | 谁授权给谁 |
|---|---|---|
| Role A Trust Policy | sts:AssumeRole | Role A 信任 `s3.amazonaws.com` |
| Role A IAM Permission Policy | 源读、目标复制、源 Decrypt、目标 Encrypt | Role A 被授权访问对应资源 |
| Source Key Policy | 允许 Role A Decrypt 或本账号 IAM 委派 | Key AA → A 身份（同账号） |
| Destination Bucket Policy | s3:ReplicateObject 等 | B 桶 → A Role（跨账号） |
| Destination Key Policy | kms:Encrypt（特定配置需其他权限） | BB → A Role（跨账号） |

源 Bucket 属于 A 且源 Object 归属正常，通常可由 Role A IAM 提供源 S3 权限；不是必须额外 Source Bucket Policy。设置复制 Rule 的管理员还需相应配置权限（如 `s3:PutReplicationConfiguration`、`iam:PassRole`），区别于运行时 Replication Role。

**1) Role A Trust Policy**：S3 是 Assume 的调用者，因此 Principal 是 S3 service；这份策略不授权 GetObject 或 Encrypt。

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"Service": "s3.amazonaws.com"},
    "Action": "sts:AssumeRole"
  }]
}
```

**2) Role A IAM Permission Policy**：核心结构如下，在正式环境须按 Rule Filter、对象所有权、标签、Delete Marker、Object Lock、Bucket Key 等需要收窄或补全。Resource 应匹配正确 ARN（不是一个 `*` 覆盖所有资源）。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:GetReplicationConfiguration", "s3:ListBucket"],
      "Resource": "arn:aws:s3:::sydney-reports"
    },
    {
      "Effect": "Allow",
      "Action": ["s3:GetObjectVersionForReplication", "s3:GetObjectVersionAcl", "s3:GetObjectVersionTagging"],
      "Resource": "arn:aws:s3:::sydney-reports/*"
    },
    {
      "Effect": "Allow",
      "Action": ["s3:ReplicateObject", "s3:ReplicateDelete", "s3:ReplicateTags"],
      "Resource": "arn:aws:s3:::tokyo-reports/*"
    },
    {
      "Effect": "Allow",
      "Action": "kms:Decrypt",
      "Resource": "arn:aws:kms:ap-southeast-2:111111111111:key/AA-KEY-ID"
    },
    {
      "Effect": "Allow",
      "Action": "kms:Encrypt",
      "Resource": "arn:aws:kms:ap-northeast-1:222222222222:key/BB-KEY-ID"
    }
  ]
}
```

`GetObjectVersionForReplication` 是复制 SSE-KMS 的源读取最小权限，`s3:GetObject` 不可代替；`GetObjectVersion` 可复制部分未加密/SSE-S3 对象，但不足以复制 KMS 加密的对象。目标是 `s3:ReplicateObject`，不是 `s3:PutObject`。`ReplicateDelete` 用于受支持的 Delete Marker，`ReplicateTags` 涉及 tags；应按具体规则设计相关权限。源 Key Policy 也必须建立有效授权，不能认为 IAM Allow 自动越过 Key Policy。对于 source `aws/s3`，虽然不能手动修改 Key Policy，仍需具备符合其同账号/S3 服务使用约束的有效 `kms:Decrypt`，不是“不用 KMS 权限”。

**3) Source Key Policy**：若 AA 是 Customer managed key，可采用本账号 Account Principal 委派与 Role IAM Allow，或直接允许 Role A 使用 Decrypt。`aws/s3` 不需要也不能让用户修改策略，按其 AWS 管理的有效授权使用。

**4) Destination Bucket Policy**：由 Account B 管理员加在 `tokyo-reports` 上。这是对 Account A Role 的资源侧授权，不创建 Role B，也不是 Trust Policy。

```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Sid": "AllowCrossAccountReplication",
    "Effect": "Allow",
    "Principal": {"AWS": "arn:aws:iam::111111111111:role/S3ReplicationRole"},
    "Action": ["s3:ReplicateObject", "s3:ReplicateDelete", "s3:ReplicateTags"],
    "Resource": "arn:aws:s3:::tokyo-reports/*"
  }]
}
```

此片段示例包含常见复制动作，实际最小权限视功能而异；不能仅写 `s3:PutObject`，因为复制动作不同。目标 Bucket 对明确 Role 的授权不是 public，不必关闭 BPA。需要考虑目标 Object Ownership 以及适用 Deny。

**5) Destination Customer managed KMS Key Policy**：在 BB 现有策略中追加下列 Statement，不覆盖管理员/账号主体等已有必要权限。

```json
{
  "Sid": "AllowCrossAccountReplication",
  "Effect": "Allow",
  "Principal": {"AWS": "arn:aws:iam::111111111111:role/S3ReplicationRole"},
  "Action": "kms:Encrypt",
  "Resource": "*"
}
```

注意两份目标 Policy 的 Principal 都是源 Role A，不是 `s3.amazonaws.com`（后者用于 Trust Policy）。KMS 的 `Resource: "*"` 指 BB 当前 Key。可限制 `kms:ViaService` 到对应 Region S3 服务、`kms:EncryptionContext:aws:s3:arn` 到目标对象或 Bucket ARN（Bucket Key 情况），避免 Key 用途过宽。没有 Bucket Key 等特殊设置时，目标单向复制只需要 Encrypt；不能为了方便授予 `kms:*`。如果有 Bucket Key，按前节额外配置 Decrypt。

| Role A IAM 允许目标 Encrypt | BB Key Policy 允许 A Role/账号 | 结果 |
|---|---|---|
| Yes | Yes | 有效跨账号授权（其他约束满足时） |
| Yes | No | 拒绝 |
| No | Yes | 拒绝 |
| No | No | 拒绝 |

S3 与 KMS 两道权限是独立的：Role IAM AND Destination Bucket Policy 管 ReplicateObject；Role IAM AND Destination Key Policy 管 Encrypt。KMS Action 写进 Bucket Policy 不能代替 Key Policy。Destination Role Trust Policy 不参与这条直接跨账号请求链。

### 8.6 为什么之前两端都用 Customer managed key？到底哪一端必须用？

这是本聊天后段最关键的纠错。最初教学示例两边都用 Customer managed key，是为展示可自定义的 Key Policy，并不是最低要求。**看实际 Replication Role 和其访问的每一个 Key 的所属账号，不是只看整体架构跨不跨账号。**

```mermaid
flowchart LR
    subgraph A[Account A]
      RA[Role A]
      KA[Source aws/s3]
      RA -->|同账号Decrypt| KA
    end
    subgraph B[Account B]
      KB[Destination Customer managed key]
    end
    RA -->|跨账号Encrypt: 需双方授权| KB
```

| Key 特性 | AWS managed key（aws/s3） | Customer managed key |
|---|---|---|
| 谁管理 | AWS KMS / AWS 服务 | 客户管理权限和生命周期；KMS 托管 |
| 自定义 Key Policy | 不可 | 可以 |
| 外部账号直接使用 | 不支持 | 可通过有效跨账号授权支持 |
| 同账号不同 Region | 可按各区域适用 Key 与 S3 集成配置使用 | 可 |
| Key 本身月租 | 无（API请求仍可能收费） | 通常有 |

在标准单向 A→B 且 Role A 位于 A、源 AA 属于 A 的场景，源 Key 可以继续用 `aws/s3`，目标 BB 需使用目标账号 Customer managed key，原因是 BB 必须授予**外部账号 A**的 Role 权限，而 aws/s3 的策略不能更改。此结论适用于 SRR 和 CRR；不是一看到 “cross account” 就两边都要改。若源 Key 实际属于第三个账号，则也要按 Role 与 Key 的真实关系判断。

| Source key (源账号持有) | Destination key (目标账号持有) | 同账号复制 | 跨账号单向复制 |
|---|---|---|---|
| aws/s3 | aws/s3 | 可 | 不可（目标外部授权失败） |
| aws/s3 | Customer managed | 可 | 可 |
| Customer managed | aws/s3 | 可 | 不可（目标外部授权失败） |
| Customer managed | Customer managed | 可 | 可 |

前提：两端 Key 位于对应 Region，规则、有效授权、其他限制均满足。源 Key 可以由 AWS 管理不意味着可以随意直接调用 KMS，也不代表省掉 Role 的源 Decrypt。目标 Bucket Policy 即使允许复制，目标 aws/s3 仍无法供 A Role 跨账号使用；B 管理员不能编辑 aws/s3 的 Key Policy 来修。改成目标 Customer managed key 并授权 A Role。只换目标默认加密不一定改变 Replication Rule 指定的目标 Key，需要配置 `ReplicaKmsKeyID`。

### 8.7 两种复制不是同一个概念：S3 CRR vs KMS Multi-Region Key

```mermaid
flowchart LR
    S[Source S3 Object] -->|S3 Replication| D[Destination S3 Replica]
    K1[Primary Multi-Region KMS Key] -->|KMS ReplicateKey| K2[Related Replica Key]
    K1 -. 共享Key ID与Key Material .- K2
```

CRR 复制对象，不复制 KMS Key。两个普通独立 Region Key 就可完成 CRR。KMS MRK (Multi-Region Key) 是相关区域 Key 共享 Key ID/密钥材料，Key ARN 含各自 Region，policy、alias 等区域属性独立。创建 MRK 的相关副本是 KMS 管理操作（`ReplicateKey`），不是 S3 复制运行时权限。Region A 主 Key、Region B Replica Key 不会因为 S3 Rule 创建而自动出现。传统显式指定 `ReplicaKmsKeyID` 的方式对 MRK 仍按相应区域 Key 授权。

**新版官方机制：Multi-Region key resolution。** 如果题目明确允许使用 MRK 并需要按源 MRK 自动选目标相关 MRK，可以启用 `UseSourceMultiRegionKey.Status=Enabled`（仍要 opt-in SSE-KMS）。目标必须已存在有效的 related MRK，否则复制失败；如果同一 Rule 还要复制用单 Region Key 加密的对象，应另配 `ReplicaKmsKeyID` 作为这类对象的目标 Key。在该机制下源 MRK 需 Decrypt，目标相关 MRK 需 Encrypt + GenerateDataKey，跨账号仍需资源侧授权。不把这个新机制套到普通独立 Key CRR 考题。

### 8.8 双向复制与最小权限

```mermaid
flowchart LR
    subgraph A[Account A]
        BA[Bucket A]
        KA[Key AA]
        RA[Role A]
    end
    subgraph B[Account B]
        BB[Bucket B]
        KB[Key BB]
        RB[Role B]
    end
    BA -->|Rule A: Role A| BB
    BB -->|Rule B: Role B| BA
    RA -->|Decrypt| KA
    RA -->|Encrypt| KB
    RB -->|Decrypt| KB
    RB -->|Encrypt| KA
```

两端分别作为源和目标：A 配 Rule A + Role A，B 配 Rule B + Role B。每边作为目标时需要给另一方源 Role 授权 Bucket ReplicateObject 和 Key Encrypt。在基线下无需给 Role A 额外授予 BB Decrypt；由 Role B 解密本地 BB 后复制回 A。仅给 BB Key Policy 增加 Decrypt 不会自动生成反向复制规则。双向跨账号复制时 A、B 均会成为对方 Role 的目标，目标 Key 均需支持跨账号授权，因此需要两边 Customer managed key（如果原来两边 aws/s3，都要改各自反向目标配置）。如果系统已有历史 `aws/s3` 对象，不应误以为改默认 Key 会全量重加密它们。

| 方向 | Source read | Source KMS | Destination write | Destination KMS |
|---|---|---|---|---|
| A → B (Role A) | GetObjectVersionForReplication A | Decrypt AA | ReplicateObject B | Encrypt BB |
| B → A (Role B) | GetObjectVersionForReplication B | Decrypt BB | ReplicateObject A | Encrypt AA |

默认不会将因复制而产生的 Replica 再次作为普通新对象进行复制，因此双向规则不会对同一普通 Replica 造成无限循环。Replica Modification Sync 用于同步在副本上作出的受支持元数据变更，和创建双向数据写入规则并不完全等价。

### 8.9 排错链与考试选型

```mermaid
flowchart TD
    A[Replication未完成] --> V{两端Versioning和目标Region可用?}
    V -->|否| Fix1[修正基础配置]
    V -->|是| R{Rule启用、Filter匹配、KMS opt-in?}
    R -->|否| Fix2[修正Rule；存量用Batch Replication]
    R -->|是| K{Replica Key存在、Region及状态正确?}
    K -->|否| Fix3[修正目标Key配置]
    K -->|是| T{S3可Assume源Role?}
    T -->|否| Fix4[Trust Policy / Role配置]
    T -->|是| P{源S3读取和目标Replicate授权有效?}
    P -->|否| Fix5[Role IAM与目标Bucket Policy]
    P -->|是| E{源Decrypt、目标Encrypt等有效?}
    E -->|否| Fix6[Role IAM与对应Key Policies]
    E -->|是| M[检查额外限制、配额、对象状态、复制指标/失败事件]
```

检查对象的 replication status（例如 PENDING、COMPLETED、FAILED、REPLICA）、失败通知/指标与 KMS 限流、Key 状态、Encryption Context、BPA、Endpoint-only Deny、Object Ownership、SCP、Bucket Key 的额外权限。配置保存不代表异步复制成功。跨账号 Key 已正确授予 IAM、桶资源侧已授权，却仍加密失败，优先查目标 Key Policy 是否授权源 Role。没有必要用 `kms:ReplicateKey`、`kms:CreateKey` 或目标 Role Trust Policy 来修。这些操作与 S3 的复制授权不同。

| 关键词 | 决断 |
|---|---|
| cross-region / same-region | CRR / SRR，Region不同维度于Account |
| SSE-KMS objects not replicated | opt-in + 正确目标Key + 权限 |
| Source kms permission / target kms permission | Decrypt / Encrypt |
| Source read action / destination write action | GetObjectVersionForReplication / ReplicateObject |
| cross-account destination | Bucket Policy + Customer managed Key Policy 允许源Role |
| Source key AWS managed (still same account as role) | 可保留；需有效源Decrypt |
| Destination key aws/s3 cross-account | 更换 Customer managed key，正确设置Rule和授权 |
| Same key material in multiple regions | MRK（不是标准 CRR 必需） |
| Existing objects | Batch Replication |
| Need replication SLA | RTC |
| Replicate in both directions | 双方 Rule + Role，各目标授权源Role |

**快速回忆：** 四个核心动作就是源 GetObjectVersionForReplication + Decrypt，目标 ReplicateObject + Encrypt。五个 Policy 位置：Role Trust、Role IAM、Source Key、Destination Bucket、Destination Key。限定标准 SSE-KMS 复制，Bucket Key、MRK 自动选择、Batch 等额外条件再补权限。

<a id="decision"></a>
## 9. 考场最终判断树：Identity → Resource → Operation → Authorization → Encryption → Path

```mermaid
flowchart TD
    Q[Identify hard requirements] --> I{当前Principal是谁?}
    I -->|STS临时凭证| P[目标Role Session]
    I -->|原凭证| A[原User/Role]
    I -->|OAC| C[CloudFront Service Principal]
    P --> AC[逐个资源判断同账号或跨账号]
    A --> AC
    C --> AC
    AC --> O[确定Action与资源ARN]
    O --> S{S3有效授权满足?}
    S -->|No| Fail[拒绝或修正授权]
    S -->|Yes| E{实际加密模式?}
    E -->|SSE-S3| Path[检查网络与额外限制]
    E -->|SSE-KMS/DSSE-KMS| K{需要的KMS权限和Key Policy满足?}
    K -->|No| Fail
    K -->|Yes| Path
    E -->|CSE| CE[先通过外层SSE检查,然后客户端另行解密]
    CE --> Path
    Path --> BP{Deny/BPA/Endpoint等适用限制?}
    BP -->|阻止| Fail
    BP -->|通过| Done[请求成功或恢复明文]
```

该图用于思考，不是服务内部固定执行顺序。对于 CDN 用户先过 Viewer 限制；Cache Hit 无需回源；对于异步 Replication，另看源 Rule 和目标许可。

### 9.1 八个判断问题

1. **Identity：** 是原 Role，还是 Assume 后的 Role Session，还是 CloudFront Service Principal？Presigned URL 按谁的有效权限？Replication 用源账号 Role，而不是上传者或目标角色。
2. **Account：** 当前 Principal 与每一个 Bucket、Key 分别属于哪个账号？Region 与 Account 是否被混在一起？
3. **Operation：** List、GetObject、PutObject、Multipart、Copy、ReplicateObject 具体哪种？Action 与 Resource 是否匹配？
4. **Authorization：** 是否获得有效 S3 权限？同账号常规 OR，跨账号常规 AND。是否有不适用的条件或 Explicit Deny？
5. **Encryption：** 下载看 Object 实际加密方式，不看 Bucket 当前默认。SSE-KMS 普通下载需 Decrypt；CSE 外层解完后仍是客户端密文。
6. **Restriction：** BPA、ACL/Object Ownership、SCP、Boundary、Session Policy、Key 状态、KMS Grant、Encryption Context、Endpoint Policy、`SourceVpce`、`SourceArn` 等是否改变结论？
7. **Path：** 必须直连 S3、必须经过 CDN、还是必须走 VPC Endpoint？签名方式必须符合链路要求。
8. **Optimization / Replication：** 大量 KMS 调用 → Bucket Key；Region 灾备 → CRR；已有对象 → Batch Replication 或重新 Copy（看目标是复制还是重加密）。

### 9.2 最重要的权限关系速查

| 场景 | 基础逻辑 |
|---|---|
| 同账号 S3 | 有效 IAM Allow OR Resource Allow（无额外限制时） |
| 直接跨账号 S3 | 调用者 IAM Allow AND 目标 Bucket Policy Allow |
| 同账号 KMS | 直接 Key Policy Allow，或 Key Policy 委派 + IAM Allow；也可能有 Grant |
| 直接跨账号 KMS | 调用者 IAM Allow AND Key 所有者授权 |
| SSE-KMS S3 | 有效 S3 授权 AND 有效 KMS 授权（基础模型） |
| Gateway Endpoint | 有效资源授权 AND Endpoint Policy 匹配，且实际走该 Endpoint |
| CloudFront | Viewer 授权（若要求）AND（Cache Miss 时）Origin S3/KMS 授权 |
| Cross-account AssumeRole | 源 IAM 允许 AssumeRole AND 目标 Trust；后续使用目标身份重新判断 |
| 多个 Policy statements | 任意适用 Deny 优先；一个匹配 Allow 可建立相应授权，但跨账号等仍须补全 |
| 一个 Condition Operator 的多个 Key | AND；否定匹配 + 缺失 Key 的特殊逻辑必须考虑 |

### 9.3 复习优先级（个人备考建议，非 AWS 官方考点占比）

| 优先级 | 内容 | 达标标准 |
|---|---|---|
| P0 | 当前 identity、同/跨账号、AssumeRole、Explicit Deny | 能逐请求、逐资源独立判断 |
| P0 | Key Policy Account Principal、SSE-S3/SSE-KMS、DEK/KEK | 能画出正常 Put/Get 及失败路径 |
| P0 | Presigned URL vs CloudFront Signed URL/Cookie vs OAC | 能直接匹配三段请求路径，不混机制 |
| P0 | CRR/SRR、两端 Versioning、四个核心权限、跨账号两份目标 Policy | 能画出源Role与四个资源的关系 |
| P1 | BPA 四开关、CORS、Default Encryption/Enforced、Endpoint Policy + SourceVpce | 能推演两个条件变化造成的结果 |
| P1 | Multipart、Bucket Key、CSE、自管Key、DSSE-KMS 与 MRK 区别 | 理解为什么及何时选择 |
| P2 | Checksum、完整复制 API 表、ViaService、Encryption Context、价格和特殊桶 | 知道适用边界，按需查文档，不背所有细节 |

英文多选题方法：先圈出 `must`、`only`、`without`、`must not`、`existing URLs`、`least operational overhead` 等硬约束和优化目标；每个硬约束至少有一个方案对应；每个选项均不能违反其他约束。不要只记服务名称。第三道 CloudFront 综合题的漏条件就是此类错误。

<a id="practice"></a>
## 10. 练习复盘：保留本聊天已有题目、作答和错因

### 10.1 五道原创英文综合测试（完整可核实）

本聊天五题实际作答：**1 ABC、2 BC、3 CDE、4 A、5 EA；3/5 完全正确（60%）**。这是课堂小测，不是 TD 或真实 SAA 成绩。Q3 用户随后说明漏读付费用户条件；Q5 是否漏读凭证要求或知识混淆没有进一步确认，因此不推断动机。

#### Q1 — Cross-account access and encryption (Choose THREE)

Account A 的私有 S3 所有 objects 使用 A 的 Customer managed SSE-KMS key；Account B EC2 用 IAM Role 直接访问，不 Assume A；BPA 开启。要使读取成功，哪三项必要？

- A. B Role IAM `s3:GetObject` 和 `kms:Decrypt`。
- B. A Bucket Policy 允许 B Role `s3:GetObject`。
- C. A Key Policy 允许 B Role `kms:Decrypt`。
- D. 关闭 BPA。
- E. 开 ACL 并授予 B READ。
- F. 用 GenerateDataKey 替代 Decrypt。

用户 ABC；正确 ABC。两个 S3 Allow + 两个 KMS Allow，A 选项合并了两项 IAM 权限；D/E 不必要，F 混淆上传与下载。对应场景 5。

#### Q2 — IAM and bucket policy evaluation (Choose TWO)

同账号角色 IAM Allow `s3:GetObject`、`s3:ListBucket`，Resource `*`；桶 Policy Explicit Deny 所有 Principal 于 `confidential/*` 执行 `s3:GetObject`；对象均 SSE-S3，无其他限制。

- A. 下载 `confidential/report.pdf`。
- B. 下载 `public/report.pdf`。
- C. List objects。
- D. 上传 `public/report.pdf`。
- E. 删除 `confidential/report.pdf`。

用户 BC；正确 BC。Deny 只匹配指定 Action 与 Resource，不能传播成 List/Deny；上传与删除没有独立 Allow。A 被明确拒绝，List 不是读取 object 内容，C 仍成功。对应场景 1。

#### Q3 — CloudFront private content (Choose THREE)

付费媒体视频由数百个 S3 文件组成。要求 only authenticated paying customers、must not bypass CloudFront、existing video URLs must not be modified、BPA 保持开启、文件用 Customer managed SSE-KMS。

- A. CloudFront Signed Cookies。
- B. S3 CORS allow all origins。
- C. OAC + Bucket Policy 指定 Distribution。
- D. KMS Key Policy 授权指定 Distribution Decrypt。
- E. 每个视频 segment 发一个 S3 Presigned URL。
- F. 公共 S3 Website Hosting。

用户 CDE；正确 ACD。C、D 是源站授权，A 才负责限制 Viewer，且数百文件、不改 URL 选择 Cookie。E 不仅没落实 Viewer 分发，还违反不能绕过 CloudFront 条件。用户说明漏读 Only authenticated paying customers；即使漏此条件，`must not bypass CloudFront` 也足以排除 E。对应场景 6。

#### Q4 — VPC Endpoint and policy evaluation (Choose ONE)

同账号 EC2 Role 允许 Get/Put；Gateway Endpoint Policy 仅允许 Get。Bucket Policy Deny 所有 `s3:*`，若 `StringNotEquals aws:SourceVpce=vpce-123456`。SSE-S3，指定 Endpoint 可用，另假设有真正绕过 Endpoint 的可用 NAT 路径。

- A. 经指定 Endpoint 下载。
- B. 经指定 Endpoint 上传。
- C. 经 NAT 下载。
- D. 经 NAT 上传。

用户 A；正确 A。B 没 Endpoint Allow；C/D 缺失 SourceVpce，Deny 匹配，不会因为 IAM Allow 成功。对应场景 7。

#### Q5 — Presigned URL and temporary credentials (Choose TWO)

Backend Role 有有效 GetObject + Decrypt。用 STS 临时凭证签 S3 URL 60 min，凭证剩 20 min。BPA 全开，浏览器跨域 fetch，CORS 允许应用 origin 与 GET。

- A. 客户下载前必须获得 AWS credentials。
- B. STS 过期后 URL 仍完整有效 60 min。
- C. 客户无需 AWS credentials，可启动成功下载。
- D. 必须关闭 BPA。
- E. STS credentials 过期后新的 URL 请求失败。
- F. CORS 授权用户解密 Object。

用户 EA；正确 CE。选对 E，代表知道 STS 有效期约束；A 与 Presigned URL 功能相反。CORS 不负责认证、S3/KMS 资源授权。对应场景 6。

### 10.2 主聊天逐步强化记录（按实际讨论顺序）

以下是已讨论的问题和可确认的作答，不合并成新的总分。未见用户答案的题保留为未作答/未记录，不虚构结果。所有结论均按本手册对应示例的前提。

| 场景/原问题 | 用户当时判断 | 结论与纠错 | 复习位置 |
|---|---|---|---|
| ACL 是否 override Bucket Policy、Object 对 Object | 认为 override、一对一 | ACL 是另一授权途径；每个对象一份清单可多条授权，不覆盖适用 Deny | 1.2 |
| BPA 前两个、后两个分别做什么；是否只对新对象 | 第二个理解成把 ACL 完全关掉 | Ignore 只是忽略公共 ACL；Bucket owner enforced 才整体禁用；BPA 两 Block 管新配置，另外两者影响既有授权 | 1.3 |
| RestrictPublicBuckets 含义 | 追问 | 现有公共策略也限制具名外部账号；删除 public Allow 后正常跨账号判断 | 1.3 |
| ListObjectsV2 Prefix reports/ 与 reports/* | 成功（历史讨论摘要） | StringLike 匹配；List/Get 分开；其他早期题面未完整可见 | 1.1 |
| B SCP Deny GetObject，B 可 Assume A，A Role 可 Get | 可，B 假设后为 A | 正确；B SCP 不跟随 A Session，原凭证仍可能存在 | 5.5 |
| A ProductionRole IAM Get+Decrypt，Key Policy 不委派也不授权 | 不能，强调 B 的原始身份 | 结果对；同一Role权限与原始归属无关，A 用户使用相同Role也失败 | 5.2–5.3 |
| Key Policy 只给 A root 委派，A Role IAM Decrypt | 不确定、认为不能 | 可以；Account Principal 允许 IAM 委派 | 5.2 |
| B 不 Assume、直接访问；A Key Policy 仅 A root | 后续贴笔记，未见明确直接答案 | 不能；A 委派不包含 B | 5.4 |
| Role 有 Put/Get/GenerateDataKey 无 Decrypt：普通Put、Get、Multipart | 未见直接作答；后续贴完整笔记 | 普通Put可以；Get与完整Multipart不可以 | 2.3–2.5 |
| 修改默认加密，100万旧文件转 SSE-KMS | 未见直接作答 | Batch Operations Copy，注意历史版本 | 4 |
| A SSE-S3、B SSE-KMS，默认KMS、无Decrypt；下载按什么 | 按Object实际加密 | 对；A可下载、B不可 | 4 |
| 新对象强制 SSE-KMS | C | Bucket Policy Deny，正确 | 4 |
| 桶默认SSE-KMS、Deny StringNotEquals aws:kms，无Header | Bucket Policy拒绝 | 正确；条件键缺失也匹配 | 4 |
| BPA+Private+CORS *，浏览器匿名无凭证 | Bucket Policy需允许所有principal，否则不public | 私有桶未授权匿名，不能下载；明确授权或Presigned可避免公开桶 | 6.1 |
| Backend可签URL但无Decrypt | 1 可以签；2不能下载 | 正确，签名与资源操作两件事 | 6.2 |
| Presigned URL 仍有效，后来Bucket Policy Explicit Deny | 不能（不确定） | 正确；签名不是权限快照 | 6.2 |
| OAC已配置，Bucket Policy没有CloudFront Allow，Cache Miss | 可以？ | 不可以；OAC认证不是授权 | 6.3 |
| OAC+Bucket Allow，SSE-KMS Key尚未授权CloudFront | 不能；创建IAM Role并attach | 结果对；改Key Policy直接授权CloudFront Service Principal+SourceArn，无需attach Role | 6.3 |
| OAC与ALB SG source | 认为SG指向CloudFront DNS | 两种不同架构；ALB managed prefix list + Header，S3 OAC + Policy | 6.4 |
| Distribution B也正确OAC签名，但SourceArn只允许A | 认证与授权都不通过 | 认证可通过、授权拒绝；不是OAC只允许A | 6.3 |
| 删除SourceArn条件、仍允许CloudFront Service | B可以 | 在无其他限制假设下可以；过宽授权风险 | 6.3 |
| 私有S3+正确OAC，CloudFront不要求Viewer签名，匿名访问 | 直连不能；CloudFront也不能 | 直连不能、Public CloudFront可以；两段认证独立 | 6.5 |
| 付费视频数百分片、不改URL、禁止绕过 | DE | C+D (Signed Cookie+OAC)，E CORS不授权用户 | 6.5 |
| Signed Cookie已过期但Cache Hit | 转而追问两种签名用途 | 不应返回要求签名的内容；先满足Viewer限制 | 6.5 |
| 付费课程多个视频、图片、PDF，不改URL | Cookie | 正确 | 6.5 |
| OAC感觉多余，Bucket Policy够不够 | 后来自述OAC证明自己是CloudFront | 理解到位；身份认证与授权分开 | 6.3 |
| IAM Get、Endpoint Put、Bucket无Allow/Deny：Get、Put | 都可以（不确定） | 都失败；Endpoint过滤不是把Allow合并 | 7 |
| IAM允许Get/Put，Endpoint只Put，另有实际NAT路径 | 经Endpoint不能、NAT要看连通/IAM/桶 | 正确方向；错误Action口误应是无Get Allow；NAT不受该Endpoint Policy | 7 |
| SourceVpce Deny：指定EP、其他EP、NAT | 1、3成功 | 仅1；NAT无Context Key也触发StringNotEquals | 7.1 |
| 同一桶还有OAC Allow，VPCE-only Deny，无例外 | 拒绝，因为Deny优先 | 正确；限制的是指定Endpoint，不是笼统VPC | 7.1 |
| Deny有SourceVpce与SourceArn两个NotEquals，A-E判断 | AB | 正确；AND逻辑，另需Allow | 7.2 |
| 五道英文综合题 | 3/5，详见上节 | Q3漏读/选型，Q5凭证要求 | 10.1 |
| 跨账号SSE-S3获取文件、有双方S3授权 | 可；无需Key授权；明文 | 三项均正确 | 2.1 |
| CSE-KMS外层SSE-S3，无Decrypt | Get可；密文也可能失败；加Decrypt | 原始S3 API成功返回CSE密文；库自动解密会失败；需有效Key授权 | 3.1–3.3 |
| CSE Key A可Decrypt，外层SSE-KMS B不可 | 追问双层KMS | Get在外层失败；要原文需两个有效Decrypt | 3.3 |
| S3永远不能看到原始明文 | D CSE | 正确 | 3.4 |
| CSE自管Master Key丢失、无备份和明文DEK | 询问Master Key是什么，随后了解 | 无法只靠S3版本控制或IAM恢复原文 | 3.2 |
| SSE-S3源、目标默认SSE-KMS的Replica | 不确定 | SSE-S3，复制保留实际加密类型 | 8.2 |
| CRR KMS源Decrypt、目标只有Decrypt无Encrypt | 转问是否考、要求细讲 | 失败，目标需要Encrypt | 8.4 |
| 跨账号CRR源Role IAM齐全，目标管理员修改哪两种Policy | CD | BC：Destination Bucket Policy+Key Policy，不需要目标Role Trust | 8.5 |
| 目标Bucket Policy只有PutObject但KMS正确 | 不可以 | 正确；应允许ReplicateObject | 8.5 |
| 目标改aws/s3，源仍Customer managed | 失败、不能改aws/s3、换Customer managed；也认为源Decrypt不行 | 三个总体正确；只改了目标，源Decrypt仍有效 | 8.6 |
| 跨账号同Region SRR，两端aws/s3 | SRR、失败、两边都换 | 前两对；单向仅目标必须Customer managed | 8.6 |
| 为什么此前两端都Customer managed | 质疑教学示例 | 示例为灵活策略设置，不是最低要求；逐资源判断跨账号 | 8.6 |
| 双向跨账号，两边aws/s3需要改多少 | 未见明确作答 | 两个方向各自的目标Key均须支持跨账号授权 | 8.8 |
| Replication Role四项核心权限：Get/Decrypt/Put/Encrypt写错哪两个 | Source GetObject、Destination PutObject | 正确识别；准确Action应为 GetObjectVersionForReplication 和 ReplicateObject | 8.5 |

### 10.3 用户贴入的独立 CRR 分支：已记录四道强化题（4/4）

该分支来自用户提供的 `SAA_S3_CRR_KMS_Review.md`。以下根据文档中记录复述，不把分支作答与主聊天 3/5 或其他题混成总分。

| 分支题 | 题意与关键干扰项 | 用户作答 / 正解 | 因果 |
|---|---|---|---|
| Q1 | SSE-KMS CRR 使用不同目标 Key。A 源GenerateDataKey；B 源Decrypt；C 目标Encrypt；D ReplicateKey；E CreateKey | BC / BC | 复制已有对象；不是新生成Key或复制MRK |
| Q2 | 跨账号跨Region复制KMS授权失败，源Key已允许IAM，S3权限齐全，无Bucket Key。A 源Decrypt；B 目标Encrypt；C 目标Key Policy授权源Role；D MRK复制；E 禁用SSE-KMS；F 源GenerateDataKey | ABC / ABC | 需跨账号两边有效授权 |
| Q3 | 源SSE-KMS、目标默认SSE-S3，保留SSE-KMS。A 自动使用SSE-S3；B 自动创建KMS副本；C opt-in+目标Key；D 必须MRK | C / C | Default Encryption不能替代Rule加密配置 |
| Q4 | 源Role有S3及KMS IAM，目标Bucket Policy已有，但目标Key Policy仅本地身份。A 加GenerateDataKey；B 目标Key Policy允许源Role Encrypt；C KMS Action写Bucket Policy；D 创建Role B不改规则；E AWS managed key | B / B | 缺的是目标Key资源侧授权 |

### 10.4 易错选项反查（什么时候才该选它）

| 干扰项 | 正确用途 / 为什么该场景不选 |
|---|---|
| Disable BPA | 真正需要公开资源且符合安全治理时另行设计；明确访问Role/OAC/Presigned不需要关闭 |
| Enable ACL | 兼容旧ACL依赖时；默认优先Bucket owner enforced + Policy |
| kms:GenerateDataKey | 普通新加密写入；不是标准加密对象Replication目标的核心Encrypt替代项 |
| kms:Encrypt | 保护已有要加密的数据；不是普通SSE-KMS PutObject需额外授权的必选项 |
| S3 Presigned URL | 临时直连S3；题目必须过CloudFront时排除 |
| Signed URL | CDN 单资源或不支持Cookie；大量分片且URL不变优先Cookie |
| CORS | 跨Origin JS；不能代替认证、IAM、KMS或Viewer权限 |
| OAC | 证明回源服务身份；不是用户鉴权，不能替代Bucket Policy |
| Security Group Source | 网络资源的IP/SG/Prefix List过滤；S3无SG，不能使用CloudFront DNS作为SG Source |
| NAT | 通用出网；访问S3可用Gateway Endpoint更合适，且无法绕过Bucket显式Deny |
| Destination IAM Role Trust Policy | 真正需要切换成目标Role时；标准S3跨账号复制以源Role访问，不需要 |
| Source和Destination都换CMK | 需要双向跨账号、自定义源密钥管理或源Key也是跨账号使用时；单向源Key与Role同账号可保留aws/s3 |
| KMS ReplicateKey | 创建相关MRK副本；与S3复制对象独立 |
| S3 Batch Operations Copy | 重写存量对象（例如新加密类型）；补齐既有对象副本用Batch Replication |

<a id="sources"></a>
## 11. 覆盖核验、技术边界与官方参考资料

### 11.1 材料覆盖清单

| 来源 | 内容 | 正文落点 |
|---|---|---|
| 本聊天最早语音/文字讨论 | ACL/BPA 四开关、公私授权、SAA 深度 | 场景1 |
| 本聊天早期 AssumeRole 与 KMS | SCP、key policy、Account Principal、直接跨账号和角色切换 | 场景5 |
| 用户两次直接粘贴的早期和更新版 SSE-KMS 笔记 | Envelope、Put/Get、Multipart、权限表、身份切换、Bucket Key | 场景2、5 |
| 用户提供的最新加密文件 `Pasted markdown.md`（原 19 章） | 完整加密和授权、Multipart+checksum、请求成本、分段数、Bucket Key/Encryption Context、ViaService、CloudTrail、Key状态、优先级/速记 | 场景2、5、8、章节9；参考资料下列 |
| 默认加密与强制加密讨论 | 新旧对象、默认值、StringNotEquals缺失Key | 场景4 |
| Web/CDN 连续教学 | CORS、Presigned URL、STS expiry、撤销、OAC签名/授权、ALB SG、Viewer两套签名 | 场景6 |
| Endpoint 连续教学 | Route Table、NAT、条件键、CloudFront例外与多个Condition | 场景7 |
| 五道英文综合题与后续错因 | 完整可见的作答及解释 | 章节10.1 |
| SSE-S3、CSE、Master Key 问答 | SSE内外层、自管Master Key、加密位置及权限 | 场景2、3 |
| 用户提供的 CRR 文件 `SAA_S3_CRR_KMS_Review.md`（原 10 章含附录） | Rule、Key Rewrapping 边界、Multi-Region Key、Replica默认加密、Role与Resource Policy、双向、排错、分支四题 | 场景8、章节10.3 |
| 本聊天后续 CRR 实际问答 | 跨账号BC/CD误选，目标Bucket Policy，aws/s3 vs CMK 两端最小要求，SRR、Replication Role精确Action | 场景8、章节10.2 |
| 可见早期学习摘要 | ListBucket与prefix、IAM/Bucket相关判断 | 场景1；早期非完整题面不宣称逐题还原 |

### 11.2 技术边界与修订

- 两份用户提供的 Markdown 已实际读取，与本聊天可见内容合并去重；原文标题、正确认知和练习记录纳入同一份笔记。较早资料中只有摘要、未完整呈现题面或音频的部分，保留可核实机制但不猜原题、答案或分数。没有纳入项目中无关 AIP 题库或其他 TD Set。
- 针对官方文档进行了重点核验（BPA、SSE-S3/KMS、Bucket Key、KMS Key Policy、CSE、CloudFront OAC/Viewer签名、Presigned URL、Endpoint限制、Condition缺失键、Replication requirements和KMS复制细节）。不是所有 API/费用/特殊Bucket逐一实测；未部署 AWS、未实际运行 SDK 或 IAM Policy Simulator。
- AWS 的实际加密内部流程未全部公开，图中 Key Rewrapping、内部密钥管理细节、Multipart 的独立调用次数属于帮助理解的概念模型，不是保证。Policy 示例为教学片段及基线，不是完整可直接部署生产的最小 IAM 权限模板。
- 纠正旧的教学表达：OAC本身不授予权限；没有Viewer签名不表示一定失败；Endpoint Policy不创造资源权限；Key Policy直接授权同账号角色和IAM委派不同；读取CSE/外层SSE-KMS失败阶段不同；S3 Bucket Key不会让每次读必然检查KMS；跨账号单向复制源/目标Key实际账号关系决定是否必须用Customer managed key。
- 新版增强：明确 S3 Bucket Key 复制时目标 Key Decrypt、移除公开策略后的 BPA 行为、目标 MRK 自动解析额外 GenerateDataKey 权限（当前文档支持，但不与常规考试模型混用）、用更窄的 GetObject Deny 展示 CloudFront/Endpoint 双例外，避免误用全桶 s3:*。
- 考前优先级和关键词是复习建议，并不是 AWS 官方细分出题权重。题中有最新服务特性或特殊 Directory Bucket 等条件，优先遵循题干和当前官方文档。

### 11.3 AWS 官方参考资料（按主题集中，正文可独立阅读）

**授权、BPA、IAM、对象操作**

- [S3 Block Public Access](https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html)
- [S3 Object Ownership 与 ACL](https://docs.aws.amazon.com/AmazonS3/latest/userguide/about-object-ownership.html)
- [S3 Bucket Policy 示例](https://docs.aws.amazon.com/AmazonS3/latest/userguide/example-bucket-policies.html)
- [IAM Policy evaluation logic](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic.html)
- [IAM Condition operators](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_elements_condition_operators.html)
- [IAM Multiple context keys and values](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_condition-logic-multiple-context-keys-or-values.html)
- [IAM AssumeRole](https://docs.aws.amazon.com/STS/latest/APIReference/API_AssumeRole.html)
- [KMS 默认 Key Policy](https://docs.aws.amazon.com/kms/latest/developerguide/key-policy-default.html)
- [KMS access and permissions](https://docs.aws.amazon.com/kms/latest/developerguide/control-access.html)
- [KMS 跨账号权限](https://docs.aws.amazon.com/kms/latest/developerguide/key-policy-modifying-external-accounts.html)
- [KMS Condition Keys（ViaService 等）](https://docs.aws.amazon.com/kms/latest/developerguide/conditions-kms.html)

**加密、Multipart、成本及默认行为**

- [SSE-S3](https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingServerSideEncryption.html)
- [SSE-KMS](https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingKMSEncryption.html)
- [DSSE-KMS](https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingDSSEncryption.html)
- [SSE-C](https://docs.aws.amazon.com/AmazonS3/latest/userguide/ServerSideEncryptionCustomerKeys.html)
- [CSE](https://docs.aws.amazon.com/AmazonS3/latest/userguide/UsingClientSideEncryption.html)
- [KMS GenerateDataKey](https://docs.aws.amazon.com/kms/latest/APIReference/API_GenerateDataKey.html)
- [KMS Decrypt](https://docs.aws.amazon.com/kms/latest/APIReference/API_Decrypt.html)
- [KMS Encrypt](https://docs.aws.amazon.com/kms/latest/APIReference/API_Encrypt.html)
- [Multipart Upload](https://docs.aws.amazon.com/AmazonS3/latest/userguide/mpuoverview.html)
- [Multipart limits](https://docs.aws.amazon.com/AmazonS3/latest/userguide/qfacts.html)
- [Bucket Key](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-key.html)
- [Default Bucket Encryption](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-encryption.html)
- [KMS Pricing](https://aws.amazon.com/kms/pricing/)
- [CloudTrail S3 Data Events](https://docs.aws.amazon.com/AmazonS3/latest/userguide/cloudtrail-logging-s3-info.html)

**浏览器、CDN、网络**

- [S3 CORS](https://docs.aws.amazon.com/AmazonS3/latest/userguide/cors.html)
- [S3 Presigned URLs](https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-presigned-url.html)
- [CloudFront OAC for S3](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-restricting-access-to-s3.html)
- [CloudFront Signed URL 与 Cookie 的选型](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-choosing-signed-urls-cookies.html)
- [CloudFront 限制 ALB 来源](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/restrict-access-to-load-balancer.html)
- [S3 Gateway Endpoints](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html)
- [VPC Endpoint Policy](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-access.html)
- [通过 Bucket Policy 限制 VPC Endpoint](https://docs.aws.amazon.com/AmazonS3/latest/userguide/example-bucket-policies-vpc-endpoint.html)

**复制**

- [Replication requirements](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-requirements.html)
- [Setting up live replication permissions](https://docs.aws.amazon.com/AmazonS3/latest/userguide/setting-repl-config-perm-overview.html)
- [Replicating encrypted objects, KMS, Bucket Keys, cross-account, MRK resolution](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-config-for-kms-objects.html)
- [S3 Batch Replication](https://docs.aws.amazon.com/AmazonS3/latest/userguide/s3-batch-replication-batch.html)
- [S3 Replication Time Control](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-time-control.html)
- [Replica Modification Sync](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-for-metadata-changes.html)
- [KMS Multi-Region Keys](https://docs.aws.amazon.com/kms/latest/developerguide/multi-region-keys-overview.html)

---

**最终记忆：** Authentication 决定是谁，Authorization 决定能做什么。STS 改变请求身份；Bucket Policy 授予资源权限；KMS Key Policy 建立密钥授权路径；OAC 证明 CloudFront 回源身份；Signed URL/Cookie 管终端用户；Endpoint Policy 管经过特定路径的请求。实际 Object 加密方式、实施操作、资源所属账号和复制方向共同决定所需权限。一旦掌握这个模型，SAA 中看似分散的 S3、KMS、IAM、CloudFront 和 CRR 就是同一套因果关系的不同组合。
