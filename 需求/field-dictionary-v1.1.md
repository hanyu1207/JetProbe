# 测试夹具产品详情页字段字典 V1.1

- 文档状态：审核修订稿
- 日期：2026-12-16
- 对应数据库迁移：`supabase/migrations/202612160001_initial_schema.sql`
- 适用范围：产品详情页、产品管理后台、Supabase 数据库

> 本文定义字段结构和维护规则，不代表第一款产品已经确定任何型号、参数、性能限值、测试数据或文件格式。所有实际产品数据必须以研发图纸、测试记录和正式业务资料为准。

## 1. 本次审核结论

V1.0 的总体建模原则保留，并补充以下能力：

1. 产品修订版本必须隔离普通参数、性能规格、测试记录和版本相关文件。
2. S 参数/TDR 曲线结果必须能够关联原始文件、曲线图和测试报告。
3. 性能指标定义、产品性能规格、实际测试结果是三个独立概念。
4. 文件分类改为数据库动态定义，不用固定 SQL ENUM 锁死。
5. 草稿文件先进入私有 staging bucket，发布后才移动到 public/private 正式 bucket。
6. 申请获取的文件使用独立下载授权记录，保存 token 哈希而非明文 token。
7. 后台对每个产品类别维护参数模板；参数定义可新增、停用、排序和翻译。
8. 第一版支持上传和下载测试数据文件，不承诺第一版解析 Touchstone 或绘制真实曲线。

## 2. 页面数据区域

| 详情页区域 | 数据来源 | 第一版要求 |
|---|---|---|
| 产品概览 | `products`、`product_translations`、`categories`、`product_media` | 必须 |
| 产品版本 | `product_revisions` | 必须建立，前台按公开版本显示 |
| 机械与接口参数 | `spec_definitions`、`product_spec_values` | 必须支持动态字段 |
| 电气性能规格 | `metric_definitions`、`product_performance_specs` | 必须支持动态指标 |
| 测试验证 | `test_runs`、`test_results`、`test_result_files` | 第一版支持手工录入及文件关联 |
| 技术资料 | `file_category_definitions`、`product_files` | 必须支持权限管理 |
| 价格与询价 | `products`、`inquiries` | 必须 |

## 3. 产品身份与修订版本

### 3.1 `products` — 产品主记录

| 字段 | 类型 | 必填 | 说明 |
|---|---|---:|---|
| `id` | uuid | 是 | 主键 |
| `slug` | text | 是 | URL 唯一标识，使用小写字母、数字和连字符 |
| `model_number` | text | 否 | 正式型号；未定型时留空 |
| `status` | enum | 是 | `draft` / `published` / `archived` |
| `pricing_mode` | enum | 是 | `hidden` / `indicative` / `range` / `quote` |
| `price_amount` | numeric(14,2) | 条件必填 | 单一参考价 |
| `price_min` / `price_max` | numeric(14,2) | 条件必填 | 参考价格区间 |
| `currency` | text | 是 | ISO 4217 三位币种代码，默认 CNY |
| `price_unit` | text | 否 | 例如 per unit、per set |
| `price_note` | text | 否 | 价格适用配置、税费、交期等说明 |
| `published_at` | timestamptz | 条件必填 | 发布时写入 |
| `created_by` / `updated_by` | uuid | 否 | Auth 用户 ID |
| `created_at` / `updated_at` | timestamptz | 是 | 时间戳 |

价格规则：`indicative` 必须有 `price_amount`；`range` 必须有 `price_min` 和 `price_max` 且最小值不大于最大值；`quote`、`hidden` 不保存对外价格数值。新产品默认 `quote`。

### 3.2 `product_translations` — 产品多语言内容

| 字段 | 类型 | 必填 | 说明 |
|---|---|---:|---|
| `product_id` | uuid | 是 | 产品 ID |
| `locale` | text | 是 | 第一版 `zh-CN`，预留 `en` |
| `name` | text | 是 | 产品名称 |
| `short_description` | text | 否 | 列表卡片简介 |
| `description_md` | text | 否 | 详情介绍，使用受控 Markdown |
| `seo_title` | text | 否 | SEO 标题 |
| `seo_description` | text | 否 | SEO 描述 |

