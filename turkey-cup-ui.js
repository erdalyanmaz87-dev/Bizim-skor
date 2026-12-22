(function(root){
'use strict';
const season='2026/27';
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
function points(ph,pa,rh,ra,opportunity=false){
 if([ph,pa,rh,ra].some(v=>!Number.isInteger(v)||v<0))return 0;
 const s=Math.abs(ph-rh)+Math.abs(pa-ra),f=Math.abs((ph-pa)-(rh-ra));
 const k=Math.sign(ph-pa)===Math.sign(rh-ra)?1:0.5;
 return Math.round(60*0.85**s*0.94**f*k)*(opportunity?2:1);
}
function roundStatus(data,now=Date.now()){
 const fixtures=data?.fixtures||[];
 if(!fixtures.length||fixtures.every(f=>f.real_home!=null&&f.real_away!=null))return null;
 const hasPrediction=f=>f.predicted_home!=null&&f.predicted_away!=null;
 const saved=fixtures.filter(hasPrediction).length,complete=saved===fixtures.length;
 const open=fixtures.filter(f=>!f.locked&&Date.parse(f.kickoff)>now);
 const next=(complete?open:open.filter(f=>!hasPrediction(f)));
 const deadlines=(next.length?next:open.length?open:fixtures).map(f=>Date.parse(f.kickoff)).filter(Number.isFinite);
 const deadline=deadlines.length?new Date(Math.min(...deadlines)).toISOString():null;
 return {week:Number(data.week),complete,deadline,saved,total:fixtures.length};
}
function roundHasLive(data,now=Date.now()){
 return (data?.fixtures||[]).some(f=>f.real_home==null&&f.real_away==null&&Date.parse(f.kickoff)<=now&&['1H','HT','2H'].includes(f.live_status)&&Number.isInteger(f.live_home)&&Number.isInteger(f.live_away)&&f.live_home>=0&&f.live_home<=20&&f.live_away>=0&&f.live_away<=20);
}
function playerLink(name){return '<button type="button" class="tc-player-link" data-tc-player="'+esc(name)+'" aria-label="'+esc(name)+' oyuncu detayını aç">'+esc(name)+'</button>'}
function playerDetailMarkup(data){
 const rank=data.ranking||{},general=data.week==null,rows=data.matches||[];
 let lastWeek=null;
 const list=rows.map(m=>{
  const heading=general&&m.week!==lastWeek?'<h3 class="tcp-round">'+Number(m.week)+'. Tur</h3>':'';lastWeek=m.week;
  const predicted=m.predicted_home==null||m.predicted_away==null?'Tahmin yok':Number(m.predicted_home)+'–'+Number(m.predicted_away)+(m.robot_applied?' 🤖':'');
  const score=m.score_home==null||m.score_away==null?'—':Number(m.score_home)+'–'+Number(m.score_away);
  const status=m.status==='live'?'🔴 Canlı':m.status==='finished'?'90 dk sonucu':'Skor bekleniyor';
  const point=m.points==null?'': '<b class="tcp-points">'+(m.status==='live'?'Geçici ':'')+'+'+Number(m.points)+' puan</b>';
  return heading+'<article class="tcp-match"><div class="tcp-meta"><span>'+status+'</span>'+(m.opportunity?'<span>★ Fırsat ×2</span>':'')+'</div><div class="tcp-teams"><span>'+esc(m.home_team)+'</span><b>'+score+'</b><span>'+esc(m.away_team)+'</span></div><div class="tcp-meta"><span>Tahmin: <strong>'+predicted+'</strong></span>'+point+'</div></article>';
 }).join('');
 return '<div class="tcp-stats"><div><span>Sıra</span><b>'+(rank.rank==null?'—':Number(rank.rank)+'.')+'</b></div><div><span>'+(general?'Kesinleşen puan':'Tur puanı')+'</span><b>'+Number(rank.points||0)+'</b></div><div><span>Tam skor</span><b>'+Number(rank.exact||0)+'</b></div></div><p class="tcp-note">'+(general?'Canlı maç puanları genel toplama dahil değildir. ':'Canlı puanlar geçicidir. ')+'Başlamamış maçların tahminleri gizlidir.</p>'+(list||'<p>Henüz başlayan maç bulunmuyor.</p>');
}
if(typeof module==='object'&&module.exports){module.exports={points,roundStatus,roundHasLive,playerLink,playerDetailMarkup};return}
const doc=root.document;if(!doc)return;
let dlg,state,week=null,mode='predictions',dirty=false,request=0,canManage=false,saving=false;
let playerDlg,playerContext=null,playerRequest=0,playerSignature=null,playerPending=false;
const hasPrediction=f=>f.predicted_home!=null&&f.predicted_away!=null;
const fixtureLocked=f=>f.locked||Date.parse(f.kickoff)<=Date.now();
const token=()=>root.localStorage.getItem('bizimSkorFriendToken');
function client(){return root.sb||(typeof sb!=='undefined'?sb:null)}
async function rpc(name,args){
 const t=token();if(!t)throw new Error('Türkiye Kupası için oyuncu hesabınla giriş yapmalısın.');
 const c=client();if(!c)throw new Error('Bağlantı hazırlanıyor. Biraz sonra tekrar dene.');
 const r=await c.rpc(name,{p_token:t,...args});if(r.error)throw Error(r.error.message);return r.data;
}
let statusCache=null,statusFlight=null,statusGeneration=0;
function invalidateStatuses(){statusGeneration++;statusCache=null;statusFlight=null}
async function getStatuses(){
 const owner=token();if(!owner){invalidateStatuses();return []}
 if(statusCache?.owner===owner&&Date.now()-statusCache.time<15000)return statusCache.rows;
 if(statusFlight?.owner===owner)return statusFlight.promise;
 const version=++statusGeneration;
 const promise=(async()=>{
  try{
   const latest=await rpc('turkey_cup_state',{p_season:season,p_week:null});
   if(version!==statusGeneration||token()!==owner)return [];
   const previous=(latest.weeks||[]).filter(w=>Number(w)!==Number(latest.week));
   const rest=await Promise.all(previous.map(w=>rpc('turkey_cup_state',{p_season:season,p_week:Number(w)}).catch(()=>null)));
   if(version!==statusGeneration||token()!==owner)return [];
   const rows=[latest,...rest].map(d=>roundStatus(d)).filter(Boolean);
   statusCache={owner,time:Date.now(),rows};return rows;
  }catch(e){return token()===owner&&statusCache?.owner===owner?statusCache.rows:[]}
  finally{if(version===statusGeneration)statusFlight=null}
 })();
 statusFlight={owner,promise};return promise;
}
function addEntry(host,kind){
 if(!host||host.querySelector(':scope > [data-tc-open]'))return;
 const b=doc.createElement('button');b.type='button';b.dataset.tcOpen=kind;
 b.className=host.matches('[data-simple-nav-group]')?'bs-simple-row':'tc-entry';
 if(b.className==='bs-simple-row')b.innerHTML='<span aria-hidden="true">🏆</span><b>Türkiye Kupası Genel Sıralaması</b><span class="bs-simple-chevron">›</span>';
 else b.textContent=kind==='ranking'?'🏆 Türkiye Kupası Genel Sıralaması':'🏆 Türkiye Kupası • 5. Tur';
 host.appendChild(b);
}
function entries(){
 // Keep the standard competitions unchanged; add a standalone entry to their screens.
 addEntry(doc.getElementById('pred')?.querySelector('.c'),'predictions');
 addEntry(doc.getElementById('general')?.querySelector('.c'),'ranking');
 addEntry(doc.querySelector('[data-simple-nav-group="rankings"]'),'ranking');
 const sheet=doc.getElementById('bsPredictionCompetitionNav');
 if(sheet&&!sheet.querySelector('[data-tc-open]')){
  const b=doc.createElement('button');b.type='button';b.dataset.tcOpen='predictions';b.innerHTML='<span>🏆</span><b>Türkiye Kupası</b>';sheet.appendChild(b);
 }
}
function ensure(){
 if(dlg)return;
 const style=doc.createElement('style');style.textContent=`
 .tc-entry{display:block;width:100%;margin:12px 0 0;border:1px solid #b91c1c;border-radius:12px;padding:12px;background:#991b1b;color:#fff;font-weight:800;cursor:pointer}
 #tc-dialog{box-sizing:border-box;max-width:670px;width:calc(100% - 20px);max-height:90dvh;overflow:auto;margin:auto;padding:0;border:1px solid #d6dae3;border-radius:20px;background:#fff;color:#172033;box-shadow:0 18px 70px #0005;z-index:10003}
 #tc-dialog::backdrop{background:#0f172acc}#tc-dialog *{box-sizing:border-box}#tc-dialog header{position:sticky;top:0;z-index:2;background:#991b1b;color:white;display:flex;align-items:center;justify-content:space-between;padding:15px 18px;gap:12px}
 #tc-dialog header h2{margin:0;font-size:20px;color:white}#tc-dialog header small{color:#fee2e2}#tc-dialog button{cursor:pointer;font-weight:750}#tc-dialog [data-tc-close]{background:#ffffff20;color:white;border:1px solid #ffffff60;border-radius:9px;padding:8px;font-size:20px}
 #tc-dialog .tc-body{padding:14px}#tc-dialog .tc-tabs{display:grid;grid-template-columns:repeat(3,1fr);gap:6px;margin-bottom:12px}#tc-dialog .tc-tabs button{border:1px solid #aab4c4;border-radius:10px;background:transparent;color:inherit;padding:9px 5px;font-size:12px}#tc-dialog .tc-tabs button[aria-selected=true]{background:#991b1b;border-color:#991b1b;color:white}
 #tc-dialog .tc-notice{font-size:13px;line-height:1.5;padding:10px 12px;background:#fee2e2;color:#7f1d1d;border-radius:12px;margin:10px 0}#tc-dialog .tc-date{margin:14px 0 7px;font-size:14px;font-weight:800}#tc-dialog .tc-match{border:1px solid #cbd5e1;border-radius:12px;margin-bottom:8px;padding:10px;display:grid;gap:7px}
 #tc-dialog .tc-match-top{display:flex;justify-content:space-between;gap:6px;align-items:center;font-size:12px;color:inherit;opacity:.9}#tc-dialog .tc-opportunity{color:#b91c1c;font-weight:900}#tc-dialog .tc-teams{display:grid;grid-template-columns:minmax(0,1fr) 92px minmax(0,1fr);gap:5px;align-items:center;font-weight:800;font-size:14px}#tc-dialog .tc-teams>span:last-child{text-align:right}
 #tc-dialog .tc-inputs{display:flex;gap:3px;align-items:center;justify-content:center}#tc-dialog input{width:39px;min-width:0;min-height:42px;text-align:center;font-size:17px;border:1px solid #94a3b8;border-radius:8px;background:transparent;color:inherit;padding:4px}#tc-dialog .tc-bot{border:1px solid #64748b;color:inherit;background:transparent;border-radius:9px;padding:6px 10px;justify-self:end;font-size:12px}#tc-dialog .tc-save{display:block;width:100%;padding:14px;background:#991b1b;color:white;border:0;border-radius:12px;margin:12px 0}#tc-dialog button:disabled{opacity:.5;cursor:not-allowed}#tc-dialog [hidden]{display:none!important}#tc-dialog .tc-actions{display:flex;gap:8px;align-items:center;justify-content:space-between;flex-wrap:wrap}#tc-dialog .tc-saved-label{background:#dcfce7;color:#166534;border-radius:8px;padding:5px 9px;font-size:12px;font-weight:800}#tc-dialog .tc-match[data-saved=true] input:disabled{border-color:#16a34a;background:#dcfce7;color:#166534;opacity:1;-webkit-text-fill-color:#166534}#tc-dialog .tc-edit{border:1px solid #64748b;color:inherit;background:transparent;border-radius:9px;padding:6px 10px;font-size:12px}#tc-dialog .tc-status{margin-top:8px;font-size:13px;min-height:18px}#tc-dialog .tc-err{color:#b91c1c;font-weight:700}
 #tc-dialog .tc-player-link{font:inherit;font-weight:800;color:#1454a3;background:none;border:0;padding:5px 0;min-height:30px;text-align:left;text-decoration:underline;text-decoration-style:dotted;text-underline-offset:3px}
 html[data-theme=dark] #tc-dialog .tc-player-link{color:#93c5fd}
 #tc-player-dialog{box-sizing:border-box;width:min(560px,calc(100% - 20px));max-height:88dvh;border:1px solid #cbd5e1;border-radius:20px;padding:0;margin:auto;background:#f8fafc;color:#172033;overflow:auto}
 #tc-player-dialog::backdrop{background:#0f172ab3}#tc-player-dialog *{box-sizing:border-box}
 #tc-player-dialog header{position:sticky;top:0;z-index:1;background:#991b1b;color:#fff;padding:14px 16px;display:flex;align-items:center;justify-content:space-between;gap:12px}
 #tc-player-dialog h2{font-size:22px;margin:4px 0 0;color:#fff}#tc-player-dialog header small{color:#fee2e2}
 #tc-player-dialog button{border:1px solid #ffffff60;background:#ffffff20;color:white;border-radius:9px;font-size:24px;padding:4px 12px;cursor:pointer}
 .tcp-body{padding:14px}.tcp-stats{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}.tcp-stats>div{padding:10px 4px;text-align:center;border:1px solid #cbd5e1;border-radius:12px;background:#fff}.tcp-stats span,.tcp-note,.tcp-meta{font-size:12px}.tcp-stats b{display:block;font-size:22px;margin-top:4px}.tcp-note{color:#64748b;line-height:1.4}.tcp-match{padding:12px 0;border-top:1px solid #cbd5e1;display:grid;gap:8px}.tcp-teams{display:grid;grid-template-columns:minmax(0,1fr) auto minmax(0,1fr);gap:8px;align-items:center;font-weight:750}.tcp-teams span:last-child{text-align:right}.tcp-meta{display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap}.tcp-points{color:#166534}.tcp-round{font-size:15px;margin:14px 0 4px}.tcp-status{font-size:12px;color:#b91c1c}
 html[data-theme=dark] #tc-player-dialog{background:#111827;color:#e5e7eb}html[data-theme=dark] #tc-player-dialog .tcp-stats>div{background:#1e293b;border-color:#475569}html[data-theme=dark] #tc-player-dialog .tcp-note{color:#cbd5e1}html[data-theme=dark] #tc-player-dialog .tcp-points{color:#86efac}html[data-theme=dark] #tc-player-dialog .tcp-status{color:#fca5a5}
 #tc-dialog table{width:100%;border-collapse:collapse;font-size:13px}#tc-dialog th,#tc-dialog td{padding:10px 5px;border-bottom:1px solid #cbd5e1;text-align:left}#tc-dialog td:last-child,#tc-dialog th:last-child{text-align:right}#tc-dialog .tc-me{font-weight:900;background:#fee2e2;color:#7f1d1d}#tc-dialog select{width:auto;max-width:100%;background:transparent;color:inherit;border:1px solid #94a3b8;border-radius:8px;padding:8px}#tc-dialog summary{font-weight:800;cursor:pointer}
 html[data-theme=dark] #tc-dialog{background:#111827;color:#e5e7eb;border-color:#475569}html[data-theme=dark] #tc-dialog .tc-match{border-color:#475569}html[data-theme=dark] #tc-dialog .tc-opportunity{color:#fca5a5}html[data-theme=dark] #tc-dialog select option{background:#111827}
 @media(max-width:400px){#tc-dialog .tc-teams{font-size:12px}#tc-dialog .tc-body{padding:10px}#tc-dialog .tc-tabs button{font-size:11px}}
 `;doc.head.appendChild(style);
 dlg=doc.createElement('dialog');dlg.id='tc-dialog';dlg.setAttribute('aria-labelledby','tc-title');
 dlg.innerHTML='<header><div><small>2026/2027 • YENİ PUAN SİSTEMİYLE</small><h2 id="tc-title">Türkiye Kupası</h2></div><button type="button" data-tc-close aria-label="Kapat">×</button></header><div class="tc-body"><div class="tc-tabs" role="tablist"><button type="button" data-tc-mode="predictions">Tahminler</button><button type="button" data-tc-mode="round">Tur Sıralaması</button><button type="button" data-tc-mode="ranking">Genel Sıralama</button></div><div id="tc-round"></div><div id="tc-content"></div><div class="tc-status" role="status" aria-live="polite"></div></div>';
 doc.body.appendChild(dlg);
 dlg.addEventListener('click',async e=>{
 const b=e.target.closest('button');if(!b||saving)return;
 if(b.hasAttribute('data-tc-close')){if(!dirty||root.confirm('Kaydedilmemiş tahminlerin var. Çıkılsın mı?'))dlg.close();return}
 if(b.dataset.tcPlayer){openPlayer(b.dataset.tcPlayer,mode==='round'?week:null);return}
 if(b.dataset.tcMode){if(dirty&&!root.confirm('Kaydedilmemiş tahminler silinsin mi?'))return;dirty=false;mode=b.dataset.tcMode;await load();return}
 if(b.dataset.tcEdit){edit(b);return}
 if(b.dataset.tcBot){await bot(b);return}
 if(b.dataset.tcResult){await manualResult(b);return}
 if(b.id==='tc-save')await save(b);
 });
 dlg.addEventListener('input',e=>{if(e.target.matches('.tc-inputs input')){dirty=true;const row=e.target.closest('.tc-match');if(row)row.dataset.robot='false'}});
 dlg.addEventListener('cancel',e=>{if(saving||(dirty&&!root.confirm('Kaydedilmemiş tahminlerin var. Çıkılsın mı?')))e.preventDefault()});
 dlg.addEventListener('close',()=>{if(playerDlg?.open)playerDlg.close();dirty=false;request++;state=null;dlg.querySelector('#tc-content').innerHTML=''});
 dlg.addEventListener('change',async e=>{if(e.target.id!=='tc-week')return;if(saving){e.target.value=week;return}if(dirty&&!root.confirm('Kaydedilmemiş tahminler silinsin mi?')){e.target.value=week;return}dirty=false;week=Number(e.target.value);await load()});
}
function status(message,error=false){const el=dlg.querySelector('.tc-status');el.textContent=message;el.classList.toggle('tc-err',error)}
function modeButtons(){dlg.querySelectorAll('[data-tc-mode]').forEach(b=>b.setAttribute('aria-selected',String(b.dataset.tcMode===mode)))}
function dateText(f){return new Intl.DateTimeFormat('tr-TR',{dateStyle:'full',timeZone:'Europe/Istanbul'}).format(new Date(f.kickoff))}
function timeText(f){return new Intl.DateTimeFormat('tr-TR',{hour:'2-digit',minute:'2-digit',timeZone:'Europe/Istanbul'}).format(new Date(f.kickoff))}
function scoreText(f){if(f.real_home!=null&&f.real_away!=null)return '90 dk: '+f.real_home+'–'+f.real_away+' · '+f.points+' puan';if(f.live_home!=null&&f.live_away!=null)return 'Canlı: '+f.live_home+'–'+f.live_away;if(fixtureLocked(f))return 'Tahmin kapalı · sonuç bekleniyor';return 'Tahmine açık'}
function render(){
 const body=dlg.querySelector('#tc-content');modeButtons();
 dlg.querySelector('#tc-round').innerHTML=mode==='ranking'?'':'<label for="tc-week">Tur seçimi </label><select id="tc-week">'+(state.weeks||[]).map(w=>'<option value="'+Number(w)+'"'+(Number(w)===Number(week)?' selected':'')+'>'+Number(w)+'. Tur</option>').join('')+'</select>';
 if(mode!=='predictions'){
  const rows=mode==='round'?state.round_ranking:state.ranking;
  const notice=mode==='round'?(roundHasLive(state)?'🔴 Canlı: Puanlar geçici olup girilen canlı skorlara göre güncellenir.':'Canlı skorlar girildikçe tur puanları güncellenir.'):'Yalnızca kesinleşen 90 dakika sonuçları genel sıralamaya yansır.';
  body.innerHTML='<p class="tc-notice">'+notice+'</p><h3>'+ (mode==='round'?week+'. Tur':'Sezon Genel')+' Sıralaması</h3>'+(rows?.length?'<table><thead><tr><th>Sıra</th><th>Oyuncu</th><th>Tam</th><th>Puan</th></tr></thead><tbody>'+rows.map(r=>'<tr'+(r.player_name===state.player_name?' class="tc-me"':'')+'><td>'+Number(r.rank)+'</td><td>'+playerLink(r.player_name)+'</td><td>'+Number(r.exact)+'</td><td><b>'+Number(r.points)+'</b></td></tr>').join('')+'</tbody></table>':'<p>Henüz tahmin girilmedi.</p>');return;
 }
 let previous='';body.innerHTML='<details class="tc-notice"><summary>BizimSkor 60 • Dinamik Puanlama</summary><p>Tam skor 60 puan. Her gol sapmasında kalan puan %15, her gol farkı sapmasında %6 azalır. Maç sonucu yanlışsa kalan puan yarıya iner. En yakın tam sayıya yuvarlanır. Fırsat maçında iki katı; eksi puan yok. Esas skor 90 dakikadır.</p></details><p>SkorBot kalan öneri hakkı: <b id="tc-bot-left">'+Number(state.bot_remaining)+'</b></p>'+state.fixtures.map(f=>{
 const date=dateText(f),heading=date===previous?'':'<h3 class="tc-date">'+esc(date)+'</h3>';previous=date;
 const locked=fixtureLocked(f),saved=hasPrediction(f);
 const disabled=locked||saved?' disabled':'';
 const inputs='<div class="tc-inputs"><input aria-label="'+esc(f.home_team)+' gol tahmini" data-tc-home type="number" min="0" max="20" inputmode="numeric" value="'+(f.predicted_home??'')+'"'+disabled+'>–<input aria-label="'+esc(f.away_team)+' gol tahmini" data-tc-away type="number" min="0" max="20" inputmode="numeric" value="'+(f.predicted_away??'')+'"'+disabled+'></div>';
 return heading+'<article class="tc-match" data-fixture="'+Number(f.id)+'" data-robot="'+Boolean(f.robot_applied)+'" data-saved="'+saved+'"><div class="tc-match-top"><span>'+esc(timeText(f))+' · '+esc(scoreText(f))+'</span>'+(f.opportunity?'<span class="tc-opportunity">★ Fırsat ×2</span>':'')+'</div><div class="tc-teams"><span>'+esc(f.home_team)+'</span>'+inputs+'<span>'+esc(f.away_team)+'</span></div>'+('<div class="tc-actions">'+(saved?'<span class="tc-saved-label">✓ Kaydedildi</span>':'')+(!locked?((saved?'<button class="tc-edit" type="button" data-tc-edit="'+Number(f.id)+'">✏️ Düzenle</button>':'')+'<button class="tc-bot" type="button" data-tc-bot="'+Number(f.id)+'"'+(saved?' hidden':'')+'>🤖 SkorBot önerisi</button>'):'')+'</div>')+(canManage&&Date.now()>=Date.parse(f.kickoff)+90*60000?'<button class="tc-bot" type="button" data-tc-result="'+Number(f.id)+'">Yönetici: 90 dk sonucu</button>':'')+'</article>'
 }).join('')+(state.fixtures.some(f=>!fixtureLocked(f))?'<button type="button" id="tc-save" class="tc-save"'+(state.fixtures.some(f=>!fixtureLocked(f)&&!hasPrediction(f))?'':' hidden')+'>Tahminlerimi Kaydet</button>':'');
}
function ensurePlayerDialog(){
 if(playerDlg)return;
 playerDlg=doc.createElement('dialog');playerDlg.id='tc-player-dialog';playerDlg.setAttribute('aria-labelledby','tcp-title');
 playerDlg.innerHTML='<header><div><small id="tcp-scope">Türkiye Kupası</small><h2 id="tcp-title"></h2></div><button type="button" data-tcp-close aria-label="Oyuncu detayını kapat">×</button></header><div class="tcp-body"><div id="tcp-content"></div><p class="tcp-status" role="status"></p></div>';
 doc.body.appendChild(playerDlg);
 playerDlg.querySelector('[data-tcp-close]').addEventListener('click',()=>playerDlg.close());
 playerDlg.addEventListener('close',()=>{playerRequest++;playerContext=null;playerSignature=null;playerPending=false;playerDlg.querySelector('#tcp-content').innerHTML=''});
}
async function refreshPlayer(silent=false){
 if(!playerDlg?.open||!playerContext||playerPending)return;
 const context=playerContext,sequence=++playerRequest;playerPending=true;
 const content=playerDlg.querySelector('#tcp-content'),statusEl=playerDlg.querySelector('.tcp-status');
 statusEl.textContent='';if(!silent)content.textContent='Yükleniyor…';
 try{
  const data=await rpc('turkey_cup_player_profile',{p_player_name:context.name,p_season:season,p_week:context.week});
  if(sequence!==playerRequest||!playerDlg.open||context!==playerContext||context.owner!==token())return;
  const signature=JSON.stringify(data);if(signature!==playerSignature){content.innerHTML=playerDetailMarkup(data);playerSignature=signature}
 }catch(e){if(sequence===playerRequest&&playerDlg.open){if(!silent)content.textContent='';statusEl.textContent=silent?'Güncellenemedi; son alınan bilgiler gösteriliyor.':e.message}}
 finally{if(sequence===playerRequest)playerPending=false}
}
function openPlayer(name,selectedWeek){
 ensurePlayerDialog();playerRequest++;playerPending=false;playerSignature=null;playerContext={name,week:selectedWeek==null?null:Number(selectedWeek),owner:token()};
 playerDlg.querySelector('#tcp-title').textContent=name;
 playerDlg.querySelector('#tcp-scope').textContent='Türkiye Kupası • '+(selectedWeek==null?'Genel Sıralama':Number(selectedWeek)+'. Tur');
 if(!playerDlg.open)playerDlg.showModal();refreshPlayer();
}
async function load(silent=false){
 const sequence=++request;status('');modeButtons();if(!silent)dlg.querySelector('#tc-content').textContent='Yükleniyor…';
 try{const data=await rpc('turkey_cup_state',{p_season:season,p_week:week});if(sequence!==request||!dlg.open)return false;
 const changed=JSON.stringify(state)!==JSON.stringify(data);state=data;week=state.week;if(!silent||changed)render();return true}
 catch(e){if(sequence===request&&dlg.open){if(!silent)dlg.querySelector('#tc-content').textContent='';status(silent?'Güncellenemedi; son alınan sıralama gösteriliyor.':e.message,true)}return false}
}
function edit(b){
 const fixture=state?.fixtures.find(f=>Number(f.id)===Number(b.dataset.tcEdit));if(!fixture||fixtureLocked(fixture)){status('Bu maçın tahmin süresi doldu.',true);return}
 const row=b.closest('.tc-match');row.dataset.saved='false';row.querySelector('.tc-saved-label').hidden=true;b.hidden=true;
 row.querySelectorAll('.tc-inputs input').forEach(input=>input.disabled=false);row.querySelector('[data-tc-bot]').hidden=false;dlg.querySelector('#tc-save').hidden=false;dirty=true;status('');row.querySelector('[data-tc-home]').focus();
}
async function bot(b){
 const fixture=state?.fixtures.find(f=>Number(f.id)===Number(b.dataset.tcBot));if(!fixture||fixtureLocked(fixture)){status('Bu maçın tahmin süresi doldu.',true);return}
 b.disabled=true;status('');
 try{const r=await rpc('turkey_cup_bot_suggestion',{p_fixture_id:Number(b.dataset.tcBot)});if(!dlg.open)return;const row=b.closest('.tc-match');if(!row.isConnected||saving||row.dataset.saved==='true'||fixtureLocked(fixture))return;row.querySelector('[data-tc-home]').value=r.home_score;row.querySelector('[data-tc-away]').value=r.away_score;row.dataset.robot='true';dlg.querySelector('#tc-bot-left').textContent=r.remaining;dirty=true;status('SkorBot önerisi uygulandı. Tahminlerini kaydetmeyi unutma.')}
 catch(e){status(e.message,true)}finally{b.disabled=false}
}
async function save(b){
 if(dlg.querySelector('[data-tc-bot]:disabled:not([hidden])')){status('SkorBot önerisinin tamamlanmasını bekle.',true);return}
 const rows=[];
 for(const row of dlg.querySelectorAll('.tc-match')){
  const h=row.querySelector('[data-tc-home]'),a=row.querySelector('[data-tc-away]');if(h.disabled)continue;
  const fixture=state.fixtures.find(f=>Number(f.id)===Number(row.dataset.fixture));
  if(!fixture||fixtureLocked(fixture)){if(h.value!==''||a.value!==''){status('Tahmin süresi dolan maçlar var. Güncel turu yeniden açıp kalan maçları kaydet.',true);return}continue}
  if(h.value===''&&a.value==='')continue;
  if(h.value===''||a.value===''||!h.checkValidity()||!a.checkValidity()){status('Her tahmin için iki gol sayısını 0–20 arasında gir.',true);return}
  rows.push({fixture_id:Number(row.dataset.fixture),home_score:Number(h.value),away_score:Number(a.value),robot_applied:row.dataset.robot==='true'});
 }
 if(!rows.length){status('Önce en az bir maç tahmini gir.',true);return}
 saving=true;const editableControls=[...dlg.querySelectorAll('input:not(:disabled), button:not(:disabled), select:not(:disabled)')];editableControls.forEach(el=>el.disabled=true);status('Kaydediliyor…');
 try{const count=await rpc('turkey_cup_save_predictions',{p_season:season,p_week:week,p_predictions:rows});dirty=false;invalidateStatuses();root.BizimSkorPredictionWeekCards?.refresh?.();const loaded=await load();status(loaded?count+' tahmin kaydedildi.':'Tahminler kaydedildi. Güncel liste yüklenemedi; turu yeniden aç.',!loaded)}
 catch(e){status(e.message,true)}finally{saving=false;editableControls.forEach(el=>{if(el.isConnected)el.disabled=false})}
}
async function manualResult(b){
 const fixture=state.fixtures.find(f=>Number(f.id)===Number(b.dataset.tcResult));if(!fixture)return;
 const input=root.prompt(fixture.home_team+' – '+fixture.away_team+' resmî 90 dakika skorunu (uzatma ve penaltı hariç) gir:',fixture.real_home==null?'':fixture.real_home+'-'+fixture.real_away);
 if(input==null)return;const m=input.match(/^\s*(\d{1,2})\s*[-:]\s*(\d{1,2})\s*$/);
 if(!m||Number(m[1])>20||Number(m[2])>20){status('Skoru 0–20 arasında, 2-1 biçiminde yaz.',true);return}
 if(!root.confirm('Doğrulanmış 90 dakika sonucu '+m[1]+'-'+m[2]+' olarak işlenecek. Onaylıyor musun?'))return;
 b.disabled=true;try{await rpc('turkey_cup_set_result',{p_fixture_id:Number(b.dataset.tcResult),p_home:Number(m[1]),p_away:Number(m[2])});await load();status('90 dakika sonucu kaydedildi.')}catch(e){status(e.message,true);b.disabled=false}
}
async function open(kind,preferredWeek=null){
 if(saving)return;
 ensure();root.BizimSkorSimpleNavigation?.closeDrawer?.(doc);mode=kind==='ranking'?'ranking':'predictions';week=preferredWeek==null?null:Number(preferredWeek);dirty=false;if(!dlg.open)dlg.showModal();canManage=false;try{canManage=await rpc('turkey_cup_can_manage',{})===true}catch(_){}await load()
}
doc.addEventListener('click',e=>{const b=e.target.closest('[data-tc-open]');if(b){e.preventDefault();open(b.dataset.tcOpen)}});
function mount(){entries();let pending=false;new MutationObserver(()=>{if(pending)return;pending=true;root.requestAnimationFrame(()=>{pending=false;entries()})}).observe(doc.body,{childList:true,subtree:true})}
if(doc.readyState==='loading')doc.addEventListener('DOMContentLoaded',mount,{once:true});else mount();
let refreshTick=0;
setInterval(()=>{if(playerDlg?.open&&doc.visibilityState!=='hidden'){if(playerContext?.owner!==token())playerDlg.close();else refreshPlayer(true)}refreshTick++;if(dlg?.open&&!dirty&&!saving&&doc.visibilityState!=='hidden'){if(mode!=='predictions'&&state)load(true);else if(refreshTick%2===0)load()}},30000);
root.BizimSkorTurkeyCup={points,open,getStatuses};
root.BizimSkorPredictionWeekCards?.refresh?.();
})(typeof globalThis==='object'?globalThis:this);

