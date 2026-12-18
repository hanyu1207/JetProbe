# GitHub 成熟项目参考

本项目借鉴成熟开源项目的组织方式和安全模式，不直接复制整套模板。

| 参考项目 | 链接 | 借鉴内容 | 使用原则 |
|---|---|---|---|
| Astro | https://github.com/withastro/astro | 内容型网站架构、组件与适配器生态 | 使用官方 Cloudflare adapter，不复制项目内部代码 |
| Astro Cloudflare adapter | https://github.com/withastro/astro/tree/main/packages/integrations/cloudflare | Workers SSR 适配和运行时配置 | 跟随官方文档和版本升级说明 |
| Supabase examples | https://github.com/supabase/supabase/tree/master/examples | Auth、SSR cookie、Storage、RLS 和 migrations | 只借鉴 Supabase 官方集成模式；示例使用 Next.js 不代表本项目改用 Next.js |
| Shadcn Dashboard | https://github.com/shadcndashboard/shadcndashboard | React 后台布局、表格、表单、上传区域 | README 声明 MIT，并要求署名；若复制其代码或资产，必须保留版权/许可证和署名 |
| Shadcn Admin Template | https://github.com/ropean/shadcn-admin-template | 后台功能目录、表格、表单、路由组织 | 仅作架构参考；使用前重新核查许可证和依赖 |

## 采用的项目结构原则

- 官网与后台分层：Astro 管理页面路由和 SEO，React 用于需要复杂交互的后台表单。
- 业务数据和界面组件分离：产品字段字典和 SQL Schema 是业务单一事实来源。
- 数据库迁移版本化：所有结构变更通过 `supabase/migrations/` 提交。
- 管理后台采用可复用表单、表格和文件上传组件，不复制完整电商后台。
- 认证使用 `@supabase/ssr` cookie 模式；服务器端检查管理员白名单。
- RLS 和最小授权是数据库安全基线；Service Role 只存在于服务端。

## 许可证说明

- Astro、官方 Cloudflare adapter 和 Supabase SDK 均按各自仓库许可证使用。
- Shadcn Dashboard README 声明 MIT，同时要求保留署名链接；若实际复用代码，按其 LICENSE 和 README 条款执行。
- 不将开源仓库的截图、品牌 Logo 或演示数据作为本企业的实际产品素材。
