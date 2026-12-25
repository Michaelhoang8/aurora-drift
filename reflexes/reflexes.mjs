// Turning five tries at catching a fly into an answer about the game.
export const TRIES = 5;
export const middle = (a) => { const s = [...a].sort((x, y) => x - y), h = s.length >> 1; return s.length % 2 ? s[h] : (s[h - 1] + s[h]) / 2; };

// Seconds for any reaction time, on the straight line between the two times that were tried either side of it.
export function lasts(rows, ms) {
  if (ms <= rows[0].ms) return rows[0].seconds;
  if (ms >= rows.at(-1).ms) return rows.at(-1).seconds;
  const i = rows.findIndex((r) => r.ms >= ms), a = rows[i - 1], b = rows[i];
  return a.seconds + ((b.seconds - a.seconds) * (ms - a.ms)) / (b.ms - a.ms);
}
export const nearest = (rows, ms) => rows.reduce((a, b) => (Math.abs(b.ms - ms) < Math.abs(a.ms - ms) ? b : a));

// How long to wait before the fly lands: 1.2 to 3.4 seconds, so it can't be guessed.
export const wait = (r) => 1200 + 2200 * r;
// Nobody reacts in under a tenth of a second. That was a guess that got lucky.
export const honest = (ms) => ms >= 100;
