# SAA-C03 — Tutorials Dojo 练习整合计划

日期：2026-11-29。配套主线：[视频 → KP 清单](video-kp-checklist.md)、[考试覆盖](coverage.md)、[Terraform 实操](../../../practice/terraform)。

## 原则

- 保留 Udemy 原章节顺序、现有 KP ID 与状态；题库作为验证环节，不创建第二套 Knowledge Map。
- 每个主题：视频 → 对应 KP → 必要实操（并行）→ Topic-Based → 错题归因 → 回到 KP → 延迟复测。
- 课时看完、练习完成、知识掌握是三个不同状态；不能仅凭做题自动标记 KP 完成。
- 题库入口：[Tutorials Dojo SAA-C03 Practice Exams](https://portal.tutorialsdojo.com/courses/aws-certified-solutions-architect-associate-practice-exams/)。
- 仅依据已提供的课程目录及现有计划做主题级映射，未读取付费题目全文；实际题目覆盖和各模式重叠程度须在使用中核实。Review/Timed 对应套题按可能重复处理，不将重复得分视为独立证据。

## 章节 → 专项练习

| Udemy 章节 | TD 专项或练习方向 | 触发条件 |
|---|---|---|
| 03–04 AWS / IAM | IAM | 现在补做基础题；高级题留待 25–26 |
| 05–07 EC2 / Storage | EC2、EBS、EFS | 现在补做 |
| 08 ELB / ASG | ELB、Auto Scaling | 现在补做 |
| 09 RDS / Aurora / ElastiCache | RDS | 当前章节完成后 |
| 10–11 Route 53 / Architecture | Section-Based 中相关题 | 学完后；未学主题标为未覆盖 |
| 12–14 S3 | S3 | 三章完成后 |
| 15 CloudFront / Global Accelerator | CloudFront | 学完后 |
| 16 Storage Extras | Section-Based 中相关题 | 学完后 |
| 17 Messaging | SQS；其他消息服务用综合题 | 学完后 |
| 18 Containers | Section-Based 中相关题 | 学完后 |
| 19–20 Serverless | Lambda、相关综合场景 | 学完后 |
| 21 Databases | DynamoDB（亦可在 19 章相关内容完成后练习） | 学完后 |
| 22–24 Analytics / ML / Monitoring | Section-Based 中相关题 | 学完后 |
| 25–27 Advanced IAM / Security / VPC | IAM、VPC；安全综合题 | 学完后 |
| 28–33 DR / Other / Architectures / Exam | Section-Based、Review、Timed、Randomized | 核心范围覆盖后 |

专项名称按主题描述，实际入口以 TD 页面为准；没有独立专项不代表不考。RDS 当前重点对应 KP039–049、217–219、230，详见视频清单。

## 12 月冲刺（建议时间，不是强制截止）

| 日期 | 任务 |
|---|---|
| 11/29–12/08 | 推进视频及 KP；补做 EC2/EBS/EFS/ELB/ASG；完成第 09 章后做 RDS |
| 12/09–12/18 | 继续剩余课程、专项练习；穿插已覆盖范围的 Section-Based |
| 12/19–12/25 | 补齐核心范围，使用部分 Review Sets 查漏补缺；保留未见完整题 |
| 12/26–12/31 | Timed Sets、Randomized Test、弱项复盘；依据准备度决定考试日期 |

平时建议时间比例：视频与 KP 60%，题库及错题 30%，Terraform 10%。最后一周做题与复盘可提高到 60–70%。进度不足则顺延考试，避免用记忆题分数代替能力。

## 模式使用策略

- Topic-Based：每学完主题即做，先独立回答再阅读解释。
- Section-Based：按安全、韧性、高性能、成本优化四类整合；未学内容不判为已掌握或已失败。
- Review：后期用于解释与补缺；不要提前刷完所有完整套题。
- Timed：保留至少两套尽量未见过的完整模拟，按 65 题 / 130 分钟练习。
- Randomized：检查跨主题切换；若抽到已见题，单独注明。
- Flashcards：用于易混服务与约束的短时复习。

建议考试准备门槛：核心范围基本覆盖；至少两套尽量未见过的完整限时模拟首次正确率均达到 80% 左右或以上，能解释主要错题及干扰项，并在时间内完成。80% 是个人建议目标，不是 AWS 官方通过线。

## 练习记录（追加实际数据，不预填结果）

| 日期 | 模式 / Set / Topic | 首次或重复 | 正确数 / 总数 | 用时 | 未学题数 | 关联 KP / 待补项 |
|---|---|---|---|---|---|---|
| | | | | | | |

错题归因：概念缺失、选型错误、英文需求误读、时间压力。猜对或不确定的题也要复盘。

| 日期 / 题目定位（不复制原题） | 自己的错因 | KP ID | 修复动作 | 延迟复测结果 |
|---|---|---|---|---|
| | | | | |

示例（自拟）：把读扩展与自动故障转移混淆 → KP040/041 → 比较 Read Replica 与 Multi-AZ 的复制方式、端点及恢复目标 → 用不同场景复测。

仅记录自己的理解、错因、来源定位及官方参考链接，不把付费题干、选项、解释批量复制到仓库。练习记录不是 KP 状态的第二来源。

## 近期行动

- [ ] 补做已学主题 EC2 / EBS / EFS / ELB / ASG（先记录首次成绩）。
- [ ] 完成第 09 章视频与对应 KP，再做 RDS 专项。
- [ ] 根据结果回到现有 KP；仅在确认缺口后按正式流程补充知识。
- [ ] 继续第 10 章及后续章节。

当前第 09 章为聊天中报告的进度，尚未以全部 KP frontmatter 验证，不据此更改学习状态。
