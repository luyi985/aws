# AWS SAA-C03 — Storage Architecture 完整复习手册

> 2026-12-22 | 中文讲解 + 英文考试关键词 | 与配套 Question Bank 一起使用  
> 范围：本聊天已学习的存储架构，并补充 v45 课件相关章节的高频考点。非官方考纲或原题库。  
> 学习顺序：先看选型图 → 按专题复习 → 合上笔记做题 → 用错题索引反查。

## 0. 一页选型图

```mermaid
flowchart TD
    A[Workload storage requirement] --> B{Access interface?}
    B -->|Disk / block device| C{Persistent?}
    C -->|Yes| EBS[EBS - AZ scoped]
    C -->|No, temporary fast scratch| IS[EC2 Instance Store]
    B -->|Object API| S3[Amazon S3]
    B -->|Shared file system| F{Protocol and workload?}
    F -->|Linux NFS, elastic| EFS[Amazon EFS]
    F -->|Windows SMB, AD, NTFS| WIN[FSx Windows]
    F -->|Parallel HPC, S3 repository| L[FSx Lustre]
    F -->|NetApp / NFS+SMB / iSCSI| ON[FSx ONTAP]
    F -->|ZFS, NFS snapshots and clones| Z[FSx OpenZFS]
```

| 服务 | 接口 | 主要作用域/可用性 | 首要选型条件 |
|---|---|---|---|
| Instance Store | Block | EC2 本地临时磁盘 | 可重建数据、快速临时 I/O |
| EBS | Block | AZ；volume 独立于实例生命周期 | 操作系统、数据库、单实例磁盘 |
| EFS | NFS 文件 | Regional 多 AZ 或 One Zone | Linux 无状态应用共享文件 |
| FSx Windows | SMB | Single-AZ / Multi-AZ | Windows 文件服务器、AD、NTFS |
| FSx Lustre | Lustre | Scratch / Persistent（具体部署类型决定） | HPC、并行计算、S3 数据集 |
| FSx ONTAP | NFS / SMB / iSCSI | Single-AZ / Multi-AZ | NetApp、混合协议、tiering、SnapMirror |
| FSx OpenZFS | NFS | Single-AZ / Multi-AZ（依配置） | ZFS、低时延、快照、克隆 |
| S3 | Object API | 区域资源，存储类决定 AZ 冗余 | 海量对象、备份、归档、静态内容 |

**决策顺序：接口/兼容性 → 持久性/故障范围 → 性能 → RPO/RTO → 成本 → 运维。** 不要先看便宜不便宜。S3 再便宜也不能直接替代必须保持 SMB/NTFS 的文件服务器。

## 1. Block storage：EBS、Instance Store、AMI

### EBS vs Instance Store
- EBS 是网络块设备，通常一个 volume 挂载同 AZ 的一个 EC2。实例停止时数据保留；终止时取决于 DeleteOnTermination（root volume 通常默认删除，检查配置）。
- Instance Store 是主机本地临时块设备；重启通常保留，stop/terminate 或底层磁盘故障可能丢失。适合 cache、临时计算结果，不是唯一持久副本。
- EBS volume 只能在其 AZ 挂载；snapshot 是区域级资源，从 snapshot 可以在区域内其他 AZ 建新 volume。跨 Region 需复制 snapshot。
- EBS Multi-Attach：支持相应 Provisioned IOPS SSD（考试传统 io1/io2），同 AZ 多实例共享块设备（最多 16 个支持的 Nitro 实例，受具体类型限制）。不自动提供共享文件系统或写入协调，应用必须支持集群并发写；不能代替跨 AZ HA。

### Volume types
| 类型 | 特点 | 场景 / 陷阱 |
|---|---|---|
| gp3 | 容量、IOPS、throughput 可分别配置（受规格比例和上限约束）；基本 3,000 IOPS / 125 MiB/s | 通用数据库、应用；gp2 burst credits 不够时优先 gp3 |
| gp2 | baseline IOPS 与容量相关，较小 volume 可 burst | 性能不足时扩容可能浪费容量 |
| io1/io2 | Provisioned IOPS SSD；io2 高耐久/高 IOPS | 关键数据库、严格延迟及 IOPS 要求；通常比 gp3 贵 |
| st1 | Throughput Optimized HDD | 大量顺序读写、日志、ETL；不可作为 boot volume |
| sc1 | Cold HDD | 不频繁访问的大型顺序数据；不可作为 boot volume |

计算：IOPS × I/O size 约等于 throughput，仍受 volume 与 EC2 EBS bandwidth 限制。性能不能只看 IOPS。
例：500 GiB gp2 baseline 约 1,500 IOPS；需要持续 6,000 IOPS 又不需扩容 → gp3 配 6,000 IOPS；并检查吞吐与实例上限。

