# AWS SAA-C03 — Storage Architecture Question Bank

> 2026-12-22 | 36 English scenario-based questions | 27 single-select + 9 select-two  
> Original practice questions, inspired by Tutorials Dojo-style difficulty; not copied from TD or a real examination.  
> Q1–12: condensed restatement of the last comprehensive quiz, options in their original authored order (the interactive quiz may shuffle them).  
> Q13–21: reconstructed from your previous error screenshots and discussions, not verbatim transcripts of unavailable quizzes.  
> Q22–36: additional original practice to cover other storage architecture topics.  
> Answer key and individual option explanations are at the end. Companion: SAA-C03_Storage_Architecture_Review.md.

## Instructions
- Choose ONE unless the question says Select TWO.
- Each multiple-select question counts as correct only when the entire answer set matches.
- Suggested time: 60 minutes for 36 questions. First redo Q9–21 to validate the known weak points.
- In every question, identify the hard constraints first: interface, fault boundary, RPO/RTO, security, performance, cost, and operational overhead.

## Part A — Comprehensive quiz recap (Q1–12)

### Q1
A transaction processing application uses a 500 GiB gp2 EBS volume. Latency increases after burst credits are depleted. The workload requires 6,000 sustained IOPS, the instance has sufficient EBS bandwidth, and no additional capacity is required. Which solution is MOST cost-effective?

A. Increase gp2 capacity to 2,000 GiB.  
B. Convert to io2 with 6,000 IOPS.  
C. Convert to gp3, retain capacity, and provision 6,000 IOPS.  
D. Convert to st1 and increase capacity.

### Q2
An application uses a 2 TiB EBS volume and periodic snapshots. During recovery testing in a different AZ, initial reads from restored volumes are slow. The company must eliminate first-read initialization penalties without continuously maintaining a duplicate volume. What should it do?

A. Enable snapshot encryption and increase restored volume IOPS.  
B. Enable EBS Fast Snapshot Restore for the snapshot in the recovery AZ and wait until it is enabled before creating the volume.  
C. Copy the snapshot to another Region and back before restoring.  
D. Enable EBS Multi-Attach between the two AZs.

### Q3
Several ECS applications share a Regional EFS file system. Each application must be restricted to its own directory and use a predefined POSIX user and group. The company must keep one file system and minimize code changes. Which solution is best?

A. Create an EFS mount target per application with a separate security group.  
B. Grant separate IAM roles ClientMount and ClientWrite on the entire file system.  
C. Create separate EFS lifecycle policies for each directory.  
D. Create an access point per application with its own root directory and POSIX identity; restrict IAM access to that access point.

### Q4
A genomics company stores 150 TB in S3. Hundreds of Linux EC2 instances require a POSIX-compatible file system with high aggregate parallel throughput. Applications cannot use the S3 API. Results must return to S3 without a custom import/export pipeline. What is best?

A. FSx for Lustre with a supported S3 data repository association and import/export policies.  
B. EFS Elastic Throughput with periodic DataSync transfers.  
C. FSx for ONTAP with capacity pool tiering.  
D. A single io2 Multi-Attach volume for all instances and scheduled S3 synchronization.

### Q5
An on-premises NetApp ONTAP system serves NFS and SMB. The enterprise must establish an AWS disaster recovery environment using native ONTAP volume replication with incremental updates after an initial baseline. Which solution has the LEAST operational overhead?

A. FSx for Windows with DFS Replication.  
B. FSx for ONTAP with periodic DataSync transfers.  
C. FSx for ONTAP with NetApp SnapMirror.  
D. FSx for OpenZFS using ZFS snapshots.

### Q6
An on-premises NFS server contains 80 TB. The company wants to migrate to EFS over Direct Connect while keeping the source operational during the initial transfer. Later tasks should copy changed data, preserve supported POSIX metadata, and minimize final downtime. What should it do?

A. Use Elastic Disaster Recovery to replicate source blocks directly into EFS.  
B. Use a DataSync agent, initial full transfer, recurring incremental tasks, pause source writes, final synchronization, and cutover.  
C. Configure EFS Replication from the on-premises NFS server.  
D. Use S3 File Gateway and mount its S3-backed share as the destination EFS file system.

### Q7
An insurer stores 300 TB of claim documents in S3 for seven years. Each object is 5–100 MB. Only 0.1% of bytes are retrieved per quarter; objects must be immediately available without a restore operation and survive loss of an AZ. Which class is MOST cost-effective?

