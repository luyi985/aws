# SAA-C03 · Tutorials Dojo Set 2 错题与追问

按对话中 16 道完整截图整理，15 道错题，1 道答对后复习。题号沿用截图，重复时按主题区分。字母按截图从上到下排列。题干已压缩，练习时先遮住最后两列。只出现开头的 Q19 不计入。

## 一分钟自测

| 编号 | 题意与决策线索 | 原选 → 正解 | 判断依据 |
|---|---|---|---|
| 01 · Q8 | 纯前端网站和高清图，高并发、低成本 | D → A | 整站 S3 + CloudFront |
| 02 · Q4 | 全球 Outposts 反复下载同一批更新 | C → D | CloudFront 边缘缓存 + Signed URLs |
| 03 · Q7 | 本地和 EC2 异步协作，选二 | C+D → A+C | SWF 编排，SQS 排队 |
| 04 · Q9 | 公司通过公网 RDP 管理私网实例 | B → D | 公有子网堡垒机 + EIP + 公司出口 IP |
| 05 · Q12 | 日本固定去东京，瑞典固定去爱尔兰 | C → A | Route 53 Geolocation |
| 06 · Q11 | 本地 MySQL 全量及持续变更写入 S3 CSV | C → B | DMS Full load + CDC + TLS |
| 07 · Q15 | ECS 图片处理，队列和应用权限 | A → A ✓ | SQS + taskRoleArn |
| 08 · Q3 | 自定义域名直连 S3 网站，选二 | B+D → A+B | 已注册域名，桶名匹配完整网站域名 |
| 09 · Q6 | Host、Path 分流和双向 gRPC | D → A | ALB + gRPC 目标组 |
| 10 · Q13 | EBS 持久性和在线调优，选二 | C+E → C+D | 生命周期可独立，Elastic Volumes |
| 11 · Q14 | 简单扩缩策略的冷却期，选二 | A+D → C+D | 等上次调整生效，默认 300 秒 |
| 12 · Q4 | DynamoDB 私网访问、跨账户长期备份 | C → A | Gateway Endpoint + AWS Backup |
| 13 · Q6 | 通过端点只允许访问可信桶 | B → C | Endpoint Policy 按目标桶限制 |
| 14 · Q8 | 建立公网 VPN，VPC 外配置什么 | C → B | 客户侧网关的静态可路由公网 IP |
| 15 · Q10 | 提升本地到 VPC-1 的专线容错，选二 | C+D → B+E | VPN 或第二条 DX 独立到达 VPC-1 |
| 16 · Q18 | 整合已有账户并沿用企业目录，选二 | B+E → D+E | Organizations + Identity Center + AD Connector |

## 一、网站与流量分发 · 01、02、05、08、09

```mermaid
flowchart TD
    U[浏览器] -->|查询域名| R[Route 53]
    R -.返回解析结果.-> U
    U -->|直连 HTTP| W[S3 Website Endpoint]
    U -->|HTTPS| C[CloudFront]
    C -->|方案一 HTTP| W
    C -->|方案二 HTTPS + OAC 始终签名| S[私有桶的 S3 REST Endpoint]
```

### 01 / 08 · 先看域名指向谁

Static Website Hosting 是桶上的网站功能，Website Endpoint 是开启后提供的网站地址。REST Endpoint 用于对象 API，桶是否私有由访问策略决定。图中三条路径是可选方案。

| 路径 | 桶名必须匹配用户域名？ | 访问特点 |
|---|---|---|
| Route 53 Alias 直接指向 S3 网站 | 是 | HTTP，可配置索引页和错误页 |
| CloudFront 使用 S3 网站源站 | 否 | 用户可用 HTTPS，回源仅 HTTP，不支持 OAC |
| CloudFront 使用私有 S3 REST 源站 | 否 | OAC 始终签名时 HTTPS 回源，根路径可设默认对象 index.html |

