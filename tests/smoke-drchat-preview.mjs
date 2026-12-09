import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { spawn } from 'node:child_process';
import { setTimeout as delay } from 'node:timers/promises';

const endpoint='/api/drchat/indicadores/diagnostico';
const range='?start=2026-05-26&end=2026-05-31&dimension=';
const metrics={iniciadas:2,concluidas:1,pendentes:1,em_andamento:0,outras:0,taxa_conclusao_pct:50,
 tme_n:1,tme_soma_seg:0,tme_media_seg:0,tma_n:1,tma_soma_seg:93600,tma_media_seg:93600,
 resposta_n:0,resposta_soma_seg:null,resposta_media_seg:null};
let mode='valid',rpcCalls=[],authCalls=0,unexpected=0;
function payload(q) {
 const key={equipe:'equipe:team-a',plataforma:'whatsapp',origem:'contato'}[q.p_dimensao];
 return {versao:1,finalidade:'diagnostico_administrativo',publicacao_permitida:false,cobertura_homologada:false,
  duracoes_homologadas:false,aviso:'Contagens observadas; ausencia de registros nao comprova zero operacional.',
  inicio:q.p_inicio,fim:q.p_fim,fuso:'America/Sao_Paulo',referencia_temporal:'created_at',situacao:'estado_atual',
  consultado_em:'2026-12-09T14:00:00.123456+00:00',checkpoint_historico:'2026-06-09T12:07:00+00:00',
  checkpoint_incremental:null,dimensao:q.p_dimensao,total:{...metrics},
  grupos:key?[{chave:key,nome:'Grupo',metricas:{...metrics}}]:[]};
}
const upstream=createServer(async(req,res)=>{
 const send=(status,body)=>{res.writeHead(status,{'Content-Type':'application/json'});res.end(JSON.stringify(body));};
 if(req.headers.apikey!=='drchat-test-key'){unexpected++;return send(401,{});}
 if(req.url==='/auth/v1/user'){
  authCalls++;
  const token=req.headers.authorization;
  if(token==='Bearer drchat-admin')return send(200,{id:'admin-fixture',app_metadata:{dashboard_role:'admin'}});
  if(token==='Bearer drchat-manager')return send(200,{id:'manager-fixture',app_metadata:{dashboard_role:'manager'},user_metadata:{dashboard_role:'admin'}});
  return send(401,{});
 }
 if(req.url!=='/rest/v1/rpc/dashboard_drchat_indicadores_diagnostico'||req.method!=='POST'||req.headers.authorization!=='Bearer drchat-admin'){
  unexpected++;return send(500,{});
 }
 const parts=[];for await(const c of req)parts.push(c);
 const q=JSON.parse(Buffer.concat(parts).toString());rpcCalls.push(q);
 if(mode==='denied')return send(403,{message:'SENSITIVE_DB_ERROR'});
 if(mode==='bad-team')return send(400,{code:'22023',message:'SENSITIVE_DB_ERROR'});
 if(mode==='unavailable')return send(500,{message:'SENSITIVE_DB_ERROR'});
 if(mode==='oversize')return send(200,{junk:'x'.repeat(530000)});
 const p=payload(q);
 if(mode==='leak')p.agent_name='SENSITIVE_DB_ERROR';
 if(mode==='bad-total')p.total.iniciadas=3;
 if(mode==='bad-groups')p.grupos[0].metricas={...metrics,iniciadas:1,pendentes:0,taxa_conclusao_pct:100};
 if(mode==='publish')p.publicacao_permitida=true;
 if(mode==='bad-mean')p.total.tma_media_seg=0;
 if(mode==='wrong-period')p.inicio='2026-05-27';
 if(mode==='duplicate')p.grupos.push({...p.grupos[0]});
 return send(200,p);
});
await new Promise(r=>upstream.listen(0,'127.0.0.1',r));
let app,logs='',passed=0;
const port=3222,origin='http://127.0.0.1:'+port;
const request=(token,path=endpoint+range+'total',method='GET')=>fetch(origin+path,{
 method,headers:token?{Cookie:'dashboard_tools_access_token='+token}:{},signal:AbortSignal.timeout(12000)});
