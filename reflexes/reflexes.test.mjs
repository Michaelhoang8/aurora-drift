import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { honest, lasts, middle, nearest, wait } from './reflexes.mjs';
import { page } from './build.mjs';

const text = (p) => readFileSync(new URL(p, import.meta.url), 'utf8').replaceAll('\r\n', '\n'), r = JSON.parse(text('results.json'));
const rows = [{ ms: 0, seconds: 80 }, { ms: 100, seconds: 40 }, { ms: 200, seconds: 20 }];

test('the middle try is what counts', () => { assert.equal(middle([900, 210, 250, 240, 260]), 250); assert.equal(middle([1, 3]), 2); });
test('times in between are read off the straight line', () => { assert.deepEqual([-5, 0, 50, 100, 150, 999].map((ms) => lasts(rows, ms)), [80, 80, 60, 40, 30, 20]); assert.equal(nearest(rows, 151).ms, 200); });
test('the fly never lands at a time you could learn', () => { assert.equal(wait(0), 1200); assert.ok(wait(0.999) < 3400); });
test('a lucky guess is not a reflex', () => assert.deepEqual([40, 99, 100, 250].map(honest), [false, false, true, true]));

test('slower hands never last much longer, and calm mode helps at every step', () => {
  for (let i = 1; i < r.reactions.length; i++) assert.ok(r.reactions[i].seconds < r.reactions[i - 1].seconds + 1.5);
  for (let i = 1; i < r.paces.length; i++) assert.ok(r.paces[i].seconds > r.paces[i - 1].seconds);
  assert.equal(r.paces[0].seconds, r.reactions.find((x) => x.ms === r.slow).seconds);
  assert.ok(text('../scripts/main.gd').includes('CALM_PACE := 0.5'));          // the page says half speed
});
test('the committed page is current', () => assert.equal(text('../docs/reflexes.html'), page()));