**Q8** 浏览器执行 JavaScript，题中没有服务端计算需求。Beanstalk 仍会用到底层计算资源，且 D 只给图片加速。A 的措辞有歧义，启用 CDN 时要把用户域名指向 CloudFront，再把 S3 配为源站。直接解析到 S3 会绕过 CDN。

**Q3** 访问 `www.example.com` 时，浏览器保留该 Host，S3 据此找同名桶。仅叫 `example.com` 不够。Route 53 公有托管区没有同 Region 要求。MX 管邮件，CORS 管浏览器跨源读取。选项之外还需启用网站托管并允许读取网站对象。

### 02 · 下载第二次时还需要回源吗？

同一边缘节点第一次拿到可缓存的更新包后，后续缓存命中即可就近下载。Signed URL 控制谁能下载和有效期。S3 Transfer Acceleration 也能加速远距离下载，但每次仍访问桶。A 的 CachingDisabled 直接放弃了复用缓存的机会。Global Accelerator 不直接以 S3 桶为端点。

### 05 · 谁决定目的地？

| 需求 | 选择 | 例子 |
|---|---|---|
| 按 DNS 查询来源地区指定目标 | Geolocation | 瑞典固定去爱尔兰，其他地区可配置默认记录 |
| 按用户与资源的地理距离划分范围 | Geoproximity | 给东京正 bias，扩大其覆盖范围 |
| 按网络延迟选区域 | Latency | 哪个区域延迟低就倾向哪个 |
| 按比例分配 DNS 响应 | Weighted | 新版本先分配约 10% |
| 按国家允许或拒绝内容访问 | CloudFront Geo Restriction | 屏蔽某国访问 |

追问：Simple Routing 的一条记录可返回多个 IP，无法逐个 IP 做健康筛选。若需按健康状态返回多个地址，考虑 Multivalue Answer。DNS 地理定位存在误差，严格合规还需应用层校验。

### 09 · 负载均衡器必须读懂什么？

Host 如 `api.example.com`，Path 如 `/billing/*`。两者都要求读取应用层请求。选 ALB 的 HTTPS 监听器，目标组 Protocol version 选 gRPC，支持双向流。NLB 可以透传承载 gRPC 的 TCP 连接，但无法按 Host 或 Path 分流。Global Accelerator 也不补足这个能力。GWLB 用于防火墙等网络设备。

## 二、混合网络与私网访问 · 04、12、13、14、15

```mermaid
flowchart TD
    O[公司网络] -->|主线路 DX + Private VIF| G[VPC-1 的 VGW]
    O -->|备选 B 公网 IPsec VPN| G
    O -->|备选 E 独立 DX + Private VIF| G
    G --> A[VPC-1 私有子网]
    A <-->|Peering 仅两端互通| B[VPC-2 公有子网]
    O -.经 VPC-2 接入无法中转到 VPC-1.-> B
```

### 14 / 15 · 先画清隧道两端

**Q8** 题眼是 outside of the VPC。传统公网、预共享密钥场景下，客户侧设备需要固定公网地址。设备位于 NAT 后面时填 NAT 出口公网地址。AWS 侧用 VGW 或 TGW。去公司网段的路由指向相应网关，私有子网本身无需 IGW 或 NAT。VGW 不需要手动绑定 EIP。

**Q10** 原有 DX 断开后，检查备用路径能否独立到达 VPC-1。B 用互联网 VPN，E 用第二条专线。独立设备和接入地点可进一步降低共同故障风险。一条 VPN 有两条隧道，两条隧道仍可能共用同一客户设备。

- C 把 VPN 接到 VPC-2。Peering 不支持借用对端 VPN、DX、IGW、NAT 或 Gateway Endpoint。可以访问对端 EC2 或 Interface Endpoint 的私有 IP，前提是路由、安全规则和必要的 DNS 配置正确。
- D/E 只写 Region，题库默认分别接向对应 VPC。实际需看 Private VIF 和网关关联，DX Gateway 也能跨区域关联 VGW。CloudHub 用于站点互联。多个 VPC 要共享 VPN，可考虑 TGW。

