---
id: saa-elb-alb-030
title: 应用层请求路由（Application Load Balancer）
status: pending
sources:
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=131
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=132
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=134
- https://docs.aws.amazon.com/elasticloadbalancing/latest/application/listener-rules.html
- https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-update-security-groups.html
- https://docs.aws.amazon.com/elasticloadbalancing/latest/application/x-forwarded-headers.html
- https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/how-elastic-load-balancing-works.html
- https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html
dependencies:
- saa-elb-healthchecks-029
---

# saa-elb-alb-030: 应用层请求路由（Application Load Balancer）

## Learning Objective

在“/users 请求进入用户服务目标组”的场景中，能说明应用层请求路由的判断依据，并指出适用限制。

## Scope

- Included: 应用层请求路由的核心机制、适用条件与所引页面的边界。
- Excluded: 完整部署教程、未引用的扩展功能、实时价格与最新配额。

## Source Context

所列课件或本地笔记提供课程依据。本次按课程范围整理，未对该服务的全部现行功能逐项核验。逻辑路径是学习组织与推导，示例为说明机制而构造，不作为原资料中的真实案例。

硬性前置：saa-elb-healthchecks-029。

## Knowledge Point

应用负载均衡器理解 HTTP 请求，可以按路径或主机名把流量分配到不同目标组。

### 2026-11-29 Section 8 补充（AWS 官方资料）

ALB 的请求处理分为入口监听（Listener）、应用层条件匹配（Listener Rules）、目标组选择（Target Group）和具体目标选择（Target）。监听器规则按较小的优先级编号先匹配，最后使用默认规则。可按 Host、Path、Header、Query String、HTTP Method 或 Source IP 匹配；动作可转发、重定向或返回固定响应。课程中的 routing table 指监听器规则集合，不是决定网络下一跳的 VPC Route Table。

ALB 是反向代理，客户端到 ALB 与 ALB 到后端是独立连接。示例：ALB Inbound TCP 80 从允许的客户端网段进入，Outbound TCP 3000 指向 sg-app；EC2 的 sg-app Inbound TCP 3000 来源为 sg-alb。若默认允许全部出站已经覆盖后端端口，无须另加出站规则；若限制出站，则还要允许健康检查端口。Security Group 有状态，已允许连接的响应无需单独反向规则，但新的后端连接仍需 ALB 出站和 EC2 入站授权。SG 不负责端口映射，Listener 和目标组/目标端口才决定连接端口。没有其他放行规则时，客户端不能直接访问 EC2:3000。

代理使后端 socket 看到的是 ALB 的连接地址。ALB 自动添加或处理 X-Forwarded-For（所观察到的客户端 IP）、X-Forwarded-Proto（客户端访问 ALB 的 HTTP/HTTPS 协议）、X-Forwarded-Port（客户端访问 ALB 的目标端口，不是客户端临时源端口）。前端不必手动设置。XFF 默认 append，可配置 preserve/remove；已有客户端 Header 可能伪造，后端应按受信任的代理链解析，不能无条件信任首个 IP。TLS 与证书见 saa-elb-tls-035。

## Logical Path

1. 需求：/users 请求进入用户服务目标组。
2. 路由规则把统一入口与后端应用划分连接起来。
3. 结果：一个入口可以承载多个应用。

## Key Terms

- Application Load Balancer：应用负载均衡器理解 HTTP 请求，可以按路径或主机名把流量分配到不同目标组。

## Example

示意例：/users 请求进入用户服务目标组，/orders 请求进入订单目标组，说明一个入口可以承载多个应用。

示意例：浏览器从 203.0.113.7 访问 HTTPS:443 的 /users，ALB 按规则转发至 HTTP:3000 的用户服务。后端接收 X-Forwarded-For: 203.0.113.7、X-Forwarded-Proto: https、X-Forwarded-Port: 443。说明应用路由与后端连接端口以及原始连接信息相互独立。

## Sources

- [课件 p.131：Application Load Balancer (v2)](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=131)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.132：Application Load Balancer (v2)](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=132)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.134：Application Load Balancer (v2)Tar get Groups](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=134)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [AWS 官方：Listener rules：priority、conditions、actions](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/listener-rules.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：ALB Security Groups：Recommended rules](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/load-balancer-update-security-groups.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：X-Forwarded-For、Proto、Port](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/x-forwarded-headers.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Request routing、HTTP connections](https://docs.aws.amazon.com/elasticloadbalancing/latest/userguide/how-elastic-load-balancing-works.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Security group basics：stateful](https://docs.aws.amazon.com/vpc/latest/userguide/vpc-security-groups.html)。用于本次补充；查阅日期：2026-11-29。
