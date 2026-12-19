import type { APIRoute } from 'astro';
import { createUserServerClient } from '../../lib/supabase/server';
import { isSameOriginPost } from '../../lib/catalog/validation';

export const prerender = false;
export const POST: APIRoute = async (context) => {
  if (!isSameOriginPost(context.request.method, context.request.headers.get('origin'), context.url)) {
    return new Response('Forbidden', { status: 403 });
  }
  try {
    const { error } = await createUserServerClient(context).auth.signOut({ scope: 'local' });
    if (!error) return context.redirect('/admin/login?signed-out=1', 303);
  } catch { /* do not return session credentials or upstream error details */ }
  return context.redirect('/admin/login?error=logout-failed', 303);
};