### Snapshot / AMI
```mermaid
flowchart LR
    V[EBS volume AZ-A] --> S[Regional incremental snapshot]
    S --> V2[New EBS in AZ-B]
    S --> C[Copy snapshot to Region B]
    C --> V3[Restore EBS in Region B]
    S --> F[Fast Snapshot Restore enabled in recovery AZ]
    F --> V4[Fully initialized new volume]
    I[EC2 image and configuration] --> A[AMI + associated EBS snapshots]
    A --> N[Launch new EC2]
```
- EBS snapshot 是块级时间点备份，Standard tier 增量保存；删除旧 snapshot 不会破坏仍被其他 snapshot 引用的块。
- Snapshot 不是 live volume：恢复后新建 volume；普通恢复可能有首次访问延迟。Fast Snapshot Restore (FSR) 按 snapshot/AZ 激活并收费，须先 enabled，再创建 volume，立即获得完整性能（仍受实例/volume 上限限制）。也可按需要预热。
- Snapshot Archive：适合长期且极少恢复的独立快照，转换为完整快照，最低 90 天计费；恢复至 Standard 可能需至多 72 小时。频繁增量快照未必适合 archive。 
- AMI = 启动模板（OS、应用、配置、block device mappings 等）及相关快照；复制 AMI 跨 Region 会复制关联的 EBS snapshots。不能把 AMI 当作独立的持续复制。
- 单文件误覆盖：从 snapshot 建一个**额外** volume，mount 并复制所需文件，而不是替换生产磁盘。
- 加密：EBS 加密保护磁盘、snapshot、及实例与 EBS 间传输。已加密 volume/snapshot 不能直接取消加密。未加密 volume 可通过 snapshot copy 加密再恢复新 volume；跨账号分享加密 snapshot/AMI 要用可授权的 customer managed KMS key、分享资源及密钥（不能分享 AWS managed key）。

## 2. EFS：Linux shared file system

- NFSv4.0/4.1、POSIX 文件系统；多 EC2/ECS/EKS/Lambda 可同时访问（应用需要自行处理并发文件语义）。用量计费、容量自动伸缩。
- Regional：跨多个 AZ 冗余，通常每个使用的 AZ 建 mount target；One Zone：单 AZ、成本较低，不适合要求 AZ 故障仍可用的唯一副本。
- Mount target 是 VPC 中的网络入口，TCP 2049，security group 放行客户端。不是目录权限。
- EFS Access Point：应用专用入口，可强制 root directory 与 POSIX UID/GID；结合 IAM 策略限制应用只能使用指定 access point，防止绕过。

```mermaid
flowchart TD
    A[App A role] --> M[Mount target / NFS 2049]
    B[App B role] --> M
    M --> X[Access point A: UID 1001]
    M --> Y[Access point B: UID 1002]
    X --> D1[/app-a/]
    Y --> D2[/app-b/]
    subgraph EFS
    D1
    D2
    end
```

| 维度 | 选项 | 判断 |
|---|---|---|
| Performance mode | General Purpose | 大多数低延迟用途，默认推荐 |
| Performance mode | Max I/O（旧题常见） | 历史高并发场景，延迟更高；不是 Elastic throughput 的搭配 |
| Throughput | Elastic | 不可预测、突发、无需手动规划 |
| Throughput | Provisioned | 可预测、需要指定吞吐，独立于容量 |
| Throughput | Bursting | 基于 Standard 存储量和 burst credits |
| Storage class | Standard | 热数据 |
| Storage class | IA | 不频繁访问，仍可直接通过同一 NFS namespace 读取，有访问费用 |
| Storage class | Archive | 更冷的数据，支持条件取决于 EFS 配置；不是 S3 Glacier restore 模式 |

EFS Lifecycle management：自动在相应存储类之间迁移文件（根据访问时间等设置），不换 API 或路径。不要改成 S3 来省成本而让应用失去 NFS。
EFS Replication：托管异步文件系统复制；同/跨 Region 取决配置。初始复制完成后，多数文件系统 RPO 约 15 分钟而非严格保证。
灾难接管：删除 replication configuration → 等待 destination 可写 → 恢复端应用 mount destination；不能靠 IAM ClientWrite 解除复制时的只读保护。重新复制/回切需要另行配置。

## 3. FSx 四兄弟：按协议及业务选型

| FSx 类型 | 协议 / 技术 | 场景 | 关键词 |
|---|---|---|---|
| Windows File Server | SMB、NTFS、AD | 企业 Windows shares、SQL Server 共享文件场景 | Active Directory, NTFS ACLs, SMB, Multi-AZ, shadow copy |
| Lustre | 并行 Lustre 文件系统 | HPC、ML、基因研究、计算密集任务 | high throughput, S3 data repository, scratch/persistent |
| NetApp ONTAP | NFS、SMB、iSCSI | NetApp 迁移、混合协议、SSD+capacity pool | SnapMirror, FlexClone, tiering, deduplication |
| OpenZFS | NFS | ZFS 应用迁移、低延迟、高 IOPS、开发环境 | ZFS snapshot, clone, compression, NFS |

