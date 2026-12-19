# 功能开发增量 01：动态分类与普通参数模板

日期：2026-12-19 | 原作基于 V1.1，V0.3 已在真实 GitHub main 7f61796 快照应用通过

## 实施范围

- /admin/catalog：中文分类名称、slug、说明、排序、启用；支持新增及更新，**保留已有父级，不支持编辑父子层级**，不硬删除。
- /admin/catalog#templates：全局或分类专属普通参数模板，支持 8 种类型、单位、单/多选选项、必填、公开、启用。
- 通过两个 service_role-only、security invoker RPC 将实体及中文翻译原子保存；复用原 /admin 中间件，并在 POST 再次验证管理员和同源 Origin。浏览器无特权 Key。
- 模板分类、编码、数据类型、默认单位、选项创建后锁定；要变更语义需新建定义。停用/公开性会影响已发布前台，请谨慎操作。
- /products?category=slug：匿名 RLS 下按分类过滤已发布产品，不存在的分类显示 404；当前查询依据 V1.1 默认小规模产品目录，后续需分页。
- 没有连接真实数据库前，后台仍不开放；此补丁不添加任何实际产品、参数值或测量数据。

## 本地测试流程

1. 将补丁应用于独立 Git 分支；先 git apply --check，遇到冲突不要硬覆盖。
2. 使用已验证的 Astro 启动配置及 lockfile，npm ci。
3. Node 24: node --test tests/catalog-validation.test.mjs；Node 22.12: node --experimental-strip-types --test tests/catalog-validation.test.mjs。
4. 待迁移新版构建脚本后执行 npx astro check、npx astro build。
5. 在可丢弃本地数据库先应用 202612160001_initial_schema.sql、202612190001_catalog_admin.sql；npx supabase test db。注意 reset 会清空本地数据，不在云端执行 reset。
6. 验证匿名用户、普通登录用户、授权管理员三种访问；恶意跨站 POST、重复编码、失效分类、模板不可变字段、停用后公开分类消失；正常保存、重新打开后数据仍存在。
7. 通过后才迁移独立云端开发项目；正式生产部署需另行验收。

## 验证状态

- 输入验证自动测试：Node 24.24.0，6/6 通过。
- SQL pgTAP：新增 16 项，尚未运行（无本地 PostgreSQL/Docker）。
- Astro check/build、浏览器实际录入：未运行（当前环境未安装项目 npm 依赖、未连接真实 Supabase）。
- GitHub：已核实 main 7f61796 快照，第一个补丁应用成功；仍未推送。
- 本次不修改原项目 package.json、lockfile、Cloudflare 配置、启动脚本；保留已经修复的启动方式。

## 下一阶段

对接实际产品 CRUD、模板驱动参数录入和工程修订；明确设计中/待发布/已发布状态转换。之后接入电气性能指标、真实测试记录及曲线、文件权限和申请授权。当前产品录入原型仍未持久化，既有文件下载或申请流程不视为通过验收。