A. S3 One Zone-IA.  
B. S3 Glacier Deep Archive.  
C. S3 Standard-IA.  
D. S3 Glacier Instant Retrieval.

### Q8
A bucket contains 40 million SSE-S3 encrypted objects. A policy requires all objects to use a designated customer managed KMS key. Default bucket encryption is now SSE-KMS, but historical objects remain SSE-S3. Which managed and auditable solution addresses these existing objects?

A. Identify affected objects using S3 Inventory and update encryption with S3 Batch Operations.  
B. Enable S3 Bucket Keys and wait for existing objects to inherit encryption.  
C. Transition existing objects to Standard-IA using Lifecycle.  
D. Enable automatic KMS key rotation.

### Q9
A company backs up EBS, EFS, and RDS using AWS Backup. Compromised administrator credentials must not allow early deletion of backup recovery points. Even the root user must be unable to delete them before their retention periods expire. Which solution meets the requirement?

A. AWS Backup Vault Lock governance mode.  
B. Deny deletion through IAM policies attached to existing administrator roles.  
C. AWS Backup Vault Lock compliance mode with appropriate retention and expired grace period.  
D. Customer managed KMS encryption and automatic rotation.

### Q10 — Select TWO
An application role in Account B directly reads private objects in Account A's S3 bucket, without assuming a role in A. The objects use a customer managed KMS key owned by A. The role already has identity permissions for s3:GetObject and kms:Decrypt. No explicit denies apply. Which TWO additional actions are required?

A. Grant the role s3:GetObject in the bucket policy in Account A.  
B. Disable S3 Block Public Access in Account A.  
C. Allow the role to use kms:Decrypt in the key policy in Account A.  
D. Create a new key with the same alias in Account B.

### Q11 — Select TWO
EC2 instances in private subnets access an S3 bucket in the same Region via NAT. Direct object access must be restricted to one designated VPC endpoint, even for otherwise-authorized credentials used from outside the VPC. The solution must have the lowest additional networking cost. IAM permissions are already configured. Which TWO actions are needed?

A. Create interface endpoints in each AZ with private DNS.  
B. Create an S3 gateway endpoint associated with private subnet route tables.  
C. Configure only an endpoint policy allowing the confidential bucket.  
D. Deny object requests at the bucket using a condition on aws:SourceVpce that matches requests not from the designated endpoint.

### Q12 — Select TWO
Worldwide customers upload 10–100 GB videos directly to S3 over unreliable connections, and frequently abandon uploads. Improve reliability and throughput while automatically removing stored parts of abandoned uploads after seven days without affecting completed objects. Which TWO actions meet the requirements?

A. Use Multipart Upload, parallel part transfers, and retry only failed parts.  
B. Use Transfer Acceleration and continue single PUT requests for entire videos.  
C. Expire all objects seven days after creation using Lifecycle.  
D. Set AbortIncompleteMultipartUpload to seven days using Lifecycle.

## Part B — Previous weak points (Q13–21)

### Q13
A financial services company is moving on-premises Windows file shares to AWS. Employees must retain existing AD credentials, NTFS permissions, and SMB shares. The file system must remain available during an AZ outage. Which solution meets all requirements?

A. Amazon EFS Regional.  
B. FSx for Windows File Server, Multi-AZ.  
C. FSx for OpenZFS, Multi-AZ.  
D. FSx for Lustre, Persistent.

### Q14
A company uses FSx for Windows to store 40 TB of large departmental documents. Files are accessed infrequently, disk IOPS needs are low, and existing Windows file permissions must be retained. What configuration is MOST cost-effective for the workload?

A. FSx for Windows using HDD storage.  
B. Amazon EFS Infrequent Access.  
C. FSx for Lustre Scratch.  
D. FSx for Windows using SSD storage.

### Q15
An existing Multi-AZ FSx for Windows file system has 30 TiB of SSD storage. Its workload has changed to infrequently accessed documents and monitoring confirms HDD performance is sufficient. The company wants lower storage costs while retaining Windows file compatibility. What should it do?

A. Switch storage type directly from SSD to HDD in place.  
B. Apply an S3 Lifecycle policy to its files.  
C. Migrate to EFS Archive.  
D. Create a backup, restore to a new FSx for Windows file system configured with HDD, and perform a controlled cutover.

### Q16
FSx for NetApp ONTAP stores 200 TB of engineering data. Only 10% is frequently accessed. The company must optimize storage costs while preserving the file namespace and without changing application code. Which solution is best?

