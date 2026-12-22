const test=require('node:test');const assert=require('node:assert/strict');const {points}=require('./turkey-cup-ui.js');
test('pilot scoring matches published examples and never affects ordinary scoring',()=>{
 for(const [h,a,p] of [[4,1,60],[3,1,48],[4,0,48],[3,0,43],[5,2,43],[2,1,38],[2,0,35],[1,1,15]])assert.equal(points(h,a,4,1),p);
 assert.equal(points(4,1,4,1,true),120);assert.equal(points(null,1,4,1),0);assert.equal(points(20,0,0,20),0);
 for(let a=0;a<=20;a++)for(let b=0;b<=20;b++){const p=points(a,b,4,1);assert.ok(p>=0&&p<=60);if(a!==4||b!==1)assert.ok(p<60)}
});

test('round live indicator requires a started match with valid provisional scores and no official result',()=>{
 const now=Date.parse('2026-12-22T12:30:00Z'),base={kickoff:'2026-12-22T12:00:00Z',live_status:'1H',live_home:0,live_away:0,real_home:null,real_away:null};
 const has=(f)=>require('./turkey-cup-ui.js').roundHasLive({fixtures:[f]},now);
 assert.equal(has(base),true);
 assert.equal(has({...base,live_status:'HT'}),true);
 assert.equal(has({...base,live_status:'FT'}),false);
 assert.equal(has({...base,live_home:null}),false);
 assert.equal(has({...base,real_home:1,real_away:0}),false);
 assert.equal(has({...base,kickoff:'2026-12-22T13:00:00Z'}),false);
});

test('cup ranking player links escape names and show details scoped to the view',()=>{
 const {playerLink,playerDetailMarkup}=require('./turkey-cup-ui.js');
 assert.match(playerLink('A < B'),/data-tc-player="A &lt; B"/);
 const row={home_team:'Ev <',away_team:'Konuk',week:5,predicted_home:2,predicted_away:1,score_home:0,score_away:0,status:'live',points:24,opportunity:true};
 const data={player_name:'A',week:5,ranking:{rank:3,points:24,exact:0},matches:[row]};
 const markup=playerDetailMarkup(data);
 assert.match(markup,/2–1/);assert.match(markup,/0–0/);assert.match(markup,/Geçici \+24 puan/);assert.match(markup,/Ev &lt;/);
 const general=playerDetailMarkup({...data,week:null,ranking:{rank:1,points:0,exact:0}});
 assert.match(general,/Canlı maç puanları genel toplama dahil değildir/);assert.match(general,/5\. Tur/);
 assert.match(playerDetailMarkup({...data,matches:[]}),/Henüz başlayan maç bulunmuyor/);
});
