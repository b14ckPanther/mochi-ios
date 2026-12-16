// Exports the practice content (lessons, hints, quizzes, complexities, pattern cards and drills)
// from the web app into Mochi/Resources/content.json. HTML is turned into plain blocks with
// light inline markdown (**bold**, `code`), which SwiftUI renders natively.
//
// Run: node tools/export-content.mjs [path/to/OA-Tutor]
import { execFileSync } from 'node:child_process';
import { mkdtempSync, readdirSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const tutor = resolve(process.argv[2] ?? join(here, '../../OA-Tutor'));
const pnpm = join(tutor, 'node_modules/.pnpm');
const esbuildDir = readdirSync(pnpm).filter((d) => d.startsWith('@esbuild+darwin-')).sort().pop();
const esbuild = join(pnpm, esbuildDir, 'node_modules/@esbuild', esbuildDir.replace('@esbuild+', '').split('@')[0], 'bin/esbuild');

const work = mkdtempSync(join(tmpdir(), 'mochi-content-'));
const entry = join(work, 'entry.ts');
const lib = join(tutor, 'src/lib');
writeFileSync(entry, `export { LESSONS, DRILLS, CX, REFS } from ${JSON.stringify(join(lib, 'content.ts'))};\nexport { CARDS } from ${JSON.stringify(join(lib, 'cards.ts'))};\n`);
const out = join(work, 'bundle.mjs');
execFileSync(esbuild, [entry, '--bundle', '--format=esm', '--platform=node', `--outfile=${out}`, '--log-level=warning']);
const { LESSONS, DRILLS, CX, REFS, CARDS } = await import(pathToFileURL(out).href);

const SUP = { 0: '⁰', 1: '¹', 2: '²', 3: '³', 4: '⁴', 5: '⁵', 6: '⁶', 7: '⁷', 8: '⁸', 9: '⁹', '-': '⁻' };
const decode = (s) => s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&');

/** inline HTML to markdown: code spans stay literal, everything else is escaped */
function inline(html) {
  const parts = [];
  const re = /<code>([\s\S]*?)<\/code>/g;
  let last = 0;
  let m;
  const text = (s) => {
    s = s.replace(/<sup>([\s\S]*?)<\/sup>/g, (_, x) => [...x].map((c) => SUP[c] ?? c).join(''));
    s = s.replace(/<\/?(b|strong)>/g, '\u0001').replace(/<\/?i>/g, '\u0002').replace(/<[^>]+>/g, '');
    s = decode(s).replace(/([\\*_`[\]])/g, '\\$1');
    return s.replace(/\u0001/g, '**').replace(/\u0002/g, '*');
  };
  while ((m = re.exec(html))) {
    parts.push(text(html.slice(last, m.index)));
    const code = decode(m[1].replace(/<[^>]+>/g, ''));
    parts.push(code.includes('`') ? '``' + code + '``' : '`' + code + '`');
    last = re.lastIndex;
  }
  parts.push(text(html.slice(last)));
  return parts.join('').replace(/\s+/g, ' ').trim();
}

/** block HTML to [{kind: 'p' | 'code', text}] */
function blocks(html) {
  const outB = [];
  const re = /<pre>([\s\S]*?)<\/pre>|<p>([\s\S]*?)<\/p>/g;
  let last = 0;
  let m;
  const loose = (s) => {
    const t = inline(s);
    if (t) outB.push({ kind: 'p', text: t });
  };
  while ((m = re.exec(html))) {
    loose(html.slice(last, m.index));
    if (m[1] !== undefined) outB.push({ kind: 'code', text: decode(m[1].replace(/<sup>([\s\S]*?)<\/sup>/g, (_, x) => [...x].map((c) => SUP[c] ?? c).join('')).replace(/<[^>]+>/g, '')).replace(/^\n+|\s+$/g, '') });
    else loose(m[2]);
    last = re.lastIndex;
  }
  loose(html.slice(last));
  return outB;
}

const reference = (id) => REFS[id].replace(/^import random\nfrom collections import Counter, deque\n/, '').trimEnd();
const usesCounter = (code) => /Counter|deque/.test(code);

const content = {
  lessons: LESSONS.map((l) => ({
    id: l.id,
    n: l.n,
    title: l.title,
    pattern: l.pattern,
    difficulty: l.diff,
    like: { number: l.like.n, title: l.like.title, slug: l.like.slug },
    why: inline(l.why),
    idea: blocks(l.idea),
    statement: blocks(l.statement),
    stub: l.stub,
    quiz: { question: inline(l.quiz.q), options: l.quiz.opts.map(inline), answer: l.quiz.ans, why: inline(l.quiz.why) },
    hints: l.hints.map(inline),
    complexity: { brute: CX[l.id].brute, best: CX[l.id].best, say: CX[l.id].say },
    reference: (usesCounter(reference(l.id)) ? 'from collections import Counter, deque\n\n' : '') + reference(l.id),
  })),
  cards: CARDS.map((c) => ({
    id: c.id, lessonId: c.lessonId, name: c.name, hook: c.hook, triggers: c.trigger, skeleton: c.skeleton,
    complexity: c.complexity, trap: c.trap, mnemonic: c.mnemonic,
  })),
  drills: DRILLS.map((d) => ({ id: d.id, n: d.n, title: d.title, skill: d.skill, statement: blocks(d.statement), stub: d.stub, peek: d.peek })),
};

// App Store 5.2: no company names or trademarks in the app. Neutral wording, same lessons.
const SCRUB = [
  [/is a classic Amazon OA shape/g, 'is a classic coding-assessment shape'],
  [/are Amazon favourites/g, 'are assessment favourites'],
  [/the single most common Amazon OA pattern/g, 'the single most common assessment pattern'],
  [/Amazon likes to test/g, 'assessments like to test'],
  [/Almost every Amazon problem/g, 'Almost every assessment problem'],
  [/Amazon logs every product page view/g, 'A shop logs every product page view'],
  [/in Amazon OAs/g, 'in coding assessments'],
  [/a known Amazon OA question in spirit/g, 'a classic assessment question'],
  [/a lot at Amazon/g, 'a lot in assessments'],
  [/"amazon"/g, '"mochi"'],
  [/"apple"/g, '"mango"'],
];
const scrub = (v) => typeof v === 'string' ? SCRUB.reduce((x, [a, b]) => x.replace(a, b), v)
  : Array.isArray(v) ? v.map(scrub) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, scrub(x)])) : v;
for (const k of Object.keys(content)) content[k] = scrub(content[k]);
for (const l of content.lessons) delete l.like; // no links or names of third-party sites
const left = JSON.stringify(content).match(/\b(amazon|google|meta|microsoft|apple|leetcode|anthropic|claude|facebook|netflix|israel)\b/gi);
if (left) throw new Error('brand names left in content: ' + [...new Set(left)].join(', '));

const dest = join(here, '../Mochi/Resources/content.json');
writeFileSync(dest, JSON.stringify(content, null, 1));
console.log(`wrote ${dest}: ${content.lessons.length} lessons, ${content.cards.length} cards, ${content.drills.length} drills`);
