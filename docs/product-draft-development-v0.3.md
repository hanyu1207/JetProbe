# V0.3 — 产品草稿、模板参数录入和初始发布流程

日期：2026-12-19 ｜ 基线 GitHub main 7f61796fe54cb866919eca51c5decfa92a71495c（GitHub ZIP commit 已核对）。

## 功能及目录

- 保留 V0.2 分类和模板后台（/admin/catalog）、公开分类筛选；见 catalog-development-v0.2.md。
- /admin/products：最近更新 200 项（未分页）。
- /admin/products/new：原原型入口已替换成真实草稿表单。
- /admin/products/[id]：基础信息、主分类、工程修订编号、真实参考价/区间/询价/隐藏；可依据全局和所属分类模板维护文本、数值、布尔、单/多选、范围、日期及 URL。
- 两个新迁移均不创建虚构产品。初始录入的设计中、待发布、发布状态由产品与修订共同表达。
- /products/[slug]：已发布资料读取，未知产品 404 / 读取出错 503，选项数组易读显示，参考价附单位/说明。
- 老 ProductEditor React 原型暂保留在 src/components/admin/ProductEditor.tsx，不再是实际新增产品路由。

## 数据模型与权限

| 操作 | 数据效果 |
|---|---|
| 创建产品草稿 | 原子写入 products、product_translations、初始 product_revisions，必要时设置主分类 |
| 编辑基础信息 | 锁定 product/revision；审核中及已发布不可编辑；校验时间戳避免覆盖其他管理员的修改 |
| 保存普通参数 | 服务端加载适用、活跃模板解析类型；清空字段删除对应 draft 值；数据库校验选项、类型、分类和范围 |
| 提交待发布 | draft 不公开，设置 review_requested_at / review_requested_by；复核普通必填参数 |
| 退回设计中 | 清空审核时间和审核提交人后允许编辑 |
| 正式发布 | 确认按钮，复查必填和分类，单事务 release/current/public revision + published product |

使用 service_role-only SECURITY INVOKER RPC、server-side active super_admin 核验及同源 POST 校验，原 RLS 与基础约束继续生效。RPC 在事务中锁 product/revision；调用方提交原 updated_at，防止陈旧表单覆盖。管理员 ID 不由浏览器提交。新审计列不公开。初始 schema 仍须单独检查默认权限及全表 RLS；不可把当前修改视为完整安全审计。

## 有意识的边界

- 当前是单超级管理员工作流，待发布与正式发布可由同一已授权管理员操作；后续独立审批角色另设计。
- 只支持未发布的**首个单一工程修订**；已发布版本只读。后续需实现创建第二/后续工程修订，发布切换及归档。
- 首版录入一个主分类，保留已有非主分类关联；切换主分类若原分类仍有参数值会被拒绝（请先清空对应值）。已停用模板的历史值保留，不隐式删除；需要清理时先重新启用该模板。模板的单位、类型及选项不可直接改语义。
- 价格只允许真实值；所选择模式的金额须一致；该版本没有在线支付、库存或报价订单。
- 普通技术参数和电气性能规格是不同表；插入损耗、TDR 等目标/实测、数据曲线、Touchstone 与去嵌入模型上传/授权、新修订及归档操作尚未实现。
- 初始发布检查普通必填参数，不强制实测数据，允许按当前成熟度公开真实的基础产品资料；后续测量与文件审核会另设验收条件。
- 失败的表单会重读数据库状态，未保存输入需要重新检查。未实现长表单自动保存。

## 本地验收

1. 验证所用 Git 分支及基线，应用补丁前 git apply --check；不要与 V0.2 重复应用。执行 git rm -r --cached --ignore-unmatch .cloudflare（保留本地缓存，停止跟踪）。
2. Node 24 推荐；lockfile 最低 22.23.4。npm ci，npm test，npm run check，npm run build。依赖树版本保持不变。
3. 在可丢弃本地 Supabase 验证迁移顺序 202612160001 → 202612190001 → 202612190002。运行 npm run db:test（原有 smoke + 新分类 16 项 + 新草稿 19 项），此外完成 security-test-matrix.md 的角色、Storage 检查。禁止对远端库执行 reset。
4. 配置独立开发环境，创建授权管理员。匿名、普通账号不能访问后台，授权管理员可访问。
5. 测试分类启用/停用、模板新增；创建一条仅用于测试环境的草稿并验证刷新后持久化；测试不同数据类型、0 值、false、日期、范围和多选。
6. 有必填缺失时审核失败；提交审核后不可直接编辑；退回后可编辑；过期表单提交被拒绝；直接发布被拒绝；已审核并再次确认后进入 published，工程版本与前台数据对应。已发布草稿只读；匿名用户不能看到设计中和待发布。测试数据不进入生产。
7. 用 git diff 检查 .dev.vars、缓存、客户资料未提交。CI 通过后才提交 PR 合并。正式 Cloudflare 配置/部署另作验收。

## 版本证明

- GitHub 公开页面与下载 ZIP 已核实基线 7f61796；未使用旧设计包作为基线。
- npm test 14 通过；lockfile 依赖树未变，只有根级 Node engine 更新。
- npm ci --offline 在本环境因缺少 registry 缓存失败；Astro check/build、Windows PowerShell 脚本、pgTAP SQL、真实 Supabase/Cloudflare 操作尚未运行。
- GitHub 公开读权限不是写权限，尚未推送此补丁。
