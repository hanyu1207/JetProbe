# 测试夹具产品详情页字段字典与数据模型 V1.0

> 状态：设计初稿（可进入 SQL 迁移评审，不代表已经部署）。
>
> 目标：支持产品分类动态维护、产品修订版本、动态普通参数、电气性能规格、实测结果、技术文件权限、参考价格和询价。

## 1. 建模原则

1. 产品型号（`products`）表示产品身份；产品修订版本（`product_revisions`）表示某次设计状态。
2. 普通机械/接口参数与电气性能指标分开建模。
3. 设计性能规格与实际测试结果分开建模。
4. 测试结果必须关联产品修订版本及测试条件。
5. 参数字段通过定义表配置，数值以类型化列保存；不把全部数据塞进一个 JSONB 字段。
6. 灵活的测试条件、验证规则和首页模块配置可使用 JSONB。
7. 文件元数据与文件二进制分离：元数据在 PostgreSQL，文件内容在 Supabase Storage。
8. 第一版中文，翻译表预留 `en`；不要求第一版完成英文文案。
9. 产品分类、参数名称、性能指标名称不预先锁定；管理员可新增。

## 2. 产品详情页字段分组

| 区域 | 内容 | 数据来源 |
|---|---|---|
| 产品概览 | 名称、型号、分类、简介、主图 | products / product_translations / categories / product_media |
| 修订信息 | 修订号、状态、生效日期、变更摘要 | product_revisions |
| 机械与接口参数 | 尺寸、材料、层数、连接器、端口、适用 DUT | spec_definitions / product_spec_values |
| 电气性能规格 | 插入损耗、回波损耗、阻抗、串扰、群时延等 | metric_definitions / product_performance_specs |
| 测试验证 | 测试日期、设备、校准、频率范围、DUT、测试结果 | test_runs / test_results |
| 技术资料 | Datasheet、Touchstone、TDR、去嵌入模型、测试报告、机械图纸 | product_files |
| 价格与询价 | 价格模式、参考价、币种、询价入口 | products / inquiries |

## 3. 产品基本信息字典

### 3.1 `products`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---:|---|
| `id` | uuid | 是 | 主键。 |
| `slug` | text | 是 | URL 标识，全局唯一，例如 `fixture-model-a`。 |
| `model_number` | text | 否 | 产品型号；定型后填写。 |
| `status` | enum | 是 | `draft` / `published` / `archived`。默认 draft。 |
| `pricing_mode` | enum | 是 | `hidden` / `indicative` / `range` / `quote`。 |
| `price_amount` | numeric(12,2) | 否 | 单一参考价。 |
| `price_min` / `price_max` | numeric(12,2) | 否 | 参考价格区间。 |
| `currency` | char(3) | 是 | 默认 CNY；遵循 ISO 4217 代码。 |
| `price_unit` | text | 否 | 例如 `per unit`、`per set`。 |
| `price_note` | text | 否 | 价格说明和配置前提。 |
| `published_at` | timestamptz | 否 | 首次/最近发布时间，由发布流程维护。 |
| `created_at` / `updated_at` | timestamptz | 是 | 创建和更新时间。 |

价格约束：`indicative` 必须有 `price_amount`；`range` 必须有 `price_min` 和 `price_max`；`hidden` 和 `quote` 不保存对外价格数值。没有真实价格时默认 `quote`。

### 3.2 `product_translations`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---:|---|
| `product_id` | uuid | 是 | 关联 products。 |
| `locale` | text | 是 | 第一版 `zh-CN`，预留 `en`。 |
| `name` | text | 是 | 产品显示名称。 |
| `short_description` | text | 否 | 列表卡片短描述。 |
| `description_md` | text | 否 | 详情页正文，使用受控 Markdown。 |
| `seo_title` | text | 否 | SEO 标题。 |
| `seo_description` | text | 否 | SEO 描述。 |

主键：`(product_id, locale)`。

### 3.3 分类表

- `categories`：分类 ID、slug、父分类 ID、排序、启用状态。
- `category_translations`：分类名称、描述、SEO 文案，按 locale 保存。
- `product_categories`：产品与分类的多对多关系；每个产品最多一个主分类。

分类不在代码中写死。没有真实分类时不创建虚构分类。

## 4. 产品修订版本字典

### `product_revisions`

