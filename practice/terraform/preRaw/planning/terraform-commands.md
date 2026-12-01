# Terraform × AWS 常用命令速查

更新：2026-12-01。用途：复习命令用法和作用；不代表所有命令都已执行或掌握。
本次实操记录见 [session-2026-12-01.md](session-2026-12-01.md)，当前学习进度见 [mode3.md](mode3.md)。

## 当前练习环境

- 实验目录：`practice/terraform/ec2-web`。
- AWS profile：`yi-dev`；区域：`ap-southeast-2`（Sydney）；认证方式：SSO。
- 已验证版本：Terraform CLI 1.17.1；AWS Provider 6.74.0；AWS CLI 2.31.35。
- 以下 Terraform 命令均在实验目录执行。`web`、`web_ip`、`review.tfplan` 等为示例名称，需按实际配置替换。
- 当前已完成 `terraform init`；尚无 `fmt` / `validate` 结果，也未执行实验资源的 `apply`。

## 1. 环境和 AWS 身份

| 命令用法 | 用处 | 执行影响 |
|---|---|---|
| `pwd` | 确认当前目录，避免在错误的 Terraform 项目操作 | 只读 |
| `ls -la` | 查看文件，包括 `.terraform/` 和 lockfile 等隐藏文件 | 只读 |
| `terraform version` | 查看 Terraform 版本及当前项目可识别的 Provider 版本 | 只读 |
| `aws --version` | 查看 AWS CLI 版本 | 只读 |
| `aws configure list-profiles` | 列出本机可用 profile 名称 | 只读，不验证登录有效性 |
| `aws configure get region --profile yi-dev` | 查看该 profile 保存的区域；实际请求还可能受其他参数或环境配置影响 | 只读 |
| `aws sso login --profile yi-dev` | 打开登录流程；SSO token 过期时重新登录 | 更新本机登录缓存，不创建 AWS 资源 |
| `aws sts get-caller-identity --profile yi-dev` | 调用 AWS，确认当前账号和 user/assumed-role 身份 | 只读 AWS API，不证明拥有所有部署权限 |

登录恢复：

```bash
aws sso login --profile yi-dev
aws sts get-caller-identity --profile yi-dev
```

遇到 `Token has expired and refresh failed` 时，先重新登录，再重试原命令。已有 profile 不需要每次重新配置。

## 2. 初始化与配置检查

| 命令用法 | 用处 | 执行影响 |
|---|---|---|
| `terraform init` | 初始化 backend、安装所需 Provider 和模块；新项目或换电脑时使用 | 写入本机初始化文件；连接远程 backend 时可能读写后端状态相关信息，不创建配置中的业务资源 |
| `terraform fmt` | 统一当前目录 Terraform 文件的格式 | 直接修改格式不规范的文件 |
| `terraform fmt -recursive` | 格式化当前目录及子目录内的 Terraform 文件 | 可能修改多个目录的文件 |
| `terraform fmt -check` | 只检查格式，适合检查或 CI | 不修改文件；格式不合要求时返回非零退出码 |
| `terraform validate` | 检查语法、引用、参数名称/类型/必填项，以及部分 Provider 参数约束 | 不修改配置、不创建 AWS 资源；通常需要先 init |

`fmt` 负责格式；`validate` 负责配置是否有效。`validate` 不查询 AMI/子网是否真实存在，也不验证 SSO、部署权限和 AWS 配额。

`init` 生成或维护的内容：

- `.terraform/`：本机下载的插件、模块及初始化信息，Git 忽略。
- `.terraform.lock.hcl`：Provider 版本选择和校验信息，应提交 Git。

普通 `init` 优先沿用满足约束的 lockfile 版本。`terraform init -upgrade` 会重新选择约束范围内的较新依赖，不作为日常固定步骤；执行后审阅 lockfile 差异。

## 3. 查看计划与执行变更

| 命令用法 | 用处 | 执行影响 |
|---|---|---|
| `terraform plan` | 默认读取受管资源的实际状态，对比配置，展示创建/修改/删除计划 | 通常调用 AWS 读取 API；不执行计划中的资源变更，不直接写回刷新后的持久 state |
| `terraform plan -out=review.tfplan` | 生成并保存一份待执行计划 | 写本地计划文件；计划可能包含敏感值，不提交 Git |
| `terraform show review.tfplan` | 查看保存的计划内容 | 只读本地计划；输出可能包含敏感信息 |
| `terraform apply` | 默认重新生成计划，确认后执行并保存 state | 可能创建、修改或删除 AWS 资源；输入 yes 才批准普通交互计划 |
| `terraform apply review.tfplan` | 执行指定的已保存计划 | 修改资源和 state；不会再次询问是否批准，也不会重新生成计划 |

计划符号：

