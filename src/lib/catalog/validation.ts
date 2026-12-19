/** Pure input parsing for catalog forms. Never accepts client-supplied JSON or SQL fragments. */
export const specTypes = ['text','number','boolean','single_select','multi_select','range','date','url'] as const;
type SpecType = typeof specTypes[number];
export class CatalogInputError extends Error {}
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
function field(form: FormData, name: string, max: number, required = false) {
  const raw = form.get(name);
  if (raw !== null && typeof raw !== 'string') throw new CatalogInputError('字段格式错误：' + name);
  const value = (raw ?? '').trim();
  if (value.length > max || (required && !value)) throw new CatalogInputError('请检查字段：' + name);
  return value;
}
function identifier(form: FormData, name: string) {
  const value = field(form,name,36);
  if (value && !uuid.test(value)) throw new CatalogInputError('标识无效：' + name);
  return value || null;
}
function order(form: FormData) {
  const value = field(form,'sort_order',8,true);
  if (!/^-?\d+$/.test(value) || !Number.isSafeInteger(Number(value)) || Math.abs(Number(value)) > 1000000) throw new CatalogInputError('排序必须是 -1000000 至 1000000 的整数');
  return Number(value);
}
function flag(form: FormData,name: string) { return form.get(name)==='on'; }
export function parseCategory(form: FormData) {
  const slug = field(form,'slug',100,true);
  if (!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(slug)) throw new CatalogInputError('分类 URL 标识仅使用小写字母、数字和中间连字符');
  return { p_id:identifier(form,'id'),p_name:field(form,'name',120,true),p_slug:slug,p_description:field(form,'description',2000)||null,p_sort_order:order(form),p_is_active:flag(form,'is_active') };
}
export function parseSpecDefinition(form: FormData) {
  const code=field(form,'code',100,true);
  if(!/^[a-z][a-z0-9_]*$/.test(code)) throw new CatalogInputError('参数编码须以小写字母开头，仅使用小写字母、数字、下划线');
  const dataType=field(form,'data_type',30,true) as SpecType;
  if(!specTypes.includes(dataType)) throw new CatalogInputError('不支持的参数类型');
  const options=field(form,'options',10000).split(/\r?\n/).map(s=>s.trim()).filter(Boolean);
  const isChoice=dataType==='single_select'||dataType==='multi_select';
  if(isChoice && (!options.length||options.length>100||options.some(s=>s.length>100)||new Set(options).size!==options.length)) throw new CatalogInputError('选项须为 1–100 个不重复的非空文本，每行一个，每项最多 100 字');
  if(!isChoice && options.length) throw new CatalogInputError('非选择类型不能设置选项');
  return {p_id:identifier(form,'id'),p_category_id:identifier(form,'category_id'),p_code:code,p_data_type:dataType,p_label:field(form,'label',120,true),p_description:field(form,'description',2000)||null,p_default_unit:field(form,'default_unit',32)||null,p_options:options,p_sort_order:order(form),p_is_required:flag(form,'is_required'),p_is_public:flag(form,'is_public'),p_is_active:flag(form,'is_active')};
}
export function isSameOriginPost(method:string,origin:string|null,url:URL) {
  return method==='POST' && origin===url.origin;
}
