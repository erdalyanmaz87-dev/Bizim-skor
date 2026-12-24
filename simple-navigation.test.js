const assert=require('assert');
const nav=require('./simple-navigation.js');
const reopen=require('./prediction-status-reopen-fix.js');
assert.strictEqual(nav.isArchivedStatusCard({dataset:{finished:'true'}}),true);
assert.strictEqual(nav.isArchivedStatusCard({dataset:{finished:'false'}}),false);
assert.strictEqual(nav.isArchivedStatusCard({dataset:{}}),false);

assert.strictEqual(nav.canonicalTab('live'),'weeklyRankings');
assert.strictEqual(nav.canonicalTab('weeklyRankings'),'weeklyRankings');
assert.deepStrictEqual(nav.preferredTabNames('weeklyRankings'),['weeklyRankings','live']);
assert.strictEqual(nav.bottomTargetForTab('home'),'home');
assert.strictEqual(nav.bottomTargetForTab('pred'),'pred');
assert.strictEqual(nav.bottomTargetForTab('predictionStats'),'predictionStats');
assert.strictEqual(nav.bottomTargetForTab('championsRanking'),'menu');
assert.strictEqual(nav.bottomTargetForTab('chat'),'menu');
assert.deepStrictEqual(nav.predictionProgress([]),{complete:0,total:0,percent:0});
assert.deepStrictEqual(nav.predictionProgress([true,false,true,false,false]),{complete:2,total:5,percent:40});
assert.deepStrictEqual(reopen.panelVisualState(true),{transform:'translate(-50%, 0)',opacity:'1',visibility:'visible'});
assert.deepStrictEqual(reopen.panelVisualState(false),{transform:'translate(-50%, calc(100% + 100px))',opacity:'0',visibility:'hidden'});
assert.strictEqual(reopen.shouldResyncForClick('predictionStatus',''),true);
assert.strictEqual(reopen.shouldResyncForClick('menu','inviteChampion'),true);
assert.strictEqual(reopen.shouldResyncForClick('menu','support'),false);

const groups=nav.groupedItems(['arena','championsRanking','nationsRanking','general','live','resultsWeek','footballCenter','friendLeagues','history','predictionStats','rules','chat']);
assert.deepStrictEqual(groups.map(group=>group.title),['Sıralamalar','Futbol','Sosyal','Hesabım','Bilgi']);
assert.deepStrictEqual(groups[0].items.map(item=>item.tab),['arena','championsRanking','nationsRanking','general','weeklyRankings']);
assert.deepStrictEqual(groups[1].items.map(item=>item.label),['Fikstür','Futbol Merkezi']);
assert.strictEqual(groups.flatMap(group=>group.items).some(item=>item.tab==='sezu'),false);

const bottom=nav.bottomMarkup('home',{complete:2,total:5,percent:40});
assert.deepStrictEqual(
  [...bottom.matchAll(/data-simple-nav="([^"]+)"/g)].map(match=>match[1]),
  ['home','pred','predictionStatus','predictionStats','menu']
);
assert.match(nav.bottomMarkup('predictionStats'),/data-simple-nav="predictionStats"[^>]*aria-current="page"/);
assert.match(bottom,/data-simple-nav="home"[^>]*aria-current="page"/);
assert.match(bottom,/>Tahmin Yap</);
assert.match(bottom,/data-simple-nav="predictionStatus"/);
assert.match(bottom,/Tahmin Durumu/);
assert.match(bottom,/%40/);

const drawer=nav.drawerMarkup(groups,{loggedIn:true});
assert.match(drawer,/id="bsSimpleNavDrawer"/);
assert.match(drawer,/data-simple-nav-group="rankings"/);
assert.match(drawer,/Süper Lig Genel Sıralaması/);
assert.match(drawer,/data-simple-tab="predictionStats"[^>]*>.*Tahmin İstatistiklerim/);
assert.match(drawer,/data-simple-account="update"/);
assert.match(drawer,/data-simple-account="museum"/);
assert.match(drawer,/data-simple-account="logout"/);
assert.match(drawer,/data-simple-account="inviteChampion"/);
assert.match(drawer,/Ayın Davet Şampiyonu/);
assert.match(drawer,/data-simple-nav-group="info"/);
assert.match(drawer,/data-simple-account="support"/);
assert.match(drawer,/Bize Ulaşın/);

const guestDrawer=nav.drawerMarkup(groups,{loggedIn:false});
assert.match(guestDrawer,/data-simple-account="login"/);
assert.doesNotMatch(guestDrawer,/data-simple-account="logout"/);
assert.match(guestDrawer,/data-simple-nav-group="info"/);
assert.match(guestDrawer,/data-simple-account="support"/);
assert.match(guestDrawer,/Bize Ulaşın/);

console.log('simple-navigation ok');