| 符号 | 含义 |
|---|---|
| `+` | 创建 |
| `~` | 原地更新 |
| `-` | 删除 |
| `-/+` 或 `+/-` | 替换资源；顺序分别是先删后建或先建后删 |

`plan` 不是完整的部署成功保证：部分问题要到 apply 才会发现。查询 AWS 时看到的状态，也可能在执行前被其他人修改。

## 4. 查看 state 和输出

| 命令用法 | 用处 | 执行影响 |
|---|---|---|
| `terraform state list` | 列出当前 state 中记录的资源地址 | 读取本地或远程 state，不刷新 AWS 实际资源 |
| `terraform state show aws_instance.web` | 查看 state 中某个资源的已记录属性 | 读取 state，不等于实时 AWS 查询 |
| `terraform output` | 显示最近保存的根模块 outputs | 读取 state，不刷新 AWS |
| `terraform output -raw web_ip` | 获取某个字符串等简单类型输出，便于终端使用 | 读取 state；指定敏感输出时可能显示实际值 |

例如，state 中可以记录 `aws_instance.web` 对应 AWS 的哪一个 EC2 ID。State 是资源对应关系与已知属性记录，不是 AWS 账号的全量资产清单。

## 5. 只更新状态，不调整 AWS 资源

```bash
terraform plan -refresh-only
terraform apply -refresh-only
```

- 第一条：查看 AWS 实际变化将如何反映到 state 和根模块输出。
- 第二条：重新生成刷新计划，确认后保存更新后的 state，不执行 AWS 资源变更。
- 两条命令独立运行；第二条不直接使用第一条的已保存计划。
- 不修改 `.tf` 文件；之后普通 plan 仍可能要求把资源改回配置描述的样子。
- 不会自动接管控制台创建、尚未导入的资源。现有资源纳入管理属于 import 流程，后续单独学习。

## 6. 销毁实验资源

```bash
terraform plan -destroy
terraform destroy
```

第一条预览销毁计划；第二条重新规划并在确认后执行销毁、更新 state。两条命令之间资源情况可能变化，仍要审阅最终提示。

销毁范围由当前根模块、选定 workspace 和 state 决定，不代表删除账号里的全部资源。只在确认是本实验的目录与资源后执行；完成后再核验有意保留或独立存在的对象。

## 7. 常见操作顺序

### 当前电脑继续本次学习

```bash
cd /Users/yilu/projects/aws_learning/practice/terraform/ec2-web
# 仅在会话过期或需要重新登录时：
aws sso login --profile yi-dev
aws sts get-caller-identity --profile yi-dev
terraform fmt
terraform validate
```

以上是当前恢复点；先看检查结果，再开始下一项资源练习。

### 后续修改资源配置

```bash
terraform fmt
terraform validate
terraform plan
# 审阅计划后，再决定是否执行：
terraform apply
```

### 第二台电脑接续（前提：已配置共享远程 backend）

先安装 Terraform、拉取项目，并配置可用的 `yi-dev` SSO profile。进入该电脑的 `ec2-web` 目录后：

```bash
aws sso login --profile yi-dev
aws sts get-caller-identity --profile yi-dev
terraform init
terraform plan
```

`init` 连接同一份远程 state；`plan` 根据其中的资源对应关系查询最新 AWS 状态。目前本实验尚未配置 S3 backend。

只有 `.tf` 配置而没有原 state 时，plan 通常会提出重新创建资源，不会自动识别并接管原资源。Git 携带 state 技术上可行，但需要人工保证最新版本和串行操作；私有仓库也不能提供 Terraform state 操作锁。跨电脑长期使用时采用共享远程 backend 与锁。

## 官方参考

- [Terraform CLI 命令总览](https://developer.hashicorp.com/terraform/cli/commands)
- [初始化 init](https://developer.hashicorp.com/terraform/cli/commands/init)
- [格式化 fmt](https://developer.hashicorp.com/terraform/cli/commands/fmt)
- [检查配置 validate](https://developer.hashicorp.com/terraform/cli/commands/validate)
- [计划 plan 与 refresh-only 模式](https://developer.hashicorp.com/terraform/cli/commands/plan)
- [执行 apply](https://developer.hashicorp.com/terraform/cli/commands/apply)
- [查看 state](https://developer.hashicorp.com/terraform/cli/commands/state)
- [输出 output](https://developer.hashicorp.com/terraform/cli/commands/output)
- [销毁 destroy](https://developer.hashicorp.com/terraform/cli/commands/destroy)
- [远程 state](https://developer.hashicorp.com/terraform/language/state/remote)
- [AWS SSO login](https://docs.aws.amazon.com/cli/latest/reference/sso/login.html)

本表结合本次已核验的官方说明和会话内容整理；上面的命令示例是复习材料，没有为编写本表而执行部署或销毁。
