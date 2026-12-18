import type { APIRoute } from 'astro';
import { createServiceSupabaseClient } from '../../../../lib/supabase/server';
import { getRuntimeEnv } from '../../../../lib/supabase/runtime';

export const GET: APIRoute = async ({ params }) => {
  const fileId = params.id;
  if (!fileId) return new Response('Missing file ID', { status: 400 });

  try {
    const service = createServiceSupabaseClient(getRuntimeEnv());
    const { data: file, error: fileError } = await service
      .from('product_files')
      .select('id, product_id, product_revision_id, storage_bucket, storage_path, access_level, status')
      .eq('id', fileId)
      .maybeSingle();

    if (fileError || !file || file.status !== 'published' || file.access_level !== 'public' || file.storage_bucket !== 'product-public') {
      return new Response('File not found', { status: 404 });
    }

    const { data: product, error: productError } = await service
      .from('products')
      .select('id, status')
      .eq('id', file.product_id)
      .maybeSingle();

    if (productError || !product || product.status !== 'published') {
      return new Response('File not found', { status: 404 });
    }

    if (file.product_revision_id) {
      const { data: revision, error: revisionError } = await service
        .from('product_revisions')
        .select('id, status, is_public')
        .eq('id', file.product_revision_id)
        .maybeSingle();
      if (revisionError || !revision || !revision.is_public || !['released', 'superseded'].includes(revision.status)) {
        return new Response('File not found', { status: 404 });
      }
    }

    const { data } = service.storage.from('product-public').getPublicUrl(file.storage_path);
    return Response.redirect(data.publicUrl, 302);
  } catch {
    return new Response('Download service is not configured', { status: 503 });
  }
};
