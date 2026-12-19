import { readFile } from 'node:fs/promises';
import { parseEnv } from 'node:util';
import { classifySupabaseKey, getPublicConfig } from '../src/lib/supabase/config.ts';
import { pathToFileURL } from 'node:url';

// Only GET requests, no mutation RPCs. Never print response bodies or credentials.
export async function checkDatabase(env, fetchImpl = fetch) {
  const results = [];
  const record = (label, ok, detail) => results.push({ label, ok, detail });
  const publicConfig = getPublicConfig(env);
  const secret = env.SUPABASE_SERVICE_ROLE_KEY;
  if (!publicConfig || !secret || classifySupabaseKey(secret) !== 'server') {
    record('配置校验', false, '检查 .dev.vars 中的 Supabase 项目 URL、公开 key、服务器 secret key；不要交换两个 key。');
    return results;
  }
  record('配置校验', true, 'URL 和两类密钥格式正确；真实凭据由 Supabase 网关验证。');
  const probes = [
    ['公开产品视图', 'public_products?select=id&limit=1', 'public', 'read'],
    ['公开分类视图', 'public_categories?select=id&limit=1', 'public', 'read'],
    ['公开测试结果视图', 'public_test_results?select=id&limit=1', 'public', 'read'],
    ['普通参数模板表', 'spec_definitions?select=id&limit=1', 'server', 'read'],
    ['V0.3 草稿审核字段', 'product_revisions?select=id,review_requested_at&limit=1', 'server', 'read'],
    ['管理员白名单', 'admin_users?select=user_id&is_active=eq.true&role=eq.super_admin&limit=1', 'server', 'exists'],
    ['性能指标种子：插入损耗', 'metric_definitions?select=code&code=eq.insertion_loss&limit=1', 'server', 'exists'],
    ['文件分类种子：Touchstone', 'file_category_definitions?select=code&code=eq.touchstone&limit=1', 'server', 'exists'],
    ['匿名角色不能读取管理员表', 'admin_users?select=user_id&limit=1', 'public', 'denied'],
    ['匿名角色不能读取询价表', 'inquiries?select=id&limit=1', 'public', 'denied'],
    ['匿名角色不能读取私有文件存储路径', 'product_files?select=storage_path&limit=1', 'public', 'denied'],
  ];
  for (const [label, path, kind, expected] of probes) {
    const key = kind === 'server' ? secret : publicConfig.key;
    const headers = { apikey: key, Accept: 'application/json' };
    // Legacy anon/service_role keys are JWTs. Modern API keys belong in apikey only.
    if (!key.startsWith('sb_')) headers.Authorization = `Bearer ${key}`;
    try {
      const response = await fetchImpl(`${publicConfig.url}/rest/v1/${path}`, {
        method: 'GET', headers, redirect: 'error', signal: AbortSignal.timeout(12000),
      });
      if (expected === 'denied') {
        const denied = response.status === 401 || response.status === 403;
        record(label, denied, denied ? '权限拒绝符合预期' : `HTTP ${response.status}；需审查数据库权限，不要公开部署。`);
      } else if (!response.ok) {
        record(label, false, `HTTP ${response.status}；请核实项目、凭据、迁移及权限。`);
      } else {
        const data = await response.json();
        const ok = Array.isArray(data) && (expected !== 'exists' || data.length > 0);
        record(label, ok, ok ? '通过' : '缺少必要记录或返回类型异常；请检查管理员初始化或种子数据。');
      }
    } catch {
      record(label, false, '请求失败；检查网络、项目地址或连接超时。');
    }
  }
  return results;
}

async function main() {
  let env;
  try {
    env = parseEnv(await readFile(new URL('../.dev.vars', import.meta.url), 'utf8'));
  } catch {
    console.error('未找到或无法解析项目根目录的 .dev.vars；请根据 .dev.vars.example 配置本地开发项目。');
    process.exitCode = 1;
    return;
  }
  const results = await checkDatabase(env);
  for (const row of results) console.log(`${row.ok ? '[PASS]' : '[FAIL]'} ${row.label} — ${row.detail}`);
  console.log(`\n${results.filter(row => row.ok).length}/${results.length} 项只读检查通过。`);
  console.log('此工具不写数据，也不替代迁移历史、pgTAP、管理员会话及发布流程验证。');
  if (results.some(row => !row.ok)) process.exitCode = 1;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) await main();
