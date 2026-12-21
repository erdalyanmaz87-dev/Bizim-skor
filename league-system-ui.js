(function(root,factory){
  const api=factory(root);
  if(typeof module==='object'&&module.exports)module.exports=api;
  else root.BizimSkorLeagues=api;
})(typeof globalThis!=='undefined'?globalThis:this,function(root){
  const LABELS={champions:'Arena Süper Lig',elite:'Arena 1. Lig',gold:'Arena 2. Lig',silver:'Arena 3. Lig',bronze:'Arena 4. Lig',bronze_a:'Arena 4. Lig A Grubu',bronze_b:'Arena 4. Lig B Grubu'};
  const ICONS={champions:'👑',elite:'💎',gold:'🥇',silver:'🥈',bronze:'🥉',bronze_a:'🥉',bronze_b:'🥉'};

  function esc(value){return String(value??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'",'&#39;')}
  function label(code){return LABELS[code]||'Arena 4. Lig'}
  function seasonText(summary={}){const number=Number(summary.period_no);if(!number)return '';if(number>=4)return `${number}. Sezon • ${5+(number-1)*4}–${8+(number-1)*4}. Haftalar`;const end=Date.parse(summary.ends_at);const date=Number.isFinite(end)?new Date(end-1).toLocaleDateString('tr-TR',{timeZone:'Europe/Istanbul',day:'numeric',month:'long',year:'numeric'}):'';return `${number}. Sezon${date?' • Bitiş: '+date:''}`}
  function renderArenaPending(){return '<div class="league-empty league-pending"><b>🏆 Arena dönemi hazırlanıyor.</b><br>Geçici başlangıç sıralaması henüz oluşturulamıyor.</div>'}
  function slot(size,rate){const n=Number(size)||0;return n>0?Math.max(1,Math.round(n*rate)):0}
  function movementTargets(code,counts={},lockedSlots=null){
    const ce=lockedSlots?Number(lockedSlots.champions_elite)||0:slot(counts.champions,.25);
    const eg=lockedSlots?Number(lockedSlots.elite_gold)||0:slot(counts.elite,.33);
    const gs=lockedSlots?Number(lockedSlots.gold_silver)||0:slot(counts.gold,.31);
    const sb=lockedSlots?Number(lockedSlots.silver_bronze)||0:slot(counts.silver,.31);
    if(code==='champions')return{promotion:0,relegation:ce};
    if(code==='elite')return{promotion:ce,relegation:eg};
    if(code==='gold')return{promotion:eg,relegation:gs};
    if(code==='silver')return{promotion:gs,relegation:sb};
    if(code==='bronze_a'||code==='bronze_b')return{promotion:1,relegation:0,group:true};
    return{promotion:sb,relegation:0};
  }

  function arenaFinalRound(fixtures,startsAt,now=Date.now()){
    const start=Date.parse(startsAt);if(!Number.isFinite(start))return null;
    const first=(fixtures||[]).filter(f=>Date.parse(f.kickoff)>=start).sort((a,b)=>Date.parse(a.kickoff)-Date.parse(b.kickoff))[0];
    if(!first)return null;const week=Number(first.week)+3,dates=fixtures.filter(f=>f.season===first.season&&Number(f.week)===week).map(f=>Date.parse(f.kickoff)).filter(Number.isFinite);
    return {week,started:dates.length>0&&Math.min(...dates)<=Number(now)};
  }
  function eligibilityNote(rounds,finalRound){return finalRound?`Bu sezon yükselme hakkı yok · ${Number(rounds)||0}/2 tur`:`Yükselme için ${Math.max(0,2-(Number(rounds)||0))} tur daha gerekli`}
  function renderLeagueSummary(summary={}){
    const code=summary.league_code||'bronze',rank=Number(summary.rank_in_league)||0,size=Number(summary.league_size)||0;
    const perf=summary.performance_score==null?'—':Number(summary.performance_score).toFixed(2),status=summary.promotion_status||'none',participation=Math.min(2,Number(summary.valid_round_count)||0);
    let statusText='Güvenli bölgedesin';
    if(status==='promotion')statusText='⬆ Yükselme hattındasın';
    else if(status==='relegation')statusText='⬇ Düşme hattındasın';
    else if(status==='championship')statusText='🏆 Liderlik koltuğundasın';
    if(!size&&Number(summary.period_no)>=4)return `<button type="button" class="league-summary league-summary-button" data-league-open="1"><span class="league-summary-title">Arena ${Number(summary.period_no)}. Sezon</span><span class="league-summary-status">Son 3 Süper Lig haftasında tahmin yapmadığın için bu sezon kadroda değilsin.</span><span class="league-summary-action">Ligleri Gör</span></button>`;
    if(!summary.is_eligible){const needed=Math.max(1,Number(summary.rounds_needed)||Math.max(1,2-(Number(summary.valid_round_count)||0)));statusText=summary.final_super_round_started?eligibilityNote(summary.valid_round_count,true):'Sezon devam ediyor'}
    return `<button type="button" class="league-summary league-summary-button${summary.is_eligible?'':' league-summary-pending'}" data-league-open="1"><span class="league-summary-title">${ICONS[code]||'🥉'} ${esc(label(code))}</span><strong class="league-summary-rank">${rank||'—'} / ${size||'—'}</strong><span class="league-summary-performance">Ort. Arena Puanı ${esc(perf)}</span><span class="league-summary-participation">Katılım ${participation} / 2</span><span class="league-summary-status" data-arena-final-round="${!!summary.final_super_round_started}">${esc(statusText)}</span><span class="league-summary-action">Arena'ya Gir ›</span></button>`;
  }
  function renderPreviewSummary(summary={}){
    const code=summary.league_code||'bronze',rank=Number(summary.rank_in_league)||0,size=Number(summary.league_size)||0,perf=summary.performance_score==null?'—':Number(summary.performance_score).toFixed(2);
    return `<button type="button" class="league-summary league-summary-button league-summary-preview" data-league-open="1"><span class="league-summary-title">${ICONS[code]||'🥉'} ${esc(label(code))}</span><strong class="league-summary-rank">${rank||'—'} / ${size||'—'}</strong><span class="league-summary-performance">Perf. ${esc(perf)}</span><span class="league-summary-status">Geçici başlangıç sıralaması • 3. ve 4. hafta</span><span class="league-summary-action">Arena'ya Gir ›</span></button>`;
  }

  function zoneFor(row,size,targets={}){
    const rank=Number(row.league_rank)||0,promotion=Number(targets.promotion)||0,relegation=Number(targets.relegation)||0;
    if(targets.rankBasedRelegation){
      if(relegation>0&&rank>0&&rank>size-relegation)return'relegation';
      if(['relegation','forced_relegation'].includes(row.promotion_status))return'none';
    }
    const rounds=Number(row.valid_round_count),knownRounds=row.valid_round_count!=null&&Number.isFinite(rounds);
    if(targets.preview&&row.promotion_status==='none'){if(promotion>0&&rank>0&&rank<=promotion)return'promotion';if(relegation>0&&rank>size-relegation)return'relegation';return'none'}
    if(!row.arena_preview&&Object.hasOwn(row,'promotion_status')){
      if(row.promotion_status==='promotion'&&(!knownRounds||rounds>=2))return'promotion';
      return ['relegation','forced_relegation'].includes(row.promotion_status)?'relegation':'none';
    }
    if(promotion>0&&rank>0&&rank<=promotion&&(!knownRounds||rounds>=2))return'promotion';
    if(relegation>0&&rank>size-relegation)return'relegation';
    return'none';
  }
  function rowClass(row,size,targets){
    const classes=['league-row'],zone=zoneFor(row,size,targets);
    if(zone==='promotion')classes.push('league-promotion-zone');
    if(zone==='relegation')classes.push('league-relegation-zone');
    if(row.promotion_status==='championship')classes.push('league-championship-zone');
    if(zone==='promotion'&&Number(row.league_rank)===Number(targets.promotionBoundary??targets.promotion))classes.push('league-promotion-boundary');
    if(zone==='relegation'&&Number(row.league_rank)===size-Number(targets.relegation)+1)classes.push('league-relegation-boundary');
    if(row.is_me)classes.push('league-me');
    return classes.join(' ');
  }
  function movementText(targets={}){
    const parts=[];if(targets.promotion)parts.push(`⬆ İlk ${targets.promotion} uygun oyuncu yükselir`);if(targets.relegation)parts.push(`⬇ Son ${targets.relegation} düşer`);return parts.join(' • ');
  }
  function renderLeagueTable(rows=[],summary={}){
    const code=summary.league_code||rows[0]?.league_code||'bronze';
    if(!rows.length)return `<div class="league-empty">Bu ligde henüz sıralamaya giren oyuncu yok.</div>`;
    const size=rows.length,targets={...(summary.movement_targets||{promotion:0}),relegation:code.startsWith('bronze')?0:Math.min(3,size),rankBasedRelegation:true,preview:!summary.final_super_round_started&&!rows.some(row=>Number(row.valid_round_count)>=2)},info=targets.group?'⬆ Grup lideri yükselir • İki grubun en iyi uygun ikincisi de yükselir':movementText(targets);targets.promotionBoundary=Math.max(0,...rows.filter(row=>zoneFor(row,size,targets)==='promotion').map(row=>Number(row.league_rank)||0));
    return `<div class="league-table-wrap" data-arena-rank-relegation="1">${info?`<div class="league-movement-info">${esc(info)}</div>`:''}<div class="league-table-head"><span>#</span><span>Oyuncu</span><span>Perf.</span><span>Tur</span></div>${rows.map(row=>`<div class="${rowClass(row,size,targets)}" data-arena-zone="${zoneFor(row,size,targets)}"><span class="league-rank">${esc(row.league_rank)}</span><span class="league-player" data-player-name="${esc(row.player_name)}">${row.is_me?'<b>Sen • </b>':''}${esc(row.player_name)}</span><span class="league-performance">${esc(row.performance_score??'—')}</span><span class="league-rounds">${esc(row.valid_round_count??0)}</span></div>`).join('')}<div class="league-table-foot">${ICONS[code]||'🥉'} ${esc(label(code))}</div></div>`;
  }

  function renderLeagueRules(){return `<div class="league-rules"><h3>ⓘ Lig Kuralları</h3><p>Bir Arena dönemi <b>4 Süper Lig haftası</b> sürer: 5, 6, 7 ve 8. hafta.</p><p>Bu tarihler arasında oynanan Uluslar Ligi ve Şampiyonlar Ligi puanları da ortalama Arena puanına eklenir; ancak tur sayısını artırmaz.</p><p>Yükselme veya ligde kalma hakkı için dönem içinde <b>en az 2 haftaya</b> eksiksiz Süper Lig tahminiyle katılmak gerekir.</p><p>2 hafta şartını tamamlamayan oyuncu dönem sonunda <b>bir alt lige düşer</b>. Arena 4. Lig oyuncusu Arena 4. Lig’de kalır.</p><p>Son 3 Süper Lig haftasında tahmin yapmayanlar yeni sezona alınmaz. İlk dört lig 13 kişidir. Arena 4. Lig iki gruptur; grup liderleri ve en iyi uygun grup ikincisi yükselir. Yeni oyuncular Arena 4. Lig’den başlar.</p><p>Yükselme ve düşme kontenjanları dönem başında belirlenir ve dönem boyunca değişmez.</p><p>Katılmadığın hafta ortalamaya 0 yazmaz; minimum 2 hafta şartı ayrıca uygulanır.</p></div>`}
  function isGroup(code){return code==='bronze_a'||code==='bronze_b'}
  function hasGroups(counts={}){return Number(counts.bronze_a)>0||Number(counts.bronze_b)>0}
  function renderOtherLeagueChips(counts={},currentLeague){const visible=['champions','elite','gold','silver','bronze'],active=isGroup(currentLeague)?'bronze':currentLeague;return `<div class="league-other"><div class="league-other-title">Diğer Ligler</div><div class="league-chips">${visible.map(code=>`<button type="button" class="league-chip${code===active?' league-chip-active':''}" data-league-code="${code}">${ICONS[code]} <span>${esc(LABELS[code])}</span><small>${code==='bronze'&&hasGroups(counts)?(Number(counts.bronze_a)||0)+(Number(counts.bronze_b)||0):Number(counts[code])||0}</small></button>`).join('')}</div></div>`}
  function renderGroupChips(counts={},currentLeague){if(!isGroup(currentLeague))return '';return `<div class="league-group-chips" role="group" aria-label="Arena 4. Lig grupları">${['bronze_a','bronze_b'].map(code=>`<button type="button" class="league-group-chip${code===currentLeague?' league-group-active':''}" aria-pressed="${code===currentLeague}" data-league-code="${code}"><span>${esc(label(code))}</span><small>${Number(counts[code])||0} oyuncu</small></button>`).join('')}</div>`}
  function resolveLeague(code,ownLeague,counts){if(code!=='bronze'||!hasGroups(counts))return code;return isGroup(ownLeague)?ownLeague:Number(counts.bronze_a)>0?'bronze_a':'bronze_b'}

  function renderLeagueShell(summary={},rows=[],counts={}){
    const code=summary.league_code||'bronze',ownCode=summary.own_league_code||code,showEligibilityNote=!summary.is_eligible&&code===ownCode&&summary.final_super_round_started;
    const targets=movementTargets(code,counts,summary.locked_promotion_slots||null);
    return `<div class="league-shell"><div class="league-header"><div><div class="league-eyebrow">Bizim Skor Ligleri</div><h2>${ICONS[code]||'🥉'} ${esc(label(isGroup(code)?'bronze':code))}</h2></div><button type="button" class="league-rules-button" data-league-rules="1">ⓘ Kurallar</button></div>${renderOtherLeagueChips(counts,code)}${renderGroupChips(counts,code)}${summary.final_super_round_started?`<div class="league-eligibility-note">Bu sezonun son Süper Lig turu ${summary.last_super_week}. haftadır. Şampiyonlar Ligi puana etki eder; tur sayısını artırmaz. İki tur şartını sağlayamayan oyuncular bu sezon yükselemez.</div>`:''}${renderLeagueTable(rows,{...summary,league_code:code,movement_targets:targets})}${showEligibilityNote?`<div class="league-eligibility-note">${summary.final_super_round_started?eligibilityNote(summary.valid_round_count,true):`Yükselme/düşme için ${Math.max(1,Number(summary.rounds_needed)||2)} tahmin turu daha tamamlamalısın.`}</div>`:''}<div class="league-rules-host" hidden>${renderLeagueRules()}</div></div>`;
  }
  function renderPreviewShell(code,rows=[],counts={}){
    const targets=movementTargets(code,counts);
    return `<div class="league-shell league-preview-shell"><div class="league-header"><div><div class="league-eyebrow">Geçici başlangıç sıralaması • 3. ve 4. hafta</div><h2>${ICONS[code]||'🥉'} ${esc(label(code))}</h2></div><span class="league-preview-badge">ÖNİZLEME</span></div>${renderOtherLeagueChips(counts,code)}${renderLeagueTable(rows.map(row=>({...row,valid_round_count:'—',arena_preview:true})),{league_code:code,movement_targets:targets})}<div class="league-preview-note">5. hafta başladığında dönem puanları sıfırdan işlenir. 8. hafta sonunda yükselme/düşme belirlenir; 9. hafta yeni liglerle başlar.</div></div>`;
  }

  function css(){return `.home-arena-spotlight{border:1px solid #818cf8;background:linear-gradient(145deg,#0f172a 0%,#1e3a8a 58%,#312e81 100%);box-shadow:0 12px 30px rgba(30,58,138,.22);color:#fff}.home-arena-heading{display:flex;align-items:flex-start;justify-content:space-between;gap:10px;margin-bottom:10px}.home-arena-heading h2{margin:2px 0;font-size:20px}.home-arena-heading>span{max-width:116px;text-align:right;font-size:11px;font-weight:800;color:#dbeafe}.home-arena-eyebrow{font-size:10px;letter-spacing:.11em;font-weight:900;color:#facc15}.home-arena-spotlight .league-summary{border-color:rgba(255,255,255,.3);background:rgba(255,255,255,.96);box-shadow:none}.league-summary{box-sizing:border-box;width:100%;border:1px solid #dbeafe;border-radius:14px;background:linear-gradient(135deg,#f8fafc,#eff6ff);padding:12px;text-align:left;color:#0f172a}.league-summary-button{display:grid;grid-template-columns:1fr auto;gap:5px 10px;cursor:pointer}.league-summary-title{font-weight:900}.league-summary-rank{font-size:18px}.league-summary-performance,.league-summary-participation{font-size:12px;font-weight:800;color:#475569}.league-summary-participation{text-align:right}.league-summary-status{font-size:12px;color:#166534}.league-summary-pending .league-summary-status{color:#92400e}.league-summary-preview .league-summary-status{color:#92400e;font-weight:800}.league-summary-action{font-size:12px;text-align:right;color:#1d4ed8;font-weight:800}.league-shell{border:1px solid #e2e8f0;border-radius:16px;background:#fff;padding:14px}.league-header{display:flex;justify-content:space-between;gap:10px;align-items:start}.league-header h2{margin:3px 0 12px}.league-eyebrow{font-size:11px;text-transform:uppercase;letter-spacing:.08em;color:#64748b;font-weight:900}.league-rules-button{padding:8px 10px;background:#f1f5f9;color:#334155;font-size:12px}.league-movement-info{margin:2px 0 8px;padding:8px 10px;border-radius:10px;background:#f8fafc;border:1px solid #e2e8f0;font-size:12px;font-weight:900;text-align:center;color:#334155}.league-table-head,.league-row{display:grid;grid-template-columns:34px minmax(0,1fr) 58px 40px;gap:6px;align-items:center;padding:9px 8px}.league-table-head{font-size:11px;color:#64748b;font-weight:800;border-bottom:1px solid #e2e8f0}.league-row-eligibility{display:block;margin-top:4px;color:#92400e;font-size:10px;font-weight:700}.league-row{border-bottom:1px solid #f1f5f9;font-size:13px}.league-promotion-zone{background:#ecfdf5}.league-relegation-zone{background:#fef2f2}.league-promotion-boundary{border-bottom:2px solid #16a34a}.league-relegation-boundary{border-top:2px solid #dc2626}.league-championship-zone{background:#fffbeb}.league-me{outline:2px solid #0f172a;outline-offset:-2px;border-radius:8px}.league-rank,.league-performance,.league-rounds{text-align:center;font-weight:800}.league-table-foot{padding:9px 8px;font-size:12px;color:#64748b}.league-eligibility-note{margin-top:10px;padding:9px 10px;border-radius:10px;background:#fffbeb;color:#92400e;font-size:12px;font-weight:800}.league-other{margin:4px 0 12px}.league-other-title{font-weight:900;margin-bottom:8px}.league-chips{display:flex;gap:7px;flex-wrap:wrap;padding-bottom:3px}.league-group-chips{display:grid;grid-template-columns:1fr 1fr;gap:8px;margin:0 0 12px}.league-group-chip{display:flex;flex-direction:column;gap:5px;align-items:center;justify-content:center;padding:12px 6px;background:#f8fafc;color:#334155;border:1px solid #cbd5e1;border-radius:12px;min-width:0;text-align:center;font-size:12px}.league-group-chip small{font-size:11px}.league-group-active{background:#0f172a;color:#fff;border-color:#0f172a}html[data-theme=dark] .league-group-chip{background:#1e293b;color:#e2e8f0;border-color:#475569}html[data-theme=dark] .league-group-active{background:#1e40af;border-color:#60a5fa}.league-chip{flex:0 0 auto;padding:9px 10px;background:#f8fafc;border:1px solid #e2e8f0;color:#334155;display:flex;align-items:center;gap:5px}.league-chip small{background:#e2e8f0;border-radius:999px;padding:2px 5px}.league-chip-active{background:#0f172a;color:#fff}.league-chip-active small{background:#334155}.league-rules{padding:10px 2px}.league-rules p{font-size:13px;line-height:1.45}.league-empty{padding:18px;text-align:center;color:#64748b}.league-pending{line-height:1.55}.league-pending b{display:block;color:#0f172a;margin-bottom:5px}.league-preview-badge{font-size:10px;font-weight:900;padding:5px 7px;border-radius:999px;background:#fef3c7;color:#92400e}.league-preview-note{margin-top:10px;padding:10px;border-radius:10px;background:#eff6ff;color:#1e3a8a;font-size:12px;line-height:1.45;font-weight:700}`}

  async function mount(options={}){
    const sb=options.sb||root.sb,token=options.token||root.localStorage?.getItem('bizimSkorFriendToken');
    const summaryHost=options.summaryHost||root.document?.getElementById('personalLeagueSummary'),detailHost=options.detailHost||root.document?.getElementById('leagueSystemPanel');
    if(!sb||!token)return false;
    const [summaryResult,countResult]=await Promise.all([sb.rpc('get_my_league_summary',{p_token:token}),sb.rpc('get_league_counts',{p_token:token,p_split_groups:true})]);
    if(summaryResult.error)throw summaryResult.error;if(countResult.error)throw countResult.error;
    const summary=Array.isArray(summaryResult.data)?summaryResult.data[0]:summaryResult.data;
    if(!summary){
      const previewResult=await sb.rpc('get_league_initial_preview',{p_token:token});if(previewResult.error)throw previewResult.error;
      const preview=previewResult.data||[];if(!preview.length){if(detailHost)detailHost.innerHTML=renderArenaPending();return true}
      const counts={champions:0,elite:0,gold:0,silver:0,bronze:0,bronze_a:0,bronze_b:0};preview.forEach(row=>{if(Object.hasOwn(counts,row.league_code))counts[row.league_code]+=1});
      const me=preview.find(row=>row.is_me)||preview[0],ownCode=me.league_code||'bronze';
      if(summaryHost)summaryHost.innerHTML=renderPreviewSummary({...me,rank_in_league:me.league_rank,league_size:counts[ownCode]});if(!detailHost)return true;
      function loadPreviewLeague(code){const target=code||ownCode;detailHost.innerHTML=renderPreviewShell(target,preview.filter(row=>row.league_code===target),counts);detailHost.querySelectorAll?.('[data-league-code]').forEach(btn=>btn.addEventListener('click',()=>loadPreviewLeague(btn.dataset.leagueCode)))}
      loadPreviewLeague(ownCode);return true;
    }
    try{const final=arenaFinalRound(typeof allFixtures!=='undefined'?allFixtures:[],summary.starts_at);summary.final_super_round_started=!!final?.started;summary.last_super_week=final?.week}catch(_){}
    const seasonNode=root.document?.querySelector?.('#homeArenaSpotlight .home-arena-heading>span');if(seasonNode)seasonNode.textContent=seasonText(summary);
    const counts={champions:0,elite:0,gold:0,silver:0,bronze:0,bronze_a:0,bronze_b:0};(countResult.data||[]).forEach(row=>{if(Object.hasOwn(counts,row.league_code))counts[row.league_code]=Number(row.player_count)||0});
    if(summaryHost)summaryHost.innerHTML=renderLeagueSummary(summary);if(!detailHost)return true;
    let leagueRequest=0;
    async function loadLeague(code){const ownLeague=summary.league_code||'bronze',target=resolveLeague(code||ownLeague,ownLeague,counts);const request=++leagueRequest;const tableResult=await sb.rpc('get_league_table',{p_token:token,p_league_code:target});if(request!==leagueRequest)return false;if(tableResult.error)throw tableResult.error;const rows=tableResult.data||[];detailHost.innerHTML=renderLeagueShell({...summary,league_code:target,own_league_code:ownLeague},rows,counts);detailHost.querySelector('[data-league-rules]')?.addEventListener('click',()=>{const host=detailHost.querySelector('.league-rules-host');if(host)host.hidden=!host.hidden});detailHost.querySelectorAll('[data-league-code]').forEach(btn=>btn.addEventListener('click',()=>loadLeague(btn.dataset.leagueCode)));
      const doc=detailHost.ownerDocument||globalThis.document;
      const rules=globalThis.BizimSkorArenaSeason1Rules;
      rules?.correctRules?.(doc);
      rules?.annotateRows?.(rows,doc,summary.period_no);
      const logos=globalThis.BizimSkorSupportedTeamRankingLogos?.refresh?.(doc);
      logos?.catch?.(error=>console.warn('Arena team logos',error));
    }
    await loadLeague(summary.league_code||'bronze');return true;
  }

  return {seasonText,arenaFinalRound,esc,movementTargets,renderArenaPending,renderLeagueSummary,renderPreviewSummary,renderLeagueTable,renderLeagueRules,renderOtherLeagueChips,renderGroupChips,resolveLeague,renderLeagueShell,renderPreviewShell,css,mount};
});