### Windows
- 原生 SMB、NTFS ACL 与 AD。要求 AZ failure 仍可用，选择 Multi-AZ（active/standby 文件服务器与自动故障转移）。
- SSD：低时延/高 IOPS；HDD：低 IOPS、较大文件、成本优先。**不能为了便宜迁移到 EFS IA**（NFS 不是 SMB）。
- HDD → SSD 支持原地升级；SSD → HDD 不支持原地降级。备份后 restore 到新 HDD 文件系统，做迁移与受控切换；官方要求目标配置兼容（恢复为 HDD 需要 Multi-AZ 或 Single-AZ 2 且容量至少 2,000 GiB）。不要先删除原系统。
- Shadow Copies：Windows VSS/Previous Versions，用户可恢复单个文件或目录；通常保留在文件系统上，不能代替独立备份。
- Data deduplication：消除重复数据块以节省存储容量，适用于重复文档等，评估性能影响。

### Lustre
```mermaid
flowchart LR
    S[S3 source data] -->|Data repository association / import| L[FSx for Lustre]
    L <-->|Parallel file I/O| EC[HPC EC2 fleet]
    L -->|Automatic export or export task| O[S3 result objects]
```
- Scratch：临时计算，数据不具备 Persistent 的冗余；结果需导出 S3。
- Persistent：长期数据、更高容错；不是自动跨 Region DR。
- 现有 S3 大数据集 + 应用要求 POSIX 文件接口 + 高并行吞吐 → Lustre。DRA 支持特定部署版本，不能假设所有 Scratch 版本支持 automatic export。

### ONTAP
- 多协议 NFS/SMB/iSCSI；需要 Windows/Linux 同时访问或现有 NetApp 功能时优先。
- SSD（hot） + 容量池（cold blocks）：tiering 保留原来的 namespace，不需要改 app 或替换 S3 object key；按访问需求配置 tiering policy。
- SnapMirror：ONTAP 到 ONTAP 的 volume replication（初次基线 + 增量/异步等按配置），用于迁移/DR；目标需要正确切换。
- Snapshots：同存储系统时间点；FlexClone：快速可写克隆；去重/压缩降低容量。

### OpenZFS
- NFS、ZFS snapshots、clone。单文件恢复：如果已开放 .zfs/snapshot 访问，复制旧文件回来，不必回滚整个 volume。
- Clone：引用原 snapshot 的数据，快速创建可写副本，仅新增更改占用额外容量；源 snapshot 仍需保留。Full copy：独立副本，复制需时间；与 clone 不同。
- OpenZFS 不是 Windows SMB/NTFS 服务器。

## 4. Recovery vocabulary：快照、备份、复制、HA

| 技术 | 本质 | 用途/局限 |
|---|---|---|
| Snapshot | 时间点数据视图（实现依服务） | 回到过去状态，可能依赖同存储；不保证跨 Region |
| Shadow Copy | Windows 文件历史版本（VSS） | 单文件/目录自助恢复 |
| Backup | 独立保留的恢复点 | 长期留存、恢复、跨账号/Region（按资源支持） |
| Replication | 同步/异步复制变化 | 降低 RPO；可能复制错误删除、损坏，不等于备份 |
| Clone | 可写副本，可能共享底层数据 | Dev/test、快速复制；不是独立灾备 |
| HA | 冗余与故障切换 | 保持服务运行，通常应对组件/AZ 故障 |
| DR | 灾难后恢复业务 | 需要数据、应用、网络、DNS、权限和演练 |

| 恢复粒度 | 正确操作 |
|---|---|
| S3 单文件覆盖 | 读取上一 object version，再复制到原 key |
| S3 普通删除 | 如版本控制启用，删除 delete marker 使旧版重新可见 |
| EBS 单文件覆盖 | snapshot → 新 volume → mount → copy file |
| FSx Windows | Shadow Copies / Previous Versions（有相应快照） |
| OpenZFS | 从可访问的 snapshot 目录复制单文件 |
| 整体故障 | 使用相应 backup/snapshot/replica 恢复，按需求选择 |

RPO = 最多可接受丢失的数据时间；RTO = 最多可接受恢复时长。
```mermaid
flowchart LR
    A[Last recoverable point] -->|RPO - data loss window| B[Disaster]
    B -->|RTO - service recovery window| C[Service restored]
```

| DR 策略 | 正常时 AWS 端 | 成本 / RTO（相对） |
|---|---|---|
| Backup & Restore | 只有备份和必要配置 | 最低 / 最慢 |
| Pilot Light | 核心数据服务运行，其余启动 | 较低 / 较慢 |
| Warm Standby | 完整缩小版应用运行 | 较高 / 更快 |
| Multi-site Active-Active | 两地服务流量 | 最高复杂度 / 通常最快 |

AWS Elastic Disaster Recovery (DRS)：agent 持续复制服务器变化块到 AWS staging area；灾难时启动 recovery instances。网络和 staging 能跟上时，可达秒级 crash-consistent RPO，典型 RTO 5–20 分钟；不是保证，不复制到 EFS 文件系统。MGN 主要用于服务器 lift-and-shift 迁移，不是长期 DR 编排选型。DMS 用于数据库 migration/CDC，而不是一般文件复制。

