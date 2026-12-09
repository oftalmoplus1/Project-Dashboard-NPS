export type DrchatTeam={id:string;nome:string};
function valid(s:unknown,max:number):s is string{
 return typeof s==='string'&&s.trim().length>0&&s.length<=max&&![...s].some(c=>c.charCodeAt(0)<32||c.charCodeAt(0)===127);
}
export function parseDrchatTeams(value:unknown):DrchatTeam[]{
 if(!Array.isArray(value)||value.length>1000)throw Error('Catálogo inválido.');
 const seen=new Set<string>();
 return value.map((v:unknown)=>{
  if(!v||typeof v!=='object'||Array.isArray(v)||Object.keys(v).sort().join(',')!=='id,nome')throw Error('Equipe inválida.');
  const row=v as Record<string,unknown>;
  if(!valid(row.id,128)||row.id.trim()!==row.id||!valid(row.nome,256)||seen.has(row.id))throw Error('Equipe inválida.');
  seen.add(row.id);
  return {id:row.id,nome:row.nome};
 }).sort((a,b)=>a.nome.localeCompare(b.nome,'pt-BR')||(a.id<b.id?-1:a.id>b.id?1:0));
}
