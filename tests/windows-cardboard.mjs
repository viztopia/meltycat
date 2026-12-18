import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
import assert from 'node:assert/strict';

const {scenarios} = JSON.parse(fs.readFileSync('encounters/cardboard/reference/golden.json'));
function replay(steps, limit=6) {
  const input = [limit, ...steps.map(s =>
    'take' in s ? `at ${s.take} take 0` :
    'drop' in s ? `drop ${Number(!!s.cancel)}` :
    'speed' in s ? `move ${s.speed} ${s.for ?? 30} ${s.until ?? '-'}` :
    `wait ${s.wait}`), 'end'].join('\n');
  const p = spawnSync('build/windows-cardboard.exe', {input, encoding:'utf8', maxBuffer: 4e6});
  assert.equal(p.status, 0, p.stderr);
  return p.stdout.trim().split(/\r?\n/);
}

for(const [name,s] of Object.entries(scenarios)){
  const rows = replay(s.steps);
  const frames = rows.filter(r => /^\d/.test(r));
  assert.equal(frames.length,s.frames.length);
  let max=0;
  s.frames.forEach((frame,i)=>{
    const got=frames[i].split(' ').map(Number);
    const expected=Object.values(frame).flat(2);
    assert.equal(got.length,expected.length);
    expected.forEach((v,j)=>{
      if(v===null)v=j===11?1:0;
      const error=Math.abs(v-got[j]);
      assert.ok(error<2e-3,`${name} t=${frame.t} index ${j}: ${got[j]} vs ${v}`);
      max=Math.max(max,error);
    });
  });
  assert.deepEqual(rows.filter(r=>r.startsWith('take')),s.inputs.filter(r=>'take' in r).map(r=>'take '+Number(r.take)));
  const events=rows.filter(r=>r.startsWith('event'));
  assert.equal(events.length,s.events.length);
  s.events.forEach(({type,t,k},i)=>{
    const [,kind,time,key]=events[i].split(' ');
    assert.equal(kind,type);
    assert.equal(Number(key),k??-1);
    assert.ok(Math.abs(time-t)<2e-3);
  });
  assert.equal(rows.at(-1),`end ${s.end.mode} ${s.end.capacity} ${s.end.count}`);
  console.log(name, frames.length, max);
}
for(const n of [3,4,5]){
  const steps=scenarios.handoffToSix.steps.slice(0,3+4*(n-3));
  assert.equal(replay([...steps,{wait:16}],n).at(-1),`end done ${n} ${n}`);
}

const heldFull = scenarios.holdFull.steps.slice(0,2);
assert.equal(replay([...heldFull, {wait:25}]).at(-1), 'end manual 3 3');
assert.equal(replay([...heldFull, {drop:true}, {wait:10}]).at(-1), 'end gone 4 0');
