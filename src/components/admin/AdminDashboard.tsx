const items = [
  { label: '产品管理', desc: '创建产品草稿、维护普通参数及发布审核', href: '/admin/products', icon: '▣' },
  { label: '产品分类与模板', desc: '创建分类、定义普通参数字段', href: '/admin/catalog', icon: '≡' },
];

export default function AdminDashboard({ counts }: { counts: (number | null)[] }) {
  return (
    <div className="space-y-6">
      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        {['已发布产品', '待处理询价', '技术资料', '待审核申请'].map((label, index) => (
          <div key={label} className="rounded-xl border border-slate-200 bg-white p-5">
            <p className="text-sm text-slate-500">{label}</p>
            <p className="mt-2 text-3xl font-semibold text-slate-900">{counts[index] ?? '—'}</p>
            <p className="mt-1 text-xs text-slate-500">{counts[index] == null ? '读取失败，请检查数据库' : '数据库实时统计'}</p>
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
      <div className="rounded-xl border border-amber-200 bg-amber-50 p-4 text-sm text-amber-900"><strong>实施提示：</strong>分类、普通参数模板和初始产品草稿入口已增加。电气性能、测试资料、后续工程修订及询价处理仍待接入；请先验证开发数据库迁移。</div>
    </div>
  );
}
