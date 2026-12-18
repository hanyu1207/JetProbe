# 测试夹具企业官网项目

**项目代号：** test-fixture-website  
**当前版本：** 0.1.0（设计审核与开发骨架）  
**日期：** 2026-12-16

这是一个面向专业测试夹具企业的产品展示与询价网站。系统定位为：产品展示 + 电气性能规格 + 实测验证 + 技术资料管理 + 客户询价。

> 当前目录包含设计文件、数据库迁移草案、产品详情页原型、后台录入原型和 Astro/React 项目骨架。尚未连接真实 Supabase 项目，也未部署到 Cloudflare；不要将本版本视为已经上线的完整业务系统。

## 1. 技术路线

- Astro 7 + Cloudflare Workers adapter：企业官网、产品详情和服务端渲染。
- React 19：后台录入和复杂交互组件。
- Tailwind CSS 4：页面样式系统。
- Supabase PostgreSQL：产品、版本、参数、性能规格、测试记录和询价数据。
- Supabase Auth：管理员认证。
- Supabase Storage：产品图片、测试数据和技术文件。
- GitHub：源代码、版本管理和 CI。

版本号以 `package.json` 为准。Astro 7 / Cloudflare adapter 15 要求 Node.js 22.12 或更高版本。

## 2. Windows 本地目录

目标目录：

```text
E:\work\working\web
```

### 方式 A：直接解压

将项目 ZIP 解压到 `E:\work\working\web`，确保 `package.json` 位于该目录根部。

### 方式 B：运行复制脚本

如果 ZIP 解压到了其他目录，在项目根目录右键 PowerShell，运行：

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\copy-to-workdir.ps1
```

脚本会把项目文件复制到 `E:\work\working\web`，不会复制 `node_modules`、`.git`、构建输出或 `.dev.vars`。

## 3. 启动网站前端

安装 Node.js 22.12+ 后，在 PowerShell 执行：

```powershell
cd E:\work\working\web
npm install
npm run dev
```

浏览器打开 `http://localhost:4321`。

首次启动和修改 `wrangler.jsonc` 后，脚本会自动运行 `wrangler types`，生成 `worker-configuration.d.ts`。该文件应随代码提交。

常用命令：

```powershell
npm run check
npm run build
npm run preview
```

首次 `npm install` 需要网络访问 npm registry，并会生成 `package-lock.json`。后续建议把 lockfile 一并提交 Git。

## 4. Supabase 本地开发

需要先安装 Docker Desktop。随后：

```powershell
cd E:\work\working\web
npx supabase start
npx supabase db reset
npx supabase test db
```

`db reset` 会将 `supabase/migrations/` 应用到本地数据库，并执行 `supabase/seed.sql`。

本地创建第一个管理员：
1. 打开 Supabase Studio（通常为 `http://127.0.0.1:54323`），在 Authentication 中创建一个管理员 Auth 用户。
2. 复制该用户的 UUID，在 SQL Editor 中执行：

```sql
insert into public.admin_users (user_id, role, is_active)
values ('替换为管理员 Auth 用户 UUID', 'super_admin', true);
```

3. 将 `npx supabase status` 显示的本地 API URL、Anon Key 和 Service Role Key 填入 `.dev.vars`。

生成 TypeScript 数据库类型：

```powershell
npm run db:types
```

**重要：** 先在本地 Supabase 测试迁移，不要直接对生产 Supabase 项目执行 SQL。当前 SQL 是 V1.1 审核稿，必须通过本地迁移和 RLS/Storage 测试后再连接独立开发项目。

## 5. 环境变量

本地 Cloudflare runtime 开发：

```powershell
Copy-Item .dev.vars.example .dev.vars
```

然后填写真实的 Supabase 开发项目 URL、Publishable/Anon Key、服务端 Secret/Service Role Key 和 Turnstile 密钥。

