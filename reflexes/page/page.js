
const $ = (id) => document.getElementById(id), still = matchMedia('(prefers-reduced-motion: reduce)').matches;
const g = $('c').getContext('2d');
let W = 0, H = 0, state = 'ready', due = 0, landed = 0, times = [], fly = null, tongue = 0, word = '', t0 = performance.now(), timer = 0;

const put = (s) => { if (s !== word) { word = s; $('say').textContent = s; } };
const PADS = [[0.14, 0.72], [0.31, 0.46], [0.69, 0.46], [0.86, 0.72], [0.5, 0.4]];

function next() {
  state = 'waiting'; tongue = 0;
  fly = { pad: PADS[Math.floor(Math.random() * PADS.length)], from: Math.random() < 0.5 ? -0.1 : 1.1, on: false };
  due = performance.now() + wait(Math.random());
  put(times.length ? `${TRIES - times.length} to go. Wait for it…` : 'Wait for it…');
}
function tap(when) {
  if (state === 'ready' || state === 'done') { times = []; next(); return; }
  if (state === 'waiting') { state = 'missed'; put('Too soon! It flew off.'); clearTimeout(timer); timer = setTimeout(next, 1100); return; }
  if (state !== 'landed') return;
  const ms = when - landed;
  if (!honest(ms)) { state = 'missed'; put('That was a guess. It flew off.'); clearTimeout(timer); timer = setTimeout(next, 1100); return; }
  times.push(ms); state = 'caught'; tongue = performance.now();
  put(`${Math.round(ms)} thousandths of a second`);
  clearTimeout(timer); timer = setTimeout(() => (times.length < TRIES ? next() : finish()), 1000);
}
function finish() {
  state = 'done'; fly = null;
  const ms = middle(times), s = lasts(RESULTS.reactions, ms), robot = RESULTS.reactions[0].seconds;
  put(`${Math.round(ms)}. Tap to go again`);
  $('head').textContent = `You took ${Math.round(ms)} thousandths of a second`;
  $('boxes').innerHTML = '';
  for (const [b, p] of [[`${Math.round(s)} seconds`, 'is how long the robot lasts in Aurora Drift with hands as slow as yours.'], [`${Math.round(robot)} seconds`, 'is how long it lasts when it reacts instantly.'], [`${Math.round(Math.min(...times))} to ${Math.round(Math.max(...times))}`, 'were your quickest and slowest flies, in thousandths of a second.']]) { const d = document.createElement('div'), x = document.createElement('b'), y = document.createElement('p'); x.textContent = b; y.textContent = p; d.append(x, y); $('boxes').append(d); }
  reeds(ms);
  if (!still) $('answer').scrollIntoView({ behavior: 'smooth', block: 'center' }); else $('answer').scrollIntoView({ block: 'center' });
}

