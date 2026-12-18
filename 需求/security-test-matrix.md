# 安全测试矩阵 V1.1

以下测试必须在本地 Supabase 或独立开发项目中执行，不要用生产数据测试。

| 身份/场景 | 操作 | 预期结果 |
|---|---|---|
| anon | 读取已发布产品视图 | 只返回 published 产品 |
| anon | 读取 draft 产品 | 无数据 |
| anon | 读取内部询价表 | 权限拒绝 |
| anon | 读取 file_access_requests | 权限拒绝 |
| anon | 读取 file_access_grants | 权限拒绝 |
| anon | 读取 product_files 原表 | 无表级读取权限；仅安全视图可读 |
| anon | 读取 product_files.storage_path | 无列权限 |
| anon | 读取 request 文件元数据 | 可看到申请所需信息，不返回 Storage 路径 |
| anon | 下载 product-private 对象 | 拒绝 |
| anon | 下载 product-staging 对象 | 拒绝 |
| anon | 下载 product-public 对象 | 仅限已发布公开对象；公共 URL 本身可访问 |
| 非管理员 authenticated | 读取公开产品视图 | 可读公开数据 |
| 非管理员 authenticated | 写入产品/规格/文件 | 权限拒绝 |
| 非管理员 authenticated | 使用 Storage 上传策略 | 拒绝 |
| 管理员 authenticated | 访问 /admin | 允许，服务端再次检查 admin_users |
| 非管理员 authenticated | 访问 /admin | 重定向/拒绝 |
| 管理员 | 上传草稿文件 | 进入 product-staging |
| 管理员 | 发布公开文件 | 对象先移到 product-public，再更新元数据 |
| 管理员 | 发布申请文件 | 对象移到 product-private，元数据标记 request |
| 客户 | 申请 internal 文件 | 拒绝 |
| 客户 | 申请 request 文件 | 创建 pending 申请 |
| 管理员 | 审核批准 | 创建限时授权，数据库只存 token hash |
| 客户 | 使用过期/撤销/超次数 token | 拒绝 |
| 客户 | 并发使用同一 token | 下载次数原子递增，不超过 max_downloads |
| 管理员 | 发布产品但没有 zh-CN 名称 | 数据库拒绝 |
| 管理员 | 发布产品但没有当前公开 released 版本 | 数据库拒绝 |
| 管理员 | 给某版本写入不匹配类型的普通参数值 | 触发器拒绝 |
| 管理员 | 将另一测试记录的文件关联到曲线结果 | 触发器拒绝 |

## 上线前额外检查

- [ ] Turnstile 服务端校验失败时表单不写入。
- [ ] 询价 API 有速率限制和请求体大小限制。
- [ ] 上传 API 校验文件扩展名、MIME、大小和实际文件签名（适用时）。
- [ ] 公开 Bucket 不存草稿、内部或申请获取文件。
- [ ] Service Role Key 不出现在浏览器 bundle、源码仓库和日志。
- [ ] 下载授权 token 使用密码学安全随机数，数据库仅存 SHA-256 哈希。
- [ ] 所有管理员写操作均有服务端身份校验。
- [ ] 定期备份数据库和 Storage 元数据/文件。
| 已批准的申请文件，但产品被归档 | 使用授权下载 token | 拒绝 |
| 已批准的申请文件，但关联修订版本取消公开 | 使用授权下载 token | 拒绝 |
| 公开文件，但关联修订版本取消公开 | 通过 Worker 下载 API | 拒绝；并且必须先将公开 Bucket 对象移至私有 Bucket 或删除，避免已知公开 URL 继续访问 |
