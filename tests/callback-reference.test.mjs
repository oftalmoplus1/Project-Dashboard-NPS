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