- `PUBLIC_SUPABASE_URL`：公开项目 URL。
- `PUBLIC_SUPABASE_ANON_KEY`：可公开使用，但必须配合 RLS。
- `SUPABASE_SERVICE_ROLE_KEY`：服务端密钥，绝对不能提交 Git 或写入浏览器代码。
- `TURNSTILE_SECRET_KEY`：服务端密钥。
- `PUBLIC_TURNSTILE_SITE_KEY`：前端站点密钥。

`.dev.vars` 已加入 `.gitignore`。生产环境通过 Cloudflare Workers Variables/Secrets 配置，不把密钥写入 `wrangler.jsonc`。

## 6. 数据库设计文件

| 文件 | 说明 |
|---|---|
| `docs/field-dictionary-v1.1.md` | 产品详情页字段字典 |
| `docs/schema-design-v1.1.md` | 数据库表关系、约束、视图与权限模型 |
| `supabase/migrations/202612160001_initial_schema.sql` | 初始数据库迁移 |
| `supabase/seed.sql` | 候选性能指标与文件类别字典；不创建虚构产品 |
| `supabase/tests/001_schema_smoke.test.sql` | pgTAP Schema 冒烟测试 |
| `docs/security-test-matrix.md` | RLS、Storage、文件授权测试矩阵 |

## 7. 页面原型

直接用浏览器打开：

- `prototypes/product-detail-v1.html`：产品详情页原型。
- `prototypes/admin-product-editor-v1.html`：后台产品录入原型。
- `prototypes/index.html`：原型入口。

原型中的“待确定”“待录入”是有意保留的空位，不得替换成未经确认的产品数据。

## 8. GitHub

先在 GitHub 创建一个空仓库，再运行：

```powershell
.\scripts\publish-to-github.ps1 -RepositoryUrl "https://github.com/YOUR_ACCOUNT/YOUR_REPO.git"
```

脚本会初始化 Git（如尚未初始化）、提交当前文件并推送到 `main`。如果仓库已有提交，先检查远端历史，避免覆盖已有内容。

`.dev.vars`、`.env`、`node_modules` 和构建产物不会提交。

## 9. 重要开发边界

- 第一款产品仍在设计优化，产品分类、型号、尺寸、接口、性能限值和价格都不预设。
- 第一版支持录入性能规格、测试条件、测试结果数值/图片和文件；不开发 Touchstone 解析器或交互式 TDR 图表。
- 测试曲线必须关联真实测试记录；没有实测数据时显示空状态。
- 公开、申请获取和内部文件必须使用不同的访问流程。
- 公开 Bucket 的文件 URL 可被任何持有者访问；草稿、申请获取和内部文件必须使用私有 Bucket。
- 管理员写操作通过服务端校验 Auth 用户和 `admin_users` 后执行；Service Role Key 不得进入浏览器。
- 第一版不做购物车、在线支付、库存或订单系统。

## 10. 当前验证状态

- [x] 原 V1.0 字段字典和 SQL 已复核。
- [x] 字段字典修订为 V1.1。
- [x] 数据库迁移 V1.1 草案和测试脚本已生成。
- [x] 产品详情页和后台录入 HTML 原型已生成。
- [x] Astro/React/Cloudflare/Supabase 项目骨架已生成。
- [ ] `npm install` / `astro check` / `astro build`：待在有 npm 网络的本地环境执行。
- [ ] Supabase 本地迁移和 pgTAP：待 Docker/Supabase CLI 环境执行。
- [ ] GitHub 远端推送：待 GitHub 仓库地址及连接确认。
- [ ] Cloudflare 部署：待账号、Worker 名称和环境变量配置。

## 11. 一键准备本地环境（可选）

将项目解压到 `E:\work\working\web` 后，运行：

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\setup-local.ps1
```

如果希望同时启动本地 Supabase、应用迁移并运行数据库测试（需要 Docker Desktop）：

```powershell
.\scripts\setup-local.ps1 -WithLocalDatabase
```