### AWS Backup
```mermaid
flowchart LR
    P[Backup Plan / Resource assignment] --> V[Backup Vault: recovery points]
    V --> C[Cross-Region / Cross-account copy where supported]
    C --> R[Recovery environment]
    V --> L[Retention / Vault Lock]
```
- Backup Plan、schedule、retention、tag-based assignment、vault、restore testing；支持资源范围以官方表为准。
- 跨账号复制通常要求同 AWS Organizations，资源与目的 vault 加密、权限、Region 支持均要检查。源 AWS-managed key 对部分服务不能跨账号共享；独立备份管理的资源有不同加密规则。
- Vault Lock Governance：有足够权限可解除保护；Compliance：宽限期至少 72 小时，结束后不能提前删除/改短 retention（包括 root）。WORM、勒索软件防护。
- Vault Lock 保护备份恢复点，不是生产数据删除保护、不是 KMS 密钥防删。不要把 AWS Backup Vault Lock 与 S3 Object Lock 或 Glacier Vault Lock 混为一谈。

## 5. Hybrid storage / 迁移：DataSync、Storage Gateway、Transfer Family

```mermaid
flowchart TD
    A[On-premises] --> N{Requirement}
    N -->|Migrate/scheduled files| DS[DataSync agent and task]
    DS --> S[S3 / EFS / FSx]
    N -->|Keep local file protocol / hybrid access| FG[S3 File Gateway]
    FG --> O[S3 objects + local cache]
    N -->|iSCSI block + backups| VG[Volume Gateway]
    N -->|Virtual tapes| TG[Tape Gateway]
    N -->|Continuous server disk DR| DRS[Elastic Disaster Recovery]
    N -->|Database full load + CDC| DMS[DMS]
    N -->|SFTP/FTPS/FTP clients| TF[Transfer Family]
    TF --> SF[S3 or EFS]
```
| 服务 | 接口 | 考试场景 | 不适合 |
|---|---|---|---|
| DataSync | NFS/SMB/HDFS/Object 等 → AWS 存储 | 大规模、校验、调度、增量文件迁移 | 秒级 server block DR、持续本地文件网关 |
| S3 File Gateway | 本地 SMB/NFS → S3 | 保留本地文件界面、热数据 cache、可供云端对象使用 | 把 S3 变成完整 POSIX/NTFS 文件系统 |
| Volume Gateway cached | iSCSI | 主数据在 AWS，热数据本地 cache | 文件协议访问 |
| Volume Gateway stored | iSCSI | 完整主数据在本地，异步备份到 AWS | 主数据仅在云端 |
| Tape Gateway | iSCSI 虚拟磁带 | 复用磁带备份软件，云端 archive | 直接 NFS 共享 |
| Transfer Family | SFTP、FTPS、FTP（按支持） | 保留客户文件传输协议、托管 endpoint | 专用文件系统复制 |
| DRS | Block-level | 整个服务器 DR，秒级 RPO 条件 | NFS→EFS 文件迁移 |
| Snowball Edge（历史题） | 离线物理设备 | 巨量数据，网络时间超限 | 新客户已不可订购 Snow Family |

DataSync 典型迁移：initial full copy（源仍运行）→ recurring incremental copy → 暂停源写入 → final sync + verification → cutover。支持的文件/元数据随端点类型而异；AWS 存储间迁移通常不需本地 agent；不等于实时双向文件同步。 
传输时间估算：时间秒 = 数据字节数 × 8 / 可用带宽 bits/s。500 TB / 100 Mbps 理论约 463 天，不含协议开销；1 Gbps 约 46 天。网络条件不满足时考虑离线方案。新客户当前评估 Data Transfer Terminal（客户携带介质到站点高速上传）、合作伙伴方案或 DataSync；旧题仍可能考 Snowball。

## 6. S3 基础 / Storage Classes / Lifecycle

- 区域级 bucket、全局命名限制；key 是对象标识，prefix 不是传统目录；S3 是 object storage，不是块设备，不能直接充当普通文件系统。
- S3 对成功 PUT/DELETE 后的 GET、LIST 提供强一致性；CRR/SRR 是异步，仍存在复制延迟。
- S3 Standard 等多 AZ 类别设计 11 个 9 durability；durability ≠ availability，One Zone 类别不抗整个 AZ 丢失。

| Storage class | 典型访问 | 恢复 | 最低计费时长（常见通用 bucket） |
|---|---|---|---|
| Standard | 频繁 | 毫秒，无 restore | 无 |
| Intelligent-Tiering | 未知/变化 | 默认在线层毫秒；可选 archive 层需 restore | 无最低存储时长；监控/自动分层费用，<128 KB 不自动分层 |
| Standard-IA | 每月少量 | 毫秒，无 restore；取回费 | 30 天，最小计费对象 128 KB |
| One Zone-IA | 可重建冷数据 | 毫秒；单 AZ | 30 天，128 KB |
| Glacier Instant Retrieval | 每季度很少 | 毫秒，无 restore；取回费 | 90 天，128 KB |
| Glacier Flexible Retrieval | 罕见 | 分钟至小时；restore | 90 天 |
| Glacier Deep Archive | 长期合规冷档 | 小时级 restore（常见 12 小时标准、48 小时批量） | 180 天 |

