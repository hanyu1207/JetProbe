export class ProductInputError extends Error {}
export interface SpecTemplate { id:string; data_type:string; options:unknown }
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
function fail(message:string):never {throw new ProductInputError(message)}
function value(form:FormData,key:string,max:number,required=false,allowAbsent=true):string {
  const raw=form.get(key);
  if((raw===null&&!allowAbsent)||(raw!==null&&typeof raw!=='string'))fail('字段缺失或格式错误：'+key);
  if(form.getAll(key).length>1)fail('重复字段：'+key);
  const result=(raw??'').trim();
  if(result.length>max||(required&&!result))fail('请检查字段：'+key);
  return result;
}
function asUuid(raw:string,required=true):string|null {
  if(!raw&&!required)return null;
  if(!uuid.test(raw))fail('记录标识无效');
  return raw;
}
export function isUuid(raw:string):boolean{return uuid.test(raw)}
function amount(raw:string):string|null{
  if(!raw)return null;
  if(!/^\d{1,12}(?:\.\d{1,2})?$/.test(raw))fail('价格须为非负数字，最多 12 位整数、2 位小数');
  return raw;
}
function cents(raw:string):bigint{
  const [a,b='']=raw.split('.');
  return BigInt(a)*100n+BigInt(b.padEnd(2,'0'));
}
export function parseProductDraft(form:FormData){
  const slug=value(form,'slug',100,true);
  if(!/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(slug))fail('产品 URL 标识请使用小写字母、数字和中间连字符');
  const pricing_mode=value(form,'pricing_mode',20,true);
  if(!['quote','hidden','indicative','range'].includes(pricing_mode))fail('无效价格显示方式');
  const currency=value(form,'currency',3,true);
  if(!/^[A-Z]{3}$/.test(currency))fail('货币须使用三位大写代码');
  const price_amount=amount(value(form,'price_amount',16)),price_min=amount(value(form,'price_min',16)),price_max=amount(value(form,'price_max',16));
  if(pricing_mode==='indicative'?(price_amount===null||price_min!==null||price_max!==null):pricing_mode==='range'?(price_amount!==null||price_min===null||price_max===null||cents(price_min)>cents(price_max)):(price_amount!==null||price_min!==null||price_max!==null))fail('请按选择的价格模式填写对应价格；隐藏/询价模式请清空金额');
  return {name:value(form,'name',120,true),slug,model_number:value(form,'model_number',100)||null,revision_code:value(form,'revision_code',60,true),category_id:asUuid(value(form,'category_id',36),false),short_description:value(form,'short_description',1000)||null,description_md:value(form,'description_md',12000)||null,pricing_mode,currency,price_amount,price_min,price_max,price_unit:value(form,'price_unit',40)||null,price_note:value(form,'price_note',300)||null};
}
function numeric(raw:string):number{
  if(!/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/.test(raw))fail('数值格式无效');
  const n=Number(raw);
  if(!Number.isFinite(n)||Math.abs(n)>1e100||(n===0&&!/^[-+]?0*(?:\.0*)?(?:e[+-]?\d+)?$/i.test(raw)))fail('数值超出支持范围');
  return n;
}
function validDate(raw:string):boolean{
  if(!/^\d{4}-\d{2}-\d{2}$/.test(raw)||raw.startsWith('0000'))return false;
  const d=new Date(raw+'T00:00:00Z');
  return !Number.isNaN(d.getTime())&&d.toISOString().slice(0,10)===raw;
}
function allowedOptions(def:SpecTemplate):string[]{
  if(!Array.isArray(def.options)||!def.options.every(s=>typeof s==='string'))fail('参数选项定义无效，请检查模板');
  return def.options;
}
type SpecValue={definition_id:string;clear?:true;value_text?:string;value_number?:number;value_boolean?:boolean;value_json?:string[];value_date?:string;value_min?:number;value_max?:number};
export function parseSpecValues(form:FormData,defs:SpecTemplate[]):SpecValue[]{
  if(defs.length>200)fail('本版本一次支持最多 200 个模板');
  return defs.map(def=>{
    if(!isUuid(def.id))fail('模板标识无效');
    const key='spec_'+def.id;
    const row:SpecValue={definition_id:def.id};
    const clear=()=>({...row,clear:true as const});
    if(def.data_type==='multi_select'){
      const opts=allowedOptions(def),raw=form.getAll(key);
      if(raw.some(x=>typeof x!=='string'))fail('无效多选选项');
      const choices=raw as string[];
      if(!choices.length)return clear();
      if(choices.some(x=>!opts.includes(x))||new Set(choices).size!==choices.length)fail('多选值不属于可用选项');
      return {...row,value_json:choices};
    }
    if(def.data_type==='range'){
      const a=value(form,key+'_min',80,false,false),b=value(form,key+'_max',80,false,false);
      if(!a&&!b)return clear();
      if(!a||!b)fail('范围参数必须填写上下限');
      const min=numeric(a),max=numeric(b);
      if(min>max)fail('范围下限不得大于上限');
      return {...row,value_min:min,value_max:max};
    }
    const raw=value(form,key,2000,false,false);
    if(!raw)return clear();
    switch(def.data_type){
      case 'text':return {...row,value_text:raw};
      case 'number':return {...row,value_number:numeric(raw)};
      case 'boolean':if(!['true','false'].includes(raw))fail('无效布尔值');return {...row,value_boolean:raw==='true'};
      case 'single_select':if(!allowedOptions(def).includes(raw))fail('单选值不属于可用选项');return {...row,value_text:raw};
      case 'date':if(!validDate(raw))fail('日期无效');return {...row,value_date:raw};
      case 'url':{let u:URL;try{u=new URL(raw)}catch{fail('URL 无效')}if(!['http:','https:'].includes(u.protocol)||u.username||u.password)fail('URL 必须为不含凭据的 HTTP(S) 地址');return {...row,value_text:raw};}
      default:return fail('不支持的参数类型');
    }
  });
}
export function parseWorkflow(form:FormData,productId:string){
  const revision=value(form,'revision_id',36,true),stamp=value(form,'expected_updated_at',80,true);
  if(!/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(?:\.\d{1,6})?(?:Z|[+-]\d\d:\d\d)$/.test(stamp)||!Number.isFinite(Date.parse(stamp)))fail('版本已失效，请刷新页面');
  return {p_product_id:asUuid(productId)!,p_revision_id:asUuid(revision)!,p_expected_updated_at:stamp};
}
