---
id: saa-scaling-policies-038
title: 自动伸缩触发方式（Scaling policy）
status: pending
sources:
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=156
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=157
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=158
- preRaw/AWS Certified Solutions Architect Slides v45.pdf#page=159
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/as-scaling-simple-step.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/as-scaling-target-tracking.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-scaling-cooldowns.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-default-instance-warmup.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-scheduled-scaling.html
- https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-predictive-scaling.html
dependencies:
- saa-scaling-asg-037
---

# saa-scaling-policies-038: 自动伸缩触发方式（Scaling policy）

## Learning Objective

在“定期活动开始前提前扩容”的场景中，能说明自动伸缩触发方式的判断依据，并指出适用限制。

## Scope

- Included: 自动伸缩触发方式的核心机制、适用条件与所引页面的边界。
- Excluded: 完整部署教程、未引用的扩展功能、实时价格与最新配额。

## Source Context

所列课件或本地笔记提供课程依据。本次按课程范围整理，未对该服务的全部现行功能逐项核验。逻辑路径是学习组织与推导，示例为说明机制而构造，不作为原资料中的真实案例。

硬性前置：saa-scaling-asg-037。

## Knowledge Point

目标跟踪维持指标目标，分步策略根据告警区间调整容量，计划策略按已知时间变化调整容量。

### 2026-11-29 Section 8 补充（AWS 官方资料）

选型要区分目标、触发条件、调整量的决定者。

| 方式 | 决策机制 | 适用场景 |
| --- | --- | --- |
| Simple Scaling | CloudWatch 告警触发固定调整（台数/比例等），之后等待 cooldown | 单一阈值、简单调整 |
| Step Scaling | CloudWatch 告警触发，根据指标越过阈值的幅度选择预配置调整量 | 不同严重程度采取不同动作 |
| Target Tracking | 给定目标指标，ASG 管理告警并计算容量调整 | 保持平均 CPU 或每实例吞吐量接近目标 |
| Scheduled Scaling | 按用户设定时间改变容量 | 已知活动开始时间 |
| Predictive Scaling | 根据历史负载预测，提前增加容量 | 有规律的负载高峰 |

前三种为动态扩缩容策略。Simple Scaling 的 cooldown 会阻止后续由 Simple Scaling 发起的调整；Step 和 Target Tracking 不必按该机制等待才继续扩容，但不是无条件无限扩容：CloudWatch 评估、容量上限、实例 warmup 都会影响决策。Warmup 是新实例进入 InService 后暂不纳入聚合 EC2 利用率指标的时间；动态扩容时仍将正在预热的实例计入容量计算，避免重复添加，动态缩容通常被阻止直至预热结束。Health Check Grace Period 则针对过早判为不健康并替换，不是扩缩容指标稳定机制（见 saa-scaling-asg-037）。

Target Tracking 要选与容量变化有合理反向比例关系的利用率或单实例吞吐量指标。内置 ALBRequestCountPerTarget 是每目标请求数量，而不是并发连接数；若目标是每实例平均并发连接数约 1000，应构建合适的自定义 CloudWatch metric 或 metric math，而非直接使用总连接数或假设已有内置连接数指标。AWS 通常优先建议 Target Tracking 或 Step，避免新方案使用 Simple Scaling。

## Logical Path

1. 需求：定期活动开始前提前扩容。
2. 指标要能反映单实例负担，并考虑启动与预热时间。
3. 结果：已知时间变化与实时负载可以用不同策略处理。

## Key Terms

- Scaling policy：将目标指标、告警或时间计划关联到容量调整的策略。

## Example

示意例：定期活动开始前提前扩容，活动中按每目标请求数调整容量，说明已知时间变化与实时负载可以用不同策略处理。

示意例（Q19）：希望平均每台实例维持约 1000 个连接，选择 Target Tracking；具体实现需可靠的每实例连接数指标。若 CPU 60–79% 加 1 台、80–89% 加 3 台、90% 以上加 5 台，则是 Step Scaling；若 CPU 超过 60% 固定增加 2 台并等待 cooldown，则是 Simple Scaling。例子说明是否指定目标值、调整幅度和冷却行为决定策略选择。

## Sources

- [课件 p.156：Auto Scaling Groups – Scaling Policies](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=156)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.157：Auto Scaling Groups – Scaling Policies](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=157)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.158：Good metrics to scale on](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=158)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [课件 p.159：Auto Scaling Groups - Scaling Cooldowns](../AWS%20Certified%20Solutions%20Architect%20Slides%20v45.pdf#page=159)。课程依据：该页所述概念、关系或场景；补充限制以所列官方来源为准。
- [AWS 官方：Step and simple scaling：adjustment types、Instance warmup](https://docs.aws.amazon.com/autoscaling/ec2/userguide/as-scaling-simple-step.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Choose metrics、Define target value、Define instance warmup](https://docs.aws.amazon.com/autoscaling/ec2/userguide/as-scaling-target-tracking.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Scaling cooldowns：Simple Scaling 行为](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-scaling-cooldowns.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Default instance warmup：聚合指标与扩缩容](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-default-instance-warmup.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Scheduled scaling：预定容量变化](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-scheduled-scaling.html)。用于本次补充；查阅日期：2026-11-29。
- [AWS 官方：Predictive scaling：历史负载预测](https://docs.aws.amazon.com/autoscaling/ec2/userguide/ec2-auto-scaling-predictive-scaling.html)。用于本次补充；查阅日期：2026-11-29。