提醒：实际成本与存储量、访问率、请求次数、数据取回、最小对象计费、生命周期转换费用相关。别只看 GB-month。
- RTO 毫秒 + AZ 冗余 + 极少访问 → Glacier Instant Retrieval / Standard-IA 按频率与费用比较；不是 Flexible/Deep Archive。
- 不可预测访问 → Intelligent-Tiering；可复现的次要数据且可接受 AZ 丢失 → One Zone-IA。
- Lifecycle：transition（改变存储类）、expiration（删除）、noncurrent version transitions/expiration、abort incomplete multipart uploads。Versioning 下 current expiration 通常创建 delete marker，而非永久删除历史版本。历史对象清理要单独设置 noncurrent expiration。
- 小对象转换有默认限制（通常 <128 KB 不转换，历史规则/显式过滤可不同）。注意最短计费期限以及多数向更冷类别转换的规则。S3 Analytics 帮助判断分层；不是复制器。
- Requester Pays：请求与下载等费用由请求方付（bucket owner 仍付存储），适合共享大型数据集，不用于匿名访问。
- S3 Express One Zone：单 AZ directory bucket，高性能、低延迟、高请求率；不符合跨 AZ 冗余要求。

## 7. S3 Versioning / Replication / WORM 

```mermaid
flowchart LR
    UP[PUT object v1 v2] --> B[Source bucket: versioning]
    B -->|Async SRR / CRR| R[Destination: versioning]
    B -->|Older objects via Batch Replication| R
    B --> P[Recovery from previous versions]
    B --> W[Object Lock retention / legal hold]
```
- Versioning：覆盖产生新版本；普通 DELETE 添加 delete marker；指定 versionId DELETE 可永久删除版本（受锁定限制）。启用后只能 suspend，不能退回从未启用状态。历史版本产生费用。
- MFA Delete：root 配置，对永久删除特定版本和改变 versioning 状态增加 MFA 要求；不是普通 GET/PUT/MFA 登录。
- SRR = same Region；CRR = cross Region；源/目标 versioning，复制角色与目标授权；新对象异步复制；历史或失败对象可用 Batch Replication。
- Delete marker replication 需启用且有规则限制；生命周期生成的 delete markers 不会复制，指定版本的永久删除不复制。默认复制不是防误删备份。
- RTC：15 分钟复制时间目标与 SLA/metrics；AWS 官方不同页面存在 99.9% 与 99.99% 表述差异，考试重点是 15 minutes + RTC，而不是把它当作 100% 保证。查看 SLA 以确认具体口径。
- SSE-KMS CRR：显式 opt-in 加密对象复制 → 指定目标 Region 的 KMS key → replication role 对源 key 有 decrypt、目标 key 有 encrypt 等相应权限。跨账号通常选目标账号 customer managed key 并配置 key policy。不是简单共享源 Region ARN。
- S3 Object Lock：versioning enabled，WORM 对指定 object version 生效。
  - Governance：特殊权限与 bypass 操作可以绕过。
  - Compliance：期限内 root 也不能删除/缩短锁定。
  - Legal Hold：无固定到期时间，授权者可解除；适合诉讼调查。
  - 锁定旧版本不禁止添加新版本；对象版本保护不同于停止所有写入。
- Glacier Vault Lock 是传统独立 Glacier vault 的合规锁，不是 S3 Glacier storage class 默认功能。

## 8. Encryption / KMS

```mermaid
flowchart TD
    A[Application uploads plaintext via TLS] --> S[S3]
    S -->|GenerateDataKey| K[KMS key in Region A]
    K -->|Plaintext + encrypted data key| S
    S --> E[Object encrypted with data key]
    S --> D[Encrypted data key stored with object]
    D -->|Decrypt on read, with authorization| K
    K -->|Plaintext data key| S
```
KMS key 通常是加密/解密 data key 的 key；真正加密对象的是 data key（envelope encryption）。服务用明文 data key 后丢弃；持久保存密文 data key。KMS 负责密钥管理，不是把 100 GB object 发给 KMS 加密。
| 模式 | 执行者 | 密钥管理 | 选型 |
|---|---|---|---|
| SSE-S3 | S3 | S3 管理 | 默认新对象加密、最低管理复杂度 |
| SSE-KMS | S3 | AWS KMS 密钥 | 密钥授权、审计、customer control |
| DSSE-KMS | S3 | 双层服务端加密 | 明确双层加密合规 |
| SSE-C | S3 | 客户每次请求提供密钥 | 客户控制密钥、不让 S3 持久保存密钥；需 HTTPS，核实当前 bucket 支持配置 |
| Client-side | 客户端 | 客户或 KMS | plaintext 不应离开客户端 |
| TLS | 网络 | 证书 | in-transit，与 at-rest 无冲突 |