### 04 · 连接由谁发起？

| 方式 | 网络和权限要求 |
|---|---|
| 题中公网 Windows 堡垒机 | 公有子网有到 IGW 的路由，EIP 提供固定地址。仅允许公司公网 CIDR 入站 TCP 3389，目标实例的 RDP 来源限制为堡垒机安全组 |
| SSM Session Manager 原生会话 | Agent 主动出站 HTTPS 443，实例具备 SSM 权限，管理员具备会话权限。无需堡垒机、公网 IP 或入站 22/3389 |
| 完全隔离子网使用 SSM | 配置 ssm、ssmmessages 等所需 Interface Endpoints、私有 DNS 和端点安全组入站 443。旧区域或 Agent 还需检查 ec2messages |

EIP 不会给私网子网添加 IGW 路由。NAT 允许已建立连接的响应，不能让外部主动 RDP 进来。安全组控制允许的协议和来源，路由表决定走哪条路。

### 12 / 13 · 路由、权限和备份分开判断

| 问题 | 应检查什么 |
|---|---|
| 本 VPC 到同区域 DynamoDB 怎么绕开公网？ | Gateway Endpoint 关联子网路由表，服务前缀列表指向端点 |
| Interface Endpoint 怎样接入？ | 子网内创建带私有 IP 的 ENI，检查 DNS 和安全组。DynamoDB 也支持这种方式 |
| 经此 S3 端点只能访问哪些桶？ | Endpoint Policy 列出允许的桶和对象 ARN，其他出口需单独约束 |
| 这个桶只接受哪个端点的请求？ | Bucket Policy 用 aws:SourceVpce 等条件约束，注意保留需要的服务访问 |
| 谁可以调用什么 API？ | 检查 IAM 和资源策略。端点策略单独放行不足以授予权限 |

**Q4** NACL 按 IP 网段匹配，不能直接填写 DynamoDB 域名，也不决定下一跳。跨账户长期保存需在 AWS Backup 启用 DynamoDB 高级功能，设置备份计划、复制规则及目标保管库权限。DAX 是缓存，无法解决备份需求。

## 三、数据迁移、复制与恢复 · 06、10、12

```mermaid
flowchart TD
    M[本地 MySQL] -->|现有表数据| F[DMS Full load]
    M -->|binlog 变更| C[DMS CDC]
    F --> S[S3 初始 CSV]
    C --> D[S3 后续变更 CSV]
    S --> Q[下游合并得到当前状态]
    D --> Q
```

### 06 · 源数据是什么？还要跟踪后续写入吗？

MySQL 到 S3 的任务选 Full load + CDC。源库开启所需 binlog 配置，DMS 源端点配置 TLS 与可信 CA，可用 verify-full 校验证书和主机名。S3 目标默认 CSV。CDC 会产生变更记录，读取最新状态时需考虑更新和删除。

- A 只有全量，Network Firewall 不能替 DMS 配置数据库证书。
- C 的 DataSync 适合文件或对象传输，不能读取 MySQL 行级变更。Data Transfer Terminal 也不做 CDC。
- D 的 SCT 处理结构转换，MGN 用于服务器迁移。未来 Aurora 和 RDS Proxy 的连接池不影响当前采集方案。

### 10 · EBS 卷和快照各在哪个范围？

EBS 卷在同一 AZ 内冗余，挂载实例必须在同一 AZ。跨 AZ 可从区域快照在目标 AZ 创建新卷。快照由 AWS 存在 S3，用户通过 EBS API 管理。选项 E 错在写成 RDS。

