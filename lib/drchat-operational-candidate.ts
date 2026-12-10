import {parseEditorDraftV3,type DrchatDraftBlock} from './editor-layout-v3-proposal';
import {drchatBlockQuery} from './editor-drchat-view';

/**
 * Candidate for the first operational release. Pure contract only:
 * not an ACL, not a coverage certificate, not an approved renderer.
 * Keep the existing application and SQL publication gates closed.
 */
export const DRCHAT_OPERATIONAL_CANDIDATE_RANGE=Object.freeze({start:'2026-11-09',end:'2026-12-08'});
export const DRCHAT_OPERATIONAL_CANDIDATE_METRICS=Object.freeze([
 'iniciadas','concluidas','pendentes','em_andamento','outras','taxa_conclusao_pct',
] as const);
type CountMetric=typeof DRCHAT_OPERATIONAL_CANDIDATE_METRICS[number];
type CandidateIssue={code:'INVALID_LAYOUT'|'EMPTY_LAYOUT'|'UNSUPPORTED_BLOCK'|'PROVISIONAL_DURATION'|'OUTSIDE_RECONCILED_RANGE'|'TEAM_SCOPE_NOT_RECONCILED';blockId:string|null};
type CandidateBlock=DrchatDraftBlock&{metric:CountMetric};
type CandidatePlan={blocks:CandidateBlock[];queryCount:number};
export type OperationalCandidate={readyForReview:true;plan:CandidatePlan;issues:[]}|
 {readyForReview:false;plan:null;issues:CandidateIssue[]};

function countMetric(value:unknown):value is CountMetric{
 return DRCHAT_OPERATIONAL_CANDIDATE_METRICS.some(metric=>metric===value);
}

/** Whole-document review, never silently remove a provisional or unsupported widget. */
export function reviewDrchatOperationalCandidate(input:unknown,today:string):OperationalCandidate{
 const blocks=parseEditorDraftV3(input,today);
 const reject=(code:CandidateIssue['code']):OperationalCandidate=>({readyForReview:false,plan:null,issues:[{code,blockId:null}]});
 if(blocks===null)return reject('INVALID_LAYOUT');
 if(blocks.length===0)return reject('EMPTY_LAYOUT');
 const issues:CandidateIssue[]=[];
 const accepted:CandidateBlock[]=[];
 for(const block of blocks){
  const add=(code:CandidateIssue['code'])=>issues.push({code,blockId:block.id});
  if(block.source!=='drchat_conversas'||!block.drchatConfig||!block.title.trim()){
   add('UNSUPPORTED_BLOCK');continue;
  }
  if(!countMetric(block.metric))add('PROVISIONAL_DURATION');
  const cfg=block.drchatConfig;
  if(cfg.range.start<DRCHAT_OPERATIONAL_CANDIDATE_RANGE.start||cfg.range.end>DRCHAT_OPERATIONAL_CANDIDATE_RANGE.end)add('OUTSIDE_RECONCILED_RANGE');
  // Only daily marginal total/origin/platform reconciliation has evidence so far.
  if(cfg.selection.mode!=='all'||cfg.dimension==='equipe')add('TEAM_SCOPE_NOT_RECONCILED');
  if(!issues.some(issue=>issue.blockId===block.id))accepted.push(block as CandidateBlock);
 }
 if(issues.length)return {readyForReview:false,plan:null,issues};
 const keys=accepted.map(block=>drchatBlockQuery(block,today));
 if(keys.some(key=>key===null))return reject('INVALID_LAYOUT');
 return {readyForReview:true,plan:{blocks:accepted,queryCount:new Set(keys).size},issues:[]};
}

/** Only a future active-version RPC may obtain parameters from this plan.
 * A browser's dashboard/block identifiers are selectors, never authority.
 * No free date range, company, team, metric or SQL from a monitor request.
 */
export function parseOperationalBlockSelector(input:unknown):{versionId:string;blockId:string}|null{
 if(!input||typeof input!=='object'||Array.isArray(input))return null;
 const row=input as Record<string,unknown>;
 if(Object.keys(row).sort().join(',')!=='blockId,versionId')return null;
 if(typeof row.versionId!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(row.versionId))return null;
 if(typeof row.blockId!=='string'||row.blockId.length<1||row.blockId.length>128||row.blockId.trim()!==row.blockId||/[\x00-\x1f\x7f]/.test(row.blockId))return null;
 return {versionId:row.versionId,blockId:row.blockId};
}
