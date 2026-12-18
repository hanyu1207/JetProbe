# Supabase 数据库 Schema 设计 V1.1

- 对应迁移：`supabase/migrations/202612160001_initial_schema.sql`
- 数据库：Supabase PostgreSQL
- 状态：开发环境评审稿；必须先在本地 Supabase 执行迁移和测试，不能直接推送到生产库。

## 1. 建模原则

1. 关系型表保存产品身份、版本、规格、测试、文件权限和询价关系。
2. 动态普通参数通过 `spec_definitions` + `product_spec_values` 管理。
3. 电气性能通过 `metric_definitions` + `product_performance_specs` 管理。
4. 设计性能规格与实际测试结果分开存储。
5. 产品修订版本是规格、测试和版本文件的边界。
6. 测试曲线文件通过 `test_result_files` 关联具体测试结果。
7. 文件二进制保存在 Supabase Storage；PostgreSQL 只保存元数据和路径。
8. 文件类别为动态表，不使用固定 ENUM。
9. 公开 API 使用 `security_invoker=true` 视图和列级授权；不向公开角色授予业务表写权限。
10. 管理员 CRUD 通过服务端 API 执行：先验证 Auth 用户，再由服务端检查 `admin_users`；Service Role 密钥仅在服务端使用。

## 2. 关系图

```mermaid
erDiagram
  categories ||--o{ category_translations : has
  categories ||--o{ product_categories : assigned
  products ||--o{ product_categories : classified
  products ||--o{ product_translations : localized
  products ||--o{ product_revisions : revised
  product_revisions ||--o{ product_spec_values : stores
  spec_definitions ||--o{ product_spec_values : defines
  categories ||--o{ spec_definitions : templates
  product_revisions ||--o{ product_performance_specs : specifies
  metric_definitions ||--o{ product_performance_specs : defines
  product_revisions ||--o{ test_runs : tested
  test_runs ||--o{ test_results : produces
  metric_definitions ||--o{ test_results : measures
  test_results ||--o{ test_result_files : attaches
  product_files ||--o{ test_result_files : attached
  products ||--o{ product_media : displays
  products ||--o{ product_files : owns
  file_category_definitions ||--o{ product_files : categorizes
  product_files ||--o{ file_access_requests : requested
  file_access_requests ||--o{ file_access_grants : authorizes
  products ||--o{ inquiries : receives
  homepage_sections ||--o{ homepage_section_translations : localizes
  homepage_sections ||--o{ homepage_section_products : features
  products ||--o{ homepage_section_products : featured
```

## 3. 数据域与表清单

| 数据域 | 表 | 说明 |
|---|---|---|
| 管理员 | `admin_users` | 超级管理员白名单 |
| 分类 | `categories`、`category_translations`、`product_categories` | 动态分类、多语言、产品分类关系 |
| 产品 | `products`、`product_translations`、`product_revisions` | 产品身份、文案、修订版本 |
| 普通参数 | `spec_definitions`、`spec_definition_translations`、`product_spec_values` | 分类参数模板和类型化参数值 |
| 电气性能 | `metric_definitions`、`metric_definition_translations`、`product_performance_specs` | 指标字典和设计规格 |
| 测试验证 | `test_runs`、`test_results`、`test_result_files` | 测试活动、实际结果和附件 |
| 文件 | `file_category_definitions`、`file_category_translations`、`product_media`、`product_files` | 文件分类、图片、技术资料元数据 |
| 文件授权 | `file_access_requests`、`file_access_grants` | 客户申请、限时下载授权 |
| 业务 | `inquiries` | 客户询价 |
| 网站内容 | `homepage_sections`、`homepage_section_translations`、`homepage_section_products`、`site_settings` | 首页模块、语言内容和公开设置 |

## 4. 关键约束

### 4.1 产品发布

- `products.status='published'` 必须存在非空 `zh-CN` 名称。
- 必须存在一个 `is_current=true`、`status='released'`、`is_public=true` 的修订版本。
- 每个产品最多一个当前版本。
- 版本相关参数、性能规格、测试和文件使用同一 `product_revision_id`。

### 4.2 动态普通参数

`product_spec_values` 使用类型化列保存值。触发器根据 `spec_definitions.data_type` 校验：

- text/single_select/url → `value_text`
- number → `value_number`
- boolean → `value_boolean`
- multi_select → JSON 数组 `value_json`
- date → `value_date`
- range → `value_min` + `value_max`

分类专属参数还会检查产品是否关联该分类。

### 4.3 性能规格与实测结果

`product_performance_specs` 记录目标、上下限、范围、典型值或通过/失败要求；`test_results` 记录真实测试值。两者不得混用。

频率范围三字段（min/max/unit）必须成组填写。插入损耗、回波损耗的符号约定由指标定义或单条规格记录，不由前端自行推断。

### 4.4 测试曲线

`test_results.result_kind='curve'` 本身不保存数组；曲线图片、CSV、Touchstone 和报告存为 `product_files`，再通过 `test_result_files` 关联。附件必须属于同一 `test_run`。

### 4.5 文件安全