A. Replace old file paths with S3 Glacier Deep Archive object keys.  
B. Enable appropriate ONTAP storage tiering so inactive blocks move to the capacity pool.  
C. Migrate all data to EFS One Zone.  
D. Store all cold data on additional premium SSD volumes.

### Q17
A developer accidentally overwrites a file on FSx for OpenZFS. A snapshot with the original file exists and clients can access its snapshot directory. The team must recover only that file without rolling back changes to any other file. What is the best action?

A. Restore the entire file system from AWS Backup and replace production.  
B. Roll back the complete volume to the snapshot.  
C. Copy the original file from the accessible snapshot directory to its live path.  
D. Enable automatic S3 replication.

### Q18 — Select TWO
One application stores documents in versioned S3; another stores files on EBS with recent snapshots. Each must recover an accidentally overwritten file without reverting unrelated changes. Which TWO procedures should be used?

A. Retrieve the previous S3 object version and copy it to the current key.  
B. Discard the current EBS volume and replace it with a volume from the earlier snapshot.  
C. Create a separate EBS volume from the correct snapshot, mount it, and copy only the required file.  
D. Delete the bucket and recreate it in another Region.

### Q19 — Select TWO
An EFS cross-Region replication source becomes unavailable. Application servers and networking are already ready in the recovery Region. Applications must resume reads and writes on the existing replica. Which TWO actions should the company take?

A. Enable EFS Multi-Attach on the replica.  
B. Delete the EFS replication configuration to make the replica writable.  
C. Keep replication unchanged and grant IAM ClientWrite.  
D. Mount the destination EFS from the recovery application servers.

### Q20 — Select TWO
An enterprise needs disaster recovery for two workloads. EFS requires managed cross-Region file system replication with a typical 15-minute RPO. On-premises servers require continuous block replication to AWS with seconds-level RPO under adequate network and staging conditions. Which TWO solutions meet the requirements?

A. Configure EFS Replication to another Region.  
B. Schedule DataSync to copy files to S3 every night.  
C. Configure AWS Elastic Disaster Recovery for the servers.  
D. Copy EBS snapshots once per day.

### Q21 — Select TWO
S3 CRR is configured between two versioned buckets in the same AWS account. The replication role has the required S3 permissions. SSE-S3 objects replicate, but customer-key SSE-KMS objects do not. Which TWO actions enable replication of newly uploaded SSE-KMS objects?

A. Specify a destination-Region KMS key and authorize required use of both source and destination keys by the replication role.  
B. Explicitly opt in to replication of SSE-KMS objects in the replication rule.  
C. Disable encryption on the source bucket.  
D. Configure the destination to use only the ARN of the source Region KMS key.

## Part C — Additional architecture practice (Q22–36)

### Q22
A company has a single final EBS snapshot of a retired server's disk. It must retain it for two years, rarely restore it, and can tolerate a recovery time of several days. Which solution minimizes ongoing snapshot storage cost?

A. Keep it in standard snapshot storage and enable FSR in every AZ.  
B. Restore it to an unattached gp3 volume.  
C. Move the snapshot to EBS Snapshots Archive.  
D. Copy it to another Region and retain both standard-tier snapshots.

### Q23
A rendering application writes temporary, reproducible scratch data to disks locally attached to its EC2 instances. The application checkpoints final results to S3 and does not need the scratch data after EC2 termination. Which storage option is most appropriate for high local I/O performance without purchasing persistent network volumes?

A. EC2 Instance Store.  
B. EBS io2 with Multi-Attach.  
C. Amazon EFS Regional.  
D. S3 Glacier Instant Retrieval.

### Q24
A media analysis workload uses a small EFS Regional file system. It runs short unpredictable bursts of high sustained throughput several times per month, with very little I/O otherwise. Throughput demand is not proportional to capacity. The team wants to avoid provisioning throughput or managing burst credits. Which change should it make?

A. Use Bursting Throughput and store unnecessary dummy files to increase capacity.  
B. Switch to General Purpose performance mode with Elastic Throughput.  
C. Provision throughput permanently at the maximum peak.  
D. Replace the EFS file system with EBS gp2 on each instance.

### Q25
A company uses FSx for Windows with many near-identical departmental documents and historical versions. It must preserve SMB access, NTFS permissions, and all original filenames. The company wants to reduce space consumed by redundant file content without modifying applications. Which feature should it evaluate first?

A. S3 Intelligent-Tiering.  
B. FSx for Windows shadow copy retention increase.  
C. FSx for Windows data deduplication.  
D. Replace the file system with ONTAP SnapMirror.