主键：`(product_id, locale)`。产品公开发布必须存在非空 `zh-CN` 名称。

### 3.3 `product_revisions` — 工程修订版本

| 字段 | 类型 | 必填 | 说明 |
|---|---|---:|---|
| `id` | uuid | 是 | 主键 |
| `product_id` | uuid | 是 | 所属产品 |
| `revision_code` | text | 是 | 研发确定的修订号，例如 A、B、R1；示例不是预设值 |
| `status` | enum | 是 | `draft` / `released` / `superseded` |
| `is_current` | boolean | 是 | 是否当前版本，每个产品最多一个 |
| `is_public` | boolean | 是 | 是否允许前台公开此版本 |
| `change_summary` | text | 否 | 版本变更摘要 |
| `release_date` | date | 否 | 发布/生效日期 |
| `created_by` / `created_at` / `updated_at` | — | — | 创建审计字段 |

规则：`is_current=true` 只能用于 `released` 版本；公开版本必须是 `released` 或 `superseded`。已发布产品必须保留一个当前、已发布且公开的版本。性能规格、测试记录、版本相关文件均关联该版本。

## 4. 产品分类

### `categories` / `category_translations` / `product_categories`

- 分类不预设具体名称，由管理员自行新增、修改、排序和停用。
- 分类支持父子层级；产品与分类采用多对多关联。
- 每个产品最多一个主分类；其他分类可作为辅助分类。
- 停用分类不删除历史数据；被产品或参数模板引用的分类不应硬删除。
- 第一款产品类别未确认前，不创建虚构分类。

## 5. 普通机械与接口参数

### 5.1 `spec_definitions` — 参数定义/模板字段

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | uuid | 参数定义 ID |
| `category_id` | uuid nullable | 空表示全局通用字段；有值表示分类专属字段 |
| `code` | text | 稳定字段键，如 `connector_type`；创建后不随意修改 |
| `data_type` | enum | `text`、`number`、`boolean`、`single_select`、`multi_select`、`range`、`date`、`url` |
| `default_unit` | text nullable | 默认单位，例如 mm、GHz、Ω |
| `is_required` | boolean | 对采用该模板的产品是否必填 |
| `is_filterable` | boolean | 是否可用于产品中心筛选 |
| `is_public` | boolean | 是否允许前台展示 |
| `is_active` | boolean | 是否继续用于录入 |
| `sort_order` | integer | 展示顺序 |
| `validation` | jsonb object | 最小值、最大值、正则等校验配置 |
| `options` | jsonb array | 单选/多选选项 |

`spec_definition_translations` 保存字段标签、描述和占位提示。第一版中文；英文标签可后续补齐。

### 5.2 `product_spec_values` — 某版本的参数值

| 字段 | 类型 | 适用数据类型 |
|---|---|---|
| `product_revision_id` | uuid | 所有参数值 |
| `spec_definition_id` | uuid | 所有参数值 |
| `value_text` | text | text / single_select / url |
| `value_number` | numeric | number |
| `value_boolean` | boolean | boolean |
| `value_json` | jsonb array | multi_select |
| `value_date` | date | date |
| `value_min` / `value_max` | numeric | range；两端都需要填写 |
| `unit_override` | text | 当前产品覆盖默认单位 |
| `notes` | text | 补充说明 |
| `sort_order` | integer | 产品详情页排序 |

数据库触发器按参数定义的数据类型校验写入值，并检查分类专属字段是否适用于该产品分类。未填写的可选参数不插入空记录。

### 5.3 候选普通参数库（仅供后台选用）

| 分组 | 候选字段 |
|---|---|
| 基本结构 | 结构形式、材料、PCB 层数、板厚、表面处理 |
| 连接与端口 | 连接器类型、连接器数量、端口数量、接口形式、端口映射 |
| 机械尺寸 | 长度、宽度、高度、安装孔位、重量 |
| 适用对象 | DUT 类型、DUT 尺寸、适用板厚、适用测试场景 |
| 配置选项 | 线缆配置、转接头、探针、附件、可选版本 |

