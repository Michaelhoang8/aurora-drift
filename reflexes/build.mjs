// Packs the page, the results and the lettering into one file: node reflexes/build.mjs
import { readFileSync, writeFileSync } from 'node:fs';

const here = (p) => new URL(p, import.meta.url), text = (p) => readFileSync(here(p), 'utf8').replaceAll('\r\n', '\n');
const font = (n) => readFileSync(here(`fonts/${n}.woff2`)).toString('base64');

export function page() {
  const r = JSON.parse(text('results.json')), at = (ms) => r.reactions.find((x) => x.ms === ms), pace = (p) => r.paces.find((x) => x.pace === p), n = Math.round;
  const put = {
    FAT: font('galindo-latin-400-normal'), TEXT: font('mitr-latin-500-normal'), BOLD: font('mitr-latin-700-normal'),
    CODE: (text('reflexes.mjs') + text('page/page.js')).replaceAll('export ', ''), RESULTS: JSON.stringify(r),
    INSTANT: n(at(0).seconds), FIFTY: n(at(50).seconds), HUMAN: n(at(r.slow).seconds), GAMES: (r.reactions.length * at(0).games + (r.paces.length - 1) * at(0).games).toLocaleString('en-CA'),
    CALM: n(pace(0.5).seconds), CALMPAST: pace(0.5).past_first, PLAINPAST: pace(1).past_first,
  };
  return text('page/source.html').replace(/@@([A-Z]+)@@/g, (_, k) => { if (!(k in put)) throw new Error(k); return put[k]; });
}

if (process.argv[1]?.endsWith('build.mjs')) writeFileSync(here('../docs/reflexes.html'), page());