### Q26
A development team uses an FSx for OpenZFS volume containing a 10 TB dataset. Ten developers need isolated, writable test copies from the same stable snapshot. Each copy will modify only a small subset of data. The source snapshot can be retained. Which approach minimizes initial copy time and additional capacity?

A. Create ten full-copy volumes from the snapshot.  
B. Restore ten full file systems from backups.  
C. Let all developers mount and modify the production volume.  
D. Create ten clone volumes from the source snapshot.

### Q27
A company uses a legacy on-premises backup application that writes to virtual or physical magnetic tape. The company wants to preserve its backup workflow while storing backups in AWS and archiving tape data. Which service best fits?

A. S3 File Gateway.  
B. AWS Storage Gateway Tape Gateway.  
C. AWS Transfer Family SFTP server.  
D. Amazon EFS with a DataSync task.

### Q28
A local application requires an iSCSI disk interface and must retain the complete primary dataset on premises. The company also wants asynchronous backups of the block storage in AWS. Which architecture is most appropriate?

A. Stored Volume Gateway.  
B. Cached Volume Gateway.  
C. S3 File Gateway.  
D. Transfer Family with an S3 backend.

### Q29
A company receives reports from business partners through an existing SFTP-based integration. Partners must continue using SFTP and the company wants a fully managed endpoint that writes received files into S3. The partner-side integration cannot be modified to use an S3 SDK. What is best?

A. Expose an EFS mount target over the internet.  
B. Ask partners to use S3 Transfer Acceleration URLs.  
C. Deploy EC2-based FTP servers maintained by the company.  
D. Configure AWS Transfer Family with an S3 backend.

### Q30
A bucket contains millions of records accessed unpredictably. Some become hot again months after they were created. The application requires millisecond access at all times, and most objects are larger than 128 KB. The company wants to automate cost optimization without manual age-based transition rules. Which option is best?

A. Transition all objects to Glacier Deep Archive after 30 days.  
B. Use S3 Intelligent-Tiering without optional asynchronous archive access tiers.  
C. Use S3 One Zone-IA for every object.  
D. Keep all objects in Standard and manually monitor each key.

### Q31
An investigation requires selected versions in an Object Lock-enabled S3 bucket to remain protected indefinitely. The end date is not known. Only specifically authorized legal personnel may lift protection; the company does not want to guess a fixed retention date. Which mechanism is best?

A. Suspend versioning.  
B. S3 Object Lock compliance retention set to a fixed 30-day period.  
C. Apply S3 Object Lock legal holds to the affected versions.  
D. Enable MFA Delete on the bucket.

### Q32
A company has two versioned S3 buckets in different Regions with live CRR already enabled. It must also replicate a historical dataset created before the rule was enabled, without rewriting source objects to create new versions. Which solution requires the least operational effort?

A. Run an S3 Batch Replication job for the historical objects.  
B. Enable Transfer Acceleration on the destination.  
C. Enable Replication Time Control and assume historical objects will be copied.  
D. Configure noncurrent-version lifecycle expiration.

### Q33
A global streaming company hosts a private S3 bucket with premium videos. Subscribers need temporary access to multiple video objects through CloudFront. The S3 bucket must reject direct viewer requests, and content uses SSE-KMS. Which solution meets all requirements?

A. S3 presigned URLs for each subscriber and public CloudFront access.  
B. CloudFront OAI with S3 website endpoint.  
C. Use only CloudFront signed cookies and leave the bucket publicly readable.  
D. CloudFront signed cookies, OAC with a private REST S3 origin, and appropriate bucket and KMS key policies.

### Q34
A company has a symmetric customer managed KMS key with AWS-generated key material. The compliance team requires periodic rotation without changing the key ARN or rewriting historical encrypted EBS snapshots. Existing snapshots must remain decryptable. Which solution should it use?

A. Create a different KMS key each year and schedule deletion of the original key.  
B. Enable automatic rotation on the existing eligible customer managed key.  
C. Copy all snapshots using an AWS managed key.  
D. Disable the key after each rotation.

### Q35 — Select TWO
Thousands of files arrive in an S3 bucket within minutes. Processing may be slower than arrival, and duplicate notifications could otherwise create duplicate business transactions. The company needs asynchronous buffering and reliable business processing. Which TWO actions should it implement?

