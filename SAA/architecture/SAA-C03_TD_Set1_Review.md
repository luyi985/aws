# AWS SAA-C03｜Set 1 架构复习手册

从一笔请求开始，沿途看清谁做决定、状态存在哪里、一个环节成功后下一个环节为什么仍会失败。正文按系统运行顺序组织。后面的题号、变式和资料来源只用于自测与核对。

## 全景｜一辆车从上架到售出

假设我们经营一个车辆交易网站。用户看图片、搜索车辆、提交订单。卖车时既要从在售列表移除车辆，又要通知下游。用这个例子串联独立知识点。它是复习用的假设系统，原场景中的医疗数据、Windows 迁移、机器学习训练等约束会单独说明。

```mermaid
flowchart TD
    U[浏览器] -->|媒体请求| C[CloudFront]
    C -->|缓存未命中| S[私有 S3]
    U -->|提交订单| L[关联 WAF 的 ALB]
    L --> A[多 AZ 应用实例]
    A -->|事务写入| D[Aurora Writer]
    A -->|查询| R[只读副本池]
    D -.->|提交后转发| Q[SQS]
    Q -->|消费者拉取后处理| W[下游服务]
```

这里省略了数据库到队列之间的转发程序，第四章会展开。图中最值得区分的四种状态如下。

|状态|谁保存|丢失或过期意味着什么|
|---|---|---|
|车辆图片|S3 保存原件，CloudFront 保存缓存副本|缓存过期可回源，源对象被删除后缓存仍可能短暂可见|
|登录资格|应用判断会员状态，边缘验证签名|数据库中取消会员不一定立刻撤销已签出的 Cookie，要设计有效期|
|交易事实|数据库事务|支付请求超时不代表事务回滚，重试前按业务键查结果|
|待处理工作|队列保存消息，消费者保存处理结果|数据库提交不代表消息已发送，消息已收到也不代表处理完成|

**阅读顺序**　① 入口和容量 → ② 私网路径 → ③ 存储 → ④ 事件和一致性 → ⑤ 数据库 → ⑥ 身份和授权 → ⑦ 边缘访问 → ⑧ 加密和审计 → ⑨ 综合故障推演。每章都可以独立阅读。

## 1｜流量来了，谁接请求，谁补机器？

```mermaid
flowchart TD
    B[浏览器] -->|HTTPS| L[ALB Listener]
    L -->|按路径选择| T[Target Group]
    T -->|健康目标| A[AZ A 实例]
    T -->|健康目标| Z[AZ B 实例]
    M[CloudWatch 指标] -.-> P[扩缩策略]
    P -.->|调整期望数量| G[ASG]
    G -.->|启动或终止| A
    G -.->|启动或终止| Z
    T -.->|启用 ELB 健康检查后| G
```

浏览器先解析域名，随后直接向 ALB 发请求。Listener 决定 `/orders` 走哪个目标组，目标组健康检查决定正常情况下哪些实例接流量。ASG 持有 min、desired、max 三个容量值，并设法使实际容量接近期望值。DNS 不转发这笔订单，ALB 也不直接创建 EC2。

**三个故障看起来都像网站慢。**

- 一台实例应用进程挂了，EC2 本身仍正常。ALB 可以将它移出健康目标集合。若 ASG 只检查 EC2，可能一直保留它。启用 ELB 健康检查后，ASG 才能依据该信号替换目标。所有目标都不健康时 ALB 可能继续向不健康目标转发，不能把健康检查当作绝对隔离。
- 所有实例都健康，但请求量翻倍。需要提高 desired capacity。替换一台健康实例并不会增加总处理能力。
- 实例 CPU 只有 15%，订单仍超时。若线程都在等数据库连接，继续扩容会增加连接压力。对比 ALB TargetResponseTime、应用连接池等待时间和数据库负载，再选指标。

### 五种扩缩机制如何选择

|策略|谁决定加减多少|适合的负载与题眼|容易忽略的限制|
|---|---|---|---|
|Simple Scaling|一次告警执行一个固定动作，然后等待 cooldown|单一阈值、固定步长|突发负载期间下一步动作可能等得太久|
|Step Scaling|依据超过阈值的幅度选档|例如 CPU 超 70% 加 1，超 90% 加 3|团队要维护分档，预热中的容量也影响判断|
|Target Tracking|服务围绕目标指标自动调节容量|maintain average、avoid over-provisioning|指标应随容量增加而下降，例如每目标请求数|
|Scheduled Scaling|到时间修改容量参数|开盘、发售、固定办公时间|流量临时提前或延后时需动态策略兜底|
|Predictive Scaling|依据历史周期预测并提前扩容|重复周期、启动耗时|新业务没有稳定历史时预测价值较低，通常结合动态缩容|

用数字推一次。4 台平均 CPU 24%，总负载约 0.96 台满负荷。假设流量稳定且均摊，减至 3 台后约 32%，减至 2 台后约 48%。目标为 50% 时，2 台从利用率看可行。但若必须在丢失一个 AZ 后立刻还有 2 台，容量下限必须先体现这个要求。**指标告诉你平均需要多少，故障预算决定你最少保留多少。**

|计时器|保护哪个阶段|配置不当的症状|
|---|---|---|
|Health check grace period|新实例启动初期，ASG 暂缓依据特定健康失败替换|应用还在初始化就反复重建|
|Instance warmup|新容量投入后，避免扩缩算法过早使用不稳定指标|新实例刚起来就触发不合理的下一轮动作|
|Cooldown|主要在 Simple Scaling 后留出观察时间|固定调整连续触发，或等待太久|
|Deregistration delay|目标注销时给在途请求留时间|长请求在缩容时中断，或实例退出过慢|

### 缩容和故障恢复的先后顺序

假设三个区分布为 3、2、2。默认策略先在有合格候选且实例最多的区缩容，以保持区间平衡。再按启动配置、模板版本等判断，仍并列才考虑进一步条件。实例缩容保护、混合实例策略会影响结果。仅凭某台 CPU 最低或启动最早，无法确定它先走。

若两个区各 1 台，丢一个区后只剩 1 台。ASG 能补回第 2 台，但这需要时间。要立刻保有 2 台，可三区各 1 或两区各 2。若峰值必须一直保有 6 台，三区均分且不等补机时需各 3 台。**跨 AZ 提供故障隔离，额外容量提供故障后的吞吐量。**

## 2｜私有子网为什么能访问 S3，却不能下载补丁？

```mermaid
flowchart TD
    E[私有 EC2] --> R[所在子网路由表]
    R -->|S3 前缀| S[S3 Gateway Endpoint]
    R -->|DynamoDB 前缀| D[DynamoDB Gateway Endpoint]
    R -->|其他公网 IPv4| N[本区公有 NAT Gateway]
    N --> P[公有子网路由表]
    P --> I[Internet Gateway]
    I --> X[补丁站点]
```

**按一次请求的实际目的地址推演。** 实例请求同区 S3，DNS 可能正常返回 AWS 服务的公共地址。路由表中 S3 前缀列表比默认路由更具体，因此流量走 Gateway Endpoint。公网地址本身不能证明流量走了 Internet。DynamoDB 需要自己的端点及路由关联。

|实际查哪张表|目的地|下一跳|
|---|---|---|
|私有 A|同区 S3 / DynamoDB 的服务前缀|各自的 Gateway Endpoint|
|私有 A|0.0.0.0/0|NAT A|
|私有 B|0.0.0.0/0|NAT B|
|公有 A、B|0.0.0.0/0|IGW|

公网补丁站点不命中服务前缀。私有实例先到本区公有 NAT，转换源地址后经 IGW 出网，返回流量沿已建立的映射回来。外部不能借此主动向这台私有实例发起新连接。

**为什么创建两台 NAT 仍会单点故障？** 如果两区私有子网仍共用一张默认路由指向 NAT A，NAT B 建好了也没流量。对于这里的分区 NAT 设计，要让两张私有表分别指向本区 NAT。改公有表无法改变实例第一跳。代价是增加网关小时费用，收益是减少跨区依赖和跨区流量。

**端点不是权限。** Gateway Endpoint 通过路由匹配服务。Interface Endpoint 在子网中提供私有网卡，通常结合 Private DNS 和安全组，适用于 Secrets Manager 等服务。两种路径都不会自动授予读取权限。连接超时查 DNS、路由、安全组及 NACL，出现明确的 AccessDenied 再查角色、端点策略、桶策略和 KMS。

## 3｜存储选型先看程序怎样读写，再看性能

```mermaid
flowchart TD
    A[现有程序怎样访问数据] -->|磁盘或 LUN| B[块存储]
    A -->|路径和目录| F[共享文件]
    A -->|Bucket 和 Key| O[S3 对象]
    B --> E[EBS 或 iSCSI]
    F --> N[Linux NFS 或 Windows SMB]
    F --> L[并行训练 Lustre]
```

### 同一个上传动作，为什么扩容后文件消失了？

用户把照片传到 EC2 A 的本地目录，下一次 GET 被 ALB 发给 B。若文件只存在 A 的 EBS 上，B 看不到。EBS 在停止实例后通常能保留数据，但“数据还在”和“另一台主机能访问”是两个问题。实例终止时还要看 DeleteOnTermination。

|使用方式|合适的服务|为什么能解决问题|
|---|---|---|
|一台 EC2 需要低延迟持久磁盘|EBS|块设备在一个 AZ 内使用，文件系统由操作系统管理。部分卷的 Multi-Attach 也有同区和并发写协调限制|
|临时排序、可重建缓存|Instance Store|本地盘可快，重启通常保留，停止、终止或底层主机损坏可丢失|
|多台 Linux 主机共享路径、权限和目录|Regional EFS|多台实例经 NFS 访问同一文件系统，适合保留 POSIX 文件访问方式|
|Windows 文件共享、AD、SMB|FSx for Windows File Server|保留共享盘与 Windows 权限管理方式|
|Windows 主机跨区要求块设备|Multi-AZ FSx for NetApp ONTAP + iSCSI|主机见到 LUN，操作系统按块使用。多主机并发写仍需集群文件系统或协调机制|
|大量训练节点并行读取数据|FSx for Lustre + S3|Lustre 承担活动数据集的并行访问，S3 保存可复用数据与结果|
|可改成直接按对象上传下载|S3|实例不再保存唯一副本，扩缩和替换机器不改变对象位置|

