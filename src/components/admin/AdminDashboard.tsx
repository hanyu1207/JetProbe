const items = [
  { label: '产品管理', desc: '创建产品、维护参数、发布或归档', href: '/admin/products/new', icon: '▣' },
  { label: '参数模板', desc: '按产品类别维护普通参数字段', href: '/admin/products/new#specs', icon: '≡' },
  { label: '电气性能指标', desc: '维护插入损耗、TDR 等候选指标', href: '/admin/products/new#metrics', icon: '⌁' },
  { label: '技术资料', desc: '管理 Datasheet、S 参数和模型文件', href: '/admin/products/new#files', icon: '▱' },
];

export default function AdminDashboard() {
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        {['已发布产品', '待处理询价', '技术资料', '待审核申请'].map((label) => (
          <div key={label} className="rounded-xl border border-slate-200 bg-white p-5">
            <p className="text-sm text-slate-500">{label}</p>
            <p className="mt-2 text-3xl font-semibold text-slate-300">—</p>
            <p className="mt-1 text-xs text-slate-400">连接数据库后显示</p>
          </div>
        ))}
      </div>
      <div className="rounded-xl border border-slate-200 bg-white p-5">
        <div className="flex flex-wrap items-center justify-between gap-3">
          <div><h2 className="text-lg font-semibold text-slate-900">常用管理入口</h2><p className="mt-1 text-sm text-slate-500">第一版优先完成产品资料和产品详情页维护。</p></div>
          <a href="/admin/products/new" className="rounded-lg bg-sky-700 px-4 py-2.5 text-sm font-semibold text-white">＋ 新增产品</a>
        </div>
        <div className="mt-5 grid gap-3 md:grid-cols-2">
          {items.map((item) => <a key={item.label} href={item.href} className="rounded-lg border border-slate-200 p-4 transition hover:border-sky-300 hover:bg-sky-50"><div className="flex items-center gap-3"><span className="grid size-10 place-items-center rounded-lg bg-sky-100 text-lg text-sky-800">{item.icon}</span><div><h3 className="font-semibold text-slate-900">{item.label}</h3><p className="text-xs text-slate-500">{item.desc}</p></div></div></a>)}
        </div>
      </div>
      <div className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900"><strong>实施提示：</strong>当前是项目骨架界面。产品 CRUD、首页模块编辑、文件审核和询价处理 API 将在数据库迁移验证通过后逐项接入。</div>
    </div>
  );
}
