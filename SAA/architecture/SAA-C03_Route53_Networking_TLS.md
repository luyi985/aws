# AWS SAA-C03 — Route 53, Networking & TLS

> 复习目标：通过架构图理解 DNS、网络连通、服务级连接、全球流量分配和传输加密的关系，而不是孤立记忆 AWS 产品。
>
> 整理日期：2026-12-17。范围：Route 53 专题讨论及其延伸知识；不是完整 SAA-C03 Networking 考纲。近期新增功能单独标注，不假定已进入正式考试题库。

## 目录

- [1. 全局心智模型](#1-全局心智模型)
- [2. DNS 与自定义域名](#2-dns-与自定义域名)
- [3. Multi-Region 与 Routing Policies](#3-multi-region-与-routing-policies)
- [4. Health Check 与 Failover](#4-health-check-与-failover)
- [5. Multi-VPC DNS](#5-multi-vpc-dns)
- [6. Hybrid DNS](#6-hybrid-dns)
- [7. Peering、TGW、PrivateLink](#7-peeringtgwprivatelink)
- [8. VPC Endpoint 与 NAT Gateway](#8-vpc-endpoint-与-nat-gateway)
- [9. Centralized Endpoint](#9-centralized-endpoint)
- [10. TLS、ACM 与 HTTPS](#10-tlsacm-与-https)
- [11. 全球入口选型](#11-全球入口选型)
- [12. SAA 关键词与主动回忆](#12-saa-关键词与主动回忆)

## 1. 全局心智模型

| 层次 | 要解决的问题 | AWS 服务 |
|---|---|---|
| DNS | 目标 IP 是什么？ | Route 53, Hosted Zone, VPC Resolver |
| Network | 如何到达目标 IP？ | VPC Peering, Transit Gateway, VPN, Direct Connect |
| Service connectivity | 如何私有访问指定服务？ | PrivateLink, VPC Endpoint |
| Traffic distribution | 选择哪个 Region、哪个后端？ | Route 53 Routing Policy, CloudFront, Global Accelerator, ELB |
| Security | 如何保护传输并认证端点？ | TLS, ACM, Security Group, IAM |

```mermaid
flowchart TD
    C[Client] -->|DNS query| D[DNS Resolver]
    D --> Z[Route 53 Hosted Zone]
    Z -->|Record answer| D
    D -->|IP address| C
    C -->|Application traffic| N[Network path]
    N --> E[Service endpoint or load balancer]
    E --> B[Backend application]
    A[ACM or other certificate source] -.->|Certificate configuration| E
```

这是职责分层，不代表每个请求都必须经过所有服务。

**四条独立判断：DNS 解析成功 ≠ 网络连通 ≠ 有权限访问 ≠ TLS 加密。**

## 2. DNS 与自定义域名

### 2.1 DNS Record 类型

| 类型 | 配置值 / 结果 | Zone Apex | 典型场景 |
|---|---|---|---|
| A | IPv4 | 支持 | EC2 Elastic IP、固定 IPv4 |
| AAAA | IPv6 | 支持 | IPv6 服务 |
| CNAME | 另一个 DNS 名称 | 不支持 | 子域名指向外部 SaaS、其他域名 |
| A / AAAA Alias | 支持的 AWS 资源或同一 Hosted Zone 中兼容的记录；对相应查询返回 IP | 支持（满足目标限制） | ALB、NLB、CloudFront、API Gateway |
| NS | 权威 DNS 服务器 | 支持 | DNS 委托 |
| SOA | DNS Zone 的权威信息 | 支持 | 区域管理、负缓存等 |

Alias 是 Route 53 扩展属性，不是独立标准 DNS 类型。支持的 AWS 资源目标发生 IP 变化时无需手动维护 IP；指向 AWS 资源的 Alias 查询免 Route 53 查询费。不是所有 Alias 查询都免费，Hosted Zone 本身仍可能收费。普通 A/CNAME 可以配置 TTL；Alias 指向 AWS 资源时使用目标的 TTL。

```mermaid
flowchart LR
    A[api.example.com] -->|A record| IP[Fixed IPv4]
    B[shop.example.com] -->|CNAME| X[vendor.example.net]
    X --> Y[Resolved IP]
    C[example.com] -->|A Alias| L[ALB target]
    L --> Q[Current ALB IPs returned by DNS]
```

### 2.2 自定义域名绑定 ALB

```mermaid
flowchart TD
    C[Browser]
    R[Route 53 Public Hosted Zone]
    A[ALB HTTPS listener 443]
    M[ACM certificate]
    E[EC2 target]
    C -.->|DNS query| R
    R -.->|A Alias returns ALB IP| C
    M -.->|DNS validation CNAME| R
    M -.->|Attach certificate| A
    C -->|HTTPS| A
    A -->|HTTP or HTTPS| E
```

配置：

1. 购买或控制域名；如果由第三方注册，按需将 NS 委托至 Route 53 的权威服务器。
2. 创建 Public Hosted Zone。
3. 在 ALB 所在 Region 申请 ACM Certificate，通过公开 DNS CNAME 完成验证。
4. 在 ALB 创建 HTTPS Listener，绑定证书，配置 Target Group。
5. 创建 A Alias 指向 ALB；可配置 HTTP:80 重定向至 HTTPS:443。

**ACM 验证 CNAME 与业务 A Alias 是不同记录。** 前者证明域名控制权，后者解析服务地址。HTTPS 连接不会经过 Route 53。

### 2.3 自定义域名绑定 API Gateway

```mermaid
flowchart TD
    C[Client]
    D[Route 53 A Alias]
    M[ACM certificate]
    G[API Gateway custom domain]
    P[API mapping to API and stage]
    L[Lambda or other integration]
    C -.->|DNS| D
    D -.->|Endpoint IP| C
    M -.-> G
    C -->|HTTPS| G
    G --> P
    P --> L
```

Regional API Gateway 使用同 Region ACM 证书；Edge-Optimized REST API 使用 us-east-1 证书。DNS 不能代替 Custom Domain、证书或 API Mapping。

参考：[Alias vs CNAME](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resource-record-sets-choosing-alias-non-alias.html) · [ELB DNS](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-to-elb-load-balancer.html) · [API Gateway DNS](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-to-api-gateway.html) · [Regional custom domain](https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-regional-api-custom-domain-create.html)

## 3. Multi-Region 与 Routing Policies

```mermaid
flowchart TD
    U[Global users]
    R[Route 53 - same name, two Alias records]
    U -.->|DNS query| R
    R -.->|Policy and health select regional address| U
    subgraph S[Region Sydney]
        A[ALB] --> E[EC2 Auto Scaling]
    end
    subgraph T[Region Tokyo]
        B[ALB] --> F[EC2 Auto Scaling]
    end
    U -->|HTTPS to selected Region| A
    U -->|Alternative HTTPS destination| B
```

示例：一个 Public Hosted Zone，两条同名同类型 A Alias，分别指向 Sydney 和 Tokyo ALB；根据所选 Routing Policy 配置对应参数，并开启适用的 Evaluate Target Health。

| Routing Policy | 决策依据 | 考试场景 |
|---|---|---|
| Simple | 单一逻辑资源，可含多个值 | 基础 DNS |
| Weighted | 相对权重 | Canary、90/10 DNS 分配 |
| Latency | AWS 网络延迟数据 | 全球用户低延迟 |
| Failover | Primary / Secondary 健康状态 | Active-Passive DR |
| Geolocation | 用户地区 | 国家、洲、内容本地化 |
| Geoproximity | 地理距离与 Bias | 扩大或缩小服务区域 |
| Multivalue Answer | 最多 8 条健康记录 | DNS 层粗略负载分担 |
| IP-based | 来源 IP 网段映射 | 自定义网络来源路由 |
| AZ-affinity | DNS 查询来源 AZ | 同 AZ 优先，减少跨 AZ 流量 |

### 3.1 Weighted vs Geoproximity

Weighted：选择记录的概率约为 weight / sum(weights)，假设记录都健康。这不是精确的 HTTP 请求比例，因为 DNS 缓存与连接复用会影响实际流量。

Geoproximity：比较各资源的调整后地理距离。

`Biased distance = Actual distance × (1 − Bias / 100)`

| 示例 | Server A | Server B | 选择 |
|---|---:|---:|---|
| 实际距离 | 150 km | 100 km | B |
| A Bias +50，B Bias 0 | 75 km | 100 km | A |

**Weighted 改比例；Geoproximity 改地理服务边界；Geolocation 按地区分类；Latency 按网络延迟选择。**

### 3.2 Simple vs Multivalue

- Simple A Record 可以有多个 IP，但不逐个根据健康状态筛选这些值。
- Multivalue 可对每个记录关联 Health Check，最多返回 8 个健康记录。
- 如果所有记录均不健康，Multivalue 仍可能返回最多 8 个不健康记录。
- Multivalue 不是 ALB 的替代品。

### 3.3 AZ-affinity（新增功能，2026-11-20）

VPC Resolver 将查询来源的 AZ 信息提供给 Route 53，优先匹配已配置、健康且最具体的位置记录。

```mermaid
flowchart TD
    Q[DNS query from EC2 via VPC Resolver] --> Z{Matching healthy AZ record?}
    Z -->|Yes| A[Return AZ-specific endpoint]
    Z -->|No| G[Zone Group]
    G --> R[Region]
    R --> P[Partition]
    P --> F[Global fallback]
```

图中回退位置只有在相应记录已配置且没有更具体健康匹配时才会尝试。应使用 AZ ID，而非可能跨账号映射不同的 AZ Name。普通互联网查询仅匹配 Global 记录。需要预先设置回退记录和健康检查；不负责自动发现服务。AZ-affinity 是 DNS 选择，不能保证 ALB 的后端转发也留在同一 AZ。

参考：[Routing Policies](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy.html) · [Geoproximity](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy-geoproximity.html) · [Multivalue](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy-multivalue.html) · [AZ-affinity](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy-azaffinity.html)

## 4. Health Check 与 Failover

| 检查方式 | 作用 |
|---|---|
| Endpoint | HTTP / HTTPS / TCP 检查 |
| Calculated | 聚合多个健康检查 |
| CloudWatch-based | 依据 Alarm 所对应的监控数据 |
| Private Endpoint | 从 VPC 内 Health Check Source 主动检查私有端点（2026-11-19 新增） |
| Evaluate Target Health | Alias 继承支持的目标资源健康状态，例如 ELB Target Group |

- Endpoint Health Check 标准间隔 30 秒、快速间隔 10 秒，失败阈值可配置（默认 3）。
- Route 53 后台检查，不是收到 DNS 请求时才检查。
- ALB 检查 Target；Route 53 依据适用健康信息选择 DNS 目标。
- ALB 某一个 EC2 不健康，不一定导致整个 ALB 被判定不健康；应结合其各 Target Group 健康情况。

```mermaid
sequenceDiagram
    participant C as Client / DNS cache
    participant R as Route 53
    participant P as Primary Region
    participant S as Secondary Region
    C->>R: DNS query
    R-->>C: Primary IP, TTL
    C->>P: HTTPS
    Note over P: Primary becomes unhealthy
    Note over R: Health status changes
    C->>P: Cached address may still be used
    C->>R: New query after cache refresh
    R-->>C: Secondary IP
    C->>S: New connection
```

Failover 总时间不能简单等同于 TTL 或健康检查间隔；还包括检测、缓存、客户端重连和应用恢复时间。对于普通关联 Health Check 的记录，AWS 建议 TTL 60 秒或更低。

### DR 关键边界

- Route 53：选择健康的 DNS 目标。
- ALB：在 Region 内转发到可用 Target。
- DynamoDB Global Tables / Aurora Global Database / RDS Cross-Region Replica：分别提供对应的数据复制能力。
- DNS 不会自动完成数据库升主、解决数据冲突或保证 RPO/RTO。

参考：[Health checking](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-failover-determining-health-of-endpoints.html) · [Active-active and active-passive](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/dns-failover-types.html) · [Private endpoint health checks](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/health-checks-private-endpoints.html)

## 5. Multi-VPC DNS

### 5.1 Public vs Private Hosted Zone

- Public Hosted Zone：公开 DNS 命名空间，需要有效委托才能通过公网权威 DNS 查询。
- Private Hosted Zone：向关联的 VPC 提供私有 DNS；不要求购买专门的域名。
- Split-view DNS：内外部可以使用相同名称，但返回不同地址。
- VPC Resolver 默认存在，示例 CIDR 10.0.0.0/16 的 AmazonProvidedDNS 地址为 10.0.0.2（主 IPv4 CIDR 起始 + 2）。
- VPC DNS 属性需要符合 Private Hosted Zone / Private DNS 的要求。
- 如果匹配的 Private Hosted Zone 缺少查询名称，默认不回退至 Public DNS；2026-11 新功能允许对符合条件的 NXDOMAIN 显式开启回退，不适用于所有无记录情况。

### 5.2 共享 Private Hosted Zone + Internal ALB

```mermaid
flowchart TD
    Z[Shared Private Hosted Zone - payment.example.com Alias]
    subgraph A[VPC A]
        C[Order EC2]
        RA[VPC Resolver A]
        C -.-> RA
    end
    subgraph B[VPC B]
        U[User EC2]
        RB[VPC Resolver B]
        U -.-> RB
    end
    subgraph S[VPC C]
        L[Internal ALB] --> P[Payment Service]
    end
    RA -.-> Z
    RB -.-> Z
    C --> T[Transit Gateway]
    U --> T
    T --> L
```

假设 Private Hosted Zone 关联 A、B、C，业务记录 A Alias 指向 C 内的 Internal ALB；配置 TGW 或 Peering，以及双向路由和安全规则。

| Network connectivity | Shared DNS | 结果（假设无其他路径） |
|---|---|---|
| No | No | 无私有网络连接，也不能解析该私有名称 |
| Yes | No | 能通过 IP 访问，但不能自动解析该私有名称 |
| No | Yes | 可解析，但无法利用这条私有网络路径访问 |
| Yes | Yes | 可通过域名访问（仍取决于安全规则和服务状态） |

Internal ALB 的 AWS 默认 DNS 名称可以公开解析为私有 IP；这不意味着其服务暴露到公网。Private Hosted Zone 提供统一的业务名称，不提供网络连接。

VPC Peering 的 DNS Resolution 选项可改变对端 EC2 公共 IPv4 DNS hostname 的解析结果，但不会自动共享 Private Hosted Zone。TGW 同样不会自动共享 DNS。

参考：[VPC Resolver](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver.html) · [ALB internal vs internet-facing](https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/how-elastic-load-balancing-works.html) · [Peering DNS](https://docs.aws.amazon.com/vpc/latest/peering/vpc-peering-dns.html) · [Cross-account PHZ association](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/hosted-zone-private-associate-vpcs-different-accounts.html) · [Public DNS fallback](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/hosted-zone-private-public-dns-fallback.html)

## 6. Hybrid DNS

```mermaid
flowchart TD
    subgraph O[On-premises]
        C[Corporate client]
        D[Corporate DNS - corp.example.com]
        C --> D
    end
    subgraph V[AWS VPC]
        I[Inbound Endpoint ENIs]
        R[VPC Resolver]
        F[Forwarding rule]
        E[Outbound Endpoint ENIs]
        P[Private Hosted Zone - aws.example.com]
        A[EC2 client]
        I --> R
        R --> P
        A --> R
        R --> F --> E
    end
    D -->|Queries for aws.example.com via DX or VPN| I
    E -->|Queries for corp.example.com via DX or VPN| D
```

- Inbound：本地 DNS 转发 AWS 私有名称查询到 Inbound Endpoint。
- Outbound：EC2 仍查询默认 Resolver；匹配 Forwarding Rule 后，通过 Outbound Endpoint 转发给本地 DNS Server。
- Resolver Endpoint 是由 AWS 管理的网络入口/出口（ENI），不是需要自行部署的 DNS Server。
- Endpoint 通常配置至少两个 IP 并分布在不同 AZ；网络路径、安全组、DNS 端口规则都需正确配置。
- 本地 DNS 不应直接转发至 VPC CIDR + 2。
- 多个 VPC 可在同 Region 共享一个 Outbound Endpoint 所关联的 Resolver Rule；跨账号通过 AWS RAM。
- 普通 VPC 间共享 PHZ 不需要 Inbound/Outbound Endpoint。

**站在 AWS 角度判断查询方向，不是应用请求方向。**

参考：[Hybrid DNS](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-overview-DSN-queries-to-vpc.html) · [Sharing Resolver Rules](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-rules-managing.html)

## 7. Peering、TGW、PrivateLink

```mermaid
flowchart TD
    subgraph P[Peering - no transitive routing]
        PA[VPC A] --- PB[VPC B] --- PC[VPC C]
    end
    subgraph T[TGW - routing hub]
        TA[VPC A] --- H[Transit Gateway]
        TB[VPC B] --- H
        TC[VPC C] --- H
        H --- O[VPN or Direct Connect Gateway]
    end
    subgraph L[PrivateLink - traditional endpoint service]
        C[Consumer EC2] --> I[Interface Endpoint ENI]
        I -->|PrivateLink| N[Provider Endpoint Service / NLB]
        N --> S[Application]
    end
```

| | VPC Peering | Transit Gateway | PrivateLink |
|---|---|---|---|
| 粒度 | 网络 | 网络 | 服务或资源 |
| 拓扑 | Point-to-point | Hub-and-spoke | Consumer / Provider |
| 传递路由 | 不支持 | 支持（受路由表约束） | 不提供通用传递路由 |
| CIDR 重叠 | 不支持直接对等连接 | 不能直接路由重叠网络 | 传统 Endpoint Service 支持 |
| 典型场景 | 少量 VPC 互通 | 大规模集中路由 | 第三方私有 API |
| 发起方向 | 双方可发起（受规则限制） | 双方可发起（受规则限制） | Consumer 发起连接 |

全互通时，N 个 VPC 需要 N(N-1)/2 条 Peering；单一 TGW 则需要 N 个 VPC attachments（不含其他连接）。这不是 TGW 总成本公式。

传统 PrivateLink Endpoint Service：Provider 创建 NLB 并发布服务；Consumer 创建 Interface Endpoint。Provider 不因此获得 Consumer 整个网络的访问权限。PrivateLink 也支持 Resource Endpoint + Resource Gateway 等较新模式，直接访问资源不一定需要 NLB。

参考：[VPC Peering](https://docs.aws.amazon.com/whitepapers/latest/aws-vpc-connectivity-options/vpc-peering.html) · [TGW](https://docs.aws.amazon.com/vpc/latest/tgw/how-transit-gateways-work.html) · [PrivateLink Endpoint Service](https://docs.aws.amazon.com/vpc/latest/privatelink/create-endpoint-service.html) · [Resource Endpoint](https://docs.aws.amazon.com/vpc/latest/privatelink/privatelink-access-resources.html)

## 8. VPC Endpoint 与 NAT Gateway

```mermaid
flowchart TD
    E[Private EC2]
    E -->|S3 or DynamoDB service prefix| G[Gateway Endpoint / Route Table]
    G --> S[S3 or DynamoDB]
    E -->|Resolved private ENI IP| I[Interface Endpoint]
    I -->|PrivateLink| M[Secrets Manager / AWS Service]
    E -->|Default IPv4 route| N[Public NAT Gateway]
    N --> W[Internet Gateway]
    W --> X[Public external API]
```

| 特性 | Gateway Endpoint | Interface Endpoint | Public NAT Gateway |
|---|---|---|---|
| 实现 | Prefix List + Route Table | ENI + PrivateLink | 地址转换 |
| DNS | 通常仍解析公共服务地址 | Private DNS 可返回 ENI IP | 通常使用公共 DNS 结果 |
| S3 / DynamoDB | 支持 | 支持 | 支持 |
| Secrets Manager | 不支持 | 支持 | 支持 |
| 公网 API | 不支持 | 不支持任意公网 API | 支持 |
| IGW 依赖 | 无 | 无 | 有 |
| Endpoint 小时费 | 无 | 有 | 有 |
| 其他 VPC 直接共享 | 不支持 | 可配置 | 可配置集中出口 |

Gateway Endpoint 一般通过更具体的 AWS Service Prefix List 路由绕过默认 NAT 路由，无需 Endpoint ENI，不使用 PrivateLink。不能从本地、Peering 或 TGW 直接扩展访问。

Interface Endpoint 是消费方创建的入口资源；PrivateLink 是实现私有服务连接的技术。启用 Private DNS 时，AWS SDK 通常无需修改服务域名。对于 AWS 托管服务，用户无需部署 Provider NLB。

**记忆：Gateway Endpoint 看 route table；Interface Endpoint 看 DNS/ENI；NAT Gateway 看默认公网路由。**

参考：[Gateway Endpoints](https://docs.aws.amazon.com/vpc/latest/privatelink/gateway-endpoints.html) · [Interface Endpoints](https://docs.aws.amazon.com/vpc/latest/privatelink/create-interface-endpoint.html) · [Secrets Manager endpoint](https://docs.aws.amazon.com/secretsmanager/latest/userguide/vpc-endpoint-overview.html)

## 9. Centralized Endpoint

```mermaid
flowchart TD
    D[Shared Private DNS or Route 53 Profile]
    subgraph A[Spoke VPC A]
        C[EC2 A]
        RA[VPC Resolver A]
        C -.-> RA
    end
    subgraph B[Spoke VPC B]
        U[EC2 B]
        RB[VPC Resolver B]
        U -.-> RB
    end
    RA -.-> D
    RB -.-> D
    C --> T[Transit Gateway]
    U --> T
    subgraph S[Shared Services VPC]
        I[Interface Endpoint ENIs in two AZs]
    end
    T --> I
    I -->|PrivateLink| M[Secrets Manager - AWS managed service]
```

核心逻辑：

1. 集中 VPC 为每个需要的服务创建 Interface Endpoint。
2. 业务 VPC 通过共享 DNS 把标准 AWS 服务域名解析到中央 ENI 私有 IP。
3. 应用流量经 TGW 到达 ENI，再经 PrivateLink 访问服务。
4. 配置正确的路由、安全组、Endpoint Policy 和 IAM 权限。

| | 传统 DNS 共享 | 新方案（2025） |
|---|---|---|
| Endpoint Private DNS | 通常关闭 | 保持开启 |
| DNS 配置 | 自建 PHZ + Alias | Route 53 Profiles 集成 Endpoint |
| 跨账号共享 | PHZ association 等配置 | AWS RAM 共享 Profile |

**Secrets Manager 不部署在 Shared Services VPC，只有访问它的 Interface Endpoint 在这里。** Shared Services VPC 不一定需要 EC2、ALB 或 NAT Gateway。VPC 本身没有额外费用。

成本示例：100 个同 Region VPC、5 个服务、2 个 AZ，分散部署为 1,000 个计费 Endpoint-AZ 单位；集中部署为 10 个。这个比较只针对 Endpoint 固定小时费，不代表总费用降低 99%。还应考虑 TGW Attachment、数据处理、跨 AZ 流量、DNS/Profile 费用，以及中央故障影响范围。已有 TGW 的大规模企业更可能受益。小规模系统不必为了集中而集中。

S3/DynamoDB Gateway Endpoint 不能照搬此共享架构；每个业务 VPC 可各自配置免费的 Gateway Endpoint。

参考：[Centralized access](https://docs.aws.amazon.com/whitepapers/latest/building-scalable-secure-multi-vpc-network-infrastructure/centralized-access-to-vpc-private-endpoints.html) · [Route 53 Profiles + Endpoint integration](https://aws.amazon.com/blogs/networking-and-content-delivery/streamlining-multi-vpc-dns-management-with-amazon-route-53-profiles-and-interface-vpc-endpoint-integration/) · [PrivateLink pricing](https://aws.amazon.com/privatelink/pricing/) · [TGW pricing](https://aws.amazon.com/transit-gateway/pricing/) · [Route 53 pricing](https://aws.amazon.com/route53/pricing/)

## 10. TLS、ACM 与 HTTPS

### 10.1 三种 TLS 模式

```mermaid
flowchart TD
    subgraph A[TLS termination]
        A1[Client] -->|HTTPS| A2[ALB - certificate]
        A2 -->|HTTP plaintext| A3[EC2]
    end
    subgraph B[TLS re-encryption]
        B1[Client] -->|TLS session 1| B2[ALB - certificate]
        B2 -->|TLS session 2| B3[EC2 - server certificate]
    end
    subgraph C[TLS passthrough]
        C1[Client] -->|TLS encrypted bytes| C2[NLB TCP 443]
        C2 -->|Same TLS session| C3[EC2 - server certificate]
    end
```

| | Termination | Re-encryption | Passthrough |
|---|---|---|---|
| Listener | ALB HTTPS | ALB HTTPS | NLB TCP:443 |
| LB 到后端 | HTTP | HTTPS | TLS 透传 |
| LB 解密 | Yes | Yes | No |
| HTTP path routing | Yes | Yes | No |
| TLS 会话 | 1 | 2 | 1（跨 LB） |

注意：

- NLB TLS Listener 会终止 TLS；需要不解密时使用 TCP Listener。
- ALB 的 HTTPS Target Group 会建立新的 TLS 连接，但不校验后端证书；不要将它等同于严格的后端证书认证。
- 后端 EC2 需要配置自己的 TLS 证书以及私钥。可采用适用的私有 PKI 或可导出的证书等方案，不能假定所有普通 ACM 证书都能直接导出到 EC2。
- ACM 负责证书生命周期管理，TLS 负责网络传输加密与认证。
- 客户端验证证书并协商会话密钥；应用数据通常通过对称会话密钥加密。
- 公网 ACM DNS 验证需要公开可解析的验证记录。纯内部域名可以考虑 AWS Private CA，并配置客户端信任。
- 私有网络连接不代表应用层传输已启用 TLS。

### 10.2 全链路 Encryption in Transit

```mermaid
flowchart TD
    U[Client] -->|HTTPS| C[CloudFront]
    C -->|HTTPS| A[ALB]
    A -->|HTTPS| E[EC2 / Node.js]
    E -->|Database TLS| R[RDS / Aurora]
    M1[ACM us-east-1] -.-> C
    M2[ACM origin Region] -.-> A
    M3[Backend certificate] -.-> E
```

- Viewer Protocol Policy：HTTPS Only 或 Redirect HTTP to HTTPS（重定向策略最初仍可能有 HTTP 请求）。
- Origin Protocol Policy：HTTPS Only（针对自定义源站）。
- CloudFront 验证源站证书是否可信且域名匹配；自签名证书不符合该要求。
- ALB Target Group：HTTPS。
- 数据库客户端：启用 TLS，适用时验证 RDS CA/hostname。
- Encryption at Rest 则由 S3 SSE-KMS、EBS/RDS Encryption、KMS 等负责。

### 10.3 ACM Region

| 使用场景 | 证书 Region |
|---|---|
| ALB / NLB TLS Listener | LB 所在 Region |
| Regional API Gateway | API 所在 Region |
| CloudFront Viewer | us-east-1 |
| Edge-Optimized API Gateway | us-east-1 |

ACM 证书是 Regional Resource；Sydney 和 Tokyo 的 ALB 即使使用同域名，也分别需要本 Region 的证书。

参考：[ACM DNS validation](https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html) · [ACM overview](https://docs.aws.amazon.com/acm/latest/userguide/acm-overview.html) · [ALB target groups](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-target-groups.html) · [NLB listeners](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/load-balancer-listeners.html) · [CloudFront certificates](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cnames-and-https-requirements.html) · [CloudFront origin TLS](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/using-https-cloudfront-to-custom-origin.html)

## 11. 全球入口选型

这部分在本次 Chat 中仅做了概览，作为后续深入学习的衔接。

```mermaid
flowchart TD
    U[Global users]
    D[Route 53]
    U -.->|DNS| D
    U -->|HTTP or HTTPS| C[CloudFront]
    U -->|TCP or UDP| G[Global Accelerator]
    C --> O[S3 / ALB / API Gateway origin]
    G --> E[Regional ALB / NLB / EC2 endpoint]
```

| 服务 | 主要职责 | 典型关键词 |
|---|---|---|
| Route 53 | DNS 解析、选择 Region 或其他 DNS 目标 | Latency policy, failover |
| CloudFront | HTTP(S) 内容交付与缓存、Edge acceleration | CDN, cache, static/dynamic content |
| Global Accelerator | TCP/UDP 网络加速、静态全球 Anycast IP、端点健康路由 | Static IP, global network, fast failover |
| ALB | HTTP(S) L7 路由 | Host/path routing |
| NLB | L4 流量转发 | TCP/UDP, static IP per AZ, TLS passthrough |

Route 53 是 DNS 服务，不是反向代理；CloudFront 和 Global Accelerator 则可以处于实际应用流量路径上。

## 12. SAA 关键词与主动回忆

### 12.1 快速选型

| 题目关键词 | 优先考虑 |
|---|---|
| Root domain to ALB | A Alias |
| Verify domain ownership | ACM DNS validation CNAME |
| Lowest latency across Regions | Latency routing |
| Active-passive / primary-secondary | Failover routing |
| Canary 90/10 DNS queries | Weighted routing |
| Country-specific content | Geolocation |
| Expand geographic coverage / Bias | Geoproximity |
| Up to 8 healthy records | Multivalue |
| Same AZ preference | AZ-affinity |
| DNS failover delay | TTL / health detection / cached connections |
| Internal DNS | Private Hosted Zone |
| On-prem resolves AWS | Inbound Resolver Endpoint |
| AWS resolves on-prem | Outbound Endpoint + Forwarding Rule |
| Share private DNS across VPCs | PHZ association / Route 53 Profiles |
| Two VPCs connect | Peering |
| Many VPCs, centralized routing | TGW |
| Overlapping CIDR, selected service | PrivateLink |
| Expose selected service to partner | PrivateLink Endpoint Service |
| Reduce S3 NAT charges | Gateway Endpoint |
| Private access to Secrets Manager | Interface Endpoint |
| Centralized Interface Endpoints | TGW + shared DNS + Endpoint |
| Encrypt ALB to target | HTTPS Target Group + backend certificate |
| No LB TLS decryption | NLB TCP listener |
| CloudFront viewer certificate | ACM us-east-1 |

### 12.2 闭卷自测

先画出请求路径再展开答案。

<details>
<summary>Q1. 根域名如何指向动态 IP 的 ALB？</summary>

A Alias；不需要手动维护 ALB IP。CNAME 不能用于 Zone Apex。
</details>

<details>
<summary>Q2. Weighted 和 Geoproximity 有什么区别？</summary>

Weight 控制 DNS 选择比例；Bias 调整地理距离计算与地理服务范围。
</details>

<details>
<summary>Q3. 为什么 Route 53 已判定主站不健康，仍有用户访问主站？</summary>

可能仍使用 DNS 缓存或原有连接；故障检测和客户端重连并非瞬时发生。
</details>

<details>
<summary>Q4. TGW 连接所有 VPC 后是否能自动解析其他 VPC 的 Private Hosted Zone？</summary>

不能。共享 PHZ 等 DNS 配置与网络互联彼此独立。
</details>

<details>
<summary>Q5. 本地服务器如何解析 AWS 私有域名？</summary>

DX/VPN 等网络连接 + Inbound Resolver Endpoint + 本地 DNS 条件转发。
</details>

<details>
<summary>Q6. EC2 如何解析本地企业域名？</summary>

VPC Resolver + Forwarding Rule + Outbound Endpoint + 到本地 DNS 的网络连接。
</details>

<details>
<summary>Q7. 为什么第三方 API 访问优先考虑 PrivateLink，而不是 Peering？</summary>

只需发布指定服务，不必提供通用网络互联；传统 Endpoint Service 还支持重叠 CIDR。
</details>

<details>
<summary>Q8. Gateway Endpoint 和 Interface Endpoint 的本质区别？</summary>

前者基于 Route Table/Prefix List；后者基于 ENI/PrivateLink。Gateway Endpoint 不使用 PrivateLink。
</details>

<details>
<summary>Q9. 如何让多个 VPC 共享 Secrets Manager Endpoint？</summary>

中央 Interface Endpoint + TGW/合适网络连接 + Shared Private DNS；Secrets Manager 本身仍是 AWS 托管服务。
</details>

<details>
<summary>Q10. 给 ALB 配置 ACM 后端是否自动加密？</summary>

不会。后端需要 HTTPS Target Group 和适当证书配置。
</details>

<details>
<summary>Q11. 如何保证 LB 不解密客户端 TLS？</summary>

NLB TCP:443 Listener，将 TLS 流量透传至后端。
</details>

<details>
<summary>Q12. CloudFront 和 Sydney ALB 的证书分别在哪个 Region？</summary>

CloudFront Viewer Certificate 在 us-east-1；Sydney ALB Certificate 在 ap-southeast-2。
</details>

### 12.3 最终心智模型

- Route 53：找地址；Hosted Zone：存记录；Resolver：解析。
- Peering：两个网络；TGW：多个网络集中路由。
- PrivateLink：指定服务的私有连接；Interface Endpoint：私有入口。
- Gateway Endpoint：通过路由访问 S3/DynamoDB；NAT：向公网发起连接。
- ALB：HTTP 请求分发；NLB：传输层转发；ACM：证书；TLS：传输加密。

建议：每天闭卷重画自定义域名 HTTPS、Multi-Region Failover、Multi-VPC DNS、Hybrid DNS、三类跨 VPC 连接、VPC Endpoint、TLS 三种模式；每张图按 **请求路径 → 配置 → 失败边界 → 选型取舍** 复述。

