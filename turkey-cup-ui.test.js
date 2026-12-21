const test=require('node:test');const assert=require('node:assert/strict');const {points}=require('./turkey-cup-ui.js');
test('pilot scoring matches published examples and never affects ordinary scoring',()=>{
 for(const [h,a,p] of [[4,1,60],[3,1,48],[4,0,48],[3,0,43],[5,2,43],[2,1,38],[2,0,35],[1,1,15]])assert.equal(points(h,a,4,1),p);
 assert.equal(points(4,1,4,1,true),120);assert.equal(points(null,1,4,1),0);assert.equal(points(20,0,0,20),0);
 for(let a=0;a<=20;a++)for(let b=0;b<=20;b++){const p=points(a,b,4,1);assert.ok(p>=0&&p<=60);if(a!==4||b!==1)assert.ok(p<60)}
});
