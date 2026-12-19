# JetProbe 测试夹具企业官网

项目代号：test-fixture-website ｜ 开发增量 V0.4（数据库联调待验收）
基线：GitHub `main` 提交 `7f61796fe54cb866919eca51c5decfa92a71495c` 的下载快照。

这是产品展示、规格/实测验证、技术资料和客户询价网站。第一款产品仍处于设计优化，不预设品类、实物数据、测试数值或售价。

**完整操作指南：[网站开发与维护手册](docs/website_operations_manual.html)**（可离线双击）。
**文档入口：[项目文档索引](docs/README.md)**。
**V0.4 联调：[Supabase 开发环境与验收步骤](docs/supabase-development-v0.4.md)**。

## 1. 技术与环境

Astro 7.5.2（lockfile）+ React + Tailwind CSS + Cloudflare Workers 适配器 + Supabase PostgreSQL/Auth/Storage。
当前 lockfile 中 Astro 定义的最低 Node.js 版本为 **22.23.4**。推荐 Node 24（CI 同版本系列）。

初次配置或同步依赖，在任意实际项目根目录：
```powershell
node -v
npm.cmd ci
npm.cmd run dev
```
打开终端显示的地址（通常 http://localhost:4321）。关闭前 Ctrl+C。已有依赖且代码未更新时仅执行 npm run dev。
可选 Windows 安装：`Set-ExecutionPolicy -Scope Process Bypass`，再执行 `.\scripts\setup-local.ps1`。
脚本默认使用自身所在项目根目录；可附加 `-WithLocalDatabase` 启动 Docker 中的本地 Supabase，不执行 reset。

## 2. 检查、构建与部署边界

```powershell
npm.cmd test
npm.cmd run check
npm.cmd run build
npm.cmd run preview
```

V0.3 使用 Astro 原生命令，CI 改用 Node 24 + npm ci + test/check/build。保留原 Worker 类型文件和旧 Wrangler 配置供迁移核验；
`npm run types` 执行 Astro sync，Cloudflare 新类型会在开发/构建阶段生成。正式 Cloudflare 部署脚本已切换为 cf deploy，但截至本版尚未运行验证；**不要直接执行 npm run deploy**。
不使用 npm audit fix --force 盲目升级，不一次性批准所有 postinstall。

锁定项目依赖版本未变；只调整 package.json 和 lockfile 根级 Node engine、npm scripts。

## 3. 数据库（先测试，后接入开发项目）

按文档核对 `supabase/migrations/`，V0.3 在初始迁移上新增分类管理和产品草稿工作流迁移。V0.4 新增 202612190003_api_privilege_hardening.sql 收紧公开 API 默认授权。新建云端开发项目无需 Docker，见联调指南。数据库测试需在可丢弃本地 Supabase 或独立测试环境运行。
**不要对已有产品数据或生产项目执行 db reset**。

```powershell
npx.cmd supabase start
npx.cmd supabase status
# 经确认只针对可丢弃本地数据库时，才运行 npm run db:reset
npm.cmd run db:test
```

只读自检：`npm.cmd run db:check`（真实开发环境预期 12/12，不写数据）。

开发项目变量在 `.dev.vars`（由 `.dev.vars.example` 复制后填真实值，不要提交）；无数据配置时前台可展示空状态。
创建管理员需授权负责人在 Supabase Auth 建用户，再按手册加入 admin_users；服务端密钥不得泄漏到浏览器、Git 或日志。

## 4. V0.3 页面与操作

| 路径 | 功能 |
|---|---|
| / | 首页 |
| /products | 产品中心及分类筛选 |
| /products/[slug] | 已发布产品详情 |
| /admin | 已授权管理员入口 |
| /admin/catalog | 分类、普通技术参数模板 |
| /admin/products | 产品草稿和已发布记录列表 |
| /admin/products/new | 创建真实产品草稿 |
| /admin/products/[id] | 编辑基础信息、按模板录入参数、提交待发布、退回或确认发布 |

设计中（products.draft）→ 待发布（产品仍 draft，revision.review_requested_at 有值）→ 已发布（产品 published + released/current/public revision）。待发布可退回编辑。发布阶段复查普通必填参数；第一阶段仅支持初始单修订，后续工程改版、性能验证与文件审核独立实现。已发布版本禁止通过本版编辑页面覆盖。
本版本保留旧的 ProductEditor 原型代码，真实入口改为服务端表单，不再使用原型伪保存。

## 5. 项目目录

- docs/：设计、维护、功能开发记录（每次更新同步）。
- prototypes/：页面视觉原型，不代表已接入真实业务。
- src/：正式应用代码。
- supabase/migrations/ & supabase/tests/：按时间戳的迁移和数据库测试。
- tests/：输入校验等自动测试。
- scripts/：安装与维护（已有远端项目不要再次执行旧 publish-to-github.ps1）。

GitHub 从当前分支同步：先 git status，确认工作区无未提交改动，再 git pull --ff-only。使用功能分支，检查测试后 PR 合并。已跟踪的 .cloudflare 运行缓存应执行 git rm -r --cached --ignore-unmatch .cloudflare（保留本地文件）。涉及敏感数据时恢复私有并评估轮换与历史清理；单次删除跟踪不会抹去旧提交。

## 6. 验证状态

- 已确认 GitHub main 7f61796 可读，V0.2 补丁成功适配，V0.3 在该快照上实施。
- 原电脑 Astro 7.5.2、首页与产品中心 HTTP 200（用户日志）。
- V0.3.1：负责人 Windows 实测 14/14、Astro 38 文件 0 errors/0 warnings/0 hints、正式构建成功。
- V0.4：Node 21/21 通过（开发工作区）；真实库只读自检、完整 Astro check/build 尚待复测。
- SQL pgTAP：原始 27 项、分类 16 项、草稿 19 项、权限 10 项，共 72 项，尚未运行。
- npm ci offline 因缺少缓存未完成；V0.4 CI、Supabase 真实录入及生产部署均待验证。
- 本次是可审查增量补丁，不表示已经写入远端或部署公网。