这些字段不是第一款产品的既定参数，也不要求全部使用。实际字段由产品研发资料决定。

## 6. 电气性能指标

### 6.1 重要术语规则

- **Insertion Loss（插入损耗）**：性能指标，常由 S21 表征。必须记录符号/幅值约定，不能假设所有软件都使用相同正负号显示方式。
- **Return Loss（回波损耗）**：性能指标，常由 S11 表征；必须记录定义和显示约定。
- **TDR**：测量方法/时域测量域，不是单一数值指标。TDR 阻抗曲线、阻抗偏差、阻抗不连续位置等才是具体结果或派生指标。
- **S 参数**：网络参数数据；Touchstone 是常见文件格式。S 参数文件不自动等于去嵌入模型。
- **De-embedding Model**：用于特定夹具去嵌入流程的模型/文件，需要记录模型方法、适用版本、参考平面和兼容软件。

### 6.2 `metric_definitions` — 指标字典

| 字段 | 类型 | 说明 |
|---|---|---|
| `code` | text | 稳定代码，如 `insertion_loss`、`impedance_deviation` |
| `metric_group` | enum | transmission、reflection、time_domain、crosstalk、mode_conversion、delay、mechanical、reliability、other |
| `metric_kind` | enum | scalar、range、pass_fail、text、curve，作为默认展示类型 |
| `default_unit` | text | 默认单位，如 dB、Ω、ps、GHz |
| `unit_dimension` | text nullable | 单位维度说明，如 decibel、frequency、impedance、time |
| `measurement_method` | text | 如 S21、S11、TDR；按实际方法填写 |
| `formula_note` | text | 计算公式/口径 |
| `sign_convention` | text | 正负号、幅值、参考方向约定 |
| `display_precision` | smallint | 前台显示小数位 |
| `is_active` / `is_public` | boolean | 是否启用、是否可公开 |
| `metadata` | jsonb object | 特殊展示配置 |

`metric_definition_translations` 保存中文、英文名称及说明。指标定义可由管理员新增；候选指标库不自动绑定到产品。

### 6.3 候选性能指标库（不构成必填清单）

| 分组 | 候选指标 | 常见单位/备注 |
|---|---|---|
| 传输 | Insertion Loss / S21 | dB；注明正负号/幅值约定 |
| 反射 | Return Loss / S11 | dB；注明定义约定 |
| 反射 | VSWR | 无量纲 |
| 传输 | Bandwidth | Hz / MHz / GHz |
| 传输 | Phase | degree |
| 传输 | Group Delay | s / ps |
| 串扰 | NEXT / FEXT / Crosstalk | dB；注明端口与定义 |
| 时域 | Characteristic Impedance | Ω |
| 时域 | Impedance Deviation | Ω 或 %；注明参考值 |
| 时域 | Impedance Discontinuity Location | mm 或 ps；注明换算条件 |
| 高速差分 | Differential Insertion Loss | dB |
| 高速差分 | Differential Return Loss | dB |
| 模式转换 | Mode Conversion | dB；注明 S 参数定义 |
| 时延 | Propagation Delay / Skew | ps |
| 可靠性 | Repeatability | 需要定义统计口径和重复次数 |

### 6.4 `product_performance_specs` — 设计规格/验收要求

| 字段 | 类型 | 说明 |
|---|---|---|
| `product_revision_id` | uuid | 所属产品修订版本 |
| `metric_definition_id` | uuid | 指标定义 |
| `requirement_kind` | enum | target、minimum、maximum、range、typical、pass_fail、text |
| `target_value` | numeric | 目标值/典型值 |
| `min_value` / `max_value` | numeric | 下限/上限/范围 |
| `value_text` | text | 文字要求 |
| `passed` | boolean | 通过/失败类要求 |
| `unit_override` | text | 单位覆盖 |
| `frequency_min` / `frequency_max` / `frequency_unit` | numeric / text | 规格适用频段；三者成组填写 |
| `conditions` | jsonb object | DUT、端口、夹具配置、温度、参考平面等 |
| `convention_note` | text | 公式、符号或测量约定 |
| `is_public` | boolean | 是否前台公开 |
| `sort_order` | integer | 显示顺序 |
| `notes` | text | 补充说明 |