**POSIX 到底约束了什么？** 应用会按路径打开文件、遍历目录，并依据用户 ID、组 ID 和权限位判定访问。如果只把文件搬进桶，原有的 `open("/uploads/a.jpg")` 并不会自动变成 GetObject。是否能改应用，决定了共享文件和对象存储谁更适合。

```mermaid
flowchart TD
    A[EC2 A] -->|NFS 2049| MA[挂载点 A]
    B[EC2 B] -->|NFS 2049| MB[挂载点 B]
    MA --> F[同一个 Regional EFS]
    MB --> F
```

使用文件系统 DNS 名时，为每个使用它的 AZ 建挂载点。挂载点安全组允许来自应用安全组的 TCP 2049。如果 A 正常、B 超时，先查 B 区挂载点和安全组。如果 B 能挂载却无法写目录，检查 UID/GID、权限位、访问点和启用的 IAM 授权。重复建第二个文件系统反而会分裂数据。

### 数据从海外进入、被计算、最后归档

每个气象站有约 500 GB 数据和高速 Internet。**Transfer Acceleration** 缩短跨洲公网传输路径，客户端需使用加速端点，先实测收益。**Multipart Upload** 把一个大对象分片并行发送，失败只重传分片，完成后由 S3 组装。500 GB 是站点总量，若全是小文件则更应关注文件级并发。未完成的分片会持续占用存储，可用 AbortIncompleteMultipartUpload 清理。

如果任务变成每天同步 NAS 的变化并校验，DataSync 的任务调度、增量传输和校验更有价值。若长期需要专线，再评估 Direct Connect 的建设周期与费用。

训练时把热数据导入或按需加载到 Lustre，计算结束确认结果已导出到 S3，再释放临时资源。归档层按恢复时限选择。毫秒读取考虑 Glacier Instant Retrieval，允许先恢复再读可比较 Flexible Retrieval 与 Deep Archive。取回费用、最低计费存储期和恢复时间都影响成本。

**备份有两条独立路径。** EC2 上的 EBS 快照由 EBS 管理，可用来还原卷。应用另行生成的备份文件才是你能在自己 S3 桶里用 Lifecycle 管理的对象。若要求满 30 天后归档，就在备份对象前缀上配置转换规则。不能因为快照底层使用 S3，就试图在自己的桶里找到它。

## 4｜事件从哪里产生，谁负责送达，失败后能否重来？

先区分三种需求。**路由**决定交给谁，**缓冲**决定下游什么时候处理，**广播**决定多少团队各得一份。一个系统可能同时需要这三种能力。

### 4.1 上传新图片，立即启动一个容器处理

```mermaid
sequenceDiagram
    participant U as 上传者
    participant S as S3
    participant E as EventBridge
    participant C as ECS
    participant F as Fargate 任务
    U->>S: PUT images/car42.jpg
    S-->>U: 对象写入成功
    S-->>E: Object Created 事件
    E->>C: RunTask 并传递桶与键
    C-->>E: 返回任务信息
    C->>F: 调度任务
    F->>S: GetObject 读取原图
    F->>S: PutObject 写入缩略图
```

1. 桶开启 EventBridge 集成。规则匹配 bucket、对象前缀和事件类型。若只要普通 PUT，还要区分 CopyObject 和完成分片上传等其他创建原因。
2. 规则目标配置集群、任务定义、子网与安全组。通过输入转换或容器参数把 bucket/key 传给程序。事件只描述对象，图片本体仍在 S3。
3. EventBridge 调用角色需要启动任务并传递指定角色的权限。ECS **execution role** 供平台拉镜像和写日志。**task role** 给业务代码读原图、写缩略图。镜像成功启动不代表业务有 GetObject 权限。
4. 规则触发独立 RunTask。若原先 ECS Service 的 desired count 为 1，任务运行时可能看见两个任务，但 Service 的期望值仍是 1。若需求明确要求调整常驻 worker 数量，应用 Service Auto Scaling。
5. 缩略图写 `thumbnails/`，规则只收 `images/`，否则生成结果会触发自身。用对象版本或业务 ID 做幂等键，避免覆盖同名新文件时误判。

**故障分界**　规则无匹配先查事件模式。匹配后调用失败看 FailedInvocations、目标角色与投递 DLQ。任务已创建又停止则查看 ECS stoppedReason、退出码、网络和日志。EventBridge 目标投递成功不证明容器业务成功，业务失败要单独安排补偿。

### 4.2 两个团队都要收到，为什么放两个消费者还会漏？

```mermaid
flowchart TD
    S[S3 创建或删除] --> T[SNS Standard]
    T -->|独立副本| Q1[开发 SQS]
    T -->|独立副本| Q2[运维 SQS]
    Q1 -->|开发服务拉取| W1[开发处理]
    Q2 -->|运维服务拉取| W2[运维处理]
    Q2 -.->|超过接收次数| D[运维 DLQ]
```

一个队列中的消息被开发服务取走后，进入 visibility timeout。处理成功并删除后，运维服务不会再获得这条消息。两组消费者适合分工，无法保证各得一份。用 SNS 把消息分别投给两个订阅队列，开发已处理时运维仍可以独立积压和重试。

S3 要获得向主题发布的权限，两个队列要各自允许该主题 SendMessage。只有运维队列空时，先看订阅过滤和队列策略。运维队列有消息但越来越旧时，检查消费者错误、并发和下游容量。

**一次失败的时间线。** 假设可见性超时 30 秒，处理耗时 45 秒。第 0 秒 A 拉取，第 30 秒消息可能再次可见，B 可能接到同一工作。第 45 秒 A 才完成。解决方法包括把超时调到合理范围、长任务续期、业务写入使用唯一键，以及成功后再删消息。DLQ 收集反复失败的工作，不能自动消除重复副作用。

|组合|关键机制|适用边界|
|---|---|---|
|S3 原生通知 → SQS|简单前缀、后缀和事件类型过滤，消费者拉取|直接通知不支持 SQS FIFO，重叠过滤规则还可能冲突|
|S3 → SNS → 多个 SQS|一次发布，每个订阅独立投递|每个团队需要一份并有独立重试节奏|
|S3 → EventBridge → 目标|按事件结构匹配，可直接调用 ECS 等目标|匹配规则本身不控制数据库并发|
|SQS → Lambda|事件源映射轮询队列并批量调用函数|按批次处理，部分失败响应可以减少成功消息重复处理|
|SQS → ECS 或 EC2 worker|应用用 SDK 长轮询并删除已完成消息|可限制 worker 数量。ALB 接收 HTTP 请求，不替 worker 拉 SQS|

把第一章容量控制接进来。若队列积压 600 条、10 个 worker，每个 worker 平均每秒完成 2 条，无新消息时约 30 秒清空。目标 15 秒则需约 20 个 worker。若数据库上限只允许 12 个，盲目扩到 20 会把积压转成数据库超时。可以按每个运行中 worker 的积压量调节容量，同时观察最老消息年龄，明确最大并发和零实例时的启动策略。

### 4.3 数据库变化为何不能统一用 RDS Event Subscription？

```mermaid
flowchart TD
    D[DynamoDB 写入] --> S[Streams 变更记录]
    S -->|事件源映射轮询| L[Lambda 筛选作者]
    L --> N[SNS 邮件订阅]
    A[Aurora MySQL 删除行] --> T[触发器读取 OLD]
    T -->|原生函数调用| F[Lambda]
    F --> Q[SQS]
    R[RDS 实例故障或维护] --> E[RDS 事件订阅]
    E --> O[管理员通知]
```

**关注作者。** 用户表开启 Streams，按是否需要前后值选择记录视图。Lambda 的事件源映射读取记录并调用函数。函数判断是否为需要通知的修改，再按作者查询关注关系或选择相应主题。不要把所有用户的所有修改广播给所有订阅人。自建 KCL 消费者也能做，但要维护进程和进度。IteratorAge 上升意味着函数落后于变更产生速度。

**卖车。** 对 Aurora MySQL，可以在删除触发器里取 `OLD.vehicle_id`，经原生函数调用 Lambda 写 SQS。实例维护或切换事件不会携带被删除的车辆行。这里有两个独立风险：事务最后回滚但消息已发出，或事务已提交但外部发送失败。

**如果售出和通知不能脱节，用 Transactional Outbox。**

```mermaid
sequenceDiagram
    participant A as 应用
    participant D as 业务数据库
    participant P as 转发程序
    participant Q as SQS
    participant W as 消费者
    A->>D: 同一事务更新车辆并插入 outbox 事件
    D-->>A: COMMIT
    P->>D: 读取已提交且待发送的事件
    P->>Q: SendMessage 携带 eventId
    Q-->>P: 已接收
    P->>D: 标记已发送
    W->>Q: ReceiveMessage
    W->>W: 根据 eventId 去重并完成业务
    W->>Q: DeleteMessage
```

事务回滚时业务变更和 outbox 行一起消失。发送失败时该行仍待发送。最容易漏掉的窗口是 **SQS 已接收，转发程序还没标记就崩溃**。重启后可能重发，因此消费者仍需幂等。若去重记录与业务结果在同一数据库，尽量在同一事务提交。外部支付等副作用还需下游接受幂等键。可靠性提升的代价是维护转发、积压监控、清理和重放。

### 4.4 改一个条件，整条处理顺序都要换

医疗处方要求在任何持久化之前完成匿名化，连中间队列和临时桶都包括。以上“先存原件再异步处理”的方案在第一步就违规。

```mermaid
flowchart TD
    A[数据源] --> B[同步接入]
    B --> C[内存中匿名化和校验]
    C -->|通过| D[DynamoDB]
    C -->|失败| F[拒绝并记录脱敏错误]
    D -->|需要回放时| E[已匿名化的变更流]
```

可以由 API Gateway 同步调用 Lambda。检查请求日志、追踪字段、异常堆栈、临时文件、日志采样与失败目的地，防止原文绕过主流程。可逆加密仍保留可还原的原文。匿名化标准还要考虑多个字段组合是否能重新识别人。若接入端失败，由源端按约定重试，不能偷偷用原文队列换取可靠性。

## 5｜数据库的三个决定，迁移、故障接管、读写分流

### 5.1 先确定哪些东西不能改

```mermaid
flowchart TD
    W[原 Windows .NET] -->|部署应用包| B[Beanstalk 多 AZ 环境]
    B -->|应用连接| R[RDS for Oracle 主库]
    O[现有 Oracle] -->|全量和可选 CDC| M[DMS]
    M --> R
    R -->|同步复制| S[其他 AZ 的备用库]
```