// The pond
function size() { const d = devicePixelRatio || 1, b = $('pond'); W = b.clientWidth; H = b.clientHeight; $('c').width = Math.round(W * d); $('c').height = Math.round(H * d); g.setTransform(d, 0, 0, d, 0, 0); }
const oval = (x, y, a, b, c, r = 0) => { g.fillStyle = c; g.beginPath(); g.ellipse(x, y, a, b, r, 0, 7); g.fill(); };
function pad(x, y, r) {
  oval(x, y + r * 0.1, r, r * 0.36, '#2f7a1d'); g.fillStyle = '#7ccf45'; g.beginPath(); g.moveTo(x, y); g.ellipse(x, y, r, r * 0.36, 0, 0.5, 5.95); g.fill();
  g.strokeStyle = '#5cb531'; g.lineWidth = Math.max(2, r * 0.03); g.beginPath(); for (let k = 0; k < 7; k++) { const a = 0.9 + k * 0.76; g.moveTo(x, y); g.lineTo(x + Math.cos(a) * r * 0.82, y + Math.sin(a) * r * 0.29); } g.stroke();
}
function lotus(x, y, r) { for (const [a, l] of [[-1.05, 0.9], [1.05, 0.9], [-0.55, 1.1], [0.55, 1.1], [0, 1.2]]) { g.save(); g.translate(x, y); g.rotate(a); oval(0, -r * l * 0.55, r * 0.27, r * l * 0.58, a ? '#ff8fc0' : '#ffb3d4'); g.restore(); } oval(x, y - r * 0.2, r * 0.22, r * 0.16, '#ffd94a'); }
function frog(x, y, r, look, open) {
  oval(x - r * 0.98, y + r * 0.42, r * 0.5, r * 0.36, '#4a9a26'); oval(x + r * 0.98, y + r * 0.42, r * 0.5, r * 0.36, '#4a9a26');
  oval(x, y + r * 0.2, r * 1.06, r * 0.76, '#6cc93a'); oval(x, y + r * 0.44, r * 0.72, r * 0.46, '#d9f29a');
  oval(x, y - r * 0.32, r * 0.98, r * 0.56, '#6cc93a');
  for (const s of [-1, 1]) { oval(x + s * r * 0.55, y - r * 0.8, r * 0.36, r * 0.36, '#6cc93a'); oval(x + s * r * 0.55, y - r * 0.82, r * 0.27, r * 0.27, '#fff'); oval(x + s * r * 0.55 + look[0] * r * 0.12, y - r * 0.82 + look[1] * r * 0.12, r * 0.14, r * 0.16, '#12323b'); }
  if (open) oval(x, y - r * 0.18, r * 0.3, r * 0.2, '#8c1c4d'); else { g.strokeStyle = '#2f7a1d'; g.lineWidth = r * 0.07; g.lineCap = 'round'; g.beginPath(); g.arc(x, y - r * 0.62, r * 0.68, 0.7, 2.44); g.stroke(); }
}
function draw(now) {
  const t = (now - t0) / 1000, base = Math.min(W / 9, H / 4.4), fx = W / 2, fy = H * 0.76, R = base * 0.98;
  g.fillStyle = '#35c2c6'; g.fillRect(0, 0, W, H);
  g.strokeStyle = '#6fdcdc'; g.lineWidth = 4; g.lineCap = 'round';
  for (let k = 0; k < 12; k++) { const x = ((k * 0.37 + t * 0.012) % 1.1) * W, y = H * (0.2 + ((k * 0.61) % 0.8)); g.beginPath(); g.moveTo(x, y); g.quadraticCurveTo(x + 24, y - 8, x + 48, y); g.stroke(); }
  for (const [px, py] of PADS) pad(px * W, py * H + Math.sin(t * 1.4 + px * 9) * 3, base * 0.86);
  lotus(W * 0.045, H * 0.5, base * 0.55); lotus(W * 0.955, H * 0.44, base * 0.62);
  pad(fx, fy + R * 0.62, R * 1.75);
  if (state === 'waiting' && now >= due) { state = 'landed'; fly.on = true; landed = now; }
  let at = null;
  if (fly) {
    const [px, py] = fly.pad, X = px * W, Y = py * H - base * 0.16;
    if (state === 'landed' || state === 'caught') at = [X, Y];
    else if (state === 'missed') { fly.gone ??= now; const a = Math.min(1, (now - fly.gone) / 700); at = [X + (0.5 - px) * -W * a, Y - H * 0.7 * a]; }
    else at = [W * (0.5 + 0.47 * Math.sin(t * 2.1 + fly.from * 5)), H * (0.16 + 0.07 * Math.sin(t * 5.3))];
  }
  const look = at ? [(at[0] - fx) / W * 2, Math.max(-1, (at[1] - fy) / H * 1.6)] : [0, 0], lick = state === 'caught' ? Math.min(1, (now - tongue) / 260) : 0;
  frog(fx, fy, R, look, lick > 0 && lick < 1);
  let gone = false;
  if (lick > 0 && lick < 1) {
    const out = lick < 0.5 ? lick * 2 : (1 - lick) * 2, mx = fx, my = fy - R * 0.18, ex = mx + (at[0] - mx) * out, ey = my + (at[1] - my) * out;
    g.strokeStyle = '#ff5c9d'; g.lineWidth = R * 0.17; g.lineCap = 'round'; g.beginPath(); g.moveTo(mx, my); g.lineTo(ex, ey); g.stroke(); oval(ex, ey, R * 0.15, R * 0.15, '#ff5c9d');
    if (lick >= 0.5) at = [ex, ey];
  } else if (lick === 1) gone = true;
  if (at && !gone) {
    const s = base * 0.2, flap = state === 'landed' || state === 'caught' ? 0.15 : Math.sin(now / 14);
    if (state === 'landed') { oval(at[0], at[1], s * 3.1, s * 3.1, '#ffd94a'); }
    g.save(); g.translate(at[0], at[1]); for (const q of [-1, 1]) { g.save(); g.scale(q, 1); g.rotate(-0.6 + flap * 0.7); oval(s * 0.9, -s * 0.5, s * 0.95, s * 0.46, '#ffffffd9'); g.restore(); } g.restore();
    oval(at[0], at[1], s * 0.62, s * 0.8, '#12323b'); oval(at[0] - s * 0.26, at[1] - s * 0.62, s * 0.25, s * 0.25, '#c42a75'); oval(at[0] + s * 0.26, at[1] - s * 0.62, s * 0.25, s * 0.25, '#c42a75');
  }
  if (state === 'landed') put('Now!');
  requestAnimationFrame(draw);
}
$('pond').addEventListener('pointerdown', (e) => { e.preventDefault(); $('pond').focus({ preventScroll: true, focusVisible: false }); tap(performance.now()); });
$('pond').addEventListener('keydown', (e) => { if ((e.key === ' ' || e.key === 'Enter') && !e.repeat) { e.preventDefault(); tap(performance.now()); } });
$('pond').addEventListener('keyup', (e) => { if (e.key === ' ') e.preventDefault(); });

// The bulrushes
function reeds(mine) {
  const top = RESULTS.reactions[0].seconds, me = mine === undefined ? null : nearest(RESULTS.reactions, mine);
  $('reeds').innerHTML = RESULTS.reactions.map((r) => `<div class="reed${r === me ? ' me' : ''}" style="--h:${(r.seconds / top) * 88}%"><i></i><u></u><b>${Math.round(r.seconds)}s</b></div>`).join('');
  $('under').innerHTML = RESULTS.reactions.map((r) => `<span>${r.ms}${r === me ? '<br>you' : ''}</span>`).join('');
}
const most = Math.max(...RESULTS.paces.map((p) => p.seconds));
$('lanes').innerHTML = RESULTS.paces.map((p) => `<div class="lane${p.pace === 0.5 ? ' on' : ''}"><span>${p.pace === 1 ? 'Full speed' : `${Math.round(p.pace * 100)}% speed`}</span><div><i style="width:max(70px,${(p.seconds / most) * 100}%)"></i><b>${Math.round(p.seconds)}s</b></div></div>`).join('');
reeds(); size(); addEventListener('resize', size); requestAnimationFrame(draw);