同一指标允许因不同频段、端口或 DUT 条件而有多条规格。数据库约束保证不同 requirement_kind 使用正确的值字段。第一款产品的实际限值必须由研发确认。

## 7. 测试验证与实测数据

### 7.1 `test_runs` — 一次测试活动/测试记录

| 字段 | 类型 | 说明 |
|---|---|---|
| `product_revision_id` | uuid | 被测产品修订版本 |
| `title` / `test_type` | text | 测试标题和类型，如 VNA、TDR；类型允许扩展 |
| `status` | enum | draft、verified、published、archived |
| `visibility` | enum | public、request、internal |
| `tested_at` | timestamptz | 测试时间 |
| `test_method` / `test_standard` | text | 测试方法及适用规范 |
| `equipment_manufacturer` / `equipment_model` / `equipment_serial` | text | 测试设备信息 |
| `software_version` | text | 测试软件版本 |
| `calibration_method` / `calibration_date` / `calibration_reference` | — | 校准方式、日期和参考信息 |
| `frequency_min` / `frequency_max` / `frequency_unit` | — | 测试频率范围 |
| `dut_description` | text | DUT 信息 |
| `setup_description` | text | 连接、线缆和夹具设置 |
| `reference_plane` | text | 参考平面说明 |
| `port_configuration` | jsonb object | 端口映射、单端/差分配置等 |
| `environment` | jsonb object | 温度、湿度等环境信息 |
| `test_settings` | jsonb object | IFBW、功率、平均次数、时域设置等实际条件 |
| `summary` | text | 测试摘要 |
| `verified_at` / `published_at` | timestamptz | 验证和公开时间 |

发布测试记录时必须有测试时间和验证时间。测试条件不清楚的曲线不能作为正式性能证明公开。

### 7.2 `test_results` — 实际结果

| 字段 | 类型 | 说明 |
|---|---|---|
| `test_run_id` | uuid | 所属测试记录 |
| `metric_definition_id` | uuid nullable | 对应指标；自定义文字结果可为空 |
| `result_kind` | enum | scalar、range、pass_fail、text、curve |
| `value_numeric` | numeric | 单值结果 |
| `min_value` / `max_value` | numeric | 测量范围/上下界 |
| `value_text` | text | 文字结果 |
| `passed` | boolean | 通过/失败 |
| `unit` | text | 实测单位 |
| `frequency_min` / `frequency_max` / `frequency_unit` | — | 结果适用频段 |
| `conditions` | jsonb object | 结果专属条件 |
| `notes` | text | 说明 |

### 7.3 `test_result_files` — 曲线与结果附件关系

一条 curve 结果可以关联多份文件：

- `plot`：曲线图片或可视化结果；
- `raw_data`：CSV、Touchstone、TDR 原始数据；
- `report`：PDF 测试报告；
- `other`：其他附件。

附件必须属于同一次 test_run。第一版支持上传、保存元数据、下载和权限管理；Touchstone 解析、TDR 数据解析、交互式绘图放在第二阶段。

## 8. 产品图片与技术文件

### 8.1 `product_media`

| 字段 | 类型 | 说明 |
|---|---|---|
| `product_id` / `product_revision_id` | uuid | 所属产品/可选修订版本 |
| `storage_bucket` / `storage_path` | text | 文件存储位置 |
| `media_type` | text | image、diagram、drawing、video_thumbnail、other |
| `alt_text` / `caption` | text | 图片替代文本和说明 |
| `is_cover` | boolean | 是否主图 |
| `sort_order` | integer | 顺序 |
| `status` | enum | draft、published、archived |