原系统是 Windows .NET 和 Oracle。目标是减少改造、提高可用性、减少管理。保留应用运行时，使用负载均衡的多区 Elastic Beanstalk 环境。保留 Oracle 引擎，迁到支持相应版本和功能的 RDS for Oracle Multi-AZ。应用环境和数据库最好独立管理生命周期，避免重建环境影响持久数据。

1. 迁移前核对版本、许可证、选件、存储过程和 OS 依赖。准备 schema、用户和授权，不能假定 DMS 自动搬齐全部依赖。
2. DMS 做全量搬迁。若要缩短停写，配置源库日志和 CDC 继续追增量。
3. 切换时冻结旧写入、确认追平、核验关键行数与业务金额，换连接配置，让连接池重建并验证新写入。切换后产生新数据再回退，需要设计反向同步或对账。
4. 同区域备用库解决主库故障。迁移任务不会代替故障接管。MGN 整机搬迁适合强依赖主机的场景，但保留了数据库补丁、备份和高可用的运维责任。

### 5.2 一个数据库为什么需要多种 Endpoint？

下面改为 Aurora 场景。原 Oracle 系统只有在另做引擎迁移后才能使用这些能力。

```mermaid
flowchart TD
    A[订单写连接池] --> W[Cluster Endpoint] --> P[当前 Writer]
    B[在线查询连接池] --> H[生产 Custom Endpoint] --> R1[高规格读副本组]
    C[报表连接池] --> L[报表 Custom Endpoint] --> R2[低规格读副本组]
```

|入口|连接指向哪里|什么时候用|
|---|---|---|
|Cluster / Writer Endpoint|当前主写实例|INSERT、UPDATE、DDL、需要刚写完就准确读到的查询|
|Reader Endpoint|通常分配到读副本，无副本时可能连到主库|读副本可互换、无业务隔离要求|
|Custom Endpoint|管理员选定的实例集合|让在线查询和内部报表走不同规格的实例，显式维护成员和角色规则|
|Instance Endpoint|指定实例|单机诊断，应用自己承担固定目标变化的影响|

**为什么一个 Reader Endpoint 不够？** 假设 2 台大副本和 2 台小副本，在线请求和报表共用连接池。Reader Endpoint 分配的是新连接，不会读 SQL 再分配执行资源。同一条长连接上的 100 条 SQL 仍落到同一实例。即使建了两个 Custom Endpoint，应用仍须建立独立连接池并按用途选池。两组副本还共享集群存储，隔离不是绝对的。

**故障时谁接手？** 主库不可用时，Aurora 可提升合格副本。Writer Endpoint 随之指向新主库，旧 TCP 连接不会自动迁移，连接池需丢弃失效连接并重新解析。检查自定义端点成员是否仍符合用途。订单提交后如果连接断开，先按订单号查询提交结果再重试。

**三种常见误判**　传统 RDS Multi-AZ DB instance 的 standby 负责接管，不给应用分担读；Multi-AZ DB cluster 的可读实例是另一种部署。Read Replica 通常异步，适合扩读，可能出现复制延迟。备份或 PITR 用于恢复误删，因为正常复制也会把错误写入复制过去。

## 6｜同一位员工，为什么能登录控制台，却读不了文件？

```mermaid
sequenceDiagram
    participant U as 员工
    participant I as 企业身份提供方
    participant T as AWS STS
    participant S as Amazon S3
    participant K as AWS KMS
    U->>I: 用企业身份登录
    I-->>U: 返回身份断言
    U->>T: 使用断言申请角色会话
    T-->>U: 临时访问密钥和会话令牌
    U->>S: 用会话凭证签名 GetObject
    S->>K: SSE-KMS 对象需要解密授权
    K-->>S: 授权后返回可用的数据密钥
    S-->>U: 返回对象
```

这是联合身份的一种简化路径，浏览器的控制台登录流程也可由代理完成。把“有权限”拆成四次判断。

1. **认证 Authentication**。AD 保存员工和组。AD Connector 把目录请求转给现有 AD，适合复用已有用户。Simple AD 是独立目录。AWS Managed Microsoft AD 提供托管的 Microsoft AD，可按需求建立信任。AD 是目录，LDAP 是查询和访问目录的协议。
2. **谁可取得角色**。信任策略指定受信主体及条件，STS 签发带有效期的 Access Key、Secret Key、Session Token。AssumeRole 成功后用新凭证发出的请求按角色会话评估，原开发者权限不会叠加。原凭证若仍有效，客户端可以切回。
3. **角色会话能做什么**。身份策略、资源策略、会话限制、权限边界及适用的 SCP 共同影响结果。显式 Deny 优先。SCP 设上限，不给账号中的角色直接授予权限。跨账号通常还需资源侧信任或授权。
4. **资源还有什么约束**。桶可要求请求来自指定 VPC Endpoint，使用客户管理 KMS 密钥的对象还需相应密钥授权。能看见对象名、能下载对象、能解密内容是不同判断。

### 1200 人共享一个桶，怎样做到每人只进自己的目录？