| 字段 | 类型 | 必填 | 说明 |
|---|---|---:|---|
| `id` | uuid | 是 | 修订版本主键。 |
| `product_id` | uuid | 是 | 所属产品。 |
| `revision_code` | text | 是 | 修订号，例如 `A`、`B`、`R1`；由实际研发规则确定。 |
| `status` | enum | 是 | `draft` / `released` / `superseded`。 |
| `is_current` | boolean | 是 | 是否为当前展示版本；每个产品最多一个。 |
| `change_summary` | text | 否 | 该版本变更摘要。 |
| `release_date` | date | 否 | 版本发布/生效日期。 |

**规则：**性能规格、测试记录、普通参数值和版本相关技术文件均关联 `product_revision_id`。不同修订版本的实测数据不可混用。

## 5. 普通参数模板字典

### 5.1 `spec_definitions`

参数定义支持全局字段（`category_id` 为空）和分类专属字段。

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | uuid | 参数定义 ID。 |
| `category_id` | uuid nullable | 为空表示通用参数；否则属于某产品分类。 |
| `code` | text | 稳定字段键，例如 `connector_type`。创建后尽量不改。 |
| `data_type` | enum | `text`、`number`、`boolean`、`single_select`、`multi_select`、`range`、`date`、`url`。 |
| `default_unit` | text nullable | 默认单位，例如 mm、GHz、Ω。 |
| `is_required` | boolean | 对该模板产品是否必填。 |
| `is_filterable` | boolean | 是否允许产品中心筛选。 |
| `is_public` | boolean | 是否允许在前台显示。 |
| `sort_order` | integer | 参数顺序。 |
| `validation` | jsonb | 最小值、最大值、正则等校验配置。 |
| `options` | jsonb | 下拉选项；适用于 select 类型。 |

`spec_definition_translations` 保存参数标签、说明和提示文字。

### 5.2 `product_spec_values`

每个产品修订版本对一个参数定义保存一条值记录。

| 字段 | 类型 | 说明 |
|---|---|---|
| `product_revision_id` | uuid | 所属产品修订版本。 |
| `spec_definition_id` | uuid | 对应参数定义。 |
| `value_text` | text | 文本、URL 或单选值。 |
| `value_number` | numeric | 数值。 |
| `value_boolean` | boolean | 布尔值。 |
| `value_json` | jsonb | 多选数组等结构化值。 |
| `value_date` | date | 日期值。 |
| `value_min` / `value_max` | numeric | 数值范围的上下界。 |
| `unit_override` | text | 当前产品的单位覆盖值。 |
| `notes` | text | 补充说明。 |

一条值记录只能使用一种值存储方式；range 类型使用 `value_min` / `value_max`。应用层必须根据 `spec_definitions.data_type` 校验值类型。

## 6. 电气性能指标字典

### 6.1 重要术语区分

- **Insertion Loss（插入损耗）**：性能指标，通常通过 S21 表征。必须记录采用的符号/显示约定；不同软件可能显示负的 S21 dB 或正的插入损耗幅值，不应由系统擅自统一符号。
- **Return Loss（回波损耗）**：性能指标，通常由 S11 表征；需记录采用的定义和显示约定。
- **TDR**：时域反射测量方法/测试域，不是单一数值指标。TDR 阻抗曲线、阻抗偏差、阻抗不连续位置等才是可展示的测试结果或派生指标。
- **S 参数 / Touchstone**：网络参数数据及其文件格式；文件本身属于技术资源或测试附件，不等于“去嵌入模型”。
- **De-embedding Model**：去嵌入模型/文件，属于技术资源，需记录模型格式、适用版本、软件/流程兼容性和访问权限。

### 6.2 `metric_definitions`

| 字段 | 类型 | 说明 |
|---|---|---|
| `code` | text | 稳定键，例如 `insertion_loss`、`return_loss`、`impedance_deviation`。 |
| `metric_group` | enum | transmission、reflection、time_domain、crosstalk、mode_conversion、delay、mechanical、reliability、other。 |
| `metric_kind` | enum | scalar、range、pass_fail、text、curve。 |
| `default_unit` | text | dB、Ω、ps、GHz 等。 |
| `measurement_method` | text | 例如 S21、S11、TDR；由实际方法确定。 |
| `formula_note` | text | 公式或计算口径说明。 |
| `sign_convention` | text | 正负号/幅值约定。 |
| `is_active` / `is_public` | boolean | 是否启用、是否允许公开。 |

`metric_definition_translations` 保存指标名称和说明。

### 6.3 候选指标库（不是必填清单）