- **C** 卷可以独立于 EC2 存在。终止实例时是否保留要看 `DeleteOnTermination`，尤其注意根卷。
- **D** 支持 Elastic Volumes 的实例可在线修改卷类型、增大容量、调整支持的 IOPS。扩容后可能还要扩分区和文件系统，不能原地缩小卷。

### 追问 · RDS、Aurora 和 DynamoDB 怎么选？

| 目标 | 优先方案 | 边界 |
|---|---|---|
| RDS 主实例故障自动切换 | Multi-AZ DB instance | 同步备用实例不接读流量，Multi-AZ DB cluster 有可读副本 |
| RDS 分担查询或异地只读 | Read Replica | 通常异步，有延迟，按引擎支持跨区域和提升 |
| Aurora 区域内读扩展和切换 | 跨 AZ 部署 Aurora Replica | Writer endpoint 写，Reader endpoint 分配读取连接 |
| Aurora 跨区域低延迟复制 | Aurora Global Database | 异步复制，误删也可能传播 |
| DynamoDB 恢复到误删前某秒 | 原生 PITR | 最长 35 天，恢复成新表 |
| DynamoDB 跨账户长期保留 | AWS Backup | 定期备份并复制至目标账户 |
| 支持的 RDS 和 Aurora 需要 PITR | 原生自动备份或 AWS Backup 连续备份 | 跨账户或跨区域复制的连续恢复点变为快照，副本无连续时间线 |

**秒级恢复有两层含义。** 能选到 10:03:25 这个恢复点，不代表几秒内恢复服务。副本解决可用性或读扩展，备份保留历史状态。

## 四、解耦、权限与扩缩容 · 03、07、11

```mermaid
flowchart LR
    A[ECS 上传任务] -->|存原图| S[S3 输入桶]
    A -->|发送对象 key| Q[SQS]
    Q -->|处理任务轮询| B[ECS 处理任务]
    S -->|读取原图| B
    B -->|成功写入| O[S3 输出桶]
    B -.成功后删除消息.-> Q
```

### 03 / 07 · 网络互通后，处理端停机怎么办？

Q7 中 SQS 保存待处理消息，本地和 EC2 可异步消费。SWF 协调有先后关系的任务，Worker 可在本地或云上运行。Peering 只连接 VPC，不能直接连接公司网络。RDS 与 DynamoDB 主要负责存储数据。

Q15 已选对。图按题干由上传任务发消息，截图参考图则由 S3 事件通知发消息。实现时选定一种触发方式，并让处理逻辑能安全重试。

| 谁要权限 | 配置位置 | 例子 |
|---|---|---|
| 容器中的业务代码 | Task Role，taskRoleArn | 上传任务 PutObject、SendMessage，处理任务 ReceiveMessage、GetObject、PutObject、DeleteMessage |
| ECS/Fargate 代理代表任务执行启动操作 | Task Execution Role，executionRoleArn | 拉 ECR 镜像、发送日志 |
| ECS 的 EC2 宿主机代理 | Container Instance Role | 注册集群和上报状态，Fargate 无需用户管理此角色 |

实际按任务拆角色。WorkSpaces Applications 做应用流式交付，Firehose 做数据投递。Amazon MQ 支持队列，但 D 给出的字段没有为应用指定任务角色。

### 11 · ASG 到底在等什么？

| 策略 | 触发逻辑 | 例子 |
|---|---|---|
| Simple | 报警后执行一次固定动作，等待 cooldown | CPU 高于 70% 加 1 台 |
| Step | 按越过阈值的幅度调整 | 70% 到 85% 加 1 台，超过 85% 加 3 台 |
| Target tracking | 持续靠近目标指标 | 平均 CPU 维持在 50% 左右 |
| Scheduled | 已知时间调整容量 | 工作日 08:00 提前扩容 |

Simple Scaling 默认 cooldown 为 300 秒，给上一轮扩缩容留出生效时间，避免连续调整。Step 和 Target tracking 重点看实例预热。Health check 判断实例是否健康，独立于策略。冷却期内仍可替换不健康实例。

