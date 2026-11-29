---
id: saa-elb-nlb-031
title: 传输层入口与固定地址（Network Load Balancer）
status: pending
sources:
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=137
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=138
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=139
- https://docs.aws.amazon.com/elasticloadbalancing/latest/network/introduction.html
- https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/how-elastic-load-balancing-works.html
- https://docs.aws.amazon.com/elasticloadbalancing/latest/network/application-load-balancer-target.html
- https://docs.aws.amazon.com/global-accelerator/latest/dg/introduction-how-it-works.html
- https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-to-elb-load-balancer.html
dependencies:
- saa-elb-healthchecks-029
---

# saa-elb-nlb-031: 传输层入口与固定地址（Network Load Balancer）

## Learning Objective

在“客户端需要把 UDP 服务地址加入允许列表时评估 NLB”的场景中，能说明传输层入口与固定地址的判断依据，并指出适用限制。

## Scope

- Included: 传输层入口与固定地址的核心机制、适用条件与所引页面的边界。
- Excluded: 完整部署教程、未引用的扩展功能、实时价格与最新配额。

## Source Context

所列课件或本地笔记提供课程依据。本次按课程范围整理，未对该服务的全部现行功能逐项核验。逻辑路径是学习组织与推导，示例为说明机制而构造，不作为原资料中的真实案例。

硬性前置：saa-elb-healthchecks-029。

## Knowledge Point

网络负载均衡器处理传输层流量，适合 TCP 或 UDP 服务以及固定入口地址等需求。

### 2026-11-29 Section 8 补充（AWS 官方资料）

ALB 对外提供 AWS 管理的 DNS 名称，节点 IP 可能随扩缩容或替换而变化，不能直接关联 Elastic IP（EIP）。NLB 为每个启用 AZ 的节点提供静态地址；internet-facing NLB 创建时可为每个启用子网指定一个 EIP。多 AZ 时应考虑客户允许列表包含所有可用入口地址，而不是假设整个负载均衡器只有一个 IP。

若同时需要固定公网入口和 HTTP 路径/主机名路由，可以使用 NLB → ALB → 应用（NLB 的 alb 类型目标组只注册一个 ALB，二者位于同一账号及 VPC），或者 Global Accelerator → ALB（标准 accelerator 提供静态 anycast IP）。Route 53 Alias 只提供稳定的 DNS 访问名称，不能让 ALB 节点地址变为固定 IP。NLB 的业务转发属于传输层，健康探测仍可使用 HTTP/HTTPS，见 saa-elb-healthchecks-029。

## Logical Path

1. 需求：客户端需要把 UDP 服务地址加入允许列表时评估 NLB。
2. 选择依据是协议和入口约束，而不只是应用实例数量。
3. 结果：非 HTTP 协议与固定地址会影响入口选择。

## Key Terms

- Network Load Balancer：网络负载均衡器处理传输层流量，适合 TCP 或 UDP 服务以及固定入口地址等需求。

## Example

示意例：客户端需要把 UDP 服务地址加入允许列表时评估 NLB，说明非 HTTP 协议与固定地址会影响入口选择。

示意例（Q11）：监管要求客户防火墙配置固定公网 IP。只有 ALB+EIP 和 NLB 两个选项时，选择 internet-facing NLB。若还需要 /users 与 /orders 的路径路由，可在 NLB 后面增加 ALB；这说明固定地址需求与 HTTP 路由需求是两个独立选型维度。

## Sources

- [课件 p.137：Network Load Balancer (v2)](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=137)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.138：Network Load Balancer (v2)TCP (Layer 4) Based Traffic Target Group for Users applicationExternal Network Load Balancer (v2) T](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=138)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.139：Network Load Balancer – Tar get Groups](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=139)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [AWS 官方：Network Load Balancer overview：static IP、Elastic IP](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/introduction.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Request routing：DNS 和节点地址变化](https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/how-elastic-load-balancing-works.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：NLB 以 ALB 为目标：适用场景、限制](https://docs.aws.amazon.com/elasticloadbalancing/latest/network/application-load-balancer-target.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Global static IP addresses、standard accelerator endpoints](https://docs.aws.amazon.com/global-accelerator/latest/dg/introduction-how-it-works.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：ELB alias record](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-to-elb-load-balancer.html)。用于本次补充；查阅日期：2026-11-29。