- 默认加密变化只影响后续写入；历史对象可以用 Inventory + S3 Batch Operations 更新加密。
- S3 Bucket Key：KMS 生成 time-limited bucket-level key，S3 基于它生成独立 data key，减少 KMS requests，最高可降低 99% KMS 请求成本；不是关闭 SSE-KMS。
- KMS key 是区域资源。Multi-Region Key 的相关主/副本有相同 key material/key ID，但各自 Region ARN、policy 等独立；使用地区对应的 key resource。S3 SSE-KMS 通常按区域使用各自 key；不是 MRK 就自动免除复制重加密流程。
- Customer managed key 可改 key policy、授权跨账号、控制 rotation；AWS managed key policy 不能由客户改以分享跨账号。
- KMS rotation 更新同一逻辑 key 的 key material，旧材料用于解密，ARN 不变；不会自动把已存数据全部重新加密。
- S3 GET SSE-KMS 需 kms:Decrypt；PUT 需 kms:GenerateDataKey，multipart 还可能需 Decrypt；身份、key policy、其他限制均要满足。

## 9. Security / Networking / CDN

### 权限是四道独立边界
```mermaid
flowchart LR
    I[IAM principal] --> E[Endpoint policy if used]
    E --> B[S3 bucket policy and BPA]
    B --> S[S3 object]
    S -. decrypt request .-> K[KMS key policy]
    X[External path] --> B
```
| Policy | 控制范围 |
|---|---|
| IAM Identity policy | 此身份能做什么 |
| Bucket policy | 此资源允许谁、什么操作、何种来源 |
| VPC Endpoint policy | 通过此 endpoint 的请求能访问什么 |
| KMS key policy | 谁可使用或管理 KMS key |
| SCP / permission boundary | 额外的授权上限；不独立授予权限 |

同账号一般 identity 或 resource allow 即可（受边界和否决等限制）。跨账号直接访问：调用方 IAM + 资源方 policy 双方授权；加密场景还需要 KMS 双方授权。Explicit Deny 优先。
Block Public Access（BPA）不等于 Block Cross-account；指定可信外部 role 的 non-public 授权可以保留 BPA。新建 bucket 默认 BPA、Bucket Owner Enforced（ACL disabled）；不要为了跨账号直接公开 bucket。

```mermaid
flowchart LR
    subgraph Account_B
    R[Role: s3 GetObject and kms Decrypt]
    end
    subgraph Account_A
    B[S3: bucket policy allows B role]
    K[KMS: key policy allows B role]
    end
    R --> B
    B --> K
```

### Gateway Endpoint vs Interface Endpoint
| 特性 | Gateway | Interface |
|---|---|---|
| 机制 | 路由表 / prefix list | PrivateLink ENI + private IP |
| 服务 | S3、DynamoDB | 很多 AWS 服务，含 S3 |
| SG | endpoint 无 SG | endpoint ENI 有 SG |
| 价格 | endpoint 免费 | 按小时/AZ 与流量计费 |
| VPC 内同 Region 低成本 | 首选 | 可行但通常多余 |
| 通过 VPN/DX/TGW/Peering 共享访问 | 不支持把远端流量通过 gateway endpoint 转发 | 支持相应路由/DNS/SG |

- 只允许经过某指定 endpoint 访问 bucket：Bucket policy explicit Deny + StringNotEquals / aws:SourceVpce；Endpoint policy 只能限制走该路径的流量，无法阻止绕行。
- 只限制某条路径可访问哪些 bucket：Endpoint policy。
- aws:SecureTransport=false + Deny 强制 TLS（考虑 AWS 服务调用例外）。注意过于严格 deny 可能阻断 console、CloudFront 或其他服务调用。
- 本地通过 VPN/DX private connection 访问 S3，需私有 IP：Interface Endpoint。可组合 inbound Route53 Resolver + interface endpoint、VPC 内 gateway endpoint，以优化费用。

### Presigned URL / CloudFront
```mermaid
flowchart LR
    U[Browser] -->|Request authorization| A[Backend IAM role]
    A -->|Presigned URL| U
    U -->|Direct PUT or GET, temporary signature| S[Private S3]
    V[Viewer] -->|Signed URL or cookie for private content| C[CloudFront]
    C -->|OAC signed origin requests| S
```
- Presigned URL：限定 object、HTTP operation、expiry；签发者必须有权限，使用临时凭证时 URL 不能超过凭证有效期；bearer token，获得 URL 者可用，无需给用户长效 AWS credentials。Browser cross-origin 上传需配置 CORS。
- CloudFront signed URL（单资源）/signed cookie（多资源）：控制 viewer→CloudFront。
- OAC（推荐于 OAI）：控制 CloudFront→S3，bucket policy 指定 CloudFront service principal 和 Distribution SourceArn。SSE-KMS 还需 key policy。OAC 不能单独限制最终用户访问 CloudFront。
- 普通 S3 REST endpoint 可做 private origin；S3 static website endpoint 不支持 OAC/OAI，仅 HTTP origin（CloudFront 可提供 viewer HTTPS，但 origin website endpoint 仍 HTTP）。
- S3 Access Points：每团队/应用专用 endpoint 与 policy，可限定 VPC；不要与 EFS Access Point（POSIX directory/identity）混淆。
- CORS 只是浏览器跨源控制，不代替 IAM/签名。S3 Access Logs / CloudTrail S3 data events / Storage Lens：分别用于请求日志、对象 API 审计（data events 配置、收费）、存储用量/活动分析；日志目标勿形成循环。