A. Configure S3 Event Notifications to an SQS Standard queue consumed by workers.  
B. Send native S3 notifications directly to an SQS FIFO queue and rely on it to restore the original order of all object events.  
C. Make the consumer idempotent using a durable processed-event identifier or equivalent conditional deduplication logic.  
D. Require the source application to delete events from S3 after exactly one Lambda invocation.

### Q36 — Select TWO
On-premises applications connect to a VPC through a private Direct Connect connection. They must access S3 using private IP addresses. EC2 instances in the VPC also access the same regional S3 bucket heavily and must avoid unnecessary interface endpoint data-processing charges. Approved network paths and IAM/bucket permissions are already planned. Which TWO endpoint choices satisfy these requirements?

A. Use an S3 gateway endpoint for the EC2 subnets' route tables.  
B. Route on-premises traffic through the VPC's S3 gateway endpoint.  
C. Use an S3 interface endpoint reachable from on premises, with appropriate DNS and security group configuration.  
D. Require all EC2 S3 traffic to use a NAT gateway.

---

# Answer key — Read after completing the questions

| Q | Key | Topic | Q | Key | Topic |
|---|---|---|---|---|---|
| 1 | C | gp3 | 19 | B,D | EFS failover |
| 2 | B | FSR | 20 | A,C | Replication vs DRS |
| 3 | D | EFS Access Point | 21 | A,B | SSE-KMS CRR |
| 4 | A | Lustre / S3 | 22 | C | EBS Archive |
| 5 | C | SnapMirror | 23 | A | Instance Store |
| 6 | B | DataSync cutover | 24 | B | EFS throughput |
| 7 | D | Glacier IR | 25 | C | Windows dedup |
| 8 | A | Inventory + Batch | 26 | D | OpenZFS clone |
| 9 | C | Vault Lock | 27 | B | Tape Gateway |
| 10 | A,C | Cross-account KMS | 28 | A | Stored Volume Gateway |
| 11 | B,D | Endpoint vs bucket policy | 29 | D | Transfer Family |
| 12 | A,D | Multipart / lifecycle | 30 | B | Intelligent-Tiering |
| 13 | B | SMB/AD/NTFS | 31 | C | Legal Hold |
| 14 | A | FSx HDD | 32 | A | Batch Replication |
| 15 | D | SSD to HDD | 33 | D | CloudFront private origin |
| 16 | B | ONTAP tiering | 34 | B | KMS rotation |
| 17 | C | OpenZFS recovery | 35 | A,C | Event buffering/idempotency |
| 18 | A,C | File-level recovery | 36 | A,C | Hybrid private endpoint |

## Option-specific explanations

### Q1 — C
- A: 2,000 GiB gp2 supplies 6,000 baseline IOPS, but pays for unnecessary storage.
- B: io2 meets IOPS, but costs more for the specified general-purpose requirements.
- **C:** gp3 decouples required performance from unnecessary capacity.
- D: st1 is designed for sequential throughput, not low-latency random transaction I/O.
- 中：没有容量要求，先独立买性能。

### Q2 — B
- A: Encryption and higher IOPS do not remove lazy initialization.
- **B:** FSR pre-enables creation of fully initialized volumes for a specific snapshot/AZ.
- C: Copying a snapshot does not initialize a future volume's blocks.
- D: Multi-Attach cannot attach across AZs.
- 中：snapshot 已经存在，不代表恢复出来的 volume 每块数据都已就绪。

### Q3 — D
- A: Mount targets and SGs provide network connectivity, not directory/UID enforcement.
- B: Whole-file-system IAM permissions do not restrict the POSIX root directory.
- C: Lifecycle manages storage classes.
- **D:** Access points enforce root directory and identity, combined with IAM for access isolation.
- 中：网络入口、IAM、POSIX 是三层不同的权限。

### Q4 — A
- **A:** Lustre supplies a parallel file system and native S3 data repository import/export.
- B: EFS plus recurring DataSync needs separate transfer management and lacks native Lustre/S3 integration.
- C: ONTAP tiering is internal and not a direct integration with the specified S3 repository.
- D: Multi-Attach has instance-count/AZ and application coordination limitations.
- 中：S3 数据集 + HPC 并行 POSIX 文件处理 → Lustre。

### Q5 — C
- A: DFS Replication is not ONTAP volume replication and Windows does not serve native NFS for this migration.
- B: DataSync is file-level transfer, not native ONTAP volume replication.
- **C:** SnapMirror supports native ONTAP-to-ONTAP baseline and incremental replication.
- D: OpenZFS uses different replication technology and cannot natively receive ONTAP SnapMirror volumes.
- 中：SnapMirror 属于 ONTAP，不是 Windows shadow copy。

