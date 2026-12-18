import { defineMiddleware } from 'astro:middleware';
import { createUserServerClient, createServiceSupabaseClient } from './lib/supabase/server';
import { getRuntimeEnv } from './lib/supabase/runtime';

export const onRequest = defineMiddleware(async (context, next) => {
  const pathname = context.url.pathname;
  const isAdminRoute = pathname === '/admin' || pathname.startsWith('/admin/');
  const isLoginRoute = pathname === '/admin/login';

  if (!isAdminRoute || isLoginRoute) return next();

  try {
    const userClient = createUserServerClient(context);
    const { data: { user }, error: userError } = await userClient.auth.getUser();
    if (userError || !user) return context.redirect('/admin/login');

    const serviceClient = createServiceSupabaseClient(getRuntimeEnv());
    const { data: admin, error: adminError } = await serviceClient
      .from('admin_users')
      .select('user_id, is_active, role')
      .eq('user_id', user.id)
      .eq('is_active', true)
      .maybeSingle();

    if (adminError || !admin) return context.redirect('/admin/login?error=not-authorized');
    return next();
  } catch {
    return context.redirect('/admin/login?error=configuration');
  }
});
