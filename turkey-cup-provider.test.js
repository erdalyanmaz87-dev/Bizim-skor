const test=require('node:test');const assert=require('node:assert/strict');
test('cup regulation-time scoring excludes ET/pens without modifying ordinary normalization',async()=>{
 const {normalizeTurkeyCupFixture:n,normalizeSoccersFixture:orig}=await import('./supabase/functions/live-score-sync/soccersapi.mjs');
 assert.equal(n({id:5,status:31,scores:{home_score:5,away_score:4,ft_score:'1-1'}}).home_score,1);
 assert.equal(n({id:5,status:12,scores:{home_score:2,away_score:1,ft_score:'1-1'}}).away_score,1);
 assert.equal(n({id:5,status:31,scores:{home_score:5,away_score:4}}),null);
 assert.equal(n({id:5,status:3,scores:{home_score:2,away_score:0}}).home_score,2);
 assert.equal(orig({id:5,status:31,scores:{home_score:5,away_score:4,ft_score:'1-1'}}),null);
});