async function start(enabled){
 logs='';
 app=spawn(process.execPath,['node_modules/next/dist/bin/next','start','-H','127.0.0.1','-p',String(port)],{
 env:{...process.env,NODE_ENV:'production',NEXT_TELEMETRY_DISABLED:'1',
 SUPABASE_URL:'http://127.0.0.1:'+upstream.address().port,SUPABASE_PUBLISHABLE_KEY:'drchat-test-key',
 APP_ORIGIN:origin,DRCHAT_ADMIN_PREVIEW_ENABLED:enabled?'true':'false'},stdio:['ignore','pipe','pipe']});
 for(const s of [app.stdout,app.stderr])s.on('data',c=>{logs=(logs+c).slice(-12000);});
 for(let i=0;i<100;i++){
  if(app.exitCode!==null)throw Error('Next exited before readiness');
  try{if((await request()).status===401)return;}catch{}
  await delay(100);
 }
 throw Error('Application readiness');
}
async function stop(){
 if(!app)return;
 app.kill('SIGTERM');
 if(app.exitCode===null)await Promise.race([new Promise(r=>app.once('exit',r)),delay(3000)]);
 if(app.exitCode===null)app.kill('SIGKILL');
 app=null;
}
async function check(label,fn){await fn();console.log('ok '+(++passed)+' - '+label);}
async function status(token,path,expected,method='GET'){
 const res=await request(token,path,method);
 assert.equal(res.status,expected);
 if(method==='GET')assert.equal(res.headers.get('cache-control'),'private, no-store');
 const body=await res.text();assert.ok(!body.includes('SENSITIVE_DB_ERROR'));
 return body;
}
try{
 await start(false);
 await check('disabled by default/flag false, no RPC',async()=>{await status('drchat-admin',endpoint+range+'total',503);assert.equal(rpcCalls.length,0);});
 await stop();await start(true);
 await check('unauthenticated and manager denied',async()=>{
  await status(null,endpoint+range+'total',401);
  await status('drchat-manager',endpoint+range+'total',403);
  await status('invalid',endpoint+range+'total',403);
  assert.equal(rpcCalls.length,0);
 });
 await check('invalid, extra and duplicate parameters rejected before RPC',async()=>{
  for(const suffix of [range+'sql',range+'total&sql=select',range+'total&start=2026-05-26',
   range+'total&team=a&team=a',range+'total&team=', '?start=2026-05-32&end=2026-06-01&dimension=total',
   '?start=2026-05-25&end=2026-05-31&dimension=total','?start=2026-05-31&end=2026-05-26&dimension=total',
   '?start=2026-05-26&end=2099-01-01&dimension=total'])
   await status('drchat-admin',endpoint+suffix,400);
  assert.equal(rpcCalls.length,0);
 });
 await check('admin totals with fixed RPC and user JWT, provisional flags',async()=>{
  const body=JSON.parse(await status('drchat-admin',endpoint+range+'total',200));
  assert.deepEqual(rpcCalls.at(-1),{p_inicio:'2026-05-26',p_fim:'2026-05-31',p_dimensao:'total',p_equipes:null});
  assert.deepEqual(body.total,metrics);assert.equal(body.publicacao_permitida,false);
  assert.equal(body.cobertura_homologada,false);assert.equal(body.duracoes_homologadas,false);
  assert.deepEqual(body.grupos,[]);
 });
 await check('all three dimensions and explicit team',async()=>{
  for(const dim of ['equipe','plataforma','origem']){
   const body=JSON.parse(await status('drchat-admin',endpoint+range+dim+'&team=team-a',200));
   assert.equal(body.grupos.length,1);assert.deepEqual(rpcCalls.at(-1).p_equipes,['team-a']);
  }
 });
 await check('RPC errors sanitized',async()=>{
  for(const [m,s] of [['denied',403],['bad-team',400],['unavailable',503]]){
   mode=m;await status('drchat-admin',endpoint+range+'total',s);
  }
 });
 await check('malformed and unexpected payloads fail closed',async()=>{
  for(const m of ['leak','bad-total','publish','bad-mean','wrong-period','oversize']){
   mode=m;await status('drchat-admin',endpoint+range+'total',502);
  }
  for(const m of ['bad-groups','duplicate']){mode=m;await status('drchat-admin',endpoint+range+'equipe',502);}
 });
 await check('non-GET cannot query RPC',async()=>{
  const before=rpcCalls.length;
  assert.equal((await request('drchat-admin',endpoint+range+'total','POST')).status,405);
  assert.equal(rpcCalls.length,before);
 });
 assert.equal(unexpected,0);assert.ok(authCalls>0);
 console.log('DRCHAT_PREVIEW_SMOKE_PASSED='+passed);
}catch(error){console.error(logs);throw error;}
finally{await stop();upstream.closeAllConnections();await new Promise(r=>upstream.close(r));}
