# JetProbe V0.4 · Supabase 开发环境联调

基线：V0.3.1；原电脑 V0.3.1 已报告 14/14 单元测试、38 个文件类型检查 0 错误/0 警告/0 提示、构建成功、首页及产品中心 HTTP 200。V0.4 增加 7 项 Node 测试，合计 21 项已在开发工作区通过。负责人 Windows 实测 V0.4 21/21、42 文件类型检查 0/0/0、构建和云端只读自检 12/12 均通过；迁移预览识别四个文件，最终迁移历史仍待核对。管理员登录页未取得公开配置，V0.4.1 补齐 cf 绑定；实际登录、72 项 pgTAP、Storage 和发布验收仍待验证。

## 1. 本版边界

- `npm.cmd run db:check`：读取项目根目录 `.dev.vars`，只发送 GET，检查连接、公开视图、草稿字段、字典记录、管理员白名单和三项匿名访问拒绝。通过不等于全部 SQL/RLS 测试通过，不证明 RPC 已创建；还需检查迁移历史与实际操作。
- `src/lib/supabase/config.ts`：明确定义公开/服务端 key 类型及允许的 URL。仅支持标准 HTTPS `*.supabase.co` 和默认本地 `http://localhost:54321` / `http://127.0.0.1:54321`；未来自定义域名需另行审查。JWT 的 role 只用于配置防误填、不是签名验证；真实请求仍由 Supabase 验证。登录页不会将误填的服务端 key 序列化给浏览器。
- 管理员后台：真实数据库计数（已发布产品、新增与处理中询价、技术资料总数、待审核申请），错误以 `—` 提示；POST 同源退出登录、禁止缓存管理员页面。尚未实现询价处理、性能指标录入、上传或后续修订管理。
- 新迁移 `202612190003_api_privilege_hardening.sql`：显式撤销 40 个 JetProbe 应用关系的 PUBLIC/anon/authenticated 宽泛表级授权，恢复原设计的公开展示列和视图读取权限；保留 service_role、RLS、数据及现有关联，避免 Supabase 默认权限差异。新增 10 项 SQL 回归断言。既有库先备份、审查，不手工重跑历史迁移。

## 2. 创建独立开发项目（无需 Docker）

1. 打开 https://supabase.com/dashboard ，创建开发项目（建议 `jetprobe-dev`，不要使用生产库）。保存数据库密码到自己的密码管理器；不要发送密钥、数据库密码、访问令牌或管理员密码给聊天工具。
2. 记下项目 Reference ID；它不是 API key。Project URL 通常是 `https://PROJECT_REF.supabase.co`。
3. 进入 Authentication 配置：禁用公开注册；Site URL 设为 `http://localhost:4321`，后续正式上线再按真实地址配置生产项目。仅允许明确需要的重定向地址。
4. 如果项目已有数据/迁移，先确认备份、迁移历史及目标，不要把新建项目流程照搬到现有项目。

## 3. 应用数据库迁移

在 V0.4 分支项目根目录操作；先确认 CLI 版本。首次通过 npx 下载 Supabase CLI 可能提示安装，确认名称为 `supabase` 后继续。

```powershell
npx.cmd supabase --version
npx.cmd supabase login
npx.cmd supabase link --project-ref YOUR_DEV_PROJECT_REF
npx.cmd supabase migration list --linked
npx.cmd supabase db push --dry-run --include-seed --remote
```

替换 `YOUR_DEV_PROJECT_REF`，只链接开发项目。首次使用时可能需要浏览器授权或交互输入数据库密码。不要把密码写进命令或 Git。对于已有库，不要使用 `db reset --remote`、`--linked` 或 `migration repair` 强行跳过错误。

全新库应预览以下 4 个文件（已有库则仅列待执行迁移）：

1. `202612160001_initial_schema.sql`
2. `202612190001_catalog_admin.sql`
3. `202612190002_product_drafts.sql`
4. `202612190003_api_privilege_hardening.sql`

`supabase/seed.sql` 只包含候选性能指标和资料类别字典，不建立虚构商品。确认项目确为新建、可丢弃的开发库，检查预览无异常后才执行：

```powershell
npx.cmd supabase db push --include-seed --remote
npx.cmd supabase migration list --linked
```

若出现权限、冲突或历史不一致，停止并保存错误文字（隐藏凭据）。不要在 SQL Editor 中逐个重跑已有迁移；新迁移应由 CLI 记录版本。若已有产品数据/字典，先审查种子内容和数据库备份再决定是否 `--include-seed`。

## 4. 创建首个管理员

- Authentication → Users → Add user，创建负责人自己的邮箱账户，使用强密码。确认账号满足登录确认条件；不启用公开注册。
- 在 Users 列表复制此用户的 UUID，仅自己保管。确认 URL 当前仍属于 `jetprobe-dev`。
- 打开该项目 SQL Editor，把下面示例的占位符替换为该 UUID，审阅后运行一次：