| 分组 | 候选指标 | 常见单位/说明 |
|---|---|---|
| 传输 | Insertion Loss | dB；通常与 S21 相关，需注明符号约定。 |
| 反射 | Return Loss | dB；通常与 S11 相关，需注明定义。 |
| 反射 | VSWR | 无量纲。 |
| 传输 | Bandwidth | Hz / MHz / GHz。 |
| 传输 | Phase | degree。 |
| 传输 | Group Delay | s / ps。 |
| 串扰 | NEXT / FEXT / Crosstalk | dB；按测试定义记录。 |
| 时域 | Characteristic Impedance | Ω。 |
| 时域 | Impedance Deviation | Ω 或 %；定义基准。 |
| 时域 | Impedance Discontinuity Location | mm 或 ps，需说明换算条件。 |
| 高速差分 | Differential Insertion Loss | dB。 |
| 高速差分 | Differential Return Loss | dB。 |
| 模式转换 | Mode Conversion | dB；注明 S 参数定义。 |
| 时延 | Propagation Delay / Skew | ps。 |
| 可靠性 | Repeatability | 需定义统计口径。 |

指标库允许管理员新增自定义指标。某个产品只展示适用于该产品的指标，不要求填写全部指标。

### 6.4 `product_performance_specs`

| 字段 | 类型 | 说明 |
|---|---|---|
| `product_revision_id` | uuid | 所属修订版本。 |
| `metric_definition_id` | uuid | 对应性能指标。 |
| `requirement_kind` | enum | target、minimum、maximum、range、typical、pass_fail、text。 |
| `target_value` | numeric | 目标/典型数值。 |
| `min_value` / `max_value` | numeric | 下限和上限。 |
| `value_text` | text | 文字型要求或 pass/fail 说明。 |
| `unit_override` | text | 单条规格的单位覆盖。 |
| `frequency_min` / `frequency_max` | numeric | 适用频率范围。 |
| `frequency_unit` | text | Hz、MHz、GHz。 |
| `conditions` | jsonb | 夹具配置、端口、DUT、温度等条件。 |
| `convention_note` | text | 符号、定义或测量约定。 |
| `is_public` | boolean | 是否前台展示。 |
| `sort_order` | integer | 展示顺序。 |

同一指标可按不同频段、端口或测试条件保存多条规格。数值上下限的业务含义由 `requirement_kind` 和应用层校验共同确定。

## 7. 实测数据与测试记录

### 7.1 `test_runs`

| 字段 | 类型 | 说明 |
|---|---|---|
| `product_revision_id` | uuid | 被测产品的修订版本。 |
| `title` | text | 测试记录标题。 |
| `test_type` | text | VNA、TDR、时域、差分等实际测试类型。 |
| `status` | enum | draft、verified、published、archived。 |
| `visibility` | enum | public、request、internal。 |
| `tested_at` | timestamptz | 测试时间。 |
| `test_method` | text | 测试方法。 |
| `test_standard` | text | 适用标准/规范（如有）。 |
| `equipment_manufacturer` / `equipment_model` | text | 测试设备厂商和型号。 |
| `calibration_method` / `calibration_date` | text / date | 校准方式和日期。 |
| `frequency_min` / `frequency_max` | numeric | 测试频率范围。 |
| `frequency_unit` | text | Hz、MHz、GHz。 |
| `dut_description` | text | DUT 描述。 |
| `setup_description` | text | 测试连接和夹具设置。 |
| `environment` | jsonb | 温度、湿度等环境条件。 |
| `summary` | text | 测试摘要。 |

### 7.2 `test_results`

| 字段 | 类型 | 说明 |
|---|---|---|
| `test_run_id` | uuid | 所属测试记录。 |
| `metric_definition_id` | uuid | 结果对应的指标。 |
| `result_kind` | enum | scalar、range、pass_fail、text、curve。 |
| `value_numeric` | numeric | 单一实测值。 |
| `min_value` / `max_value` | numeric | 测量范围或上下界。 |
| `value_text` | text | 文字结果。 |
| `passed` | boolean | 是否通过（如适用）。 |
| `unit` | text | 实测单位。 |
| `frequency_min` / `frequency_max` | numeric | 该结果适用频率范围。 |
| `notes` | text | 说明。 |

曲线图片、原始 CSV、Touchstone 文件和 PDF 报告通过 `product_files.test_run_id` 关联测试记录。第一版先支持上传、权限和下载；后续再开发 Touchstone/TDR 数据解析和交互绘图。

## 8. 图片与技术文件

### 8.1 `product_media`