### Q6 — B
- A: DRS replicates server blocks into staging, not directly into EFS.
- **B:** DataSync handles initial transfer, changed data, supported metadata, and final controlled cutover.
- C: EFS Replication requires EFS as the source.
- D: S3 File Gateway is backed by S3, not EFS.
- 中：第一次全量复制时源仍在写入 → 增量追赶 → 停写 → 最后同步。

### Q7 — D
- A: One Zone-IA cannot satisfy AZ loss resilience.
- B: Deep Archive requires a restore taking hours.
- C: Standard-IA meets availability and latency, but higher storage charges dominate at the stated very low retrieval rate.
- **D:** Glacier Instant Retrieval meets multi-AZ, millisecond access, and very cold long-lived data needs.
- 中：Glacier 不一定需要 restore；Instant Retrieval 是例外。

### Q8 — A
- **A:** Inventory can identify affected objects and Batch Operations performs managed encryption changes with reporting.
- B: Bucket Keys reduce request costs, not retroactive encryption conversion.
- C: Storage class transitions do not implement the specified KMS migration.
- D: Key rotation does not change objects encrypted using SSE-S3.
- 中：默认值只负责将来，历史对象要明确处理。

### Q9 — C
- A: Authorized users can remove governance-mode protection.
- B: Policies on administrator roles do not create immutable root-proof retention.
- **C:** Compliance mode becomes immutable after the grace period and protects recovery points until retention expires.
- D: Encryption protects confidentiality, not deletion authorization.
- 中：root cannot delete → Compliance；AWS Backup grace period 最少 72 小时。

### Q10 — A,C
- **A:** The source bucket policy authorizes the external role's object operation.
- B: Specific trusted roles are not public principals; BPA can stay enabled.
- **C:** The key owner's key policy must permit external-role decryption in addition to the existing caller IAM authorization.
- D: Aliases are names; independent keys do not share cryptographic material.
- 中：资源权限、密钥权限都需要跨账号双方授权。Cross-account ≠ public。

### Q11 — B,D
- A: Interface endpoints cost more and are not needed for this local S3 path.
- **B:** Gateway route-table integration avoids NAT processing and endpoint fees for the specified traffic.
- C: An endpoint policy cannot inspect requests that bypass that endpoint.
- **D:** Resource-side explicit deny verifies the requested network origin, regardless of other IAM allows.
- 中：限制入口流量和限制 Bucket 接受来源是不同方向。

### Q12 — A,D
- **A:** Parallel parts improve throughput and retries need only resend failed parts.
- B: Transfer Acceleration does not bypass the single PUT size restriction or add part-level retry; the files are too large.
- C: Expiration affects completed objects and violates the retention requirement.
- **D:** AbortIncompleteMultipartUpload removes stored unfinished parts after the specified duration, not completed files.
- 中：不要只看 worldwide；选项的 single PUT 已违反硬限制。

### Q13 — B
- A: EFS offers NFS, not native SMB/NTFS permissions.
- **B:** Windows FSx provides SMB, AD, NTFS, and Multi-AZ protection.
- C: OpenZFS is NFS-based, despite Multi-AZ capability.
- D: Lustre serves parallel HPC workloads, not the Windows compatibility requirement.
- 中：协议必须先匹配，再选择 Multi-AZ。

### Q14 — A
- **A:** HDD reduces storage cost for low-IOPS large-file Windows workloads while preserving the access model.
- B: EFS IA does not preserve native SMB/NTFS.
- C: Lustre Scratch cannot replace departmental Windows shares.
- D: SSD has higher cost than HDD when HDD meets performance needs.
- 中：在同一种文件系统内部省钱。

### Q15 — D
- A: In-place storage type change is supported from HDD to SSD, not the reverse.
- B: S3 Lifecycle does not apply to the contents of FSx Windows.
- C: EFS Archive loses Windows protocol compatibility.
- **D:** Restoring a compatible backup to a new HDD FSx file system and cutting over fulfills the requirements. The specified deployment type/capacity supports HDD restore.
- 中：不要先删生产系统；先恢复新系统验证再切换。

### Q16 — B
- A: S3 object keys and restore operations change the original application interface.
- **B:** ONTAP tiering moves inactive data blocks into the lower-cost capacity pool transparently.
- C: Switching to EFS changes platform features and One Zone reduces AZ resilience.
- D: Additional premium SSD does not optimize inactive data cost.
- 中：Namespace unchanged → 原生 tiering。

