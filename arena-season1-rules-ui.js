(function(root){
  if(typeof document==='undefined')return;
  const RULES_HTML='<h3>ⓘ Lig Kuralları</h3><p>Bir Arena sezonu <b>4 Süper Lig haftası</b> sürer.</p><p>Yükselme/düşme hakkı için oyuncunun erişebildiği Süper Lig haftalarının <b>en az 2</b> tanesinde tüm maçlara tahmin yapması gerekir.</p><p>Oyuncunun <b>kayıt olmadan önce</b> tahmin süresi kapanmış turlar hesaba girmez ve Arena puanını düşürmez.</p><p>Oyuncu kayıtlıyken erişebildiği bir turu kaçırırsa o tur <b>0 puan</b> ile ortalamaya girer.</p><p>Sezon aralığına denk gelen ve oyuncunun erişebildiği Şampiyonlar Ligi ile Uluslar Ligi performansları <b>ortalamaya katılır, tur sayısına katılmaz</b>.</p><p>Sezon sonunda en az 2 Süper Lig haftasını tamamlamayan mevcut Arena oyuncusu bir alt lige düşer; Arena 4. Lig oyuncusu daha alt lig olmadığı için Arena 4. Lig’de kalır. Son üç Süper Lig haftasında tahmin yapmayanlar yeni sezona alınmaz. İlk dört lig 13 kişidir. Arena 4. Lig A/B gruplarında liderler ve en iyi uygun grup ikincisi yükselir. Yeni oyuncular Arena 4. Lig’den başlar.</p><p>Yükselme ve düşme kontenjanları sezon başında belirlenir.</p>';
  let timer=null,busy=false;
  const norm=v=>String(v||'').trim().toLocaleLowerCase('tr-TR');
  function token(){return root.localStorage?.getItem('bizimSkorFriendToken')||''}
  function activeLeagueCode(doc=document){return (doc.querySelector('.league-group-active[data-league-code]')||doc.querySelector('.league-chip-active[data-league-code]'))?.dataset?.leagueCode||''}
  function rowPlayerName(row){const player=row?.querySelector?.('.league-player');if(!player)return'';if(player.dataset?.playerName)return player.dataset.playerName;const clone=player.cloneNode(true);clone.querySelectorAll('.league-forced-relegation-note').forEach(x=>x.remove());return clone.textContent.replace(/^\s*Sen\s*•\s*/i,'').trim()}
  function ensureStyles(doc=document){if(doc.getElementById('arenaSeason1RulesStyles'))return;const s=doc.createElement('style');s.id='arenaSeason1RulesStyles';s.textContent='.league-forced-relegation{background:#fee2e2!important}.league-forced-relegation-note{display:block;margin-top:4px;color:#b91c1c;font-size:9px;line-height:1.35;font-weight:900}html[data-theme="dark"] .league-forced-relegation{background:#450a0a!important;color:#fee2e2!important}html[data-theme="dark"] .league-forced-relegation-note{color:#fca5a5!important}';doc.head.appendChild(s)}
  function correctRules(doc=document){doc.querySelectorAll('.league-rules').forEach(host=>{if(host.dataset.arenaSeason1Rules==='3')return;host.innerHTML=RULES_HTML;host.dataset.arenaSeason1Rules='3'})}
  function zeroRoundRelegation(record,periodNo){return Number(periodNo)===1&&['champions','elite','gold','silver'].includes(record.league_code)&&record.valid_round_count!=null&&Number(record.valid_round_count)===0}
  function annotateRows(rows,doc=document,periodNo){
    const list=rows||[];
    const provisional=list.length>0&&list.every(record=>Number(record.valid_round_count)<2)&&Number(periodNo)>1;
    const byName=new Map(list.map(row=>[norm(row.player_name),row]));
    const promotionRanks=list.filter(record=>record.promotion_status==='promotion'&&Number(record.valid_round_count)>=2).map(record=>Number(record.league_rank));
    const lastPromotionRank=Math.max(0,...promotionRanks);
    doc.querySelectorAll('.league-table-wrap .league-row').forEach(row=>{
      const record=byName.get(norm(rowPlayerName(row)));
      if(!record||row.closest?.('[data-arena-rank-relegation]'))return;
      const forced=record.promotion_status==='forced_relegation'||zeroRoundRelegation(record,periodNo);
      row.classList.toggle('league-forced-relegation',forced);
      if(forced)row.classList.add('league-relegation-zone');
      const inPromotionZone=record.promotion_status==='promotion'&&Number(record.valid_round_count)>=2||provisional&&row.dataset.arenaZone==='promotion';
      const provisionalRelegation=provisional&&row.dataset.arenaZone==='relegation';
      const provisionalBoundary=provisional&&row.classList.contains('league-promotion-boundary');
      row.dataset.arenaZone=inPromotionZone?'promotion':forced||record.promotion_status==='relegation'||provisionalRelegation?'relegation':'none';
      row.classList.toggle('league-promotion-zone',inPromotionZone);
      row.classList.toggle('league-relegation-zone',row.dataset.arenaZone==='relegation');
      row.classList.toggle('league-promotion-boundary',inPromotionZone&&(provisionalBoundary||Number(record.league_rank)===lastPromotionRank));
      const player=row.querySelector('.league-player');
      let note=player?.querySelector('.league-forced-relegation-note');
      if(forced&&player){if(!player.dataset.playerName)player.dataset.playerName=record.player_name;if(!note){note=doc.createElement('small');note.className='league-forced-relegation-note';player.appendChild(note)}note.textContent='⬇ Küme düştü'}else{note?.remove()}
    })
  }
  function updateOwnSummary(summary,doc=document){if(!summary)return;const status=doc.querySelector('.league-summary-status');if(!status)return;if(zeroRoundRelegation(summary,summary.period_no)){status.textContent='⬇ Küme düştü';return}const roundsNeeded=Math.max(0,Number(summary.rounds_needed||0));if(roundsNeeded>0&&status.dataset?.arenaFinalRound==='true'){status.textContent=`Bu sezon yükselme hakkı yok · ${Number(summary.valid_round_count)||0}/2 tur`;return}if(roundsNeeded>0){status.textContent='Sezon devam ediyor';return}if(summary.promotion_status==='forced_relegation'){status.textContent='⬇ Kural gereği küme düşürüldü'}}
  async function refresh(doc=document){correctRules(doc);const sb=root.sb,t=token();if(!sb||!t||busy)return false;const code=activeLeagueCode(doc);if(!code&&!doc.querySelector('.league-summary'))return false;busy=true;try{const jobs=[sb.rpc('get_my_league_summary',{p_token:t})];if(code)jobs.push(sb.rpc('get_league_table',{p_token:t,p_league_code:code}));const results=await Promise.all(jobs),summaryResult=results[0],tableResult=results[1];if(!summaryResult.error){const summary=Array.isArray(summaryResult.data)?summaryResult.data[0]:summaryResult.data;updateOwnSummary(summary,doc)}if(tableResult&&!tableResult.error){const summary=Array.isArray(summaryResult.data)?summaryResult.data[0]:summaryResult.data;annotateRows(tableResult.data||[],doc,summary?.period_no)};return true}finally{busy=false}}
  function schedule(doc=document,delay=120){root.clearTimeout?.(timer);timer=root.setTimeout?.(()=>refresh(doc).catch(e=>console.warn('arena season1 rules',e)),delay)}
  function mount(doc=document){ensureStyles(doc);correctRules(doc);schedule(doc,350);doc.addEventListener('click',event=>{if(event.target?.closest?.('[data-league-open],[data-league-code],[data-league-rules]'))schedule(doc,180)});doc.addEventListener('visibilitychange',()=>{if(doc.visibilityState==='visible'&&doc.querySelector('.league-shell'))schedule(doc,80)});return true}
  root.BizimSkorArenaSeason1Rules=Object.freeze({zeroRoundRelegation,activeLeagueCode,rowPlayerName,correctRules,annotateRows,updateOwnSummary,refresh,schedule,mount});
  if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',()=>mount(document),{once:true});else mount(document);
})(typeof globalThis!=='undefined'?globalThis:this);

