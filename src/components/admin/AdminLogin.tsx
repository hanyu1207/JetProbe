import { useState } from 'react';
import type { ComponentProps } from 'react';
import { createBrowserClient } from '@supabase/ssr';

type Props = { supabaseUrl: string; supabaseAnonKey: string };

export default function AdminLogin({ supabaseUrl, supabaseAnonKey }: Props) {
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');

  const handleSubmit: NonNullable<ComponentProps<'form'>['onSubmit']> = async (event) => {
    event.preventDefault();
    setBusy(true);
    setMessage('');
    try {
      const supabase = createBrowserClient(supabaseUrl, supabaseAnonKey);
      const { error } = await supabase.auth.signInWithPassword({ email, password });
      if (error) throw error;
      window.location.assign('/admin');
    } catch (error) {
      setMessage(error instanceof Error ? error.message : '登录失败，请检查账号配置。');
      setBusy(false);
    }
  };

  if (!supabaseUrl || !supabaseAnonKey) {
    return <div className="rounded-xl border border-amber-200 bg-amber-50 p-5 text-sm text-amber-900">尚未配置 Supabase URL 和 Publishable/Anon Key。请先配置本地 `.dev.vars`。</div>;
  }

  return (
    <form onSubmit={handleSubmit} className="space-y-4">
      <label className="block text-sm font-medium text-slate-700">管理员邮箱
        <input value={email} onChange={(event) => setEmail(event.target.value)} type="email" autoComplete="username" required className="mt-1 w-full rounded-lg border border-slate-300 px-3 py-2.5 outline-none focus:border-sky-600" />
      </label>
      <label className="block text-sm font-medium text-slate-700">密码
        <input value={password} onChange={(event) => setPassword(event.target.value)} type="password" autoComplete="current-password" required className="mt-1 w-full rounded-lg border border-slate-300 px-3 py-2.5 outline-none focus:border-sky-600" />
      </label>
      {message && <p role="alert" className="rounded-lg bg-rose-50 p-3 text-sm text-rose-700">{message}</p>}
      <button disabled={busy} className="w-full rounded-lg bg-sky-700 px-4 py-3 font-semibold text-white disabled:opacity-60">{busy ? '正在登录…' : '管理员登录'}</button>
      <p className="text-xs leading-5 text-slate-500">第一版不开放公开注册。登录成功后，服务器还会检查该账号是否存在于管理员白名单。</p>
    </form>
  );
}
