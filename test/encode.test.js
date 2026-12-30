// SPDX-License-Identifier: GPL-3.0-only
const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const {bitmap, cursor, ani} = require('../src/encode');

test('bottom-up BGRA and DWORD-padded alpha mask', () => {
  const src = Buffer.from([1,2,3,255, 4,5,6,255, 7,8,9,0, 10,11,12,128]);
  const buf = bitmap(2,src);
  assert.equal(buf.readUInt32LE(8),4);
  assert.deepEqual([...buf.subarray(40,48)],[0,0,0,0,12,11,10,128]);
  assert.deepEqual([...buf.subarray(48,52)],[3,2,1,255]);
  assert.deepEqual([...buf.subarray(56)],[128,0,0,0,0,0,0,0]);
  assert.throws(()=>bitmap(33,src),RangeError);
});

test('hotspot scaling and icon offsets for a multi-resolution CUR', () => {
  const entries = [32,48].map(size=>({size,buf:bitmap(size,Buffer.alloc(size*size*4))}));
  const cur = cursor({x:12.5,y:32},entries);
  assert.equal(cur.readUInt16LE(2),2);
  assert.equal(cur.readUInt16LE(4),2);
  assert.equal(cur.readUInt16LE(10),6);
  assert.equal(cur.readUInt16LE(26),9);
  assert.equal(cur.readUInt16LE(28),24);
  assert.equal(cur.readUInt32LE(34),38+entries[0].buf.length);
  const animated = ani([cur,cur],[6,9]);
  assert.equal(animated.readUInt32LE(4)+8,animated.length);
  assert.equal(animated.readUInt32LE(68),9);
  assert.throws(()=>ani([cur],[0]),RangeError);
});

const themes = require('../themes.json');
for (const [folder,{profile,title}] of Object.entries(themes)) {
  test(folder+' ships 17 roles, four animations and a complete local preview',()=>{
    const roles = require('../profiles/'+profile+'.json');
    const dir = path.resolve(__dirname,'..',folder);
    const page = fs.readFileSync(path.join(dir,'Preview.html'),'utf8');
    const model = JSON.parse(page.match(/^const roles=(.*);$/m)[1]);
    assert.equal(model.length,17);
    assert.ok(page.includes(title));
    const hero=page.match(/<img class="girl"[^>]*base64,([^"]+)"/)[1];
    assert.ok(['Arrow','Hand'].some(name=>fs.readFileSync(path.join(dir,'HD',name+'.png')).toString('base64')===hero),
      'Use a finished cursor in the preview header');
    assert.equal(fs.readdirSync(path.join(dir,'Cursors')).length,17);
    assert.equal(fs.readdirSync(path.join(dir,'Motion')).length,4);
    assert.equal(fs.readdirSync(path.join(dir,'HD')).length,17);
    assert.equal(new Set(roles.map(r=>r.id)).size,17);
    assert.equal(roles.filter(r=>r.rates.length>1).length,4);
    for (const r of roles) {
      const view = model.find(row=>row.id===r.id);
      assert.deepEqual([view.x,view.y,view.rates],[r.x,r.y,r.rates]);
      assert.equal(view.frames.length,r.rates.length);
      const cur = fs.readFileSync(path.join(dir,'Cursors',r.id+'.cur'));
      assert.equal(cur.readUInt16LE(4),8);
      for(let j=0;j<8;j++){
        const offset=6+j*16;
        const n=cur[offset];
        assert.equal(cur.readUInt16LE(offset+4),Math.floor(r.x*n/64));
        assert.equal(cur.readUInt16LE(offset+6),Math.floor(r.y*n/64));
      }
      if (r.rates.length===1) continue;
      const aniFile=fs.readFileSync(path.join(dir,'Motion',r.id+'.ani'));
      assert.equal(aniFile.toString('ascii',8,12),'ACON');
      assert.equal(aniFile.readUInt32LE(24),r.rates.length);
      r.rates.forEach((v,j)=>assert.equal(aniFile.readUInt32LE(64+j*4),v));
    }
  });
}

for (const gallery of new Set(Object.values(themes).map(t=>t.gallery).filter(Boolean))) {
  test(gallery+' links only to its own offline themes',()=>{
    const html=fs.readFileSync(path.resolve(__dirname,'..',gallery+'.html'),'utf8');
    const folders=Object.keys(themes).filter(name=>themes[name].gallery===gallery);
    const pages=[...html.matchAll(/<a href="\.\/([\w-]+)\/Preview\.html"/g)].map(m=>m[1]);
    assert.deepEqual(pages,folders);
    const thumbs=[...html.matchAll(/<img [^>]*src="\.\/([^"]+)"/g)];
    assert.equal(thumbs.length,folders.length*4);
    for (const [,file] of thumbs) assert.ok(fs.existsSync(path.resolve(__dirname,'..',file)),file);
  });
}