| Bucket | 访问模式 | 用途 |
|---|---|---|
| `product-staging` | Private | 所有新上传/草稿 |
| `product-public` | Public | 经审核发布的公开文件和图片 |
| `product-private` | Private | 申请获取和内部文件 |

公开角色可查询 `public_product_files` 元数据，但视图不返回私有 Storage 路径。公开下载由服务端根据文件 ID 查验后返回公开 URL；申请下载由服务端校验 token 后生成签名 URL。

Supabase 公共 Bucket 的对象 URL 对任何持有 URL 的人可访问；数据库状态变化不会自动撤销已公开对象。将公开文件转为私有或归档时，必须先移动/删除公开对象，再更新数据库元数据。

### 4.6 管理员权限模型

- 浏览器使用 Supabase Publishable/Anon Key；只读公开视图。
- 管理员登录使用 Supabase Auth。
- 每个管理员 API 请求都要验证用户会话，并在服务端查 `admin_users.is_active=true`。
- 管理员写入和私有文件元数据操作由服务端使用 Service Role Key 完成。
- Service Role Key 不得出现在浏览器、Git、`.env.example` 或公开日志。
- Storage 上传可由管理员 Auth 会话按 `is_admin()` Storage policy 操作；正式实现前需测试上传、移动、删除策略。

## 5. 索引

迁移文件创建了：

- 产品状态/发布时间索引；
- 型号唯一索引；
- 分类排序索引；
- 产品版本状态索引；
- 参数定义和参数值索引；
- 指标分组及性能规格索引；
- 测试记录时间和状态索引；
- 文件访问等级、测试记录和排序索引；
- 询价状态/时间索引；
- 文件申请和授权有效期索引；
- 首页模块启用状态和排序索引。

第一版不为所有 JSONB 字段建立 GIN 索引；只有出现明确查询需求和数据量后再添加。

## 6. 公开视图

| 视图 | 用途 |
|---|---|
| `public_products` | 产品列表和详情的公开字段 |
| `public_categories` | 产品分类 |
| `public_product_revisions` | 公开版本信息 |
| `public_product_specs` | 公开普通参数 |
| `public_product_performance_specs` | 公开电气性能规格 |
| `public_test_runs` | 已公开测试记录 |
| `public_test_results` | 已公开测试结果 |
| `public_product_media` | 已发布产品图片 |
| `public_product_files` | 公开/申请获取文件的安全元数据，不含 Storage 路径 |
| `public_test_result_files` | 测试结果与附件关联 |
| `public_homepage_sections` | 已启用首页模块 |
| `public_homepage_section_products` | 首页模块推荐产品 |
| `public_site_settings` | 标记为公开的网站设置 |

这些视图采用 `security_invoker=true`，底层表的列级授权和 RLS 同样生效。不要改为默认视图或 `security_invoker=false`，除非重新完成安全审查。

## 7. 迁移和测试流程

1. 安装 Docker Desktop 和 Supabase CLI。
2. 在项目根目录执行 `npx supabase start`。
3. 执行 `npx supabase db reset`，从空数据库应用迁移和 seed。
4. 执行 `npx supabase test db`。
5. 按 `docs/security-test-matrix.md` 执行匿名、管理员、非管理员和私有文件访问测试。
6. 生成 TypeScript 类型：`npx supabase gen types typescript --local > src/lib/supabase/database.types.ts`。
7. 通过本地测试后，才将迁移推送到单独的远程开发 Supabase 项目；不直接推生产。

## 8. 当前限制和后续决策

- Supabase Free 计划当前全局单文件上传上限不能超过 50 MB；迁移先设置 50 MiB。实际限制以项目 Dashboard 全局限制和 Bucket 限制为准。
- 第一版不解析 Touchstone、不做交互式 TDR/S 参数图表。
- 文件格式允许新增，但服务端上传校验仍需白名单/扩展名/MIME/大小检查。
- 数据库迁移尚未在真实 Supabase 实例执行；本文件是代码评审稿，不是已部署证明。

## 9. 版本冻结和发布校验补充

- `product_spec_values` 与 `product_performance_specs` 只能写入 `draft` 产品修订版本；修订版本 release 后数据冻结。
- 修订版本从 draft 进入 released 时，数据库触发器检查该产品分类/全局模板中所有启用的必填参数是否已填写。
- 产品发布时再次检查中文名称、当前公开 released 版本和必填参数。
- 测试记录发布后，测试结果和测试附件不可直接修改；需要更正时新增一条测试记录。
- 公开测试记录的每条 curve 结果必须至少关联一个已发布的 public/request 文件。
- 文件下载授权通过 `consume_file_access_grant(text)` 原子校验并递增下载次数；该函数只授予 `service_role` 执行权限。

### 8.1 公开文件元数据最小化

匿名/普通登录用户只能读取 `product_files` 的安全元数据列。模型方法、模型版本、网络参数类型、Touchstone 版本、参考平面、端口映射、兼容软件、原始文件名、Storage 路径、SHA-256 和 `technical_metadata` 不授予公开列权限，也不出现在公开视图中。若以后确实要公开部分模型说明，先新增明确的公开字段/表，再做单独安全审查。