```sql
insert into public.admin_users (user_id, role, is_active)
values ('YOUR_AUTH_USER_UUID', 'super_admin', true);
```

若已存在记录或账号已被停用，不要无条件覆盖/重新激活，先检查当前角色和授权意图。管理员身份来自 Auth 会话与此白名单共同验证。不要将实际 UUID 或密码写入仓库、测试脚本或聊天日志。

## 5. 配置本地环境

打开项目根目录 PowerShell：

```powershell
if (!(Test-Path .dev.vars)) { Copy-Item .dev.vars.example .dev.vars }
notepad .dev.vars
```

项目 Settings → API Keys / Connect 对话框可获取项目连接信息。推荐新的 `sb_publishable_...` 和 `sb_secret_...`；旧的 `anon`/`service_role` JWT 也兼容。项目原有变量名保留，避免破坏其他电脑的配置。

```dotenv
PUBLIC_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
PUBLIC_SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY
SUPABASE_SERVICE_ROLE_KEY=YOUR_SERVER_SECRET_KEY
```

前端公开 key 与服务器 secret 必须分开。`.dev.vars` 保持在项目根目录，不提交 Git。Turnstile 本版尚不接入询价表单，可暂不配置其真实值。保存后关闭旧 dev 服务，再运行：

```powershell
npm.cmd test
npm.cmd run check
npm.cmd run build
npm.cmd run db:check
npm.cmd run dev
```

自检预期 12/12。若显示 `[FAIL]`，可发送输出的标签和状态码（不包含连接 URL/key 及响应体）；不要发送 `.dev.vars` 文件、完整请求头或账号密码。自检工具不会自动建用户、执行迁移或写入产品。

## 5.1 V0.4.1：数据库自检通过但登录页提示未配置

`db:check` 直接读取 `.dev.vars`；Astro SSR 的 `getRuntimeEnv()` 读取 Worker 的 `env`。新版 cf 配置需要在 `cloudflare.config.ts` 的 `worker.env` 中明确声明 `bindings.secret()`，才能可靠地将本地值提供给 Worker。V0.4.1 为五个变量声明绑定（只声明名称，绝不把实际密钥写进配置源代码）。

应用修复后，保持 `.dev.vars` 不变（如果曾分享 Secret Key，先确认轮换及撤销旧 key）。停止旧 dev 服务（Ctrl+C），然后执行 `npm.cmd run check`、`npm.cmd run build`、`npm.cmd run dev`。刷新 `/admin/login`，确认邮箱和密码输入框出现。若仍未出现，不发送密钥或配置值，仅提供终端报错和页面截图。不要绕过 `getPublicConfig()` 校验。

参考：https://developers.cloudflare.com/cf/wrangler/migrate/

## 6. 后台联调验收（仅开发库）

| 步骤 | 操作 | 预期 |
|---|---|---|
| 1 | 无痕浏览器访问 `/admin` | 跳转 `/admin/login`；无公开后台缓存 |
| 2 | 使用授权账号登录 | 后台显示真实数据库计数；无失败提示 |
| 3 | 退出登录后重新访问后台 | 跳转登录页；同源 POST 才能退出 |
| 4 | 以另一个未加入白名单的开发账号登录 | 不得进入后台，显示无权提示 |
| 5 | `/admin/catalog` 添加专用临时分类和普通参数模板 | 保存、刷新后仍存在；参数代码与内部类型准确 |
| 6 | 创建标记为“联调专用（非实际产品）”的草稿 | 管理端可见，前台产品页/搜索不可见 |
| 7 | 录入专用模板值（例如仅用于验证的数值 0 和布尔 false） | 保存刷新后值保持，清空可删除；不作为真实工程指标 |
| 8 | 在开发库提交待发布、退回、重新提交 | 状态正确；前台仍不可见 |
| 9 | 仅在可丢弃开发库确认发布临时记录 | 前台该 slug 可见；已发布初始工程版本禁止在本版覆盖 |
| 10 | 对匿名公开数据与访问受限附件检查 | 客户看不到内部字段或申请记录；不伪造附件 |

第一款真实产品可以继续保持设计中、无型号、无价格、无真实测量数据。不要将联调专用记录或人为参数推到生产库。当前没有已发布版本的下架/删除后台界面，因此发布测试仅在可丢弃开发库进行；暂不做生产发布。

## 7. 数据库自动验证

本地 Docker Desktop 已可用时，才执行 `npx.cmd supabase start` 和 `npx.cmd supabase test db`（测试前应确认本地库已包含四次迁移）。SQL 测试共 72 项计划断言（27+16+19+10），包含以事务回滚隔离的测试数据。本版尚未实际执行。不对含真实产品或客户数据的远程项目运行破坏性重置。云端独立开发项目可以先做只读自检和上述手工联调，pgTAP 仍需后续在可丢弃本地或专用测试库验证。

参考：
- https://supabase.com/docs/guides/deployment/database-migrations
- https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys
- https://supabase.com/docs/guides/database/postgres/row-level-security
- https://supabase.com/docs/guides/auth/users
