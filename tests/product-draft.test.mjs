import test from 'node:test';
import assert from 'node:assert/strict';
import {parseProductDraft,parseSpecValues,parseWorkflow} from '../src/lib/products/validation.ts';
const f=(obj={})=>{const data=new FormData();for(const [k,v] of Object.entries(obj)){for(const x of Array.isArray(v)?v:[v])data.append(k,x)}return data};
const base={name:'待确认产品',slug:'test-draft',revision_code:'R-test',pricing_mode:'quote',currency:'CNY'};
const id='12345678-1234-1234-1234-123456789abc';
const rev='aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee';
const stamp='2026-12-19T00:00:00.123456+00:00';
const def=(type,options=[])=>({id,data_type:type,options});
const name='spec_'+id;
test('draft does not require invented model, price or category',()=>{const data=parseProductDraft(f(base));assert.equal(data.model_number,null);assert.equal(data.category_id,null);assert.equal(data.price_amount,null);});
test('price modes enforce exact inputs, cents and ordered ranges',()=>{
 assert.equal(parseProductDraft(f({...base,pricing_mode:'indicative',price_amount:'0.00'})).price_amount,'0.00');
 assert.throws(()=>parseProductDraft(f({...base,price_amount:'2'})));
 assert.throws(()=>parseProductDraft(f({...base,pricing_mode:'range',price_min:'10',price_max:'2'})));
 assert.throws(()=>parseProductDraft(f({...base,pricing_mode:'indicative',price_amount:'12.345'})));
 assert.throws(()=>parseProductDraft(f({...base,pricing_mode:'indicative',price_amount:'1000000000000'})));
});
test('draft slug, update timestamp, ids, revision are validated',()=>{for(const x of [{slug:'bad slug'},{name:''},{revision_code:''},{category_id:'invalid'}])assert.throws(()=>parseProductDraft(f({...base,...x})));assert.throws(()=>parseWorkflow(f({revision_id:rev,expected_updated_at:'x'}),id));assert.throws(()=>parseWorkflow(f({revision_id:rev,expected_updated_at:stamp}), 'x'));});
test('numbers retain zero; boolean false is not missing; empty removes',()=>{
 assert.deepEqual(parseSpecValues(f({[name]:'0'}),[def('number')]),[{definition_id:id,value_number:0}]);
 assert.deepEqual(parseSpecValues(f({[name]:'false'}),[def('boolean')]),[{definition_id:id,value_boolean:false}]);
 assert.deepEqual(parseSpecValues(f({[name]:''}),[def('number')]),[{definition_id:id,clear:true}]);
});
test('invalid numeric, URL, date and range values rejected',()=>{
 for(const value of ['NaN','Infinity','0x10','1e999'])assert.throws(()=>parseSpecValues(f({[name]:value}),[def('number')]));
 for(const value of ['2025-02-29','2026-13-01'])assert.throws(()=>parseSpecValues(f({[name]:value}),[def('date')]));
 assert.throws(()=>parseSpecValues(f({[name]:'javascript:alert(1)'}),[def('url')]));
 assert.throws(()=>parseSpecValues(f({[name+'_min']:'5',[name+'_max']:'2'}),[def('range')]));
 assert.throws(()=>parseSpecValues(f({[name+'_min']:'5',[name+'_max']:''}),[def('range')]));
});
test('single/multi selects enforce server-loaded options',()=>{
 assert.deepEqual(parseSpecValues(f({[name]:['A','B']}),[def('multi_select',['A','B'])]),[{definition_id:id,value_json:['A','B']}]);
 assert.throws(()=>parseSpecValues(f({[name]:'C'}),[def('single_select',['A','B'])]));
 assert.throws(()=>parseSpecValues(f({[name]:['A','A']}),[def('multi_select',['A','B'])]));
});
test('workflow requires exact revision identity and concurrency stamp',()=>assert.deepEqual(parseWorkflow(f({revision_id:rev,expected_updated_at:stamp}),id),{p_product_id:id,p_revision_id:rev,p_expected_updated_at:stamp}));
test('absent field cannot silently clear non-multi parameter',()=>assert.throws(()=>parseSpecValues(f({}),[def('text')])));