假设可信 IdP 把不可由员工随意修改的 `employeeId` 传为角色会话标签。员工 42 的对象位于 `home/42/`。以下示例只展示列目录和读写对象，不含删除、密钥和额外控制台权限。

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "s3:ListBucket",
      "Resource": "arn:aws:s3:::example-staff-docs",
      "Condition": {
        "StringLike": {
          "s3:prefix": "home/${aws:PrincipalTag/employeeId}/*"
        }
      }
    },
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject"],
      "Resource": "arn:aws:s3:::example-staff-docs/home/${aws:PrincipalTag/employeeId}/*"
    }
  ]
}
```

|使用员工 42 的会话|仅按上述授权判断|决定原因|
|---|---|---|
|列举 home/42/|允许|桶 ARN 匹配，prefix 正确|
|列举 home/43/|无授权|prefix 不匹配|
|已知 home/43/pay.pdf 的完整键，直接 GET|无授权|对象 ARN 不匹配，GET 不需要先执行 LIST|
|删除 home/42/a.txt|无授权|没有 DeleteObject|

再看原讨论的 `boracay` 策略。第一条在所有资源允许 `s3:Get*`、`s3:List*`，第二条只对 `arn:aws:s3:::boracay/*` 允许 PutObject。**第二条不会收窄第一条。** 若给前面个人目录角色再附加这类广泛读取授权，就可能失去隔离。评估时先逐条匹配 Action、Resource、Condition，再合并所有适用策略，最后检查拒绝及其他限制。

### 多账号中，员工登录和基础设施共享分别怎么做？

```mermaid
flowchart TD
    A[Organizations 账号与 OU] --> I[Identity Center 分配范围]
    G[企业目录组] --> I
    I -->|Permission Set| D[Dev 账号角色]
    I -->|Permission Set| P[Prod 账号角色]
    A --> R[RAM 共享范围]
    O[网络账号拥有的 TGW] --> R
    R --> M[成员账号可使用共享资源]
```

同一个 AD 组在 Dev 和 Prod 都被分配 ReadOnly permission set，Identity Center 会在两个目标账号分别配置相应角色。员工选 Dev 或 Prod 就取得对应的会话。Control Tower 可以帮助建立账号基线和治理控制。**想用同一个网络资源**则由所有者通过 RAM 把支持的 TGW、Resolver 规则或许可证配置共享给账号或 OU。使用方仍须具备相应 IAM 权限。TGW 还需 attachment、路由和安全规则，Resolver 规则需关联 VPC。看到共享资源不证明网络已通。

### 数据库连接也有独立的认证层

|问题|RDS MySQL 的 IAM DB Authentication|Redis 长期密码场景|
|---|---|---|
|凭证来源|EC2 实例角色取得临时凭证，据此生成数据库登录令牌|客户端安全获取 AUTH token 或相应用户密码|
|服务端前提|启用 IAM DB 认证，配置数据库用户和认证插件，角色获 rds-db:connect|配置支持的 AUTH 或 RBAC 用户，并启用相应传输加密|
|连接过程|对正确主机、端口、用户名签发令牌，经 TLS 作为密码登录|先建立 TLS，再 AUTH，再执行获准的 MULTI、EXEC 等命令|
|常见误判|只绑角色不会改变 MySQL 认证方式。令牌通常 15 分钟内用于新连接，已建连接不因此准点断开|支持 IAM 的版本也可使用短期令牌，但与 long-lived password 约束不同|

连接超时先排查安全组、DNS 和路由。认证失败再看用户名、时钟、令牌、证书与服务端配置。认证成功后查询被拒绝，查数据库 GRANT 或 Redis ACL。不要为了修 SQL 权限去放开网络。

## 7｜会员媒体、登录延迟与恶意流量

```mermaid
sequenceDiagram
    participant U as 浏览器
    participant A as 会员应用
    participant C as CloudFront
    participant S as 私有 S3
    U->>A: 登录并请求会员内容
    A->>A: 校验订阅并使用私钥签名
    A-->>U: Set-Cookie
    U->>C: GET 视频分片并携带 Cookie
    C->>C: 可信公钥验签并检查资源与有效期
    alt 授权且缓存命中
        C-->>U: 返回缓存
    else 授权但缓存未命中
        C->>S: OAC 签名回源
        S-->>C: 返回对象
        C-->>U: 返回并按策略缓存
    else 签名无效或已过期
        C-->>U: 403
    end
```

**前门和后门各管一段。** Signed Cookies 让浏览器使用原来的多个 URL 访问会员资源，特别适合 HLS 清单和许多分片。Signed URL 适合只分享一个文件。CloudFront 通过可信密钥组验签，私钥留在签发端。OAC 让私有 S3 REST 源站验证 CloudFront 请求，桶策略可限定具体 distribution。若桶仍公开，访问者可以绕开会员检查。S3 Website Endpoint 是自定义源，不能直接套用这条 OAC 私有访问路径。

|需求|控制点|不解决什么|
|---|---|---|
|防第三方长期盗链|短时签名 + 私有源站|Referer 可伪造，签名有效期内也可能被持有者转发|
|只授权单个 S3 操作|S3 Presigned URL|客户端直接访问 S3，不经过 CloudFront 会员策略|
|保护表单中某些敏感字段|Field-Level Encryption|不判断谁是会员|
|缓存命中前校验自定义令牌|Viewer Request 阶段的边缘逻辑|无法让依赖远端数据库的密码验证凭空变快|

**为什么历史资料会提到 RTMP？** RTMP 是流媒体协议。这里讨论的是浏览器通过 HTTP 获取媒体对象，授权粒度是文件或路径。旧式 RTMP distribution 不能当作现在这条 HLS 分发路径的必需组件。

### 504 不等于缓存太短

CloudFront 的 Viewer Request 发生在查缓存前；Origin Request 通常只在需要回源时发生；Origin Response 处理源响应；Viewer Response 在适用时处理返回给用户的响应。若鉴权必须覆盖缓存命中，只把判断放在 Origin Request 会漏掉命中路径。

把首页拆成三个请求看。`GET /logo.png` 可增加合理 TTL。`GET /media/42.ts` 如果主源 504，配置了对应失败状态码的 Origin Group 可尝试备用源，前提是备用源有相同内容和访问权限。`POST /login` 不在 CloudFront 源站故障转移支持的 GET、HEAD、OPTIONS 内。应查应用 P95、数据库连接等待和源站网络。延长静态缓存不能补救 POST 超时，也不要共享缓存用户私有登录响应。

### IP 一直变，怎样避免误伤正常用户？

对关联 ALB 或 CloudFront 的 WAF，先用 Count 看登录路径、请求方法、来源分布和频率。用 scope-down 限定受保护路径，再按业务可用的聚合键设置 rate-based rule。大量分布式低频请求可能绕过单 IP 限速，考虑 Challenge、Bot Control 或应用层身份限制。共享 NAT 后有大量正常用户时，单 IP 阈值过低又会误伤。先看阻断样本和正常登录成功率再收紧规则。SQL 注入规则、DDoS 防护和会员签名处理的是不同威胁。

## 8｜同样写着 secure，究竟要保护哪份数据？

```mermaid
flowchart TD
    A[敏感值] -->|外部保存| S[Secrets Manager]
    A -->|Kubernetes Secret| K[EKS API Server]
    K -->|数据密钥加密| E[etcd 密文]
    M[KMS 密钥] -.->|保护数据密钥| K
    S -->|按角色取密| L[应用运行时]
    E -->|经 API 授权读取| L
```

**信封加密 Envelope Encryption。** 服务用数据密钥加密实际数据，再用 KMS 密钥保护数据密钥，保存密文与加密后的数据密钥。授权读取时才获得可用的数据密钥。这样大数据的加解密可以在服务侧完成。密钥权限被移除后，依赖新解密操作的读取可能失败；已在进程中解密的值不会自动消失。

- **EKS**。Secret 的 Base64 是编码。要求保护 etcd 中的数据时，看 EKS 控制面的加密设置。EKS 1.28 及以上默认对 Kubernetes API 数据使用信封加密。合规若指定客户管理密钥，还要核对实际密钥。把密码另存 Secrets Manager 不会自动改写 etcd 中已有的副本。读取 Secret 的 API 权限仍由 Kubernetes RBAC 控制。
- **Lambda**。静态加密保护保存的环境变量。如果还要求能看函数配置的人也不能看到明文，可在部署前将敏感字段加密，代码用执行角色解密，限制其他人的解密权。若允许修改设计，将普通配置和 secret ARN 放环境变量，密码由函数运行时从 Secrets Manager 获取。按环境隔离角色和密钥，规划缓存与轮换。能修改函数代码的人仍可能借执行角色泄露敏感值。
- **KMS 和 CloudHSM**。需要自己控制 HSM 内不可导出的密钥材料，同时沿用 KMS API 并独立审计时，考虑 CloudHSM Custom Key Store。断开密钥存储会导致需要访问 HSM 的操作失败。断开、禁用、销毁是三种不同操作。普通 AWS managed key 不能直接迁入自己的 HSM。只有 API 审计需求时先看 CloudTrail，避免不必要的 HSM 集群、费用和可用性依赖。

### 为什么加密、版本控制和不可变保留不能互换？

设 1 月 1 日写入 `trial.csv` 的 v1，并对它设置一年 Compliance retention。2 月写同名 v2，3 月对键做普通删除，可能产生 delete marker。此时正常读取看似文件消失，但 v1 仍受保护，可以通过版本 ID 查找。若攻击者尝试永久删除受保护 v1，即使是账号 root 也不能在期限内绕过 Compliance 保留。

|机制|保护的对象|能否满足固定一年、连 root 也不能提前删除|
|---|---|---|
|Versioning|保存同名键的多个版本|单独不够，有版本删除权限仍可永久删|
|Governance|带保留期的版本|有相应旁路权限并明确请求绕过时可提前操作|
|Compliance|带固定保留期的对象版本|可以，需确认已有版本也设置了正确保留期|
|Legal Hold|对象版本上的法律保留状态|无自动到期时间，由获授权者解除|
|Backup Vault Lock|备份库中的恢复点|保护范围不同，无法替代原桶对象级保护|

若还要求“只有指定 VPC 能访问”，额外用桶策略限制来源 VPC 或端点，预先考虑控制台与服务代访问路径。不可变保留控制删除，网络条件控制请求来源，KMS 控制解密，三者不能互相替代。

### 审计时先问需要什么证据

|问题|服务|拿到的证据|
|---|---|---|
|AWS 有 SOC、PCI 等报告吗？|Artifact|AWS 发布的合规报告和协议|
|谁改了桶策略？|CloudTrail|调用身份、API、时间、请求上下文。查对象级读写须配置对应数据事件|
|过去一周哪些桶违反配置要求？|Config|配置历史与规则评估，取决于记录和规则范围|
|服务何时变慢？|CloudWatch|日志、指标、告警，取决于采集配置|
|如何在信号出现后触发处理？|EventBridge|匹配事件并投递到目标，目标执行结果需另行跟踪|
|哪些资源可能对外授权？|IAM Access Analyzer|基于策略分析访问边界，不证明实际有人访问|
|哪些 S3 对象含敏感数据？|Macie|敏感数据发现结果|
|是否存在可疑调用或异常网络活动？|GuardDuty|威胁发现|
|软件包或镜像有哪些已知漏洞？|Inspector|漏洞和适用的可达性发现|
|在哪里集中查看安全发现并调查？|Security Hub、Detective|前者汇集发现和安全态势，后者辅助关联调查|

## 9｜把各章连起来排查一次事故

**场景**　高峰期间，用户看到车辆仍在售，第二次购买却提示已售。运维还收到两封售出通知。两个症状可以同时发生，先分别取证。

```mermaid
flowchart TD
    A[按 vehicleId 和订单号查 Writer] -->|未提交| B[查事务与客户端超时]
    A -->|已提交| C[页面仍显示在售]
    A -->|已提交| D[收到重复通知]
    C --> E[比较主库与副本结果]
    C --> F[检查 CDN 和应用缓存]
    D --> G[比较 outbox 的 eventId]
    G -->|同一个 ID| H[重投或消费者重试]
    G -->|不同 ID| I[检查重复业务写入]
```

1. **先确认事实。** 使用业务主键查询 Writer，核对订单提交时间。前端超时和后台失败不能画等号。写入应有条件更新或唯一约束，避免两人同时买到。
2. **再定位旧值。** 比较 Writer、Reader、应用 API 和浏览器响应。Writer 正确、Reader 旧，查复制延迟。两者都正确但浏览器旧，查缓存键、Age 和失效时间。加大 ASG 解决不了旧缓存。
3. **独立核对重复通知。** 如果一条 eventId 发了两封，比较投递记录、SQS 接收次数、可见性超时与消费者提交时间。两个 eventId 指向同一业务动作时，查客户端重试和生产端幂等约束。
4. **最后验证修复。** 在测试环境分别模拟副本滞后、转发后未标记、处理后未删消息。期望只有一笔交易、通知副作用可去重、页面在允许的延迟内收敛。没有这些证据，不能把故障直接归因于某个服务。

**到这里已经覆盖全部架构主题。** 下方保留原有题号、误选记录和练习，按需使用。


## 附录 A｜Set 1 成绩、题目索引和变式自测

**34 / 65，52.31%。** 考前先读下表中自己最容易误选的行，点题号看推演。复测时遮住答案列，再展开每题的变式。编号按各领域独立计算。

|领域|答对|错题|正确率|
|---|---:|---:|---:|
|H · High-Performing|10/21|11|47.62%|
|S · Secure|11/22|11|50%|
|R · Resilient|12/19|7|63.16%|
|C · Cost-Optimized|1/3|2|33.33%|

**怎么安排时间**　H 和 S 合计 22/31，约 71%。成本题只有 3 道，单看百分比容易高估它的失分贡献。你之前提到题意理解不足。下面优先训练能排除干扰项的限定词，不能据此断言每道错题的心理原因。

**核对范围**　原对话 53 张图片中，12 月 20 日 23:45:15 至 23:49:10 的 11 张成绩页用于核对题干及领域内编号，后续展开页和解析页去重。20 题有答案截图，列出可见的误选项，多选题只列已确认的错误部分。另 11 题以「推导」标记，原选未知，解法按可见约束推断。题干均为转述。变式和工程提醒为复习补充。图中箭头按节点文字表达调用、数据去向或依赖，独立分支代表不同路径。

[扩缩容](#C1) · [事件与消息](#C3) · [存储](#H4) · [网络](#H21) · [数据库](#H13) · [边缘访问](#H14) · [身份与组织](#R15) · [认证和密钥](#S1) · [审计与保留](#S11) · [延伸与串讲](#extra) · [混合复测](#quiz)

<a id="index"></a>
### 题号与选型速查

|题号与场景|原选或误选部分|题解或推导|决定性条件|
|---|---|---|---|
|[C1 动态扩缩容](#C1)|Suspend and Resume|Target Tracking|over-provisioning / dynamic|
|[R10 缩容先终止谁](#R10)|未知|推导 · 先看 AZ 分布，再看终止策略|default settings / three AZs|
|[R18 跨区保底容量](#R18)|未知|推导 · 跨 AZ 的 ASG，按故障后容量定下限|at least two / scale to six|
|[C3 上传触发容器](#C3)|EventBridge 绕经 Lambda|EventBridge 直接触发 ECS RunTask|object PUT / least effort|
|[H3 两个团队收同一事件](#H3)|再配一条同类 S3 到 SQS 通知|SNS Standard 扇出到两条 SQS|created or deleted / both teams|
|[H9 关注用户动态](#H9)|KCL 和 Adapter 自建消费者|DynamoDB Streams、Lambda、SNS|follow / updates / email|
|[H20 车辆售出后转发](#H20)|RDS 事件订阅到 SNS|Aurora MySQL 触发器调用 Lambda，再写 SQS|row deleted / distributed processing|
|[H15 处方事件先匿名化](#H15)|未知|推导 · 同步处理后写 DynamoDB|before persisting / including intermediary|
|[H4 训练热数据与冷归档](#H4)|未知|推导 · FSx for Lustre 搭配 S3 分层|parallel hot storage / archive|
|[H7 CMS 多机共享上传文件](#H7)|未知|推导 · Regional EFS|POSIX / shared / Auto Scaling|
|[R9 在线卷与长期备份](#R9)|Instance Store|EBS 加 S3 生命周期转 Glacier Flexible Retrieval|persistent block / after 30 days|
|[H17 全球气象文件汇聚](#H17)|DataSync|S3 Transfer Acceleration 加 Multipart Upload|500 GB per site / one-time / fast Internet|
|[H21 私网访问两种 AWS 服务](#H21)|未知|推导 · 分别建立 S3 和 DynamoDB Gateway Endpoint|private endpoints / no public Internet|
|[R16 跨区公网出口](#R16)|修改公有子网路由指向 NAT|每区一个 Zonal NAT，改私有路由表|single NAT / AZ failure|
|[H13 Windows .NET 和 Oracle 迁移](#H13)|误选 MGN 搬 Oracle 到 EC2|Elastic Beanstalk 多 AZ 加 DMS 迁到 RDS for Oracle Multi-AZ|minimum changes / easier management / TWO|
|[R12 生产与报表分流](#R12)|两者共用 Reader Endpoint|两组 Custom Endpoints|high-capacity / reporting|
|[H14 边缘鉴权与 504](#H14)|延长 Cache-Control max-age|Lambda@Edge 加 Origin Group 故障转移|login latency / HTTP 504 / TWO|
|[S12 会员媒体访问](#S12)|Field-Level Encryption|CloudFront Signed Cookies|multiple files / unchanged URLs|
|[S14 防止图片盗链](#S14)|未知|推导 · 限制源站，签名授权访问|referrer can be spoofed|
|[S18 恶意流量 IP 经常换](#S18)|未知|推导 · ALB 关联 WAF，按请求特征限速或挑战|changing IPs / minimal impact|
|[R15 复用公司目录登录控制台](#R15)|误选 Simple AD|AD Connector 加 IAM Roles|existing AD groups / federation / TWO|
|[S10 1200 人 SSO 与个人目录](#S10)|仅第三方 SSO 加逐人 IAM User|IdP 联合身份与 STS，加角色策略|AD or LDAP / designated folder / TWO|
|[S22 逐句读 S3 Policy](#S22)|未知|推导 · 广泛 Get、List，仅特定桶对象 PutObject|Get* / List* / boracay / THREE|
|[H19 跨账号共享基础设施](#H19)|误选 Control Tower|Organizations 加 AWS RAM|TGW / Resolver rules / TWO|
|[S1 EC2 到 MySQL 的身份](#S1)|只给 EC2 IAM Role|启用 RDS IAM DB Authentication|token specific to instance profile|
|[S4 Redis 会话鉴权](#S4)|IAM 短期令牌|Redis AUTH 加传输加密|long-lived credentials / password|
|[S6 Lambda 环境变量保护](#S6)|未知|推导 · 保留环境变量时用 KMS 客户端加密并隔离解密权|cannot see plaintext / DEV to PROD|
|[R14 EKS 中的 Secret](#R14)|Secrets Manager 自动保护 etcd|EKS KMS Envelope Encryption|within etcd / encrypted|
|[S17 密钥材料和独立审计](#S17)|AWS managed key 加 CloudHSM|KMS Custom Key Store 关联 CloudHSM|non-extractable / independent audit|
|[S11 获取 AWS 审计报告](#S11)|Security Hub|AWS Artifact|compliance documents / reports|
|[S20 一年内连 root 也不能删](#S20)|未知|推导 · S3 Object Lock Compliance 模式|one year / root / object level|

<a id="C1"></a>
### C1 · 动态扩缩容

答案截图 image(20261221-000128).webp · [速查](#index)

**先圈题眼**　over-provisioning / dynamic

```mermaid
flowchart TD
    N0["请求"]
    N1["ALB"]
    N2["EC2 池"]
    N0 --> N1 --> N2
    N3["平均 CPU"]
    N4["ASG"]
    N2 --> N3 --> N4
    N4 --> N2
```

目标 50%，4 台平均 25%，负载均摊且稳定时约 2 台就够。策略观察指标再调容量，实际还受最小容量、预热和缩容保护影响。暂停进程会关掉部分能力，不能追踪目标。

**题解**　Target Tracking。　**原选或误选部分**　Suspend and Resume。


<details>
<summary>变式 · 已知每天九点开盘？</summary>

Scheduled 先补容量。Simple 每次固定调整并等待 cooldown，Step 按偏差分档，Predictive 用历史规律预测，临时尖峰仍需动态策略。

</details>

<a id="R10"></a>
### R10 · 缩容先终止谁

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　default settings / three AZs

```mermaid
flowchart TD
    N0["缩容信号"]
    N1["ASG"]
    N2["候选 AZ"]
    N3["候选实例"]
    N0 --> N1 --> N2 --> N3
    N4["ALB"]
    N5["健康实例"]
    N4 --> N5
```

先选有可终止实例且实例最多的 AZ。在普通同质组内再看过期启动配置或模板版本等，仍并列时可看距下一计费小时的时间。ALB 路径、CPU 最低、实例最老都不能单独定案。缺实例清单，无法点名。

**推导**　先看 AZ 分布，再看终止策略。　**原选或误选部分**　未知。


<details>
<summary>变式 · 最多实例的区全部有缩容保护？</summary>

从有未受保护候选的区选择。混合购买组还涉及购买比例和分配策略。

</details>

<a id="R18"></a>
### R18 · 跨区保底容量

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　at least two / scale to six

```mermaid
flowchart TD
    N0["ALB"]
    N1["AZ A"]
    N0 --> N1
    N2["AZ B"]
    N0 --> N2
    N3["AZ C"]
    N0 --> N3
    N4["ASG"]
    N4 --> N1
    N4 --> N2
    N4 --> N3
```

稳态至少 2 台、峰值扩至 6 台，常规配置 min 2、max 6。但 1+1 丢一个区就只剩 1。若必须即时仍有 2 台，三区各 1 或两区各 2，并核查实际分布。健康检查能触发补机，补机需要时间。

**推导**　跨 AZ 的 ASG，按故障后容量定下限。　**原选或误选部分**　未知。


<details>
<summary>变式 · 峰值 6 台时还要承受单区故障且不等待？</summary>

三区均分需预置 9 台，故障后剩 6。若硬上限是 6，不能同时满足。

</details>

<a id="C3"></a>
### C3 · 上传触发容器

答案截图 image(20261222-104823).webp · [速查](#index)

**先圈题眼**　object PUT / least effort

```mermaid
flowchart TD
    N0["S3"]
    N1["EventBridge 规则"]
    N2["ECS RunTask"]
    N3["Fargate 任务"]
    N0 --> N1 --> N2 --> N3
    N4["任务角色"]
    N4 --> N0
```

在桶上启用 EventBridge，匹配桶及 Object Created，若只要 PUT 再限定原因。规则角色需 RunTask、PassRole。事件传的是对象标识，任务仍要获准读文件。独立 RunTask 不会改变常驻服务的 desired count。

**题解**　EventBridge 直接触发 ECS RunTask。　**原选或误选部分**　EventBridge 绕经 Lambda。


<details>
<summary>变式 · 大量上传且数据库只能并发处理 5 个？</summary>

引入 SQS 和受控消费者，以积压调节 worker 数。检查规则失败、任务停止原因和业务幂等。

</details>

<a id="H3"></a>
### H3 · 两个团队收同一事件

答案截图 image(20261223-085035).webp · [速查](#index)

**先圈题眼**　created or deleted / both teams

```mermaid
flowchart TD
    N0["S3"]
    N1["SNS"]
    N0 --> N1
    N2["开发队列"]
    N1 --> N2
    N3["运维队列"]
    N1 --> N3
    N4["开发消费者"]
    N4 --> N2
    N5["运维消费者"]
    N5 --> N3
```

S3 向主题发布一次，SNS 主动投递到两个订阅队列，消费者各自拉取。相同事件且过滤范围重叠的通知配置会冲突。单队列两组消费者会竞争。若只有一个队列收到，检查另一订阅与队列策略。

**题解**　SNS Standard 扇出到两条 SQS。　**原选或误选部分**　再配一条同类 S3 到 SQS 通知。


<details>
<summary>变式 · 只要求任意一个 worker 处理？</summary>

一条队列即可。若要按事件字段路由，再考虑 EventBridge。

</details>

<a id="H9"></a>
### H9 · 关注用户动态

答案截图 image(20261223-090846).webp · [速查](#index)

**先圈题眼**　follow / updates / email

```mermaid
flowchart TD
    N0["用户表"]
    N1["变更流"]
    N0 --> N1
    N2["Lambda 事件源映射"]
    N2 --> N1
    N3["函数"]
    N4["SNS"]
    N5["邮件订阅者"]
    N2 --> N3 --> N4 --> N5
```

表开启 Streams，映射轮询并批量触发函数。按作者和变更类型筛选，再发布到匹配的订阅关系。KCL 能实现但需维护消费进度和进程。重试可能重复发信，用事件 ID 去重并看 IteratorAge。

**题解**　DynamoDB Streams、Lambda、SNS。　**原选或误选部分**　KCL 和 Adapter 自建消费者。


<details>
<summary>变式 · 只需要加速读取用户资料？</summary>

DAX 可缓存适合的读取，无法替代变更流。

</details>

<a id="H20"></a>
### H20 · 车辆售出后转发

答案截图 image(20261223-102814).webp · [速查](#index)

**先圈题眼**　row deleted / distributed processing

```mermaid
flowchart TD
    N0["删除行"]
    N1["触发器"]
    N2["Lambda"]
    N3["SQS"]
    N0 --> N1 --> N2 --> N3
    N4["处理器"]
    N4 --> N3
```

用 OLD 取删除前车辆 ID，经原生函数调用 Lambda。RDS 事件订阅报告实例等运行状态，拿不到删除行。核查数据库角色、网络和函数日志。题解依赖 MySQL 兼容版。

**题解**　Aurora MySQL 触发器调用 Lambda，再写 SQS。　**原选或误选部分**　RDS 事件订阅到 SNS。


<details>
<summary>变式 · 数据库回滚时绝不能对外发出已售消息？</summary>

同一事务写 outbox，提交后再转发，消费者做幂等。直接异步调用与数据库事务并不原子。

</details>

<a id="H15"></a>
### H15 · 处方事件先匿名化

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　before persisting / including intermediary

```mermaid
flowchart TD
    N0["上游"]
    N1["同步 API"]
    N2["内存脱敏"]
    N0 --> N1 --> N2
    N3["校验通过"]
    N4["DynamoDB"]
    N2 --> N3 --> N4
    N5["拒绝并记录脱敏错误"]
    N2 --> N5
```

原文进入 Kinesis、SQS、S3 或失败队列就已经持久化。可用 API Gateway 同步调用 Lambda，关闭原文日志和请求缓存，校验失败时拒绝写入。仅加密可还原，不能代替匿名化。

**推导**　同步处理后写 DynamoDB。　**原选或误选部分**　未知。


<details>
<summary>变式 · 允许保留已脱敏事件以便回放？</summary>

把 Stream 放到脱敏成功之后，仍不能放到之前。

</details>

<a id="H4"></a>
### H4 · 训练热数据与冷归档

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　parallel hot storage / archive

```mermaid
flowchart TD
    N0["S3 数据集"]
    N1["导入"]
    N2["Lustre"]
    N0 --> N1 --> N2
    N3["训练节点"]
    N3 --> N2
    N4["结果导出"]
    N5["S3 归档"]
    N3 --> N4 --> N5
```

多节点并行读训练集需要高吞吐共享文件系统。低价值数据导出并验证后，再用 S3 生命周期归档。Lustre 临时缓存不能充当唯一副本。归档对象可能要先恢复。

**推导**　FSx for Lustre 搭配 S3 分层。　**原选或误选部分**　未知。


<details>
<summary>变式 · 要求随时毫秒读取冷数据？</summary>

比较 Glacier Instant Retrieval 与 Standard-IA，排除必须先 restore 的归档层。

</details>

<a id="H7"></a>
### H7 · CMS 多机共享上传文件

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　POSIX / shared / Auto Scaling

```mermaid
flowchart TD
    N0["ALB"]
    N1["EC2 A"]
    N2["挂载点 A"]
    N3["EFS"]
    N0 --> N1 --> N2 --> N3
    N4["EC2 B"]
    N5["挂载点 B"]
    N0 --> N4 --> N5 --> N3
```

A 上传、B 读取同一路径。POSIX 涉及目录、UID/GID、权限等文件语义。单机 EBS 随实例分散，S3 对象接口也不直接提供这些语义。挂载超时查网络，挂载成功后拒绝访问查文件权限。

**推导**　Regional EFS。　**原选或误选部分**　未知。


<details>
<summary>变式 · Windows AD 与 SMB 共享？</summary>

选 FSx for Windows File Server。若是跨区 iSCSI 块设备，见 C2 扩展。

</details>

<a id="R9"></a>
### R9 · 在线卷与长期备份

答案截图 image(20261223-103525).webp · [速查](#index)

**先圈题眼**　persistent block / after 30 days

```mermaid
flowchart TD
    N0["EC2"]
    N1["EBS"]
    N2["EBS 快照"]
    N0 --> N1 --> N2
    N3["应用备份"]
    N4["S3"]
    N5["Glacier Flexible Retrieval"]
    N0 --> N3 --> N4 --> N5
```

在线卷要持久，Instance Store 在停止或终止时会丢失。题中已有 EBS 快照策略，另把备份文件存到自己的桶，满 30 天转层。EBS 托管快照无法直接套用用户桶的规则。

**题解**　EBS 加 S3 生命周期转 Glacier Flexible Retrieval。　**原选或误选部分**　Instance Store。


<details>
<summary>变式 · 只需临时排序空间，数据可重算？</summary>

Instance Store 合理。若备份必须即取，重新评估归档层恢复时间。

</details>

<a id="H17"></a>
### H17 · 全球气象文件汇聚

答案截图 image(20261223-093357).webp · [速查](#index)

**先圈题眼**　500 GB per site / one-time / fast Internet

```mermaid
flowchart TD
    N0["站点"]
    N1["并行分片"]
    N2["加速端点"]
    N3["AWS 网络"]
    N4["目标桶"]
    N0 --> N1 --> N2 --> N3 --> N4
```

每站 500 GB 是站点总量。大文件分片失败可单独重传，远距离走加速端点。两者分别解决传输路径和重试粒度。实际提速先实测，未完成分片设生命周期清理。

**题解**　S3 Transfer Acceleration 加 Multipart Upload。　**原选或误选部分**　DataSync。


<details>
<summary>变式 · 每天同步自建 NAS 的变更并校验？</summary>

DataSync 更贴合增量搬运与任务管理。

</details>

<a id="H21"></a>
### H21 · 私网访问两种 AWS 服务

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　private endpoints / no public Internet

```mermaid
flowchart TD
    N0["EC2"]
    N1["私有路由表"]
    N0 --> N1
    N2["S3 前缀列表"]
    N3["S3 网关端点"]
    N1 --> N2 --> N3
    N4["DDB 前缀列表"]
    N5["DDB 网关端点"]
    N1 --> N4 --> N5
```

同区访问关联实际子网路由表，目标前缀命中端点。具备路由后仍要 IAM、端点策略和相关资源策略放行。收到 AccessDenied 时优先核对授权。

**推导**　分别建立 S3 和 DynamoDB Gateway Endpoint。　**原选或误选部分**　未知。


<details>
<summary>变式 · 下载公网软件补丁？</summary>

这两个端点不匹配公网目的地，转到 R16。

</details>

<a id="R16"></a>
### R16 · 跨区公网出口

答案截图 image(20261223-112139).webp · [速查](#index)

**先圈题眼**　single NAT / AZ failure

```mermaid
flowchart TD
    N0["私有子网 A"]
    N1["NAT A"]
    N2["IGW"]
    N0 --> N1 --> N2
    N3["私有子网 B"]
    N4["NAT B"]
    N3 --> N4 --> N2
    N5["公网"]
    N2 --> N5
```

私有表的 0.0.0.0/0 指向本区公有 NAT，NAT 所在公有表默认路由指向 IGW。A 区故障时 B 已有独立路径。题设采用分区 NAT，代价是多份网关费用。

**题解**　每区一个 Zonal NAT，改私有路由表。　**原选或误选部分**　修改公有子网路由指向 NAT。


<details>
<summary>变式 · 两区共用同一私有路由表可以吗？</summary>

同一默认目的地无法按源子网分别选两个本区 NAT，分开关联路由表。

</details>

<a id="H13"></a>
### H13 · Windows .NET 和 Oracle 迁移

答案截图 image(20261223-091742).webp · [速查](#index)

**先圈题眼**　minimum changes / easier management / TWO

```mermaid
flowchart TD
    N0["旧 Oracle"]
    N1["DMS"]
    N2["RDS Oracle"]
    N0 --> N1 --> N2
    N3["用户"]
    N4["负载均衡"]
    N5["Windows 应用池"]
    N3 --> N4 --> N5 --> N2
```

应用沿用 .NET，Beanstalk 管部署和扩缩。数据库同引擎迁移，提前准备 schema、权限及兼容性，验证数据后切换。整机迁移仍要自管数据库和高可用。

**题解**　Elastic Beanstalk 多 AZ 加 DMS 迁到 RDS for Oracle Multi-AZ。　**原选或误选部分**　误选 MGN 搬 Oracle 到 EC2。


<details>
<summary>变式 · 依赖 RDS 不支持的 OS 插件？</summary>

重新评估自管 EC2，接受运维和容灾成本。

</details>

<a id="R12"></a>
### R12 · 生产与报表分流

答案截图 image(20261223-105727).webp · [速查](#index)

**先圈题眼**　high-capacity / reporting

```mermaid
flowchart TD
    N0["生产读"]
    N1["生产端点"]
    N2["高规格副本"]
    N0 --> N1 --> N2
    N3["报表读"]
    N4["报表端点"]
    N5["低规格副本"]
    N3 --> N4 --> N5
    N6["写入"]
    N7["集群写端点"]
    N8["Writer"]
    N6 --> N7 --> N8
```

应用按用途建立两个连接池。普通 Reader 只分配新连接，不识别 SQL 成本。Custom Endpoint 指定成员，不会把只读副本变成 Writer。若仍偏载，看长连接和端点成员。

**题解**　两组 Custom Endpoints。　**原选或误选部分**　两者共用 Reader Endpoint。


<details>
<summary>变式 · 生产流量包含 UPDATE？</summary>

写入走 Writer，不能把生产读池当通用写入口。指定单机诊断用 Instance Endpoint。

</details>

<a id="H14"></a>
### H14 · 边缘鉴权与 504

答案截图 image(20261223-092517).webp · [速查](#index)

**先圈题眼**　login latency / HTTP 504 / TWO

```mermaid
flowchart TD
    N0["浏览器"]
    N1["边缘校验"]
    N2["缓存"]
    N0 --> N1 --> N2
    N3["主源"]
    N2 --> N3
    N4["备用源"]
    N2 --> N4
```

边缘可校验已有令牌，缓存未命中才需回源。主源符合配置的 504 等失败条件时，CloudFront 对符合条件的请求尝试备用源。延长静态缓存不能修复动态鉴权超时。

**题解**　Lambda@Edge 加 Origin Group 故障转移。　**原选或误选部分**　延长 Cache-Control max-age。


<details>
<summary>变式 · 失败的是 POST 登录请求？</summary>

源站故障转移只覆盖 GET、HEAD、OPTIONS。POST 需另做应用容错，排查源站连接、超时和数据库。

</details>

<a id="S12"></a>
### S12 · 会员媒体访问

答案截图 image(20261223-115552).webp · [速查](#index)

**先圈题眼**　multiple files / unchanged URLs

```mermaid
flowchart TD
    N0["会员"]
    N1["应用"]
    N2["签发 Cookie"]
    N0 --> N1 --> N2
    N3["CloudFront"]
    N4["验证策略"]
    N0 --> N3 --> N4
    N5["私有 S3"]
    N4 --> N5
```

应用验证订阅资格后签 Cookie，浏览器请求多个匹配路径时携带。CloudFront 用可信公钥验签、时间及资源范围，缓存命中也要授权。通过 OAC 限制绕过 CDN。字段加密不判断会员资格。

**题解**　CloudFront Signed Cookies。　**原选或误选部分**　Field-Level Encryption。


<details>
<summary>变式 · 仅分享单个文件且客户端不支持 Cookie？</summary>

用 Signed URL。HLS 多分片适合 Cookie，旧 RTMP 分发不是这里的访问控制机制。

</details>

<a id="S14"></a>
### S14 · 防止图片盗链

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　referrer can be spoofed

```mermaid
flowchart TD
    N0["访客"]
    N1["授权服务"]
    N2["短效签名"]
    N0 --> N1 --> N2
    N3["CloudFront"]
    N4["私有桶"]
    N0 --> N3 --> N4
    N5["直接匿名请求"]
    N6["拒绝"]
    N5 --> N6
```

Referer 可伪造。若用 CDN，签名 URL 控制单张图并限制源站直连。若选项只提供 S3，私有桶加预签名 URL 也能限制时间。缺选项不能唯一指定产品。

**推导**　限制源站，签名授权访问。　**原选或误选部分**　未知。


<details>
<summary>变式 · 签名链接被复制？</summary>

有效期内持有者仍可能复用。缩短时效并限制签发资格，不能保证阻止合法用户另存。

</details>

<a id="S18"></a>
### S18 · 恶意流量 IP 经常换

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　changing IPs / minimal impact

```mermaid
flowchart TD
    N0["请求"]
    N1["WAF"]
    N0 --> N1
    N2["正常"]
    N3["ALB"]
    N1 --> N2 --> N3
    N4["可疑"]
    N5["挑战或阻止"]
    N1 --> N4 --> N5
```

固定 IP 黑名单易失效。先用 Count 和日志识别路径、请求特征及频率，再限定匹配范围。若每个来源都很低频，仅按 IP 聚合也会漏过。

**推导**　ALB 关联 WAF，按请求特征限速或挑战。　**原选或误选部分**　未知。


<details>
<summary>变式 · 攻击来自大量不同 IP 且只打登录接口？</summary>

按该路径缩小范围，选择合理聚合维度和 Challenge，观察合法用户误伤率。

</details>

<a id="R15"></a>
### R15 · 复用公司目录登录控制台

答案截图 image(20261223-110925).webp · [速查](#index)

**先圈题眼**　existing AD groups / federation / TWO

```mermaid
flowchart TD
    N0["员工"]
    N1["目录登录"]
    N2["AD Connector"]
    N3["公司 AD"]
    N0 --> N1 --> N2 --> N3
    N4["组到角色映射"]
    N5["临时会话"]
    N1 --> N4 --> N5
```

AD 保存员工身份和组。Connector 转发认证请求，已有组映射到角色，角色策略决定能做什么。Simple AD 新建独立目录。登录失败先看 DNS 和目录可达性，登录后拒绝再看授权。

**题解**　AD Connector 加 IAM Roles。　**原选或误选部分**　误选 Simple AD。


<details>
<summary>变式 · 跨多个账号统一分配员工权限？</summary>

考虑 IAM Identity Center，分配组、账号、permission set，在目标账号配置对应角色。

</details>

<a id="S10"></a>
### S10 · 1200 人 SSO 与个人目录

答案截图 image(20261223-114547).webp · [速查](#index)

**先圈题眼**　AD or LDAP / designated folder / TWO

```mermaid
flowchart TD
    N0["员工"]
    N1["IdP"]
    N2["STS"]
    N3["角色会话"]
    N4["S3"]
    N0 --> N1 --> N2 --> N3 --> N4
    N5["会话标签"]
    N6["前缀策略"]
    N5 --> N6 --> N4
```

登录后换临时凭证，传入可信员工标识。ListBucket 用桶 ARN 和 s3:prefix，GetObject、PutObject 用个人对象 ARN。第三方 IdP 可以参与，但单靠登录不能隔离目录。

**题解**　IdP 联合身份与 STS，加角色策略。　**原选或误选部分**　仅第三方 SSO 加逐人 IAM User。


<details>
<summary>变式 · 看不到同事列表但能读已知对象键？</summary>

只限制了 ListBucket，继续收紧对象操作范围，核查其他策略授权。

</details>

<a id="S22"></a>
### S22 · 逐句读 S3 Policy

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　Get* / List* / boracay / THREE

```mermaid
flowchart TD
    N0["请求"]
    N1["匹配 Action"]
    N2["匹配 Resource"]
    N0 --> N1 --> N2
    N3["全局 Get 和 List"]
    N2 --> N3
    N4["boracay 对象写入"]
    N2 --> N4
```

第一条资源为星号，覆盖匹配的 Get 和 List 类动作。第二条仅授予对 boracay/* 的 PutObject。本策略未授予 DeleteObject 或其他桶写入。跨账号、显式拒绝和 KMS 权限仍会影响结果。

**推导**　广泛 Get、List，仅特定桶对象 PutObject。　**原选或误选部分**　未知。


<details>
<summary>变式 · 把对象 ARN 改成桶 ARN？</summary>

PutObject 要匹配对象资源，仅写桶 ARN 不够。

</details>

<a id="H19"></a>
### H19 · 跨账号共享基础设施

答案截图 image(20261223-102348).webp · [速查](#index)

**先圈题眼**　TGW / Resolver rules / TWO

```mermaid
flowchart TD
    N0["组织"]
    N1["OU 成员"]
    N2["共享范围"]
    N0 --> N1 --> N2
    N3["资源所有者"]
    N4["RAM 共享"]
    N3 --> N4 --> N2
    N5["使用账号"]
    N2 --> N5
```

Organizations 维护账号和 OU，RAM 选择支持的资源、使用方和权限。共享 TGW 后仍需创建 attachment 和路由。Control Tower 建治理基线，不代替资源共享。

**题解**　Organizations 加 AWS RAM。　**原选或误选部分**　误选 Control Tower。


<details>
<summary>变式 · 仅需要管理员进入其他账号操作？</summary>

跨账号 AssumeRole 可满足代操作，不需要把资源共享给整个 OU。

</details>

<a id="S1"></a>
### S1 · EC2 到 MySQL 的身份

答案截图 image(20261223-113253).webp · [速查](#index)

**先圈题眼**　token specific to instance profile

```mermaid
flowchart TD
    N0["实例角色"]
    N1["临时凭证"]
    N2["生成认证令牌"]
    N0 --> N1 --> N2
    N3["应用"]
    N4["通过 TLS 连接"]
    N5["MySQL"]
    N3 --> N4 --> N5
    N2 --> N4
```

启用数据库认证、配置数据库用户插件、给角色 rds-db:connect。应用生成通常有效 15 分钟的令牌作为密码。令牌过期影响新登录，不会在第 15 分钟强拆已有会话。

**题解**　启用 RDS IAM DB Authentication。　**原选或误选部分**　只给 EC2 IAM Role。


<details>
<summary>变式 · 只要求限制哪些实例能连端口？</summary>

用安全组限制网络来源。网络通了仍须数据库认证。

</details>

<a id="S4"></a>
### S4 · Redis 会话鉴权

答案截图 image(20261223-113943).webp · [速查](#index)

**先圈题眼**　long-lived credentials / password

```mermaid
flowchart TD
    N0["客户端"]
    N1["TLS"]
    N2["Redis AUTH"]
    N0 --> N1 --> N2
    N3["通过"]
    N4["MULTI 与 EXEC"]
    N2 --> N3 --> N4
    N5["失败"]
    N6["拒绝"]
    N2 --> N5 --> N6
```

连接先建立加密通道，再用 AUTH token 验证。静态加密保护磁盘，不执行命令鉴权。IAM 认证在受支持版本也可用，但令牌是短期的。

**题解**　Redis AUTH 加传输加密。　**原选或误选部分**　IAM 短期令牌。


<details>
<summary>变式 · 要求按用户隔离命令和键？</summary>

用 Redis ACL 与 ElastiCache RBAC。认证与细粒度命令授权分别配置。

</details>

<a id="S6"></a>
### S6 · Lambda 环境变量保护

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　cannot see plaintext / DEV to PROD

```mermaid
flowchart TD
    N0["部署端"]
    N1["加密"]
    N2["环境变量密文"]
    N0 --> N1 --> N2
    N3["函数角色"]
    N4["KMS 解密"]
    N5["运行时使用"]
    N3 --> N4 --> N5
```

默认静态加密不能保证有读取配置权限者看不到明文。只给对应环境的执行角色解密权，限制改代码和传角色，否则仍可间接泄露。日志不能打印密钥。

**推导**　保留环境变量时用 KMS 客户端加密并隔离解密权。　**原选或误选部分**　未知。


<details>
<summary>变式 · 允许改为运行时取密且要轮换？</summary>

Secrets Manager 保存敏感值，环境变量只放 secret ARN。题面未展开，需按选项区分。

</details>

<a id="R14"></a>
### R14 · EKS 中的 Secret

答案截图 image(20261223-110446).webp · [速查](#index)

**先圈题眼**　within etcd / encrypted

```mermaid
flowchart TD
    N0["Secret"]
    N1["API Server"]
    N2["数据密钥加密"]
    N3["etcd"]
    N0 --> N1 --> N2 --> N3
    N4["KMS"]
    N5["保护数据密钥"]
    N4 --> N5
```

Base64 只是编码。外部存密不会自动重写已存的 Kubernetes Secret。EKS 1.28 及以上默认对 API 数据做信封加密，合规要求自管密钥时再核查 CMK。

**题解**　EKS KMS Envelope Encryption。　**原选或误选部分**　Secrets Manager 自动保护 etcd。


<details>
<summary>变式 · 谁能通过 API 读取解密后的 Secret？</summary>

看 Kubernetes RBAC。静态加密无法阻止已获准的读取者。

</details>

<a id="S17"></a>
### S17 · 密钥材料和独立审计

答案截图 image(20261223-120323).webp · [速查](#index)

**先圈题眼**　non-extractable / independent audit

```mermaid
flowchart TD
    N0["应用"]
    N1["KMS"]
    N2["自定义密钥存储"]
    N3["CloudHSM"]
    N0 --> N1 --> N2 --> N3
    N4["HSM 审计日志"]
    N3 --> N4
```

应用仍用 KMS 接口，客户管理的 HSM 保存不可导出的材料并提供独立审计。断开存储会阻断依赖它的加密操作，断开与销毁材料含义不同。不能把 AWS managed key 搬入自己的 HSM。

**题解**　KMS Custom Key Store 关联 CloudHSM。　**原选或误选部分**　AWS managed key 加 CloudHSM。


<details>
<summary>变式 · 只要求审计谁调用了 KMS API？</summary>

先用 CloudTrail，无需仅为 API 审计承担 HSM 运维。

</details>

<a id="S11"></a>
### S11 · 获取 AWS 审计报告

答案截图 image(20261223-115231).webp · [速查](#index)

**先圈题眼**　compliance documents / reports

```mermaid
flowchart TD
    N0["审计人员"]
    N1["Artifact"]
    N2["下载 SOC 等报告"]
    N0 --> N1 --> N2
    N3["安全团队"]
    N4["Security Hub"]
    N5["查看发现"]
    N3 --> N4 --> N5
```

题目索要 AWS 已出具的合规材料。Security Hub 汇总安全发现，Inspector 找漏洞，Config 核查资源配置。报告不能证明你自己的每个桶配置正确。

**题解**　AWS Artifact。　**原选或误选部分**　Security Hub。


<details>
<summary>变式 · 要追查谁修改了桶策略？</summary>

用 CloudTrail 查 PutBucketPolicy 等管理事件。

</details>

<a id="S20"></a>
### S20 · 一年内连 root 也不能删

题干推导 · 选项未展开 · [速查](#index)

**先圈题眼**　one year / root / object level

```mermaid
flowchart TD
    N0["写入"]
    N1["对象版本"]
    N2["一年保留"]
    N0 --> N1 --> N2
    N3["删除该版本"]
    N4["保留期校验"]
    N5["拒绝"]
    N3 --> N4 --> N5
```

对需要保护的版本应用保留期。Compliance 期间不能提前缩短或永久删除。相同键可写入新版本，也可能出现删除标记，旧受保护版本仍在。仅启用 Versioning 不够。

**推导**　S3 Object Lock Compliance 模式。　**原选或误选部分**　未知。


<details>
<summary>变式 · 允许特权人员提前解除？</summary>

用 Governance 并严格限制 bypass 权限。Legal Hold 没有固定到期日。

</details>

<a id="extra"></a>
### 延伸讨论与跨题串讲

#### C2 · 答对后值得保留的 Windows 块存储题

Windows 交易系统跨 AZ，需要 low-latency **block storage**。截图选中 FSx for NetApp ONTAP Multi-AZ，通过 iSCSI 暴露 LUN。Windows 只提示操作系统，决定选型的是块协议。普通 EBS 受 AZ 限制，FSx for Windows 提供 SMB 文件共享。多主机写同一 LUN 还需集群感知的访问协调。
```mermaid
flowchart TD
    A[Windows 主机 A] -->|iSCSI| L[ONTAP LUN]
    B[Windows 主机 B] -->|iSCSI| L
    L --> M[Multi-AZ 存储]
```

#### H7 延伸 · EFS 新实例挂载失败

独立练习图未计入 31 题。使用 Regional EFS 的文件系统 DNS 名时，在每个使用它的 AZ 建 mount target。挂载点安全组允许来自应用安全组的 TCP 2049。原题 EC2 已允许全部出站。先查 DNS 是否解析到本区挂载点，再查 NFS 连通性，最后查 UID/GID、目录权限及所用 IAM 配置。一个 AZ 的挂载点不等于一个独立文件系统。[回到 H7](#H7)

#### 三组端到端决策

|从哪一步开始|传递的内容|下一步如何使用|条件改变时的处理|
|---|---|---|---|
|[C3](#C3) 上传对象 → [H3](#H3) 多方订阅|桶、键、版本等事件元数据|任务读取对象，队列让各团队独立消费|若加入 [H15](#H15) 的原文不得落盘要求，必须在上传前脱敏，事后触发已经太晚|
|[R15](#R15) 目录 → [S10](#S10) 联合身份 → [S22](#S22) 策略|员工身份、组和可信属性|角色会话携带标识，策略限定个人前缀|加上 [H21](#H21) 的私网路由也不会自动获得对象权限。列目录成功仍可能读文件失败|
|[H13](#H13) 迁移 → [R12](#R12) 分流 → [H20](#H20) 行变化|引擎决定后续可用能力|保留 Oracle 时不能照搬 Aurora 端点。Aurora PostgreSQL 分流也不能直接用 Aurora MySQL 原生函数|先确认数据库引擎，再选连接入口和业务事件机制。不要把三道题拼成一个部署|

<a id="quiz"></a>
### 混合复测

<details>
<summary>① S3 一次上传，开发收到了、运维没收到。第一步查哪里？</summary>

先确认是不是两组消费者在抢同一队列。若已用 SNS 扇出，查运维订阅、过滤规则、队列策略与投递失败指标。开发收到说明发布路径至少对该消息成功过。[H3](#H3)

</details>

<details>
<summary>② 登录正常，能列出自己的前缀，却能下载同事给出的对象键。改 IdP 还是改策略？</summary>

先核对 GetObject 的资源范围。ListBucket 的前缀条件没有自动约束对象读取。再查其他策略是否宽放。[S10](#S10) · [S22](#S22)

</details>

<details>
<summary>③ 两个 AZ 都能读 S3，只有 B 区下载公网补丁失败。能排除路由问题吗？</summary>

不能。S3 可命中网关端点的前缀路由。查 B 区实际私有表的默认路由、NAT 状态和公有表的 IGW 路由。[H21](#H21) · [R16](#R16)

</details>

<details>
<summary>④ 已开版本控制并加密，能否保证 root 一年内无法永久删除某版本？</summary>

不能。确认目标版本具有 Compliance retention 及正确的到期时间。加密、版本控制与不可变保留各管不同问题。[S20](#S20)

</details>

## 附录 B｜AWS 参考资料（选读）

- C1 · [动态扩缩容](https://docs.aws.amazon.com/autoscaling/ec2/userguide/as-scale-based-on-demand.html)
- R10 · [缩容先终止谁](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-termination-policies.html)
- R18 · [跨区保底容量](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-availability-zone-balanced.html)
- C3 · [上传触发容器](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/CWE_IAM_role.html)
- H3 · [两个团队收同一事件](https://docs.aws.amazon.com/AmazonS3/latest/userguide/EventNotifications.html)
- H9 · [关注用户动态](https://docs.aws.amazon.com/amazondynamodb/latest/developerguide/HowItWorks.CoreComponents.html)
- H20 · [车辆售出后转发](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/AuroraMySQL.Integrating.Lambda.html)
- H15 · [处方事件先匿名化](https://docs.aws.amazon.com/apigateway/latest/developerguide/getting-started-with-lambda-integration.html)
- H4 · [训练热数据与冷归档](https://docs.aws.amazon.com/fsx/latest/LustreGuide/fsx-data-repositories.html)
- H7 · [CMS 多机共享上传文件](https://docs.aws.amazon.com/efs/latest/ug/accessing-fs.html)
- R9 · [在线卷与长期备份](https://docs.aws.amazon.com/AmazonS3/latest/userguide/storage-class-intro.html)
- H17 · [全球气象文件汇聚](https://docs.aws.amazon.com/AmazonS3/latest/userguide/transfer-acceleration-getting-started.html)
- H21 · [私网访问两种 AWS 服务](https://docs.aws.amazon.com/vpc/latest/privatelink/gateway-endpoints.html)
- R16 · [跨区公网出口](https://docs.aws.amazon.com/us_us/vpc/latest/userguide/vpc-nat-gateway.html)
- H13 · [Windows .NET 和 Oracle 迁移](https://docs.aws.amazon.com/prescriptive-guidance/latest/replatform-oracle-database-options/high-availability.html)
- R12 · [生产与报表分流](https://docs.aws.amazon.com/AmazonRDS/latest/AuroraUserGuide/Aurora.Endpoints.Custom.html)
- H14 · [边缘鉴权与 504](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/disaster-recovery-resiliency.html)
- S12 · [会员媒体访问](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-choosing-signed-urls-cookies.html)
- S14 · [防止图片盗链](https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-presigned-url.html)
- S18 · [恶意流量 IP 经常换](https://docs.aws.amazon.com/waf/latest/developerguide/waf-rule-scope-down-statements.html)
- R15 · [复用公司目录登录控制台](https://docs.aws.amazon.com/directoryservice/latest/admin-guide/ad_connector_manage_apps_services.html)
- S10 · [1200 人 SSO 与个人目录](https://docs.aws.amazon.com/AmazonS3/latest/userguide/security_iam_service-with-iam.html)
- S22 · [逐句读 S3 Policy](https://docs.aws.amazon.com/AmazonS3/latest/userguide/security_iam_service-with-iam.html)
- H19 · [跨账号共享基础设施](https://docs.aws.amazon.com/ram/latest/userguide/getting-started-sharing.html)
- S1 · [EC2 到 MySQL 的身份](https://docs.aws.amazon.com/AmazonRDS/latest/UserGuide/UsingWithRDS.IAMDBAuth.html)
- S4 · [Redis 会话鉴权](https://docs.aws.amazon.com/AmazonElastiCache/latest/dg/auth-iam.html)
- S6 · [Lambda 环境变量保护](https://docs.aws.amazon.com/lambda/latest/dg/configuration-envvars-encryption.html)
- R14 · [EKS 中的 Secret](https://docs.aws.amazon.com/us_en/eks/latest/userguide/envelope-encryption.html)
- S17 · [密钥材料和独立审计](https://docs.aws.amazon.com/kms/latest/developerguide/keystore-cloudhsm.html)
- S11 · [获取 AWS 审计报告](https://docs.aws.amazon.com/artifact/latest/ug/what-is-aws-artifact.html?icmpid=docs_artifact_console)
- S20 · [一年内连 root 也不能删](https://docs.aws.amazon.com/us_en/AmazonS3/latest/userguide/object-lock-managing.html)
- C2 · [跨区块存储](https://docs.aws.amazon.com/us_en/fsx/latest/ONTAPGuide/what-is-fsx-ontap.html)