## 10. S3 Performance / Data processing

```mermaid
flowchart LR
    U[Global client] --> E[Edge location]
    E -->|AWS optimized path| S[S3]
    B[Large file] -->|Parallel parts and retry| S
    S -->|Object event| Q[SQS / SNS / Lambda / EventBridge]
    I[S3 Inventory or CSV] --> O[Batch Operations]
    O --> S
```

| 性能/运维问题 | 解决方案 |
|---|---|
| 单个大文件上传、网络不稳定 | Multipart Upload：并行、只重传失败 part |
| 全球用户跨地域上传 | Transfer Acceleration：edge + 优化网络路径，不是 CDN 缓存 |
| 两种限制都存在 | TA + Multipart 可组合 |
| 大文件并行下载 | Byte-Range GET |
| 重复 GET 静态内容 | CloudFront caching |
| 高频并发 API | 多 prefix、并行请求、逐步增加负载；不必随机化 key |
| 503 Slow Down | Exponential backoff + retry |
| Abandoned Multipart Parts | Lifecycle AbortIncompleteMultipartUpload |
| 大批现有对象操作 | Inventory/CSV Manifest + Batch Operations |
| 对象新增触发处理 | Event Notifications |

Multipart：CreateMultipartUpload → UploadPart → CompleteMultipartUpload；100 MB 起建议考虑，单次 PUT 最大约 5 GB（按官方 API 限制）；10,000 parts、每 part 5 MiB–5 GiB（最后一块例外）。现行官方 multipart limits 显示最大 48.8 TiB；旧课件 5 TB 是历史限制。失败未完成的 parts 计费直到完成/abort；7 天 lifecycle abort 不会删除已完成 object。
S3 Event Notifications：Lambda（直接处理）、SQS Standard（buffer）、SNS（fan-out）、EventBridge（复杂路由、FIFO target）。至少一次投递、可能重复/乱序；业务幂等是必需。S3 不能直接发送 SQS FIFO，EventBridge 可以路由；FIFO 不能恢复上游丢失的原始事件顺序。防 recursive invocation：input/output 不同 bucket 或监听指定 input prefix。
S3 Batch Operations：对 manifest 内对象做 copy/tag/restore/encryption/Lambda/Batch Replication 等（按操作限制）；completion report。S3 Inventory 是对象清单，不执行更改；Storage Lens 是指标、趋势，不是对象更新；Lifecycle 是按规则/年龄处理。

## 11. Yi 的错题重点（优先复习）

| 已观察到的混淆 | 正确思维 | 练习题 |
|---|---|---|
| SMB + AD + NTFS 选 OpenZFS | 先保留协议；Windows FSx Multi-AZ | Q13 |
| 低访问频率就选 EFS IA 替代 Windows | 同一种服务内部成本优化：FSx Windows HDD | Q14 |
| SSD 可以原地降 HDD | backup/restore 到新 HDD FS + cutover | Q15 |
| ONTAP 冷数据直接搬 S3 Glacier | ONTAP capacity pool tiering 保留 namespace | Q16 |
| 单文件恢复整个 FS/volume | 恢复粒度匹配，复制单文件 | Q17/Q18 |
| EFS failover 开启 Multi-Attach | 删除 replication config + mount replica | Q19 |
| DataSync 代替秒级 block DR | EFS Replication / DRS 分别适配 | Q20 |
| CRR 使用源 KMS key | 目标 Region key + 显式 opt-in + 双方授权 | Q21 |
| Vault Lock Governance vs Compliance | root 不能删：Compliance + grace period | Q9 |
| 跨账号访问必须关闭 BPA | 非公开的指定角色授权；还要 KMS key policy | Q10 |
| Endpoint Policy 能禁止绕过 endpoint | Bucket Policy Deny + SourceVpce | Q11 |
| worldwide → TA，忽略 single PUT | 10–100 GB 必须分段；部分重传 + abort lifecycle | Q12 |
| EFS Access Point 与 Mount Target | 目录/UID 与网络入口不是同一层 | Q3（这次答对） |
| DataSync cutover | Full + incremental + pause writes + final sync | Q6（这次答对） |

最近一次可见结果：Q3/Q6 对，Q9/Q10/Q11/Q12 错；其余未展示，若全对则 8/12。三道多选各选中一个对项，但全题不算对。不是所有存储题正确率的统计。
**判题口诀：先圈不可违反的硬条件，逐字验证选项后半句。Cross-account ≠ Public；network path ≠ resource authorization；replication ≠ backup；cost optimization ≠ change protocol。**

