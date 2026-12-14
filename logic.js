(function(){
const STAKE={league:50,qualifier:100,eliminator:100,final:200,intl:50};
const IST=5.5*3600e3;
function stageKey(s){s=String(s||'').toLowerCase();if(s.startsWith('intl'))return'intl';if(s.includes('final')&&!s.includes('semi'))return s.includes('qual')?'qualifier':'final';if(s.includes('elim'))return'eliminator';if(s.includes('qual')||s.includes('play'))return'qualifier';return'league'}
function stakeOf(m){return STAKE[stageKey(m.stage)]}
// Cutoff in ms. IPL: 3:30 PM IST (afternoon) or 7:30 PM IST (evening); a match with its own "HH:MM" IST time uses that.
function cutoffOf(m){const [y,mo,d]=m.date.split('-').map(Number);const [h,mi]=m.time?m.time.split(':').map(Number):m.slot==='afternoon'?[15,30]:[19,30];return Date.UTC(y,mo-1,d,h,mi)-IST}
const isIntl=m=>stageKey(m.stage)==='intl';
function pickOf(picks,pid,m){const p=picks[pid]&&picks[pid]['m_'+m.id];if(!p||!p.t)return null;if(p.at&&p.at>cutoffOf(m))return null;return p.t}
function settle(m,pids,picks){
  const out={};pids.forEach(p=>out[p]=0);
  if(!m.result)return{status:'pending',delta:out,winners:[],losers:[]};
  if(m.result==='NR')return{status:'nr',delta:out,winners:[],losers:[]};
  const s=stakeOf(m),winners=pids.filter(p=>pickOf(picks,p,m)===m.result),losers=pids.filter(p=>!winners.includes(p));
  if(!winners.length||!losers.length)return{status:winners.length?'allwin':'alllose',delta:out,winners,losers,stake:s};
  const share=losers.length*s/winners.length;
  winners.forEach(p=>out[p]=share);losers.forEach(p=>out[p]=-s);
  return{status:'done',delta:out,winners,losers,stake:s,share};
}
function transfers(bal){
  const r=x=>Math.round(x*100)/100;
  const deb=[],cred=[];
  for(const[k,v]of Object.entries(bal)){const x=r(v);if(x<0)deb.push([k,-x]);else if(x>0)cred.push([k,x])}
  deb.sort((a,b)=>b[1]-a[1]);cred.sort((a,b)=>b[1]-a[1]);
  const t=[];let i=0,j=0;
  while(i<deb.length&&j<cred.length){const a=r(Math.min(deb[i][1],cred[j][1]));if(a>0)t.push({from:deb[i][0],to:cred[j][0],amt:a});deb[i][1]=r(deb[i][1]-a);cred[j][1]=r(cred[j][1]-a);if(deb[i][1]<=0)i++;if(cred[j][1]<=0)j++}
  return t;
}
function parseDate(s){s=String(s).trim();let m;
  if(m=s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/))return`${m[1]}-${m[2].padStart(2,'0')}-${m[3].padStart(2,'0')}`;
  if(m=s.match(/^(\d{1,2})[-\/.](\d{1,2})[-\/.](\d{4})$/))return`${m[3]}-${m[2].padStart(2,'0')}-${m[1].padStart(2,'0')}`;
  const MON='jan feb mar apr may jun jul aug sep oct nov dec'.split(' ');
  if(m=s.match(/(\d{1,2})\s*([a-z]{3})[a-z]*,?\s*(\d{4})/i)){const k=MON.indexOf(m[2].toLowerCase());if(k>=0)return`${m[3]}-${String(k+1).padStart(2,'0')}-${m[1].padStart(2,'0')}`}
  if(m=s.match(/([a-z]{3})[a-z]*\s+(\d{1,2}),?\s*(\d{4})/i)){const k=MON.indexOf(m[1].toLowerCase());if(k>=0)return`${m[3]}-${String(k+1).padStart(2,'0')}-${m[2].padStart(2,'0')}`}
  return null}
function parseSlot(s){s=String(s||'').toLowerCase().trim();if(!s)return null;if(s.startsWith('a')&&!s.includes(':'))return'afternoon';if(s.startsWith('e')||s.startsWith('n'))return'evening';
  const m=s.match(/(\d{1,2})(?::(\d{2}))?\s*(am|pm)?/);if(!m)return null;let h=+m[1];if(m[3]==='pm'&&h<12)h+=12;if(!m[3]&&h<9)h+=12;return h<17?'afternoon':'evening'}
function splitCsv(line){const o=[];let c='',q=false;for(let i=0;i<line.length;i++){const ch=line[i];if(q){if(ch==='"'&&line[i+1]==='"'){c+='"';i++}else if(ch==='"')q=false;else c+=ch}else if(ch==='"')q=true;else if(ch===','||ch==='\t'){o.push(c.trim());c=''}else c+=ch}o.push(c.trim());return o}
function parseCsv(text){
  const lines=text.split(/\r?\n/).filter(l=>l.trim());if(lines.length<2)return{rows:[],errors:['Add a header row and at least one match.']};
  const H=splitCsv(lines[0]).map(h=>h.toLowerCase());
  const col=(...n)=>H.findIndex(h=>n.some(x=>h===x||h.includes(x)));
  const ci={no:col('no','match','#','sl'),date:col('date'),time:col('time','slot','session'),t1:col('team1','team 1','home','team a'),t2:col('team2','team 2','away','team b'),venue:col('venue','ground','city'),stage:col('stage','type','round')};
  const errors=[],rows=[];
  if(ci.date<0||ci.t1<0||ci.t2<0||ci.time<0)return{rows,errors:['The header needs date, time, team1 and team2 columns.']};
  lines.slice(1).forEach((l,i)=>{const c=splitCsv(l),g=k=>ci[k]>=0?(c[ci[k]]||''):'';
    const date=parseDate(g('date')),slot=parseSlot(g('time')),no=parseInt(g('no'))||i+1;
    if(!date||!slot||!g('t1')||!g('t2')){errors.push(`Line ${i+2}: couldn't read the date, time or teams.`);return}
    rows.push({id:String(no).padStart(3,'0'),no,date,slot,t1:g('t1').toUpperCase(),t2:g('t2').toUpperCase(),venue:g('venue'),stage:g('stage')||'league'})});
  return{rows,errors};
}
const L={isIntl,STAKE,stakeOf,cutoffOf,pickOf,settle,transfers,parseCsv,parseDate,parseSlot,stageKey};
if(typeof module!=="undefined")module.exports=L;else window.L=L;
})();