## 五、多账户与员工登录 · 16

```mermaid
flowchart TD
    U[员工] --> I[IAM Identity Center]
    I <-->|AD Connector| A[现有企业 AD]
    I -->|组和账户分配| P[Permission Sets]
    P --> D[Dev 开发角色]
    P --> R[Prod 只读角色]
    O[AWS Organizations] -->|纳管| D1[Dev 账户]
    O -->|纳管| R1[Prod 账户]
    D1 --- D
    R1 --- R
```

**Q18** 两个动作分别覆盖两项需求。D 在管理账户创建开启全部功能的组织，邀请已有账户加入。E 按题目选项假设公司已有自管 Microsoft AD，通过 AD Connector 接入 Identity Center。管理员把组、账户和权限集关联起来，Identity Center 在对应账户配置角色。

- A 把企业认证配置放错了位置。Organizations 负责账户管理。
- B 的 Cognito Identity Pool 给应用用户临时 AWS 凭证。User Pool 负责应用登录和令牌。员工访问多个 AWS 控制台优先考虑 Identity Center。
- C 的 SCP 设定成员账户的权限上限，不能授予登录权限，也没有完成已有账户的邀请。

## 复测 · 换一个条件再判断

1. 域名是 www.example.com，桶叫 assets-prod，桶必须私有且全程 HTTPS。怎样接入？
2. 公司从全球上传大量不同文件到同一个 S3 桶，缓存复用率接近零。优先测试哪种加速？
3. 开发组能通过某端点访问桶 A 和 B。现在要求桶 A 拒绝其他端点访问。改哪里？
4. DX 断开后，本地可以到达对等 VPC。要让多个 VPC 共享 VPN，应考虑什么？
5. 数据库删除操作已经同步到只读副本。怎样取回删除前的记录？
6. 新 ECS 任务可以启动，但业务读取 SQS 报 AccessDenied。先查哪个角色？
7. 日本用户必须去东京，即使另一地区更快。选哪个 DNS 策略？
8. 企业要限制成员账户能用的区域，并让员工使用现有 AD 登录。分别用什么？

<details>
<summary>展开答案</summary>

1. Route 53 指向 CloudFront，使用私有 S3 REST 源站和始终签名的 OAC。用户侧强制 HTTPS。
2. S3 Transfer Acceleration。用实际网络和对象大小比较收益。
3. 桶 A 的 Bucket Policy，检查 aws:SourceVpce 条件及必要例外。
4. TGW 连接 VPN 和各 VPC，并配置双向路由。
5. 在可恢复窗口内用 PITR 恢复到新库，校验后补回记录。
6. Task Role。再检查队列策略和相关显式拒绝。
7. Geolocation。Latency 无法保证指定国家固定去某区域。
8. SCP 限制权限范围，Identity Center 配合 AD Connector 支持员工登录。

</details>

## AWS 文档索引

- [S3 自定义域名](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/RoutingToS3Bucket.html) · [CloudFront 与 OAC](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-restricting-access-to-s3.html) · [Route 53 路由策略](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy.html)
- [Peering 限制](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-basics.html) · [DX Gateway](https://docs.aws.amazon.com/directconnect/latest/UserGuide/direct-connect-gateways-intro.html) · [S3 端点策略](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html)
- [DMS 写入 S3](https://docs.aws.amazon.com/dms/latest/userguide/CHAP_Target.S3.html) · [AWS Backup 功能矩阵](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html) · [连续备份复制](https://docs.aws.amazon.com/aws-backup/latest/devguide/point-in-time-recovery-copying.html)
- [ASG 冷却期](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-scaling-cooldowns.html) · [ECS 任务角色](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task-iam-roles.html) · [IAM Identity Center](https://docs.aws.amazon.com/singlesignon/latest/userguide/what-is.html)