## 12. 15 分钟复习顺序
1. 3 分钟：选型总表（protocol + AZ + storage type）。
2. 3 分钟：Snapshot、单文件恢复、RPO/RTO、DRS/DataSync。
3. 3 分钟：S3 class、versioning、CRR、WORM。
4. 4 分钟：KMS、跨账号、endpoint/bucket policies、OAC。
5. 2 分钟：Multipart、TA、Event、Batch。
随后在配套题库中先做 Q9–Q21，全部正确后再做综合新场景。多选按整组答案计分，不能以选中一项算通过。

## 13. 参考资料与版本说明
来源：项目内 AWS Certified Solutions Architect Slides v45.pdf 的 EC2 storage、S3 基础/高级/安全、advanced storage、DR/migration/backup 相关章节；本聊天的教学、题目与截图；以及 AWS 官方文档。以下链接便于核对重点，不声称已逐页核对整个 AWS 服务目录。
- [EBS volume types](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-volume-types.html) · [Fast Snapshot Restore](https://docs.aws.amazon.com/ebs/latest/userguide/ebs-fast-snapshot-restore.html) · [Snapshot archive](https://docs.aws.amazon.com/ebs/latest/userguide/snapshot-archive-considerations.html)
- [EFS Access Points](https://docs.aws.amazon.com/efs/latest/ug/efs-access-points.html) · [EFS replication](https://docs.aws.amazon.com/efs/latest/ug/efs-replication.html) · [Failover](https://docs.aws.amazon.com/efs/latest/ug/delete-replications.html)
- [FSx Windows storage types](https://docs.aws.amazon.com/fsx/latest/WindowsGuide/managing-storage-configuration.html) · [Restore backup](https://docs.aws.amazon.com/fsx/latest/WindowsGuide/how-to-restore-backups.html) · [Lustre repository](https://docs.aws.amazon.com/fsx/latest/LustreGuide/overview-dra-data-repo.html)
- [ONTAP migration](https://docs.aws.amazon.com/fsx/latest/ONTAPGuide/migrate-files-to-fsx-datasync.html) · [OpenZFS clones](https://docs.aws.amazon.com/fsx/latest/OpenZFSGuide/creating-volumes.html)
- [DataSync](https://docs.aws.amazon.com/datasync/latest/userguide/what-is-datasync.html) · [Changed data options](https://docs.aws.amazon.com/datasync/latest/userguide/configure-metadata.html) · [DRS RPO/RTO](https://docs.aws.amazon.com/drs/latest/userguide/CloudEndure-Concepts.html) · [Snow availability change](https://docs.aws.amazon.com/snowball/latest/developer-guide/snowball-edge-availability-change.html)
- [Backup Vault Lock](https://docs.aws.amazon.com/aws-backup/latest/devguide/vault-lock.html) · [Cross-account backup](https://docs.aws.amazon.com/aws-backup/latest/devguide/create-cross-account-backup.html)
- [S3 storage classes](https://docs.aws.amazon.com/AmazonS3/latest/userguide/storage-class-intro.html) · [Glacier classes](https://docs.aws.amazon.com/AmazonS3/latest/userguide/glacier-storage-classes.html) · [Object Lock](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html)
- [S3 RTC (99.9% wording)](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-time-control.html) · [Replication config (99.99% wording)](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-add-config.html) · [KMS replication](https://docs.aws.amazon.com/AmazonS3/latest/userguide/replication-config-for-kms-objects.html)
- [KMS rotation](https://docs.aws.amazon.com/kms/latest/developerguide/rotate-keys.html) · [S3 Bucket Keys](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-key.html) · [S3 default encryption](https://docs.aws.amazon.com/AmazonS3/latest/userguide/bucket-encryption.html)
- [Cross-account IAM](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_evaluation-logic-cross-account.html) · [Block Public Access](https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html) · [Endpoint policies](https://docs.aws.amazon.com/us_en/AmazonS3/latest/userguide/example-bucket-policies-vpc-endpoint.html) · [Gateway endpoint](https://docs.aws.amazon.com/vpc/latest/privatelink/vpc-endpoints-s3.html) · [PrivateLink](https://docs.aws.amazon.com/AmazonS3/latest/userguide/privatelink-interface-endpoints.html)
- [Presigned URLs](https://docs.aws.amazon.com/AmazonS3/latest/userguide/using-presigned-url.html) · [CloudFront OAC](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-restricting-access-to-s3.html)
- [Multipart limits](https://docs.aws.amazon.com/AmazonS3/latest/userguide/qfacts.html) · [Abort incomplete](https://docs.aws.amazon.com/AmazonS3/latest/userguide/mpu-abort-incomplete-mpu-lifecycle-config.html) · [Transfer Acceleration](https://docs.aws.amazon.com/AmazonS3/latest/userguide/transfer-acceleration.html) · [S3 performance](https://docs.aws.amazon.com/AmazonS3/latest/userguide/optimizing-performance.html) · [Event destinations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/notification-how-to-event-types-and-destinations.html) · [Batch Operations](https://docs.aws.amazon.com/AmazonS3/latest/userguide/batch-ops.html)

