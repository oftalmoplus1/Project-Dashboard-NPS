import {test,after} from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {execFileSync} from 'node:child_process';
import {createRequire} from 'node:module';
import {fileURLToPath,pathToFileURL} from 'node:url';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const out=fs.mkdtempSync(path.join(os.tmpdir(),'hourly-history-'));
const compiler=createRequire(import.meta.url).resolve('typescript/lib/tsc.js');
execFileSync(process.execPath,[compiler,'lib/hourly-history.ts','--target','ES2022','--module','commonjs','--strict','--skipLibCheck','--outDir',out],{cwd:root});
const {default:lib}=await import(pathToFileURL(path.join(out,'hourly-history.js')).href);
after(()=>fs.rmSync(out,{recursive:true,force:true}));
const range={start:'2026-12-01',end:'2026-12-07'},today='2026-12-07';
const fixture=()=>Array.from({length:24},(_,hora)=>({hora,total_atual:hora===13?90:0,total_historico:hora===13?406:0,dias_atuais:2,dias_historicos:10,meses_historicos:4}));
const parse=rows=>lib.parseHourlyHistory({rows},range,today);
test('six preceding calendar months, no overlap, year boundary',()=>{
 assert.deepEqual(lib.historyWindow(range,today),{start:'2026-06-01',end:'2026-11-30'});
 assert.deepEqual(lib.historyWindow({start:'2024-03-15',end:'2024-03-31'},today),{start:'2023-09-01',end:'2024-02-29'});
});
test('weighted daily mean and comparison, no intermediate rounding',()=>{
 const result=parse(fixture().reverse()),row=result.rows[13];
 assert.equal(row.atual,45);assert.equal(row.historico,40.6);
 assert.ok(Math.abs(row.diferenca-4.4)<1e-9);
 assert.ok(Math.abs(row.variacao-10.83743842364532)<1e-9);
 assert.equal(result.mesesHistoricos,4);assert.equal(result.diaAtualParcial,true);
 assert.equal(result.rows[0].variacao,null);
});
test('missing history vs observed zero hour',()=>{
 const rows=fixture().map(r=>({...r,total_historico:0,dias_historicos:0,meses_historicos:0}));
 assert.equal(parse(rows).rows[13].historico,null);
 assert.equal(parse(rows).rows[13].variacao,null);
 assert.equal(parse(fixture()).rows[0].historico,0);
});
test('missing current and historical observations do not fabricate zero means',()=>{
 const rows=fixture().map(r=>({...r,total_atual:0,total_historico:0,dias_atuais:0,dias_historicos:0,meses_historicos:0}));
 const row=parse(rows).rows[13];
 assert.equal(row.atual,null);assert.equal(row.historico,null);assert.equal(row.diferenca,null);
});
test('reject invalid dates, incomplete hours and divergent coverage',()=>{
 assert.throws(()=>lib.historyWindow({...range,end:'2026-12-08'},today));
 assert.throws(()=>parse(fixture().slice(1)));
 const rows=fixture();rows[1].hora=0;assert.throws(()=>parse(rows));
 const invalid=fixture();invalid[1].dias_atuais=3;assert.throws(()=>parse(invalid));
 assert.throws(()=>parse(fixture().map(r=>({...r,meses_historicos:7}))));
 assert.throws(()=>parse(fixture().map(r=>({...r,dias_atuais:0}))));
});