草稿图片必须放 `product-staging` 私有 Bucket；发布后移动到 `product-public`。公共 Bucket 的对象一旦可通过 URL 访问，不能仅靠数据库把状态改回 draft 就实现保密。归档公开图片时需要删除公开对象或先移入私有 Bucket。

### 8.2 `file_category_definitions` / `file_category_translations`

文件类别是动态数据表，不是 SQL ENUM。初始候选类别：

- `datasheet`
- `user_manual`
- `touchstone`
- `tdr_data`
- `deembedding_model`
- `fixture_characterization`
- `test_report`
- `test_plot`
- `raw_measurement`
- `mechanical_drawing`
- `other`

管理员可以新增类别、修改中英文标签、停用类别和调整顺序。

### 8.3 `product_files` — 技术文件元数据

| 字段 | 类型 | 说明 |
|---|---|---|
| `product_id` / `product_revision_id` / `test_run_id` | uuid | 所属产品、版本和可选测试记录 |
| `file_category_id` | uuid | 动态文件类别 |
| `title` / `description` | text | 前台文件标题和说明 |
| `storage_bucket` / `storage_path` | text | 存储位置；不直接暴露给公开 API |
| `original_filename` | text | 原始文件名，仅后台使用 |
| `mime_type` / `file_format` | text | MIME 和文件格式/扩展名 |
| `size_bytes` | bigint | 文件大小 |
| `checksum_sha256` | text | 可选完整性校验 |
| `version_label` | text | 文件版本 |
| `locale` | text | 文件语言 |
| `access_level` | enum | public、request、internal |
| `status` | enum | draft、published、archived |
| `applicable_frequency_min_hz` / `max_hz` | numeric | 文件适用频段，统一用 Hz 存储 |
| `port_count` | smallint | 端口数量，如适用 |
| `reference_impedance_ohm` | numeric | 参考阻抗，如适用 |
| `network_parameter_type` | text | 网络参数类型，如 S/Y/Z，按文件内容填写 |
| `touchstone_version` | text | Touchstone 版本，如适用 |
| `model_method` / `model_version` | text | 去嵌入方法和模型版本 |
| `reference_plane` | text | 模型参考平面 |
| `port_map` | jsonb object | 端口映射 |
| `compatible_software` | text[] | 兼容软件列表 |
| `technical_metadata` | jsonb object | 特殊文件元数据扩展 |

### 8.4 文件访问等级

| 等级 | Bucket | 前台行为 |
|---|---|---|
| `public` | `product-public` | 公开下载 |
| `request` | `product-private` | 显示资料信息，提交申请，经审核后下载 |
| `internal` | `product-private` | 仅管理员访问 |

所有新文件先进入 `product-staging` 私有 Bucket，后台审核元数据和权限后再移动到正式 Bucket。公开文件路径不作为请求型文件的公开元数据返回。

### 8.5 文件申请与下载授权

`file_access_requests` 保存申请人、公司、地区、邮箱、用途、审核状态、审核人和有效期。

`file_access_grants` 保存申请对应的下载授权：

- 只存随机 token 的 SHA-256 哈希，不存明文 token；
- 默认有效期建议 72 小时，可调整；
- 默认最多 3 次下载，可调整；
- 支持撤销、过期和下载次数记录；
- 服务器原子校验授权后才生成 Supabase 私有文件签名 URL。

只有 `access_level=request` 且已发布的文件可以提交申请。内部文件不提供客户申请入口。

## 9. 价格与询价

### 9.1 价格模式

- `hidden`：不显示价格；
- `indicative`：显示参考价格；
- `range`：显示参考价格区间；
- `quote`：显示联系询价。

每款产品独立配置。新产品默认 `quote`。第一版不做购物车、支付、库存和订单。

### 9.2 `inquiries`