| 字段 | 类型 | 说明 |
|---|---|---|
| `product_id` | uuid | 所属产品。 |
| `product_revision_id` | uuid nullable | 如图片只适用于某一修订版本，则填写。 |
| `storage_bucket` / `storage_path` | text | Storage 桶和对象路径。 |
| `media_type` | text | image、diagram、drawing 等。 |
| `alt_text` | text | 图片替代文本。 |
| `caption` | text | 图片说明。 |
| `is_cover` | boolean | 是否主图。 |
| `sort_order` | integer | 排序。 |
| `status` | enum | draft、published、archived。 |

### 8.2 `product_files`

| 字段 | 类型 | 说明 |
|---|---|---|
| `product_id` | uuid | 所属产品。 |
| `product_revision_id` | uuid nullable | 所属修订版本。 |
| `test_run_id` | uuid nullable | 如文件属于某次测试，则填写。 |
| `file_category` | enum | datasheet、user_manual、touchstone、tdr_data、deembedding_model、fixture_characterization、test_report、test_plot、raw_measurement、mechanical_drawing、other。 |
| `title` / `description` | text | 前台显示名称和说明。 |
| `storage_bucket` / `storage_path` | text | Storage 位置。 |
| `original_filename` | text | 原始文件名。 |
| `mime_type` | text | MIME 类型。 |
| `size_bytes` | bigint | 文件大小。 |
| `checksum_sha256` | text | 可选完整性校验值。 |
| `version_label` | text | 文件版本。 |
| `locale` | text | zh-CN、en 或其他约定语言。 |
| `access_level` | enum | public、request、internal。 |
| `status` | enum | draft、published、archived。 |

**Bucket 规则：**`public` 文件进入 `product-public`；`request` 和 `internal` 文件进入 `product-private`。数据库检查约束应防止把私有级别文件误存入公开桶。

## 9. 价格、询价和文件申请

### 9.1 价格

价格字段放在 `products`：`pricing_mode`、`price_amount`、`price_min`、`price_max`、`currency`、`price_unit`、`price_note`。每款产品单独配置。第一版不做购物车、支付和订单。

### 9.2 `inquiries`

姓名、邮箱、公司、国家/地区、电话、关联产品、关联修订版本、需求内容、状态、内部备注、处理人和创建时间。必填：姓名、邮箱、需求内容。第一版客户不上传附件。

状态：`new`、`processing`、`quoted`、`completed`、`closed`。

### 9.3 `file_access_requests`

关联文件、申请人姓名、公司、地区、邮箱、用途、申请状态、审核人、审核时间、内部备注、授权到期时间和完成下载时间。申请文件默认不直接公开。

建议初始签名链接有效期 72 小时；该值属于可调整的业务配置，正式上线前复核。

## 10. 首页和网站内容管理

- `homepage_sections`：模块类型、启用状态、排序、JSONB 配置。
- `homepage_section_translations`：标题、副标题、正文、按钮文案和链接，按语言保存。
- `homepage_section_products`：模块与推荐产品的关系。
- `site_settings`：品牌、联系方式、页脚等结构化设置。

后台可以配置已实现的模块类型；新增模块类型仍需开发代码。

## 11. 数据关系概览

```text
categories ──< product_categories >── products ──< product_revisions
                                            │                 │
                                            │                 ├──< product_spec_values >── spec_definitions
                                            │                 ├──< product_performance_specs >── metric_definitions
                                            │                 └──< test_runs ──< test_results
                                            │                              │
                                            ├──< product_media                └──< product_files
                                            ├──< product_files
                                            └──< inquiries

product_files ──< file_access_requests
homepage_sections ──< homepage_section_products >── products
```

## 12. 第一版字段维护流程

1. 管理员新增分类。
2. 为分类配置普通参数模板（例如接口、尺寸、端口等）。
3. 为分类选择已有性能指标，或新增自定义指标。
4. 创建产品并指定分类。
5. 创建产品修订版本（例如 A / R1，实际命名由研发规则确定）。
6. 按模板录入普通参数和性能规格。
7. 上传产品图片、测试记录和技术文件。
8. 设置每个文件的访问级别。
9. 预览并发布产品。

## 13. 需要真实业务确认的字段

以下不由开发人员猜测：第一款产品类别、型号、修订命名规则、实际尺寸和接口、适用 DUT、插入损耗符号约定、频率范围、TDR 指标定义、测试设备和校准方式、去嵌入模型格式及兼容软件、文件公开范围和参考价格。
