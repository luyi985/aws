---
id: saa-elb-tls-035
title: HTTPS 证书与域名选择（TLS termination and SNI）
status: pending
sources:
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=146
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=147
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=148
- https://docs.aws.amazon.com/elasticloadbalancing/latest/application/https-listener-certificates.html
- https://docs.aws.amazon.com/elasticloadbalancing/latest/application/create-https-listener.html
- https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html
- https://docs.aws.amazon.com/acm/latest/userguide/import-certificate.html
- https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-to-elb-load-balancer.html
dependencies:
- saa-elb-alb-030
---

# saa-elb-tls-035: HTTPS 证书与域名选择（TLS termination and SNI）

## Learning Objective

在“同一负载均衡入口承载两个域名”的场景中，能说明HTTPS 证书与域名选择的判断依据，并指出适用限制。

## Scope

- Included: HTTPS 证书与域名选择的核心机制、适用条件与所引页面的边界。
- Excluded: 完整部署教程、未引用的扩展功能、实时价格与最新配额。

## Source Context

所列课件或本地笔记提供课程依据。本次按课程范围整理，未对该服务的全部现行功能逐项核验。逻辑路径是学习组织与推导，示例为说明机制而构造，不作为原资料中的真实案例。

硬性前置：saa-elb-alb-030。

## Knowledge Point

HTTPS 监听器使用证书建立加密连接。

### 2026-11-29 Section 8 补充（AWS 官方资料）

HTTPS 证书绑定在 Listener 而不是 Listener Rule 上。处理顺序：TCP 连接 → TLS 握手（通过证书和私钥建立安全连接）→ 解密 HTTP 请求 → Listener Rules → Target Group。一个 HTTPS Listener 必须有默认服务器证书，可添加多个证书；客户端在 TLS 握手中发送 SNI 主机名，ALB 选择匹配证书；无 SNI 或无匹配时使用默认证书。证书所覆盖的域名需匹配访问域名。前端 HTTPS 与后端 HTTP/HTTPS 是独立配置，TLS termination 不等于后端一定加密。

外部注册商（如 GoDaddy）不妨碍使用 ACM。若域名的权威 DNS 仍由外部服务管理，可在 ALB 所在 Region 申请 ACM 公有证书并通过 DNS CNAME 验证所有权，证书签发后绑定 HTTPS Listener。ACM 管理签发证书的私钥，通常不用手动填入。保留验证记录以支持符合条件的自动续签。另建业务 DNS 记录（例如 api 子域名 CNAME 指向 ALB DNS）用于访问；这与 ACM 验证记录用途不同。普通 CNAME 不能用于根域名；使用 Route 53 作为权威 DNS 时可用 Alias 指向 ALB。已有第三方证书也可导入 ACM，需提供匹配私钥、证书及必要证书链；导入证书由用户负责续签。

## Logical Path

1. 需求：同一负载均衡入口承载两个域名。
2. 服务器名称指示允许客户端在握手中提供目标主机名，从而让同一入口选择匹配的证书。
3. 结果：域名信息参与握手阶段的证书选择。

## Key Terms

- TLS termination and SNI：HTTPS 监听器使用证书建立加密连接。

## Example

示意例：同一负载均衡入口承载两个域名，根据客户端提供的名称选择证书，说明域名信息参与握手阶段的证书选择。

示意例：在 GoDaddy 管理 example.com 的 DNS，为 api.example.com 申请 Sydney Region 的 ACM 证书；添加验证 CNAME 后，绑定到同 Region ALB 的 443 Listener，再添加 api 的业务 CNAME 指向 ALB。说明域名注册、DNS 验证、证书管理、TLS 监听和业务路由是不同职责。

## Sources

- [课件 p.146：SSL/TLS - Basics](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=146)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.147：Load Balancer - SSL Certificates](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=147)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.148：SSL – Server Name Indication (SNI)](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=148)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [AWS 官方：Default certificate、Certificate list、SNI](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/https-listener-certificates.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：HTTPS listener：TLS termination、certificate、security policy](https://docs.aws.amazon.com/elasticloadbalancing/latest/application/create-https-listener.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：DNS validation：CNAME 验证及续签](https://docs.aws.amazon.com/acm/latest/userguide/dns-validation.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：ACM 导入证书、区域与续签责任](https://docs.aws.amazon.com/acm/latest/userguide/import-certificate.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：根域名与子域名的 Alias/CNAME 差异](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-to-elb-load-balancer.html)。用于本次补充；查阅日期：2026-11-29。
