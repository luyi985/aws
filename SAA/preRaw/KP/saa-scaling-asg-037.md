---
id: saa-scaling-asg-037
title: 期望容量与实例替换（Auto Scaling Group）
status: pending
sources:
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=151
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=152
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=154
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/autoscaling-load-balancer.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/health-checks-overview.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/health-check-grace-period.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/launch-templates.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/launch-configurations.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/create-asg-launch-template.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/asg-instance-refresh.html
dependencies:
- saa-scaling-availability-028
---

# saa-scaling-asg-037: 期望容量与实例替换（Auto Scaling Group）

## Learning Objective

在“期望容量为三”的场景中，能说明期望容量与实例替换的判断依据，并指出适用限制。

## Scope

- Included: 期望容量与实例替换的核心机制、适用条件与所引页面的边界。
- Excluded: 完整部署教程、未引用的扩展功能、实时价格与最新配额。

## Source Context

所列课件或本地笔记提供课程依据。本次按课程范围整理，未对该服务的全部现行功能逐项核验。逻辑路径是学习组织与推导，示例为说明机制而构造，不作为原资料中的真实案例。

硬性前置：saa-scaling-availability-028。

## Knowledge Point

自动伸缩组根据最小、最大与期望容量维护实例集合，并可替换不健康实例。

### 2026-11-29 Section 8 补充（AWS 官方资料）

Load Balancer 决定请求分配，ASG 决定并维持计算容量。Target Group 是二者的集成资源：ALB 的转发规则引用 TG；ASG 附加 instance 类型 TG 后自动注册新 EC2、注销终止的 EC2，不需要每次扩缩容修改 Listener Rules。注册不等于就绪，目标仍须通过初始健康检查。健康实例数量与 Desired Capacity 在创建、故障或终止期间可能不相同。

ASG 默认使用 EC2 健康检查；额外启用 ELB health check 后，应用层不健康也可触发实例替换。ALB 避开不健康目标并不等于终止 EC2；当 ASG 按其健康检查机制判定 InService 实例不健康，正常流程会终止并补建实例以维持期望容量，而非仅 Detach 或重启应用。Deregister 是从 TG 注销；Detach 是脱离 ASG 且实例可继续运行；Terminate 是销毁实例。Grace Period 给新 InService 实例初始化时间，避免过早按失败健康检查终止；不停止 ELB 探测，不等于允许不健康目标接流量，也不能保护已经不处于 EC2 running 状态的实例。Warmup 的指标与扩缩容含义见 saa-scaling-policies-038。

Launch Template 描述怎么启动（AMI、实例类型、SG、EBS、User Data 等），ASG 配置 VPC/子网/AZ、Min/Desired/Max、策略及 TG。不在 Template 指定 Subnet 可让 ASG 从指定子网中选位置。Launch Template 支持版本及混合实例类型、On-Demand/Spot；Launch Configuration 是旧机制，2024-10-01 起新账号不能创建。修改模板或 ASG 引用的版本不会自动刷新既有实例；如需逐步替换可使用 Instance Refresh。

## Logical Path

1. 需求：期望容量为三。
2. 它与负载均衡器配合，让新实例进入可服务集合。
3. 结果：维护目标容量与应对流量增长是两类行为。

## Key Terms

- Auto Scaling Group：自动伸缩组根据最小、最大与期望容量维护实例集合，并可替换不健康实例。

## Example

示意例：期望容量为三，一台实例故障后自动补建一台，说明维护目标容量与应对流量增长是两类行为。

示意例（Q17）：Desired=3，ASG 启用了 ELB health checks，过了适用宽限期后其中一台被判不健康。ALB 正常情况下停止给它发送新请求；ASG 终止并补建实例；新实例注册 TG 后通过检查才开始正常接流量。说明流量隔离和容量自愈是两个独立控制过程。

## Sources

- [课件 p.151：What’s an Auto Scaling Group?](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=151)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.152：Auto Scaling Group in AWS EC2Instance EC2Instance EC2Instance EC2Instance EC2InstanceEC2InstanceEC2Instance Auto Scaling Grou](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=152)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.154：Auto Scaling Group Attributes](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=154)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [AWS 官方：ASG/ELB 集成：自动注册、注销、可选 ELB health check](https://docs.aws.amazon.com/autoscaling/ec2/userguide/autoscaling-load-balancer.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Health check types、Elastic Load Balancing health checks](https://docs.aws.amazon.com/autoscaling/ec2/userguide/health-checks-overview.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Health Check Grace Period 及例外](https://docs.aws.amazon.com/autoscaling/ec2/userguide/health-check-grace-period.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Launch Template 版本与混合实例类型](https://docs.aws.amazon.com/autoscaling/ec2/userguide/launch-templates.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Launch Configuration 限制](https://docs.aws.amazon.com/autoscaling/ec2/userguide/launch-configurations.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：ASG 网络、子网、版本和容量配置](https://docs.aws.amazon.com/autoscaling/ec2/userguide/create-asg-launch-template.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Instance Refresh：逐步部署新实例配置](https://docs.aws.amazon.com/autoscaling/ec2/userguide/asg-instance-refresh.html)。用于本次补充；查阅日期：2026-11-29。
