# SAA-C03 · TD Set 2 架构复习手册

16 个场景，按架构主题编排。每节先读题、沿图走一遍请求，再用折叠题检查能否在条件变化时重新选型。编号沿用上一版，Q 为截图题号。数值例子用于推演，不代表服务默认配置。

<a id="toc"></a>

## 按问题找考点

| 专题 | 点击跳转到场景 |
|---|---|
| 计算与弹性 | [ASG 扩缩容与健康检查](#case11) · [读懂 gRPC 请求需要哪一层](#case9) · [ECS 图片任务的读写顺序与角色](#case7) · [本地和云端怎样异步协作](#case3) |
| 网站与全球分发 | [静态网站的两段 HTTPS](#case1) · [Route 53 直连 S3 为什么要求同名](#case8) · [同一软件包的第二次下载](#case2) · [Route 53 根据什么选区域](#case5) |
| 网络与访问控制 | [公网堡垒机与 SSM 的连接方向](#case4) · [公网 VPN 怎样连进私网](#case14) · [专线故障时备用流量走哪里](#case15) · [同一条 S3 请求上的三种策略](#case13) |
| 数据库与存储 | [MySQL 全量迁移后持续同步](#case6) · [实例、卷和快照的故障范围](#case10) · [DynamoDB 私网访问与跨账户备份](#case12) |
| 多账户身份管理 | [员工登录多个 AWS 账户的完整路径](#case16) |

### 按服务协作流程复习

| 从一个问题出发 | 连起来看的知识点 |
|---|---|
| [一次交易请求，谁选区域、谁分流、谁换机？](#flow1) | Route 53 → ALB → ASG，三种健康判断 |
| [私有文件从登录、上传到全球下载](#flow2) | Cognito、预签名、CloudFront 和 OAC |
| [上传成功后，图片为什么还没处理？](#flow3) | S3 通知、SQS 重试、ECS 服务扩缩容 |
| [同一台私有 EC2，四种目的地怎么走？](#flow4) | SSM、NAT、端点、VPN 和三种 VIF |
| [从本地 MySQL 迁移到 Aurora，数据怎样保住？](#flow5) | DMS、RDS Proxy、Aurora、副本与备份 |
| [同一个人用公司身份和应用身份，为什么权限不同？](#flow6) | 员工 SSO、STS、IAM、端点和桶策略 |

**先问三个问题**　谁发起请求？哪一个组件做决定？如果这一步失败，下一次请求会怎样？例如 ASG 改变期望容量，ALB 选择健康目标，SQS 保存尚未成功处理的工作。三者分别解决容量、分流和重试问题。

## 一、计算与弹性

<a id="case11"></a>

### 11 · Q14 · ASG 扩缩容与健康检查

**架构题**　外汇平台有 4 台 EC2。低峰刚缩到 3 台，监控仍显示负载低。怎样避免过早再删一台？如果每早开盘前就要备好容量，策略又该如何选？

**英文考点**　`cooldown period` · `previous scaling activity takes effect` · `scale in` · `scale out`

```mermaid
flowchart TD
    L["交易请求"] --> B["ALB"]
    B --> A["AZ-A 实例"]
    B --> C["AZ-B 实例"]
    A --> M["CloudWatch 平均 CPU"]
    C --> M
    M --> P{"动态伸缩策略"}
    T["开盘时间表"] --> G["ASG 期望容量"]
    P --> G
    G -->|增加或移除实例| A
    G -->|增加或移除实例| C
    B -.目标健康状态.-> H["启用 ELB 健康检查"]
    H -->|替换坏实例| G
```

**沿图推演**

1. 先设 Min=2、Desired=4、Max=10。Desired 是希望保有的实例数，实际健康实例数在启动、退出或故障期间可能不同。
2. 假设 4 台平均 CPU 为 24%，总负载不变且分布均匀。缩到 3 台后，平均值约 32%。如果缩容阈值是 30%，此时已无需继续缩容。
3. 刚缩完时，监控窗口可能还含有旧的 24%。Simple Scaling 在上一次伸缩后等待 cooldown，让新容量的效果有时间反映到指标中。组默认值为 300 秒，可被简单策略覆盖。
4. 冷却结束后重新看报警条件。若平均值已经升至 32%，低负载报警解除，不继续减。若期间某台实例故障，ASG 仍可替换它。

**原选 → 正解　A+D → C+D**　C 描述等待的目的，D 给出默认时长。A 把等待放在首次扩容前，还把对象理解成 EC2 自己需要降温。B 所说的零停机无法靠一个计时器保证。

#### 同一交易平台，四种策略怎么选？

| 场景和英文提示 | 策略 | 谁决定数量 | 执行过程 |
|---|---|---|---|
| 报警后固定加 1 台，fixed adjustment + cooldown | Simple Scaling | 运维设定一次动作 | 告警 → 加 1 → 等冷却 → 再判断 |
| 超阈值越多就加越多，magnitude of breach | Step Scaling | 运维定义阶梯 | CPU 70% 至不足 85% 加 1，达到 85% 加 3。92% 命中第二档，只加 3 |
| 持续保持 CPU 在 50% 左右，maintain a target | Target Tracking | AWS 根据偏差调容量 | 4 台平均 75%，理想均摊约需要 4 × 75 ÷ 50 = 6 台。实际由服务计算并受边界约束 |
| 工作日 08:55 已知流量上升，recurring schedule | Scheduled Scaling | 时间表设定容量参数 | 08:45 提前调整 Min 和 Desired，低峰恢复 Min，让动态策略继续调整 |

前三种属于动态策略。Scheduled 是按时间执行的动作，可以和动态策略一起用。如果只知道历史负载有规律，希望服务预测容量，另看 **Predictive Scaling**。

#### 四个容易混淆的等待机制

| 机制 | 它在等什么 | 典型题眼 |
|---|---|---|
| Scaling cooldown | 上一轮简单伸缩的效果显现 | avoid repeated scaling |
| Instance warmup | 新实例启动负载趋稳，避免干扰聚合指标和缩容判断 | initialization、startup CPU spike |
| Health check grace period | 新实例启动后给应用留出就绪时间，避免 ASG 因初期健康检查失败过早替换 | replaced before application starts |
| Deregistration delay | 负载均衡器给正在处理的请求留出完成时间 | drain in-flight requests |

ASG 默认使用 EC2 健康检查。若操作系统正常但应用一直返回 500，目标组能停止给坏目标分流。要让 ASG 也依据这个信号换机，需启用对应 ELB 健康检查。Simple、Step、Target 和 Scheduled 都不会取消实例健康检查。

<details>
<summary>变式自测 · 每早开盘前要预热，开盘后流量不可预测，还要保持每台请求量稳定，怎么组合？</summary>

先用 Scheduled 提前提高容量，再用 Target Tracking 跟踪 ALBRequestCountPerTarget。使用每个目标的请求量，因为增添实例会降低该值。总请求量通常不会随实例数增加而下降。

</details>

[跨题串讲 · 一次交易请求，谁选区域、谁分流、谁换机？](#flow1) · [回到目录](#toc) · [AWS · Cooldown](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-scaling-cooldowns.html) · [AWS · Step 与 Simple](https://docs.aws.amazon.com/autoscaling/ec2/userguide/as-scaling-simple-step.html) · [AWS · Target tracking](https://docs.aws.amazon.com/autoscaling/ec2/userguide/as-scaling-target-tracking.html) · [AWS · Scheduled](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-scheduled-scaling.html)

<a id="case9"></a>

### 09 · Q6 · 读懂 gRPC 请求需要哪一层

**架构题**　同一个入口给会计和报表服务分流，客户端还要持续收发 gRPC 消息。怎样跨两个 AZ 部署？

**英文考点**　`host-based routing` · `path-based routing` · `bidirectional streaming` · `gRPC`

```mermaid
flowchart TD
    U["gRPC 客户端"] -->|HTTPS 和 HTTP/2| L{"ALB 监听规则"}
    L -->|Host 匹配会计域名| A["会计目标组 gRPC"]
    L -->|Path 匹配报表方法| R["报表目标组 gRPC"]
    A --> X["AZ-A 会计实例"]
    A --> Y["AZ-B 会计实例"]
    R --> Z["跨 AZ 报表实例"]
```

**沿图推演**

1. 客户端和 ALB 建立 HTTPS 连接。ALB 终止 TLS 后能读取 Host 和请求路径，例如 /billing.Invoice/Get。
2. 监听规则按优先级匹配，转发到配置了 gRPC 协议版本的目标组。目标组按健康状态选择实例，ASG 管理实例数量。
3. 双向流建立后，双方可在同一 RPC 中持续发送消息。新增实例可以接收新调用，已打开的流不会自动迁到新实例。

**原选 → 正解　D → A**　NLB 可以透传承载 gRPC 的 TCP 流量，却无法按 Host 和 Path 分流。UDP 监听器不适用。Global Accelerator 加速网络路径，GWLB 使用 GENEVE 封装流量交给防火墙等虚拟设备。

<details>
<summary>变式自测 · 合作方要求固定入口 IP，同时还要保留路径分流呢？</summary>

可让 Global Accelerator 以 ALB 为端点。静态入口和跨区域调度由加速器提供，应用层规则仍由 ALB 执行。

</details>

[跨题串讲 · 一次交易请求，谁选区域、谁分流、谁换机？](#flow1) · [回到目录](#toc) · [AWS · 目标组协议](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-target-groups.html)

<a id="case7"></a>

### 07 · Q15 · ECS 图片任务的读写顺序与角色

**架构题**　上传很快，图片转换很慢。两个 ECS 任务如何交接？如果处理进程在上传结果后、删除消息前崩溃，会发生什么？

**英文考点**　`object key` · `poll messages` · `taskRoleArn` · `visibility timeout` · `least privilege`

```mermaid
sequenceDiagram
    participant A as 上传任务
    participant I as 输入桶
    participant Q as SQS
    participant B as 转换任务
    participant O as 输出桶
    A->>I: PutObject 原图
    A->>Q: SendMessage 桶名和对象键
    B->>Q: ReceiveMessage
    Q-->>B: 对象键和收据句柄
    B->>I: GetObject
    B->>O: PutObject 转换结果
    B->>Q: 成功后 DeleteMessage
```

**沿图推演**

1. 先把图片写入输入桶，再发轻量消息。大对象留在 S3，消费者收到对象键才去下载。题干由上传任务发消息，参考图用 S3 事件通知，二者都可以触发处理。
2. 消费者取到消息后进入可见性超时。处理中可延长超时。写入结果成功后再删消息，避免先删后失败造成任务丢失。
3. 写成功但删除前崩溃，超时后可能再次投递。用对象版本和转换规格构造稳定输出键，必要时用条件写记录完成状态。反复失败的消息按 redrive policy 放到 DLQ。

**原选 → 正解　A → A ✓**　题库选 A。SQS 负责缓冲，Task Definition 的 taskRoleArn 指定应用角色。Firehose 用来投递流数据。Amazon MQ 有队列能力，但 D 的字段没有正确指定应用角色。

| 谁在调用 | IAM 配置 | 用失败现象定位 |
|---|---|---|
| 上传任务代码 | Task Role | 输入桶 PutObject 或 SQS SendMessage 被拒绝 |
| 转换任务代码 | 另一个 Task Role | ReceiveMessage、DeleteMessage、GetObject、输出桶 PutObject 被拒绝 |
| ECS 代理代表任务启动容器 | Execution Role，executionRoleArn | 例如 Fargate 拉 ECR 镜像或发送日志缺少权限 |
| ECS 的 EC2 宿主机代理 | Container Instance Role | EC2 无法注册到集群。Fargate 无需用户配置该宿主机角色 |

**与 ASG 联动**　若 1,200 条可见消息、12 个活跃任务，则每任务积压 100 条。假设每任务串行处理、平均每张 2 秒，允许等待约 60 秒，则目标积压约 30 条/任务。可用积压量除以运行任务数做目标跟踪，并单独处理任务数为零的情况。ECS Service 调任务数，EC2 启动模式下还要考虑集群容量。

<details>
<summary>变式自测 · 任务已启动，调用 S3 GetObject 报 AccessDenied。给 Execution Role 加 S3 权限有用吗？</summary>

应用代码使用 Task Role。检查该角色的对象 ARN、桶策略、端点策略和适用的 KMS 权限。

</details>

[跨题串讲 · 上传成功后，图片为什么还没处理？](#flow3) · [回到目录](#toc) · [AWS · ECS 任务角色](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/task-iam-roles.html)

<a id="case3"></a>

### 03 · Q7 · 本地和云端怎样异步协作

**架构题**　订单在 EC2 创建，机房负责核对，最后云端归档。机房短暂离线时，前端仍要接单。只需排队和需要追踪整个流程时各用什么？

**英文考点**　`decoupled architecture` · `on-premises workers` · `coordinate tasks` · `poll queue`

```mermaid
flowchart TD
    A["EC2 接单"] -->|独立任务| Q["SQS"]
    Q -->|本地 Worker 拉取| W["执行核对"]
    W -->|成功删除消息| Q
    A -->|多步工作流| S["SWF 任务与事件历史"]
    D["Decider"] <-->|决定下一步| S
    S <-->|领取任务和回报结果| L["本地核对 Worker"]
    S <-->|领取任务和回报结果| C["EC2 归档 Worker"]
```

**沿图推演**

1. 上半条路径使用 SQS。EC2 收到成功入队响应即可继续处理其他请求。机房恢复连接后，在保留期内拉取积压消息。生产者不依赖消费者同时在线。
2. 下半条路径使用 SWF。Decider 根据工作流历史决定先核对还是归档。不同地点的 Worker 主动领取活动任务并回报结果，流程可以处理超时和重试。
3. 两条路径是题目要求选择的两种可行方式。两端需要能访问相应服务端点并有授权，无需彼此直接调用。

**原选 → 正解　C+D → A+C**　VPC Peering 连接两个 VPC，无法直接接入机房，也不负责保存工作。共享 RDS 或 DynamoDB 只提供数据存储，仍需自行实现任务领取和协调。

| 新需求 | 更合适的服务 | 判断方法 |
|---|---|---|
| 多个 Worker 分摊同一批任务 | SQS | 一条任务交给一个消费者处理，仍需防重复 |
| 财务、风控都要各收一份 | SNS + 各自 SQS | 发布一次，订阅方独立积压和重试 |
| 按事件内容匹配多个目标 | EventBridge | 事件总线及规则 |
| 托管状态机，明确分支、并行、重试 | Step Functions | 用状态定义表达流程 |
| 已有自定义 Decider 和 Activity Worker | SWF | 程序自己决定下一步 |

<details>
<summary>变式自测 · 财务和风控都订阅同一条 SQS 队列，能否保证双方各收到一份？</summary>

不能。它们会竞争消息。可让 SNS 向两个独立 SQS 队列扇出，各自消费。

</details>

[跨题串讲 · 上传成功后，图片为什么还没处理？](#flow3) · [回到目录](#toc) · [AWS · SWF](https://docs.aws.amazon.com/amazonswf/latest/developerguide/swf-welcome.html)

## 二、网站与全球分发

<a id="case1"></a>

### 01 · Q8 · 静态网站的两段 HTTPS

**架构题**　网页只有 HTML、CSS、浏览器执行的 JavaScript 和高清图。用户遍布全球，怎样让页面与图片都就近加载？

**英文考点**　`static content` · `high-resolution images` · `high request rates` · `cost-effective`

```mermaid
flowchart TD
    U["浏览器"] -->|HTTPS| C{"CloudFront 边缘缓存"}
    C -->|命中| R["直接返回文件"]
    C -->|未命中 方案 A| W["S3 网站端点 HTTP"]
    C -->|未命中 私有桶方案| S["S3 REST 端点 HTTPS + OAC"]
    W --> F["HTML JS CSS 图片"]
    S --> F
```

**沿图推演**

1. 用户域名通过 Route 53 Alias 解析到 CloudFront。浏览器先取首页，再分别请求样式、脚本和图片，每个对象可以有不同的缓存寿命。
2. 边缘节点命中时直接响应。未命中且上层缓存也没有时，CloudFront 才向源站取文件，再按缓存策略保留。
3. 题库 A 开启 Static Website Hosting，S3 按网站规则处理索引页和错误页。浏览器到 CloudFront 能用 HTTPS，CloudFront 到网站端点只能用 HTTP。
4. 若要求桶私有且全程加密，改用普通 S3 REST 源站，OAC 选择始终签名，桶策略只允许指定分配读取，CloudFront 配默认根对象 index.html。

**原选 → 正解　D → A**　D 的 Beanstalk 要维护底层计算资源，且仅图片经 CDN。B 的 Nginx、C 的 Apache ASG 都没有必要。题库 A 最后一句容易读反，域名应指向 CloudFront，CloudFront 的源站才指向 S3。

<details>
<summary>变式自测 · 换成私有 REST 源站后，访问 /docs/ 会自动返回 /docs/index.html 吗？</summary>

不会。CloudFront 默认根对象处理根路径。子目录需要显式文件路径或重写规则。网站端点才提供目录索引语义。

</details>

[跨题串讲 · 私有文件从登录、上传到全球下载](#flow2) · [回到目录](#toc) · [AWS · OAC](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-restricting-access-to-s3.html)

<a id="case8"></a>

### 08 · Q3 · Route 53 直连 S3 为什么要求同名

**架构题**　已注册 example.com，要让 www.example.com 直接打开 S3 网站。桶叫 example.com 可行吗？

**英文考点**　`registered domain` · `bucket name` · `alias record` · `website endpoint`

```mermaid
sequenceDiagram
    participant B as 浏览器
    participant D as DNS 解析器
    participant R as Route 53
    participant S as S3 网站端点
    B->>D: 查询 www.example.com
    D->>R: 查询 A 记录
    R-->>D: Alias 对应的地址
    D-->>B: 返回地址
    B->>S: HTTP GET /，Host 为 www.example.com
    S-->>B: 同名桶的索引页
```

**沿图推演**

1. 在 example.com 公有托管区建立 www 的 A Alias，目标选桶所在区域的 S3 网站端点。DNS 查询结束后，浏览器自己建立 HTTP 连接。
2. DNS 解析不会改写浏览器发出的 Host。S3 看到 www.example.com 就按这个完整名字找桶，只有 example.com 这个桶不能匹配 www。
3. 桶要启用网站托管，有索引文件并允许读取。根域和 www 都要直连时，可用另一个同名网站桶做重定向。

**原选 → 正解　B+D → A+B**　已注册域名和桶名匹配完整访问域名是两项前提。托管区没有需要与桶匹配的 Region。MX 指邮件，CORS 用于浏览器跨源访问。

<details>
<summary>变式自测 · 如果桶叫 assets-prod，必须保留这个名字并提供 HTTPS 呢？</summary>

将域名指向 CloudFront，配置匹配域名的证书和备用域名。源站可独立指定 assets-prod。CloudFront 使用的 ACM 查看器证书放在 us-east-1。

</details>

[跨题串讲 · 私有文件从登录、上传到全球下载](#flow2) · [回到目录](#toc) · [AWS · 路由到 S3](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/RoutingToS3Bucket.html)

<a id="case2"></a>

### 02 · Q4 · 同一软件包的第二次下载

**架构题**　全球 Outposts 服务器反复下载美国西部桶中的相同补丁。Transfer Acceleration 与 CDN 都用到边缘网络，差别在哪？

**英文考点**　`frequently download` · `software updates` · `edge caching` · `signed URLs`

```mermaid
sequenceDiagram
    participant A as 服务器 A
    participant B as 服务器 B
    participant C as CloudFront 同一缓存节点
    participant S as S3
    A->>C: 签名链接请求 v42.zip
    C->>S: 验签通过且缓存未命中
    S-->>C: 对象和缓存指令
    C-->>A: 返回并缓存
    B->>C: 有效签名请求同一版本
    C-->>B: 命中后直接返回
```

**沿图推演**

1. 发布系统给有权限的客户端生成限时 Signed URL。CloudFront 先验证签名和时间，即使对象已缓存也要检查访问权限。
2. 在缓存键一致、对象未过期且节点仍有副本时，下一台机器直接下载。不同地点第一次取文件仍可能回源。
3. 发布 v43 时改用新对象名，客户端请求新版本，旧缓存不会混入新版本。OAC 负责限制回源，Signed URL 负责限制下载者。

**原选 → 正解　C → D**　Transfer Acceleration 优化客户端与 S3 之间的传输路径，不提供可复用的对象缓存。A 关闭缓存，增加备用源主要解决故障。Global Accelerator 优化通往应用端点的网络路径，不能直接把桶设为端点。

<details>
<summary>变式自测 · 每天全球分支上传不同的视频素材，几乎没有重复读取呢？</summary>

优先测试 S3 Transfer Acceleration，长距离大文件还可配合 Multipart Upload。先测吞吐收益，再决定额外费用是否值得。

</details>

[跨题串讲 · 私有文件从登录、上传到全球下载](#flow2) · [回到目录](#toc) · [AWS · 传输加速](https://docs.aws.amazon.com/AmazonS3/latest/userguide/transfer-acceleration.html) · [AWS · 签名 URL](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-signed-urls.html)

<a id="case5"></a>

### 05 · Q12 · Route 53 根据什么选区域

**架构题**　交易平台规定日本用户去东京，瑞典用户去爱尔兰。如果斯德哥尔摩更快，谁来保证 DNS 仍返回爱尔兰入口？

**英文考点**　`based on country` · `compliance` · `geolocation` · `bias` · `lowest latency`

```mermaid
flowchart TD
    J["日本查询"] --> R{"Route 53 来源地区规则"}
    S["瑞典查询"] --> R
    R -->|日本记录| T["返回东京 ALB 地址"]
    R -->|瑞典记录| I["返回爱尔兰 ALB 地址"]
    R -->|未匹配| D["默认记录"]
    T --> A["东京多 AZ 实例"]
    I --> B["爱尔兰多 AZ 实例"]
```

**沿图推演**

1. 为同一域名创建日本、瑞典和默认记录。Route 53 依据解析器来源或可用的客户端子网信息估计地区。
2. 浏览器获得对应 ALB 地址后直接连接。ALB 再在区域内按监听规则和健康状态选目标。图中上半段是 DNS 选择，下半段是应用连接。
3. 若目标是强制合规，DNS 定位可能受解析器和缓存影响，还要在应用层验证访问资格。

**原选 → 正解　C → A**　CloudFront Geo Restriction 按国家允许或拒绝访问，无法单靠这项配置指定两个不同源站。Weighted 只分配 DNS 响应比例。

| 路由策略 | 怎么决定 | 英文提示 |
|---|---|---|
| Simple | 单条普通记录可带多个值，不能逐个值过滤健康状态 | single resource |
| Multivalue Answer | 可逐记录关联健康检查，最多返回 8 条健康记录 | multiple healthy IPs |
| Failover | 主记录不健康时使用备用记录 | active-passive |
| Weighted | 按相对权重返回，DNS 缓存使实际请求比例有偏差 | canary、percentage |
| Geolocation | 国家、洲或美国州的显式规则 | users from Japan |
| Geoproximity | 用户与资源的地理距离，bias 可扩大或缩小覆盖范围 | shift geographic boundaries |
| Latency | 按 AWS 的网络延迟数据选择区域 | best network performance |
| IP-based | 按预先定义的来源 CIDR 集合选择 | ISP、known IP ranges |

<details>
<summary>变式自测 · 东京希望多接一些附近用户，边界可调，但不用固定百分比？</summary>

Geoproximity 给东京正 bias。明确 90/10 用 Weighted，只求网络延迟低用 Latency。

</details>

[跨题串讲 · 一次交易请求，谁选区域、谁分流、谁换机？](#flow1) · [回到目录](#toc) · [AWS · 路由策略](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy.html) · [AWS · Simple](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy-simple.html)

## 三、网络与访问控制

<a id="case4"></a>

### 04 · Q9 · 公网堡垒机与 SSM 的连接方向

**架构题**　公司没有 VPN 或专线，需要管理私有 Windows 实例。堡垒机已有 EIP，放私有子网为什么仍然连不上？

**英文考点**　`over the Internet` · `RDP` · `corporate public IP` · `no inbound ports`

```mermaid
flowchart TD
    U["公司固定出口 IP"] -->|RDP 3389| I["IGW"]
    I --> B["公有子网 Windows 堡垒机"]
    B -->|私有 IP 新建 RDP 会话| E["私有 EC2"]
    U -->|备选 IAM 验证| S["Session Manager"]
    E -->|Agent 主动出站 443| V["Interface Endpoints"]
    V --> S
```

**沿图推演**

1. 第一跳来自互联网。堡垒机要有公网地址、公有子网的 IGW 路由和允许公司公网 CIDR 入站 TCP 3389 的安全组。仅绑定 EIP 不会创建路由。
2. 第二跳从堡垒机发起，使用 VPC 内部路由和目标私有 IP。目标安全组只允许堡垒机安全组访问 3389。端口、来源和可达路径分别检查。
3. 如果要求关闭所有管理入站端口，可改用 Session Manager 原生会话。管理员有发起会话权限，EC2 上 Agent 通过实例角色等方式获得权限并主动建立出站连接。

**原选 → 正解　B → D**　题设要求公网堡垒机，选 D。私有子网的 NAT 允许主动出站及相应回包，无法接收任意互联网 RDP。C 还开放了任意来源的 SSH。

**隔离子网排查顺序**　Agent 在运行 → 实例权限（如 AmazonSSMManagedInstanceCore）→ DNS 解析到 ssm、ssmmessages 接口端点 → 实例出站及端点安全组入站允许 443。按区域和 Agent 版本检查 ec2messages。会话日志或加密还可能需要其他服务端点。

<details>
<summary>变式自测 · 没有 IGW、NAT 和公网 IP，能否建立原生 SSM 会话？</summary>

可以。接口端点提供到 Systems Manager 的私网路径，实例无需开放入站 SSH 或 RDP。若使用端口转发访问应用，应用本身仍须监听相应端口。

</details>

[跨题串讲 · 同一台私有 EC2，四种目的地怎么走？](#flow4) · [回到目录](#toc) · [AWS · Systems Manager 端点](https://docs.aws.amazon.com/systems-manager/latest/userguide/setup-create-vpc.html)

<a id="case14"></a>

### 14 · Q8 · 公网 VPN 怎样连进私网

**架构题**　本地 SAP HANA 留在机房，AWS 应用必须用私有地址查询。题目要求找 VPC 外部需要配置的对象。

**英文考点**　`outside of the VPC` · `customer gateway` · `static Internet-routable IP` · `IPsec`

```mermaid
flowchart TD
    H["本地 SAP HANA"] <--> C["客户网关设备 公网出口"]
    C <-->|IPsec 隧道 1| V["VGW"]
    C <-->|IPsec 隧道 2| V
    V <--> R["VPC 路由表"]
    R <--> E["私有 EC2"]
```

**沿图推演**

1. 区分隧道外层和内层。传统公网预共享密钥方案用公司出口的静态公网 IP 建隧道。设备在 NAT 后时提供 NAT 的公网地址并支持 NAT 穿越。
2. AWS 侧 Customer Gateway 资源记录对端信息，本地设备实际终止隧道。AWS 端由 VGW 或 TGW 接入。两条隧道应都配置好。
3. 应用访问本地 192.168.0.0/16 时，子网路由把该网段指向 VGW。公司侧也要知道到 VPC 的回程路由，配合安全组和防火墙放行。

**原选 → 正解　C → B**　C 讨论 VPC 内部 NAT 路由，既不在题目指定的位置，也无法建立 IPsec 隧道。公网承载的是外层加密包，私有实例无需 IGW、公网 IP 或 NAT。

<details>
<summary>变式自测 · 两条隧道都连到同一台公司路由器，路由器断电后还有冗余吗？</summary>

没有客户设备级冗余。再部署独立客户网关设备和额外 VPN 连接，并考虑不同运营商。

</details>

[跨题串讲 · 同一台私有 EC2，四种目的地怎么走？](#flow4) · [回到目录](#toc) · [AWS · 客户网关](https://docs.aws.amazon.com/vpn/latest/s2svpn/your-cgw.html)

<a id="case15"></a>

### 15 · Q10 · 专线故障时备用流量走哪里

**架构题**　VPC-1 只有私有子网，VPC-2 只有公有子网。二者已对等连接。公司唯一的 DX 通往 VPC-1，备用线接到哪边才有用？

**英文考点**　`single Direct Connect` · `fault tolerance` · `private VIF` · `edge-to-edge routing`

```mermaid
flowchart TD
    O["公司机房"] -->|原 DX 和 Private VIF| V["VPC-1 的 VGW"]
    O -->|B 备用公网 VPN| V
    O -->|E 第二条独立 DX| V
    V --> A["VPC-1 私有实例"]
    O -.错误备选.-> B["VPC-2"]
    B <-->|Peering 仅两端资源互访| A
```

**沿图推演**

1. 假设原 DX 断开。先从图上删掉第一条边，再检查每一条候选路径能否到达目标私网，并确认返回路由。
2. B 让 VPN 直接接入 VPC-1，通常成本较低，但带宽和延迟可能变化。E 通过独立物理连接及 Private VIF 接入同一目标网络。不同设备、接入站点和线路降低共同故障风险。
3. 配置可用的路由通告和优先级，例如相同前缀下使 DX 主用、VPN 备用。验证主线路撤回后双向路由能收敛。仅在原线路上加 VIF 无法抵御物理断线。

**原选 → 正解　C+D → B+E**　C 的 VPN 终止在 VPC-2，Peering 不提供到 VPC-1 的中转。D/E 只写了 Region，题库默认分别接入对应 VPC。实际要查网关关联，DX Gateway 可以跨区域关联 VGW。VPN CloudHub 用于站点互联。

| 想经 Peering 使用对端的什么？ | 可行性 |
|---|---|
| EC2、RDS 私有地址、Interface Endpoint 的私网 ENI | 路由、安全规则和 DNS 满足时可达 |
| IGW、NAT、VPN、DX、S3 或 DynamoDB Gateway Endpoint | 不支持借用对端出口或网关 |
| 多个 VPC 通过一个中心共享 VPN | 改用 Transit Gateway，配置附件及双向路由 |

<details>
<summary>变式自测 · VPC-1 没有公有子网，为什么 B 仍然可用？</summary>

公网隧道由 AWS 的 VPN 网关终止。业务实例发往公司网段的内层流量通过 VGW 即可。

</details>

[跨题串讲 · 同一台私有 EC2，四种目的地怎么走？](#flow4) · [回到目录](#toc) · [AWS · Peering 限制](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-basics.html) · [AWS · DX Gateway](https://docs.aws.amazon.com/directconnect/latest/UserGuide/direct-connect-gateways-intro.html)

<a id="case13"></a>

### 13 · Q6 · 同一条 S3 请求上的三种策略

**架构题**　VPC 内多个团队共用 S3 Gateway Endpoint，只允许经过它访问桶 A 和 B。如何防止开发人员通过该端点向外部桶 C 写数据？

**英文考点**　`trusted buckets` · `through this VPC endpoint` · `least privilege` · `aws:SourceVpce`

```mermaid
flowchart TD
    R["EC2 应用角色"] -->|发起 PutObject| T["路由表命中 S3 前缀"]
    T --> E{"Endpoint Policy"}
    E -->|在允许清单| A["桶 A 或 B"]
    E -->|不允许| C["桶 C 请求被拦截"]
    A --> P{"资源和身份授权检查"}
    P -->|具备权限且无显式拒绝| S["写入成功"]
```

**沿图推演**

1. 读题时先圈定限制发生的位置。请求走这个端点时，把它可访问的目标限定为 A 和 B。图中顺序帮助排查，实际授权综合评估适用策略。
2. 列举对象时 s3:ListBucket 作用于桶 ARN。读写对象时 GetObject、PutObject 作用于对象 ARN，例如 arn:aws:s3:::bucket-a/*。按业务只开放必要动作。
3. 即使角色在别处有更多权限，通过该端点的请求仍受端点策略限制。反过来，端点允许也不会自动授予角色对应权限。

**原选 → 正解　B → C**　只改 A、B 两个桶的策略，无法约束开发者对第三方桶 C 的访问。若还存在绕开此端点的其他出口，需要额外限制。

| 英文提问方向 | 策略放在哪里 |
|---|---|
| What can this role do? | IAM identity policy，限制调用者动作和资源 |
| Which buckets through this endpoint? | Endpoint Policy，限制这一条路径上的目标 |
| Only requests from this endpoint to my bucket | Bucket Policy，使用 aws:SourceVpce，评估控制台和服务调用例外 |
| Only from a specific VPC | Bucket Policy，适用时用 aws:SourceVpc |

<details>
<summary>变式自测 · 把端点策略放行桶 B，但桶 B 对该角色显式 Deny，会怎样？</summary>

访问被拒绝。显式拒绝优先。再检查是桶策略、身份策略、SCP 还是其他适用策略造成。

</details>

[跨题串讲 · 上传成功后，图片为什么还没处理？](#flow3) · [回到目录](#toc) · [AWS · S3 端点策略](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html)

## 四、数据库与存储

<a id="case6"></a>

### 06 · Q11 · MySQL 全量迁移后持续同步

**架构题**　本地 MySQL 仍在接单。先把历史订单复制到 S3，复制期间和之后的更新都不能遗漏。如何避免每天全量导出？

**英文考点**　`full load` · `ongoing changes` · `change data capture` · `CSV` · `CA certificate`

```mermaid
flowchart TD
    M["本地 MySQL"] -->|TLS 连接| D["DMS 全量加 CDC 任务"]
    D --> F["扫描历史行"]
    D --> C["跟踪 binlog 变更"]
    F --> S["S3 初始 CSV"]
    C --> T["S3 变更 CSV"]
    S --> A["按主键与变更顺序合并"]
    T --> A
```

**沿图推演**

1. 为 MySQL 配置 DMS 所需的行级二进制日志、保留时间和读取权限。打通网络，在 DMS 源端点导入可信 CA，使用适用的 TLS 校验模式，例如 verify-full 校验服务器名称。
2. 启动 Full load + CDC。DMS 在全量阶段跟踪并缓存并发变更，随后继续读取日志。若只做 Full load，就缺少后续持续复制。
3. 例如订单 42 初始是 pending，后来改为 paid。S3 默认 CSV 中会有初始行和后续更新记录。下游若需要当前状态，应按主键和变更顺序合并，不能把所有行当成新订单。

**原选 → 正解　C → B**　DataSync 同步文件，不能理解数据库行变更。Network Firewall 不会替 DMS 创建 TLS 端点。以后采用 Aurora 和 RDS Proxy 解决的是应用连接，与眼下采集任务无关。

| 迁移对象或要求 | 选择依据 |
|---|---|
| 已有基线，只需从已知日志位置追增量 | DMS CDC only |
| 停写后一次性迁移数据库 | DMS Full load |
| 异构数据库存储过程、表结构改写 | Schema Conversion，再评估 DMS 搬运数据 |
| NFS、SMB 目录或对象同步 | DataSync |
| 服务器按原有系统整体搬迁 | Application Migration Service，MGN |

<details>
<summary>变式自测 · 为什么只计划每晚运行一次 DataSync 无法保证拿到订单的每次状态变化？</summary>

它看到的是文件与对象。即使定期导出当前表，日内多次修改也可能被覆盖。CDC 从源数据库变更日志捕获事件。

</details>

[跨题串讲 · 从本地 MySQL 迁移到 Aurora，数据怎样保住？](#flow5) · [回到目录](#toc) · [AWS · DMS 与 S3](https://docs.aws.amazon.com/dms/latest/userguide/CHAP_Target.S3.html)

<a id="case10"></a>

### 10 · Q13 · 实例、卷和快照的故障范围

**架构题**　数据库跑在 EC2，要求换实例时保留数据，并在运行中调高磁盘性能。单台实例故障和整个 AZ 故障分别怎么恢复？

**英文考点**　`off-instance storage` · `persist independently` · `live configuration changes` · `IOPS`

```mermaid
flowchart TD
    subgraph ZA["AZ-A"]
    E["原 EC2"] --- V["EBS 数据卷"]
    N["替代 EC2"] -.重新挂载.-> V
    end
    V -->|创建快照| S["区域级 EBS Snapshot"]
    subgraph ZB["AZ-B"]
    W["新 EBS 卷"] --- B["新 EC2"]
    end
    S -->|恢复| W
```

**沿图推演**

1. EBS 在卷所在 AZ 内维护冗余。实例停止时卷仍保留。终止前检查 DeleteOnTermination，特别是默认随实例删除的根卷。
2. 若只有实例故障且卷保留，先确保原实例停止写入，再将卷挂到同 AZ 替代实例。若整个 AZ 不可用，只能用已存在的可用恢复点等方式重建，不能跨 AZ 直接挂原卷。
3. Elastic Volumes 支持在兼容配置上在线增大容量、更改类型和调整 IOPS。增容后常需扩展分区及文件系统。不能直接原地缩小卷。

**原选 → 正解　C+E → C+D**　EBS 快照由 AWS 在 S3 中管理，使用 EBS API 操作。E 写成存入 RDS。常见随机 I/O 先考虑 gp3，需要高且稳定的预置 IOPS 再看 io2。大块顺序扫描考虑 st1，冷数据顺序访问考虑 sc1。

#### 延伸架构 · 复制、可用性和时间点恢复

```mermaid
flowchart TD
    W["应用写请求"] --> P["RDS 主库"]
    P -->|同步 单备用部署| S["异 AZ Standby"]
    P -->|异步| R["Read Replica"]
    Q["报表查询"] --> R
    P -->|备份和事务日志| B["历史恢复点"]
    B -->|恢复到误删前| N["独立新库"]
```

上图是传统 RDS 单备用实例部署。一个 UPDATE 可能同时进入备用库和读副本。主机故障时可切换，但误操作也会复制，因此需要独立的历史恢复点。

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

<details>
<summary>变式自测 · 报表拖慢主库，加传统 Multi-AZ standby 能否分担 SELECT？</summary>

不能。用 Read Replica 并让报表显式连接其端点，接受复制延迟。若要求读到刚提交的结果，走主库。

</details>

[跨题串讲 · 从本地 MySQL 迁移到 Aurora，数据怎样保住？](#flow5) · [回到目录](#toc) · [AWS · Elastic Volumes](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-modify-volume.html) · [AWS · 连续备份复制](https://docs.aws.amazon.com/aws-backup/latest/devguide/point-in-time-recovery-copying.html)

<a id="case12"></a>

### 12 · Q4 · DynamoDB 私网访问与跨账户备份

**架构题**　EKS Fargate 上的 GraphQL 服务使用 DAX 和 DynamoDB。既要让直接数据库调用走私网，又要在另一账户保存长期副本。

**英文考点**　`prevent public internet` · `appropriate route table` · `cross-account` · `long-term retention`

```mermaid
flowchart TD
    P["GraphQL Pod"] -->|缓存读取| X["DAX 集群"]
    X -->|未命中 由 DAX 取数| D["DynamoDB"]
    P -->|直接调用 DynamoDB API| R["子网路由表"]
    R -->|DynamoDB 前缀列表| G["Gateway Endpoint"]
    G --> D
    D --> B["账户 A 的 AWS Backup"]
    B -->|计划复制| V["账户 B 的备份保管库"]
```

**沿图推演**

1. 先分清客户端。应用访问 DAX 使用集群私网地址。DAX 缓存未命中时由服务取数，不能假设所有请求都会经过 Pod 子网的 DynamoDB 端点。
2. 对于直接 DynamoDB API 请求，把同区域 Gateway Endpoint 关联到工作负载使用的路由表。服务前缀列表比默认路由更具体，因此匹配的流量走端点，即使 DNS 仍显示公共服务地址。
3. 备份是另一条路径。启用 DynamoDB 的 AWS Backup 高级功能，在组织内配置跨账户复制、目标保管库权限及适用的密钥权限。备份计划确定频率、复制目的地和保留期限。

**原选 → 正解　C → A**　C 用 NACL 匹配域名不可行，NACL 按网段过滤，不能选路。原生按需备份也不提供题目所需的自动跨账户复制。DynamoDB 支持 Interface Endpoint，但它创建私有网卡，不能按 B 所述直接关联路由表实现。PITR 不解决长期跨账户留存。

<details>
<summary>变式自测 · 只要求找回昨天 14:03:22 误删前的数据，应该怎么做？</summary>

提前启用 DynamoDB 原生 PITR。在可恢复窗口内选误删前一秒，还原为新表，验证后补回记录。最长窗口 35 天。

</details>

[跨题串讲 · 从本地 MySQL 迁移到 Aurora，数据怎样保住？](#flow5) · [回到目录](#toc) · [AWS · Gateway Endpoint](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-ddb.html) · [AWS · 备份能力](https://docs.aws.amazon.com/aws-backup/latest/devguide/backup-feature-availability.html)

## 五、多账户身份管理

<a id="case16"></a>

### 16 · Q18 · 员工登录多个 AWS 账户的完整路径

**架构题**　公司有独立 Dev 和 Prod 账户，员工已有公司 AD 账号。怎样让同一开发组在 Dev 部署、在 Prod 只读？

**英文考点**　`consolidate existing accounts` · `existing directory` · `workforce` · `single sign-on` · `permission set`

```mermaid
flowchart TD
    O["Organizations 管理账户"] -->|邀请并接受| D["Dev 账户"]
    O -->|邀请并接受| P["Prod 账户"]
    U["员工登录访问门户"] --> I["IAM Identity Center"]
    I <-->|AD Connector| A["公司 Microsoft AD"]
    I -->|开发组分配 Developer 权限集| R["Dev 中的角色"]
    I -->|开发组分配 ReadOnly 权限集| S["Prod 中的角色"]
    D --- R
    P --- S
```

**沿图推演**

1. D 解决账户归属。在管理账户启用 Organizations 全部功能，邀请现有账户，成员接受后进入组织。此时员工还没有自动获得这些账户的权限。
2. E 解决身份来源。按选项假设公司使用自管 Microsoft AD。AD Connector 通过可达的私网连接向现有目录转发认证请求。若题干改成企业 SAML IdP，可考虑直接联合并通过 SCIM 配置用户和组。
3. 管理员配置组、目标账户和权限集的组合。Identity Center 在各目标账户中配置相应 IAM 角色。同一权限集分配给两个账户，也会分别产生对应角色。
4. 员工用公司身份登录门户，选择账户和权限集，获得该角色的临时会话。进入 Prod 后使用 Prod 角色授权范围，Dev 权限不会叠加。

**原选 → 正解　B+E → D+E**　B 引入了应用用户的临时凭证服务，遗漏了整合账户。A 把认证配置放在 Organizations。C 的 SCP 只能约束权限上限，不会替员工创建登录入口。

| 看到的英文需求 | 服务和输出 |
|---|---|
| consolidated billing、organizational units | Organizations 管理账户层级和合并账单 |
| maximum permissions、deny across an OU | SCP 约束成员账户的可用权限 |
| employees access multiple AWS accounts | Identity Center 提供员工门户和账户分配 |
| use existing on-premises Microsoft AD | AD Connector 代理现有目录认证 |
| application sign-up、JWT | Cognito User Pool 认证应用用户并发令牌 |
| temporary AWS credentials for app users | Cognito Identity Pool 将受信身份映射为角色临时凭证 |

<details>
<summary>变式自测 · 开发组在 Prod 已获管理员权限集，Prod 所在 OU 的 SCP 显式拒绝删除桶，能否删除？</summary>

受该 SCP 约束的成员账户角色不能删除。权限集授予的权限仍受组织策略约束。

</details>

[跨题串讲 · 同一个人用公司身份和应用身份，为什么权限不同？](#flow6) · [回到目录](#toc) · [AWS · Identity Center](https://docs.aws.amazon.com/singlesignon/latest/userguide/what-is.html)

## 六、跨题串讲与扩展知识

以下是根据原题和讨论构造的变式，图中新增的组件用于解释条件变化。复习时先沿实线找数据流，再看监控、身份与故障处理。

<a id="flow1"></a>

### 1 · 一次交易请求，谁选区域、谁分流、谁换机？

关联题目　[Route 53 根据什么选区域](#case5) · [读懂 gRPC 请求需要哪一层](#case9) · [ASG 扩缩容与健康检查](#case11)

**英文线索**　country of origin → Geolocation · host/path → ALB · unhealthy target → ELB health checks · maintain target → Target Tracking

```mermaid
flowchart TD
    U["日本客户端"] -->|查询域名| D["Route 53 地理位置记录"]
    D -.返回东京 ALB 地址.-> U
    U -->|HTTPS 请求| L["东京 ALB"]
    L -->|订单路径| A["订单目标组"]
    L -->|报表路径| B["报表目标组"]
    A --> X["订单 EC2 跨两个 AZ"]
    A -.目标健康信号.-> H["启用 ELB 检查的 ASG"]
    X -->|平均 CPU| M["CloudWatch"]
    M -->|目标跟踪调整期望容量| H
    H -->|启动或替换| X
```

**把三道题合成一个故障。** 日本用户必须由东京服务。开盘后交易量翻倍，一台订单服务器又开始返回 500。此时会同时发生三件事。

1. **选入口。** DNS 缓存到期后，解析器才需要重新查询。Geolocation 仍按国家选择东京。已有连接不会因为 DNS 记录改变而自动迁走。若规定数据只能在日本处理，备用目标也要符合这个约束。
2. **选健康目标。** ALB 定期请求健康检查路径。假设该路径也持续返回 500，达到失败阈值后，只要还有健康目标，ALB 就停止向坏目标分配新请求。若检查路径始终返回 200，业务接口报错未必触发摘除。
3. **补容量。** ASG 开启 ELB 健康检查后，可根据目标不健康状态替换实例。假设期望值为 4，坏了 1 台，替换只需恢复到 4 台。若其余实例也持续过载，目标跟踪可以把期望值调到 6。新实例通过目标组健康检查后才接收正常流量。

| 看到的现象 | 先查哪一层 | 为什么 |
|---|---|---|
| 用户始终拿到错误区域的入口 | Route 53 记录、默认记录、解析器来源和 TTL | 请求可能根本没到目标区域 |
| 只有一个路径失败 | ALB 规则优先级及对应目标组 | 一个域名能分到多个后端 |
| 目标已被摘除，实例还活着 | ASG 是否接收 ELB 健康信号、宽限期是否结束 | EC2 状态检查正常不保证应用正常 |
| 实例数增加却仍然慢 | 目标是否注册成功、启动时间、数据库连接数 | 增加 Web 层可能让数据库压力更高，见[数据库路径](#flow5) |

**之前追问的两个 Simple。** Route 53 Simple 一条普通记录中的多个地址不能分别做健康筛选。需要逐地址健康判断时比较 Multivalue Answer，需要主备时比较 Failover。Alias 指向支持的 AWS 资源时，还要区分 Evaluate Target Health。ASG Simple Scaling 只描述如何调整容量，组的实例健康检查仍独立运行。

<details>
<summary>推演题 · 4 台变成 3 台健康、1 台异常，CPU 仍低，应该等 300 秒才补机器吗？</summary>

不需要等 Simple Scaling 的冷却期。先确认 ASG 能看到该故障。若只有应用失败且 ASG 仅用 EC2 检查，它可能根本不会换机。若 ASG 已判定实例不健康，替换可在冷却期内进行。

</details>

[回到目录](#toc) · [AWS · DNS 健康判断](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-failover-simple-configs.html) · [AWS · ASG 健康检查](https://docs.aws.amazon.com/autoscaling/ec2/userguide/health-checks-overview.html)

<a id="flow2"></a>

### 2 · 私有文件从登录、上传到全球下载

关联题目　[静态网站的两段 HTTPS](#case1) · [同一软件包的第二次下载](#case2) · [Route 53 直连 S3 为什么要求同名](#case8)

**英文线索**　JWT · temporary AWS credentials · presigned PUT · signed cookies · Origin Access Control

```mermaid
sequenceDiagram
    participant U as 应用用户
    participant P as Cognito User Pool
    participant A as 后端 API
    participant S as 私有 S3
    participant C as CloudFront
    U->>P: 登录
    P-->>U: JWT
    U->>A: 携带令牌申请上传
    A-->>U: 授权后签发指定对象的 PUT URL
    U->>S: 直接上传文件
    U->>A: 请求下载已发布文件
    A-->>U: 返回 CloudFront 签名链接
    U->>C: HTTPS 下载
    C->>C: 校验签名和有效期
    opt 缓存未命中
        C->>S: OAC 签名回源
        S-->>C: 对象
    end
    C-->>U: 返回文件
```

**同一个桶可以有不同入口。** 假设应用内获授权的发布者上传软件包，客户登录后下载。图中上传与下载可使用不同前缀和不同权限。下载可走 CDN，上传可以直达 S3。若桶策略明确拒绝所有非 CloudFront 请求，预签名上传也会失败，应区分输入与发布资源。

| 交接点 | 得到什么 | 下一步拿它做什么 |
|---|---|---|
| 用户登录 User Pool | JWT，例如 access token | API 验证令牌以及调用者是否能操作该对象 |
| API 用自身角色生成 S3 Presigned URL | 限时、带签名的具体 S3 请求 | 浏览器按指定方法和对象键 PUT 或 GET，文件无需穿过 API |
| 另一条路：Identity Pool 信任 User Pool | 临时访问密钥、会话令牌等 | 客户端 SDK 使用临时凭证签名，在角色允许的范围内执行多次操作 |
| 应用签发 CloudFront Signed URL 或 Signed Cookies | 对 CDN 内容的访问许可 | 单文件常选 URL，一批受限文件或视频分片常选 Cookies |
| CloudFront 使用 OAC | 由 CloudFront 签名的源站请求 | S3 根据桶策略识别授权分配，缓存命中时无需回源 |

**两个容易记反的结论。** 开发者可以生成多条 S3 预签名 URL，同一条通常也能在有效期内重复使用。若要求用户在自己前缀下列举、上传和删除多个对象，Identity Pool 加范围受限的角色更自然。另一个区别是两段 HTTPS 必须分别判断，浏览器地址栏的小锁只说明浏览器这一段。

**回到原题。** 公开公司网站可以省去用户登录和下载签名，仍然保留私有源站与 OAC。Outposts 批量更新可以由企业系统分发签名链接，无需为了使用 CloudFront 额外引入 Cognito。

<details>
<summary>推演题 · 没有 OAC，只启用了 Signed URL，桶又允许公开读取。用户能绕过 CDN 吗？</summary>

能。直接访问公开对象不经过 CloudFront 验签。将发布桶设为私有，使用 S3 REST 源站、OAC 和限定分配的桶策略，并审查其他授权路径。

</details>

[回到目录](#toc) · [AWS · 预签名 URL](https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-presigned-url.html) · [AWS · 用户池与身份池的衔接](https://docs.aws.amazon.com/cognito/latest/developerguide/amazon-cognito-integrating-user-pools-with-identity-pools.html) · [AWS · 签名 URL 与 Cookies](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-choosing-signed-urls-cookies.html)

<a id="flow3"></a>

### 3 · 上传成功后，图片为什么还没处理？

关联题目　[本地和云端怎样异步协作](#case3) · [ECS 图片任务的读写顺序与角色](#case7) · [同一条 S3 请求上的三种策略](#case13)

**英文线索**　object created · fan-out · visibility timeout · dead-letter queue · backlog per task

```mermaid
flowchart TD
    A["ECS 上传任务"] -->|PutObject| I["输入桶 incoming 前缀"]
    I -->|ObjectCreated| Q["SQS Standard"]
    Q -->|Worker 主动轮询| W["ECS 转换任务"]
    W -->|GetObject 读取原图| I
    W -->|PutObject| O["输出桶"]
    W -.完成后删除消息.-> Q
    Q -->|多次失败| D["DLQ"]
    Q -.可见消息数.-> M["CloudWatch 积压指标"]
    M --> S["ECS Service Auto Scaling"]
    S -->|调整任务数| W
```

**改变原题的一步。** 原题让上传任务依次写桶、发消息。如果第一步成功、第二步前进程崩溃，桶里有图片但队列没有任务。图中改由 S3 在对象创建后发通知，去掉应用的第二次写入。通知仍可能重复或乱序，重要链路可定期核对输入与输出。

1. **交接数据。** 消息是指向对象的索引，真正的图片始终在 S3。应用主动发消息时要给上传任务 SendMessage 权限。改成 S3 通知后，队列资源策略要允许指定源桶的 S3 服务发送，并限制来源账户。
2. **保证重试。** Worker 领取消息后，用任务角色下载原图，写入结果，最后删除消息。处理要 90 秒、可见性超时只有 30 秒时，另一台 Worker 可能重复领取。应合理设置或续期，并用对象键、版本及处理参数实现幂等。
3. **隔离坏任务。** 图片损坏反复失败时，按最大接收次数转至 DLQ，告警后修复再重投。若同桶读写，限定输入前缀，避免生成缩略图又触发自身。
4. **扩对那一层。** API 很快但排队很久，先看最老消息年龄及每个运行任务的积压。增加 ECS 服务期望任务数。EC2 模式若任务一直 Pending，再看容量提供程序和底层 ASG。Fargate 由 AWS 管理计算主机。

| 条件变化 | 选择 | 关键差别 |
|---|---|---|
| 一组转换进程分工 | S3 → SQS Standard → Workers | 同队列消费者竞争任务 |
| 转换和审计各收一份且独立重试 | S3 → SNS Standard → 两条 SQS | 每个下游有自己的积压和失败处理 |
| 按事件字段筛选或需要投递到 FIFO 队列 | S3 → EventBridge → 目标 | S3 原生通知不直投 SQS FIFO。FIFO 不能修复上游已发生的乱序 |
| 完成核对后才能归档，含超时、分支和补偿 | Step Functions，或题中已有自定义 Decider 的 SWF | 编排器记录流程走到哪一步，队列只保留待处理工作 |

<details>
<summary>推演题 · 最老消息年龄一直上涨，EC2 的 CPU 只有 15%，直接按 CPU 扩容可靠吗？</summary>

不可靠。先区分消费者数量不足、权限错误和下游限流。计算任务被 I/O 阻塞时 CPU 可能很低。只有下游还有容量且增加消费者能提高完成速率时，再按每任务积压扩容。

</details>

[回到目录](#toc) · [AWS · S3 事件目标](https://docs.aws.amazon.com/AmazonS3/latest/userguide/notification-how-to-event-types-and-destinations.html) · [AWS · EventBridge 接入](https://docs.aws.amazon.com/AmazonS3/latest/userguide/enable-event-notifications-eventbridge.html)

<a id="flow4"></a>

### 4 · 同一台私有 EC2，四种目的地怎么走？

关联题目　[公网堡垒机与 SSM 的连接方向](#case4) · [公网 VPN 怎样连进私网](#case14) · [专线故障时备用流量走哪里](#case15)

**英文线索**　no public IP · outbound only · hybrid connectivity · PrivateLink · private VIF · transit VIF

```mermaid
flowchart TD
    E["私有 EC2"] -->|公司网段| V["VGW 或 TGW"]
    V -->|专线或 VPN| O["公司机房"]
    E -->|同区域服务前缀| G["Gateway Endpoint"]
    G --> B["S3 或 DynamoDB"]
    E -->|DNS 返回私有 IP| I["Interface Endpoint 的 ENI"]
    I --> S["SSM 服务"]
    E -->|其余公网 IPv4 目的地| N["公有 NAT Gateway"]
    N --> X["IGW 与互联网"]
```

**先确定目的地址，再匹配路由，最后核对是否放行。** 图中四条路径可按需保留。假设 VPC 为 10.0.0.0/16，机房为 192.168.0.0/16，EC2 没有公网 IP。

| 应用要访问的目标 | 子网路由表示例 | 还要检查 |
|---|---|---|
| 机房数据库 192.168.2.10 | 192.168.0.0/16 → VGW 或 TGW | 公司回程路由、数据库端口、防火墙 |
| 同区域 S3 公共服务地址 | 服务前缀列表 → Gateway Endpoint | 比默认路由更具体。再检查端点、角色和桶策略 |
| 解析到 10.0.2.15 的 SSM 端点 | 10.0.0.0/16 → local | Private DNS、端点 ENI 安全组入站 443、Agent 出站和实例身份 |
| 下载公网补丁 | 0.0.0.0/0 → 公有 NAT Gateway | NAT 所在公有子网还需要到 IGW 的路由 |

删掉最后一行，其他三条路径仍可工作。**没开 80/443 入站**无法解释实例为何不能主动发 HTTPS 请求。安全组有状态，允许出站请求后对应响应可以返回。NACL 无状态，要同时检查请求和回程临时端口。给实例绑定 EIP 也不会改变子网类型，判断公有子网要看是否有直接通往 IGW 的路由。

#### 再把起点移到机房

- **访问 EC2 私网地址。** 公网 VPN 的外层用客户公网地址与 AWS VPN 端点建立 IPsec，内部业务地址仍是私有地址。使用 Direct Connect 时，Private VIF 可接 VGW 或经 DX Gateway 接 VGW。多个 VPC 经 TGW 集中接入 DX 时，用 Transit VIF 接 DX Gateway，再关联 TGW。
- **访问 S3。** VPC 的 Gateway Endpoint 不能借给机房或对等 VPC 中的实例。可在具备路由的 VPC 部署 S3 Interface Endpoint，配合 DNS 让机房解析到其私有地址。若题目允许公共服务地址、要求经专线访问 AWS 公共服务，则考虑 Public VIF。使用公网地址与是否走公共互联网是两个判断。
- **管理员远程操作。** RDP 经堡垒机需要两段入站授权。SSM 原生会话由 Agent 主动连接服务，管理员向 AWS 发起会话。Interface Endpoint 是 AWS PrivateLink 在 VPC 里的私有接入点，能解决连接路径，不能替代 IAM 授权。

<details>
<summary>推演题 · 删掉 NAT 之后 SSM 仍通，S3 也通，但系统无法从公共软件仓库升级。矛盾吗？</summary>

没有矛盾。SSM 和 S3 各有服务端点，公共仓库不匹配这些路径。可恢复受控互联网出口或使用内部软件源。

</details>

[回到目录](#toc) · [AWS · Gateway Endpoints](https://docs.aws.amazon.com/vpc/latest/privatelink/gateway-endpoints.html) · [AWS · SSM 私网连接](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-getting-started-privatelink.html) · [AWS · 三种 VIF](https://docs.aws.amazon.com/directconnect/latest/UserGuide/WorkingWithVirtualInterfaces.html)

<a id="flow5"></a>

### 5 · 从本地 MySQL 迁移到 Aurora，数据怎样保住？

关联题目　[MySQL 全量迁移后持续同步](#case6) · [实例、卷和快照的故障范围](#case10) · [DynamoDB 私网访问与跨账户备份](#case12)

**英文线索**　ongoing changes · connection pooling · read scaling · automatic failover · RPO · RTO · PITR

```mermaid
flowchart TD
    M["机房 MySQL"] -->|DMS 任务一| C["S3 全量和 CDC 文件"]
    M -->|另建迁移任务并验证| W["Aurora Writer"]
    A["切换后的应用"] -->|短连接| P["RDS Proxy"]
    P -->|默认读写端点| W
    Q["报表服务"] -->|Reader Endpoint| R["Aurora Reader"]
    W --> S["跨 AZ 共享集群存储"]
    R --> S
    S -.历史保护.-> B["连续备份与快照"]
    B -->|恢复到新集群| N["校验后回补或切换"]
```

**原题只要求落地 S3。** 图中第二条迁移任务是假设后来真的要切换到 Aurora 的扩展方案。S3 里的 CSV 不会因为创建了 Aurora 就自动变成在线数据库。

1. **迁移期间。** 保持源库写入，DMS 加载历史行并跟踪 binlog。若另做数据库迁移，先准备目标结构，再核对数据、复制延迟和应用兼容性。切换时控制写入、追平最后变更、验证目标，再改应用连接。持续复制会传播误删，无法代替历史备份。
2. **运行期间。** 应用短连接很多时，RDS Proxy 尽可能复用数据库连接，减少连接风暴。它不会自动把每条 SELECT 发给 Reader。报表可显式连 Reader Endpoint；读刚提交的交易时可连 Writer，避免副本延迟。Reader Endpoint 在建立连接时分发，新建长连接池可能分布不均。
3. **发生故障。** 比较下面四种部署，先问“副本平时能不能读”，再问“故障后谁接写入”。即使自动切换，客户端仍应能重连和安全重试。

| 部署 | 数据如何跟随 | 平时承担读取 | 写端故障 |
|---|---|---|---|
| RDS Multi-AZ DB instance | 主库同步复制到另一 AZ 的备用实例 | 单备用实例不可读 | 自动切换，应用通过原数据库端点重连 |
| 常规 RDS Read Replica | 通常用引擎级异步复制 | 应用显式使用副本端点 | 通常需主动提升并调整连接，留意复制延迟 |
| RDS Multi-AZ DB cluster | 一个 Writer、两个可读实例，跨三个 AZ 半同步复制 | 两个 Reader 可读 | 自动提升合适的 Reader |
| Aurora 区域集群 | 计算实例共享跨 AZ 的集群卷 | 可添加最多 15 个 Aurora Reader | 有可用 Reader 时可提升，预置异 AZ Reader 有助于缩短中断 |

**之前问到的快照与复制。** 以常规 RDS MySQL 读副本为例，可先用快照建立基线，再持续应用源库日志。只复制一份快照只能得到当时状态。Aurora 区域内的 Reader 共享底层集群卷。跨区域读和灾备再考虑支持该场景的 RDS 跨区域读副本或 Aurora Global Database。

#### 同一笔订单，三种事故

| 事故 | 需要的能力 | 为什么其他机制不够 |
|---|---|---|
| 机器坏了，数据正确 | 高可用和自动故障切换 | 从快照重建通常更慢 |
| 14:03:22 错删订单，副本同步了删除 | 在可恢复窗口内 PITR 到误删前，在新资源校验并回补 | 恢复整个生产库会覆盖误删后的正常订单 |
| 生产账户失陷，需保留多年独立副本 | AWS Backup 计划、跨账户复制、隔离保管库，必要时 Vault Lock | 在线副本缺少保留历史，原账户内备份也可能受影响 |

**用数字区分时间。** 假设故障发生在 14:00，最后可用数据到 13:55，14:40 恢复业务。实际数据缺口为 5 分钟，中断为 40 分钟。若目标 RPO ≤ 10 分钟、RTO ≤ 30 分钟，则只满足前者。PITR 能选择某一秒，既不保证最新一秒已可恢复，也不保证一秒内完成恢复。

AWS Backup 的支持范围按服务区分。支持的 RDS 和 Aurora 可配置连续备份，复制到其他账户或区域的恢复点会转为周期性快照。DynamoDB 要任意时间点回退用原生 PITR，跨账户长期留存用 AWS Backup，跨区域在线多活考虑 Global Tables。

<details>
<summary>推演题 · 开发人员把一万行数据更新错了。同步备用库、异步副本和昨晚快照都在，先查什么？</summary>

先确认错误提交时间、可恢复时间窗口和日志链，避免盲目切换到已同步错误的副本。有 PITR 时恢复到错误前再差异回补。只有昨晚快照时，应评估今天正常变更的损失与重放来源。

</details>

[回到目录](#toc) · [AWS · RDS 读副本](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/USER_ReadRepl.html) · [AWS · Aurora 复制](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Aurora.Replication.html) · [AWS · Multi-AZ 集群](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/multi-az-db-clusters-concepts.html) · [AWS · RDS Proxy](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/rds-proxy.html) · [AWS · 连续备份副本](https://docs.aws.amazon.com/aws-backup/latest/devguide/point-in-time-recovery-copying.html)

<a id="flow6"></a>

### 6 · 同一个人用公司身份和应用身份，为什么权限不同？

关联题目　[员工登录多个 AWS 账户的完整路径](#case16)

**英文线索**　workforce SSO · assume role · temporary credentials · explicit deny · resource policy

```mermaid
flowchart TD
    U["员工身份"] -->|公司 AD| I["IAM Identity Center"]
    I -->|Dev 权限集| D["Dev 角色会话"]
    I -->|Prod 权限集| P["Prod 角色会话"]
    A["应用用户"] -->|User Pool 令牌| C["Identity Pool"]
    C --> R["应用临时角色会话"]
    D --> E{"当前请求使用哪个身份"}
    P --> E
    R --> E
    E -->|经端点时再检查端点策略| B["S3 桶和对象权限"]
```

**沿着一次读文件失败来排查。** 同一个开发者能在 Dev 读取测试图片，切换到 Prod 后读取同一份文件却返回 AccessDenied。

1. **身份认证。** 公司 AD 证明员工是谁，Identity Center 根据组和账户分配列出可选择的角色。应用端的 User Pool 则签发应用令牌。二者都能登录，但目标系统不同。
2. **领取会话。** 选择 Prod 时，当前请求使用 Prod 角色凭证。Dev 会话可能仍然有效，但其权限不会自动叠加。先用当前 CLI 配置执行 `aws sts get-caller-identity`，确认实际账户和角色。
3. **承担角色和使用角色是两次判断。** 普通跨账户 AssumeRole 中，调用方需具备承担目标角色的权限，目标角色信任策略还要信任调用方。成功后再根据目标角色会话权限判断能否调用 S3。Identity Center 的人员访问由账户分配与受管角色完成，不必为每个人手写一套跨账户角色。
4. **检查最终资源。** 若 Prod 角色直接读另一个账户的 Dev 桶，通常既要调用方允许 GetObject，又要 Dev 桶授予跨账户访问。检查对象 ARN、适用的 SCP、端点策略和显式拒绝。SSE-KMS 对象还要有对应的 KMS 解密授权。

| 错误发生的位置 | 优先检查 | 常见误判 |
|---|---|---|
| 员工能登录门户，却看不到 Prod | 用户或组、账户与权限集分配 | 给桶加权限不会让门户显示新账户 |
| 应用登录成功，浏览器没有 AWS 临时凭证 | 是否采用 Identity Pool；若用预签名 URL 则无需发凭证 | 把 JWT 当成 AWS access key |
| ECS 容器能启动，读取 S3 被拒绝 | Task Role、桶与端点策略、加密密钥 | 为登录控制台的员工或拉镜像的 Execution Role 加权限 |
| 请求超时，服务名还解析到公网地址 | 先确认是 Gateway Endpoint 还是 Interface Endpoint，再查实际路由 | Gateway Endpoint 场景出现公共服务 IP 可以是正常现象 |

<details>
<summary>推演题 · 切换到 Prod 角色后，想读 Dev 桶，一定要先退出 Prod 吗？</summary>

不一定。可以切回有权限的 Dev 会话，也可以为 Prod 角色配置受控的跨账户读取。核心是当前请求使用的身份是否获得完整授权。

</details>

[回到目录](#toc) · [AWS · 跨账户授权](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic-cross-account.html) · [AWS · Identity Center 权限集](https://docs.aws.amazon.com/singlesignon/latest/userguide/permissionsetsconcept.html)

## 综合复测 · 换一个条件再判断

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

## 考前速查与原选项对照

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
