import { defineMiddleware } from 'astro:middleware';
import { createUserServerClient, createServiceSupabaseClient } from './lib/supabase/server';
import { getRuntimeEnv } from './lib/supabase/runtime';

function noStore(response: Response): Response {
  try {
    response.headers.set('Cache-Control', 'private, no-store');
    return response;
  } catch {
    // Some redirect responses have an immutable Headers guard. Copy rather than dropping headers.
    const headers = new Headers(response.headers);
    headers.set('Cache-Control', 'private, no-store');
    return new Response(response.body, { status: response.status, statusText: response.statusText, headers });
  }
}

export const onRequest = defineMiddleware(async (context, next) => {
  const pathname = context.url.pathname.replace(/\/+$/, '') || '/';
  const isAdminRoute = pathname === '/admin' || pathname.startsWith('/admin/');
  if (!isAdminRoute) return next();
  // Login is public; logout validates POST origin and clears only the current session.
  if (pathname === '/admin/login' || pathname === '/admin/logout') return noStore(await next());

  try {
    const userClient = createUserServerClient(context);
    const { data: { user }, error: userError } = await userClient.auth.getUser();
    if (userError || !user) return noStore(context.redirect('/admin/login'));

    const serviceClient = createServiceSupabaseClient(getRuntimeEnv());
    const { data: admin, error: adminError } = await serviceClient
      .from('admin_users')
      .select('user_id, is_active, role')
      .eq('user_id', user.id)
      .eq('is_active', true)
      .eq('role', 'super_admin')
      .maybeSingle();

    if (adminError) return noStore(context.redirect('/admin/login?error=configuration'));
    if (!admin) return noStore(context.redirect('/admin/login?error=not-authorized'));
  } catch {
    return noStore(context.redirect('/admin/login?error=configuration'));
  }
  return noStore(await next());
});
