import type { APIContext } from 'astro';
import {createUserServerClient,createServiceSupabaseClient} from '../supabase/server';
import {getRuntimeEnv} from '../supabase/runtime';
export const productService=()=>createServiceSupabaseClient(getRuntimeEnv());
export type ProductService=ReturnType<typeof productService>;
export async function adminActor(context:Pick<APIContext,'cookies'|'request'>,service:ProductService):Promise<string|null>{
  const {data:{user},error}=await createUserServerClient(context).auth.getUser();
  if(error||!user)return null;
  const admin=await service.from('admin_users').select('user_id').eq('user_id',user.id).eq('is_active',true).eq('role','super_admin').maybeSingle();
  return !admin.error&&admin.data?user.id:null;
}
export async function getCategories(service:ProductService){
  const response=await service.from('categories').select('id,slug,is_active,sort_order,category_translations(locale,name)').order('sort_order').order('slug');
  if(response.error)throw new Error('分类数据读取失败');
  return (response.data??[]).map((c:any)=>({id:c.id as string,name:(c.category_translations??[]).find((t:any)=>t.locale==='zh-CN')?.name??c.slug,is_active:Boolean(c.is_active)}));
}
export function workflowError(error:{code?:string;message?:string}):string{
  const messages:Record<string,string>={
    'Draft changed; reload before saving':'草稿已被其他页面修改，请刷新后再提交。',
    'Required specifications are missing':'尚有必填参数未填写，无法提交审核或发布。',
    'Clear previous category specific values before changing category':'请先在参数区清空原分类专属参数，再修改分类。',
    'Category must be active':'所选择的分类已停用，请选择启用的分类。',
    'Product has an inactive category':'存在已停用分类，不能发布。',
    'Return draft from review before editing':'请先退回设计中，再修改草稿。',
    'Invalid review transition':'当前状态不允许执行该转换。',
    'Only an unpublished product draft is editable':'只支持编辑尚未发布的产品草稿。',
    'Only the initial single draft revision is supported':'当前版本仅支持首个工程修订的录入。',
    'Specification is not applicable to product':'有参数不再适用于该分类，请刷新页面。',
  };
  if(error.code==='23505')return '产品 URL 标识、型号或修订编号已存在，请检查。';
  if(error.code==='40001')return messages['Draft changed; reload before saving'];
  if(error.code==='PGRST202'||error.code==='42703')return '开发数据库缺少 V0.3 迁移，请核对数据库版本。';
  if(error.code==='42501')return '当前账号没有操作权限。';
  return messages[error.message??'']??'保存失败。请检查草稿字段与开发数据库迁移状态。';
}