### Q17 — C
- A: Full file system restore/replacement affects more than the requested file.
- B: Rolling back an entire volume discards unrelated recent changes.
- **C:** Copying the old file from the snapshot preserves all other live data.
- D: S3 replication is unrelated to the available OpenZFS snapshot.
- 中：恢复粒度最小化。

### Q18 — A,C
- **A:** Copying the previous S3 version to the current key restores the selected object's content.
- B: Replacing live EBS with an old snapshot loses unrelated recent changes.
- **C:** A separate restored volume lets you extract only the desired file.
- D: Bucket recreation does not recover the file and risks deleting unrelated data.
- 中：从块级快照获取文件，要先恢复独立 volume。

### Q19 — B,D
- A: Multi-Attach is an EBS feature, not EFS.
- **B:** Removing replication allows the destination file system to become writable.
- C: IAM ClientWrite cannot override the replica's write protection while replication remains active.
- **D:** Recovery servers must mount and use the destination file system.
- 中：切换写入权 + 切换应用连接，缺一不可。

### Q20 — A,C
- **A:** EFS Replication supports managed cross-Region replication with typical RPO of 15 minutes after initial sync for most file systems.
- B: Scheduled file transfers cannot deliver continuous seconds-level block replication.
- **C:** DRS supports continuous block replication and seconds-level crash-consistent RPO when infrastructure keeps up.
- D: Daily snapshots cannot provide seconds-level RPO.
- 中：不是所有 replication 都是实时的，粒度/时间窗口都要满足。

### Q21 — A,B
- **A:** Replication needs access to the source KMS key and a permitted key in the destination Region to encrypt replicas.
- **B:** SSE-KMS replication must be explicitly enabled in the replication rule.
- C: Disabling encryption violates the intent of protecting encrypted objects.
- D: A source-Region key ARN is not a destination-Region key resource.
- 中：两把区域密钥的授权 + opt-in；MRK 同材料也仍有各自 ARN。

### Q22 — C
- A: Standard storage plus FSR creates unnecessary costs for rare recovery.
- B: An unattached EBS volume is paid for continuously.
- **C:** Snapshot Archive is suitable for a final long-lived snapshot with relaxed recovery time; archive restore can take up to 72 hours.
- D: Additional standard snapshots increase storage cost.
- 中：archive 是完整快照，频繁增量备份不能简单全转 archive。

### Q23 — A
- **A:** Local instance store is appropriate for disposable, high-performance scratch data.
- B: Persistent provisioned IOPS storage is unnecessary for the disposable data.
- C: Shared network file storage is not required.
- D: S3 is object storage, not locally attached disk.
- 中：可重建、临时、local disk → Instance Store。最终结果另存。

### Q24 — B
- A: Dummy capacity creates storage cost and depends on burst credits.
- **B:** Elastic Throughput adjusts automatically to unpredictable workload activity without manual provisioning or burst-credit planning.
- C: Permanently provisioning peak throughput does not match the stated operating preference.
- D: Per-instance EBS loses the shared EFS file system.
- 中：spiky/unpredictable + no provisioning → Elastic。

### Q25 — C
- A: S3 Intelligent-Tiering does not operate on FSx Windows files directly.
- B: More shadow copies protect history but can consume additional space.
- **C:** Data deduplication reduces redundant data while preserving the Windows file system interface.
- D: SnapMirror is ONTAP replication; changing platforms is unnecessary.
- 中：重复数据，先 dedup；归档与备份不是去重。

### Q26 — D
- A: Full copies duplicate source data and take time to initialize.
- B: Whole-file-system restore is excessive for temporary test views.
- C: Sharing writable production data fails isolation.
- **D:** Clones initially reference snapshot data and consume additional capacity for differences; retaining the source snapshot is allowed.
- 中：快速、可写、低额外容量：clone，不是 full copy。

### Q27 — B
- A: File Gateway does not present a tape library.
- **B:** Tape Gateway presents virtual tapes to compatible backup software and archives in AWS.
- C: SFTP is a transfer protocol, not tape emulation.
- D: EFS/DataSync does not provide a virtual tape interface.
- 中：Tape backup software → Tape Gateway。

### Q28 — A
- **A:** Stored volumes retain the complete primary data set on premises and asynchronously back up to AWS.
- B: Cached volumes keep primary data in AWS plus a local cache.
- C: File Gateway exposes file protocols, not the specified iSCSI block disk.
- D: Transfer Family provides file transfer endpoints, not local iSCSI.
- 中：stored = 主数据本地；cached = 主数据云端。

