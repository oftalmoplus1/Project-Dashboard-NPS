import test from 'node:test';
import assert from 'node:assert/strict';

// Synthetic reference only: never import in the application or return phone keys.
// Production SQL must be independently tested against these cases after validating the source.
const DAY=24*60*60*1000;
const HOUR=DAY/24;
function classify(events, {start,end,watermark}) {
  if (!(start<end && end<=watermark)) throw new Error('invalid cohort');
  const ids=new Set();
  const queue=new Map(), abandons=[];
  for (const event of [...events].sort((a,b)=>a.time-b.time || (a.kind==='return'?0:1)-(b.kind==='return'?0:1) || a.id.localeCompare(b.id))) {
    if (ids.has(event.id)) throw new Error('duplicate id');
    ids.add(event.id);
    if (!Number.isFinite(event.time)) throw new Error('invalid timestamp');
    if (event.time>watermark) continue;
    if (event.kind==='abandon') {
      const row={...event,recovered:false};
      abandons.push(row);
      if (event.key) {
        const list=queue.get(event.key)??[];
        list.push(row);
        queue.set(event.key,list);
      }
    } else if (event.kind==='return' && event.answered && event.key) {
      const list=queue.get(event.key);
      if (!list) continue;
      while (list.length && event.time-list[0].time>DAY) list.shift();
      if (list.length && event.time>list[0].time) list.shift().recovered=true;
    }
  }
  const result={total:0,recovered:0,expired:0,pending:0,earlyRecovered:0,unknown:0};
  for(const row of abandons.filter(a=>a.time>=start&&a.time<end)) {
    result.total++;
    if(!row.key) result.unknown++;
    else if(row.time+DAY>watermark) {
      if(row.recovered)result.earlyRecovered++;
      else result.pending++;
    } else if(row.recovered)result.recovered++;
    else result.expired++;
  }
  const mature=result.recovered+result.expired;
  // Unknown identity is not evidence of no return. Fail closed for the KPI.
  return {...result,rate:result.unknown||!mature?null:100*result.recovered/mature,
    withoutReturn:result.unknown?null:result.expired};
}
const abandon=(id,h,key='A')=>({id,time:h*HOUR,kind:'abandon',key});
const callback=(id,h,key='A',answered=true)=>({id,time:h*HOUR,kind:'return',key,answered});
const range=(start=0,end=48,watermark=72)=>({start:start*HOUR,end:end*HOUR,watermark:watermark*HOUR});
test('one confirmed return recovers only oldest eligible abandonment',()=>{
 const x=classify([abandon('a',1),abandon('b',2),callback('c',3)],range());
 assert.deepEqual([x.recovered,x.expired,x.rate],[1,1,50]);
});
test('two returns can recover two calls; retries and other keys cannot',()=>{
 const x=classify([abandon('a',1),abandon('b',2),callback('c',3,'A',false),callback('d',4,'B'),callback('e',5),callback('f',6)],range());
 assert.deepEqual([x.recovered,x.expired,x.rate],[2,0,100]);
});
test('exact 24h counts; simultaneous and late returns do not',()=>{
 const x=classify([abandon('a',1),callback('b',1),callback('c',25),abandon('d',26,'B'),callback('e',50.001,'B')],range(0,48,72));
 assert.deepEqual([x.recovered,x.expired],[1,1]);
});
test('recent calls separated from mature cohort; early recovery tracked',()=>{
 const x=classify([abandon('a',1),abandon('b',40),abandon('c',41,'B'),callback('d',42)],range(0,48,48));
 assert.deepEqual([x.expired,x.pending,x.earlyRecovered,x.rate],[1,1,1,0]);
});
test('return after filter end still eligible and prior abandonment consumes first return',()=>{
 const x=classify([abandon('a',0),abandon('b',1),callback('c',2),callback('d',4)],range(1,3,30));
 assert.deepEqual([x.total,x.recovered],[1,1]);
 const y=classify([abandon('a',0),abandon('b',1),callback('c',2)],range(1,3,30));
 assert.deepEqual([y.recovered,y.expired],[0,1]);
});
test('unknown identity and empty mature population do not fabricate rate',()=>{
 const x=classify([abandon('a',1,null)],range());
 assert.equal(x.unknown,1);assert.equal(x.rate,null);assert.equal(x.withoutReturn,null);
 assert.equal(classify([],range()).rate,null);
});
test('duplicated event IDs rejected',()=>{
 assert.throws(()=>classify([abandon('a',1),callback('a',2)],range()),/duplicate/);
});


// Format hypotheses for source validation only, not production configuration.
// National shape is deliberately conservative. No last-digit or inferred DDD matching.
function normalizeCandidate(raw,{localDdd=null,allowTrunkZero=false,allowInternational0055=false}={}){
 if(typeof raw!=='string'||!raw.trim()||!/^[0-9(). -]+$/.test(raw.trim()))return null;
 let digits=raw.replace(/[^0-9]/g,'');
 if(allowInternational0055&&/^0055[1-9][1-9][0-9]{8,9}$/.test(digits))digits=digits.slice(4);
 else if(allowTrunkZero&&/^0[1-9][1-9][0-9]{8,9}$/.test(digits))digits=digits.slice(1);
 else if(/^[0-9]{8,9}$/.test(digits)&&typeof localDdd==='string'&&/^[1-9][1-9]$/.test(localDdd))digits=localDdd+digits;
 return /^[1-9][1-9](?:[2-5][0-9]{7}|9[0-9]{8})$/.test(digits)?digits:null;
}
test('normalization preserves full national number and punctuation',()=>{
 assert.equal(normalizeCandidate('(27) 99999-0000'),'27999990000');
 assert.equal(normalizeCandidate('27 3333-0000'),'2733330000');
});
test('local DDD is never inferred by default',()=>{
 assert.equal(normalizeCandidate('99999-0000'),null);
 assert.equal(normalizeCandidate('3333-0000'),null);
 assert.equal(normalizeCandidate('99999-0000',{localDdd:'27'}),'27999990000');
});
test('prefix removal requires explicit policy and supported shape',()=>{
 assert.equal(normalizeCandidate('00552733330000'),null);
 assert.equal(normalizeCandidate('00552733330000',{allowInternational0055:true}),'2733330000');
 assert.equal(normalizeCandidate('027999990000'),null);
 assert.equal(normalizeCandidate('027999990000',{allowTrunkZero:true}),'27999990000');
});
test('extensions, arbitrary prefix and invalid inputs remain unknown',()=>{
 const policy={localDdd:'27',allowTrunkZero:true,allowInternational0055:true};
 for(const raw of [null,'','123','99999','+55999990000','0279999900000','abc999990000','00000000000'])assert.equal(normalizeCandidate(raw,policy),null);
});
test('same subscriber suffix in different DDDs remains distinct',()=>{
 assert.notEqual(normalizeCandidate('27999990000'),normalizeCandidate('28999990000'));
});