| 字段 | 必填 | 说明 |
|---|---:|---|
| `name` | 是 | 姓名 |
| `email` | 是 | 邮箱 |
| `message` | 是 | 需求内容 |
| `company` | 否 | 公司 |
| `country_region` | 否 | 国家/地区 |
| `phone` | 否 | 电话 |
| `product_id` / `product_revision_id` | 否 | 自动关联产品和版本 |
| `status` | 是 | new、processing、quoted、completed、closed |
| `internal_note` | 否 | 内部跟进备注 |
| `handled_by` | 否 | 处理管理员 |

公开表单必须经过服务端 Turnstile 验证、速率限制和 Zod 校验，再由服务端密钥写入数据库。第一版不开放客户附件上传。

## 10. 首页模块和网站设置

`homepage_sections` 保存模块类型、启用状态、顺序和 JSONB 配置；`homepage_section_translations` 保存多语言内容；`homepage_section_products` 保存关联产品。

后台可以管理已开发的模块类型。全新模块类型或全新交互功能仍需代码开发。`site_settings` 只存非敏感网站展示设置；任何密钥不得放在这里。

## 11. 产品详情页字段显示规则

1. 未填写的字段不显示空值或“0”；
2. 数值必须连同单位显示；
3. 频率范围必须注明 Hz/MHz/GHz；
4. 插入损耗、回波损耗必须记录 S 参数定义和符号约定；
5. TDR 结果必须说明测量设置、阻抗参考值、时间/距离换算条件；
6. 测试曲线必须关联测试记录和实际文件；
7. 设计规格与实测值不能混用；
8. 历史修订版本的测试数据不得显示为当前版本测试结果；
9. 无真实数据时显示“暂未发布测试数据”，不能生成示意曲线冒充实测结果；
10. 文件下载入口按访问等级显示“直接下载”或“申请获取”。

## 12. 第一版与第二阶段边界

| 功能 | 第一版 | 第二阶段 |
|---|---|---|
| 动态产品分类 | 支持 | 支持 |
| 普通参数模板 | 支持 | 支持 |
| 电气性能指标定义 | 支持 | 支持 |
| 设计性能规格录入 | 支持 | 支持 |
| 测试记录/条件 | 支持 | 扩展 |
| 实测数值/图片 | 支持 | 扩展 |
| PDF、CSV、Touchstone 文件上传下载 | 支持 | 支持 |
| 去嵌入模型元数据 | 支持 | 扩展 |
| Touchstone 解析 | 不做 | 规划 |
| TDR/频域交互曲线 | 不做 | 规划 |
| 自动邮件审批通知 | 不做 | 规划 |

## 13. 仍需真实业务资料确认（不是数据库结构缺陷）

第一款产品分类、型号、修订命名规则、机械尺寸、连接器、端口映射、适用 DUT、频率范围、插入损耗符号约定、TDR 阻抗定义和容差、测试仪器和校准方法、去嵌入模型方法/软件兼容性、实际文件公开范围、标准产品价格。这些字段已预留，不能由开发人员猜测。

## 14. 版本冻结和数据不可变规则

- 普通参数和电气性能规格只允许写入 `draft` 产品修订版本。
- 产品修订版本发布为 `released` 后，相关参数值和性能规格不可直接修改或删除；需要修正时新建下一修订版本。
- 产品修订版本状态按 `draft → released → superseded` 前进，不允许从 superseded 重新打开。
- 测试记录发布后，测试结果和测试结果附件不可直接修改；发现错误时新建测试记录并保留旧记录。
- 公开测试记录中的 curve 结果必须至少关联一个已发布的公开或申请获取附件。
- 标记为 `is_required=true` 的参数字段必须在产品修订版本 release 前填写；产品发布时再次校验。

### 8.6 对外文件元数据边界

公开 API 默认只返回文件标题、说明、类别、格式、大小、版本、语言和访问等级。去嵌入方法、模型版本、参考平面、端口映射、兼容软件、原始文件名、Storage 路径、校验哈希和 `technical_metadata` 默认仅管理员可见。若未来需要公开其中部分信息，应通过单独的“允许公开字段”配置或独立公开元数据表实现，不应直接给匿名用户开放 `product_files` 的内部字段权限。