### Q29 — D
- A: EFS mount targets are NFS endpoints, not managed internet SFTP endpoints.
- B: Transfer Acceleration uses the S3 API, not SFTP.
- C: Self-managed FTP is not the requested managed SFTP solution.
- **D:** Transfer Family exposes managed SFTP and supports S3 as storage backend.
- 中：老协议不改客户端，用 Transfer Family。

### Q30 — B
- A: Deep Archive requires restoration and fails the millisecond requirement.
- **B:** Default Intelligent-Tiering access tiers automatically respond to changing access patterns while keeping immediate access. Optional asynchronous archive tiers are excluded.
- C: One Zone-IA may incur repeated retrieval charges and does not optimize changing access patterns automatically.
- D: Manual monitoring fails the automation goal.
- 中：未知访问频率 + online access → Intelligent-Tiering 默认在线层。

### Q31 — C
- A: Suspending versioning does not provide legal retention protection.
- B: Fixed compliance retention cannot protect indefinitely for the unknown investigation duration.
- **C:** Legal Hold remains until authorized removal; it protects the selected object versions.
- D: MFA Delete provides an additional authentication requirement, not an indefinite case-specific hold.
- 中：Legal Hold 无固定到期，授权者解除。

### Q32 — A
- **A:** Batch Replication explicitly handles existing objects created before live replication.
- B: Transfer Acceleration optimizes client transfers, not replication eligibility.
- C: RTC provides timing controls for eligible live replication, not automatic replication of historical objects.
- D: Noncurrent-version expiration deletes old versions instead of copying them.
- 中：CRR 设置前的历史对象 → Batch Replication。

### Q33 — D
- A: Presigned S3 URLs allow direct S3 access and do not enforce the required CloudFront-only delivery path.
- B: OAI/OAC do not support S3 website endpoints as private S3 origins.
- C: Signed cookies control viewers at CloudFront but cannot prevent bypass of a public bucket.
- **D:** Signed cookies authorize multiple protected objects, OAC authenticates origin requests, and bucket/key policies authorize the CloudFront distribution.
- 中：两层门：viewer → CDN；CDN → origin。KMS 再独立授权。

### Q34 — B
- A: Deleting the original key can make historical snapshots undecryptable, and the key ARN will change.
- **B:** KMS rotates key material within the same logical customer managed key; historical material remains for decryption.
- C: Copying snapshots with a different managed key is unnecessary and changes the specified encryption scheme.
- D: Disabling the key prevents cryptographic use, including decrypting old data.
- 中：Rotation ≠ 重新加密所有数据，也不换逻辑 key ARN。

### Q35 — A,C
- **A:** SQS Standard buffers bursts and decouples ingestion from slower consumers.
- B: Native S3 events do not support direct FIFO queue delivery, and FIFO cannot recreate the source event order.
- **C:** Idempotent durable deduplication prevents repeated business effects under at-least-once delivery.
- D: S3 notifications do not promise exactly one invocation; deleting source objects is not an event acknowledgment mechanism.
- 中：At-least-once + 幂等；SQS 缓冲，不保证端到端 exactly-once。

### Q36 — A,C
- **A:** Same-VPC regional S3 traffic uses the gateway endpoint at no additional endpoint charge.
- B: Gateway endpoints cannot be extended to on-premises traffic via DX/VPN.
- **C:** Interface endpoint ENI provides private IP access from connected on-premises networks with appropriate DNS/SG.
- D: NAT is unnecessary and adds cost for the VPC's S3 traffic.
- 中：两种 endpoint 可共存，让各来源走对应网络路径。

## Self-review sheet

| Q | First try | Retry | Hard requirement missed | Reason for wrong choice |
|---|---|---|---|---|
| 9 | Previously wrong | | Root-proof immutable retention | Governance vs compliance |
| 10 | Previously wrong | | Private cross-account and key authorization | Cross-account mistaken for public |
| 11 | Previously wrong | | Deny requests bypassing endpoint | Path vs resource |
| 12 | Previously wrong | | 10–100 GB; partial retry | Worldwide keyword distracted from single PUT |
| 13–21 | Prior missed scenarios | | | |
| 22–36 | New | | | |

For supporting official documentation and diagrams, refer to sections 1–13 of the companion review manual. Estimated difficulty is an instructional approximation, not a measured equivalence to Tutorials Dojo or live exam scoring.

