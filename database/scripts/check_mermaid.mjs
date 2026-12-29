import { JSDOM } from 'jsdom';
import fs from 'fs';
const dom = new JSDOM('<!DOCTYPE html><body></body>', { pretendToBeVisual: true });
globalThis.window = dom.window; globalThis.document = dom.window.document;
Object.defineProperty(globalThis, 'navigator', { value: dom.window.navigator, configurable: true });
globalThis.DOMParser = dom.window.DOMParser; globalThis.Element = dom.window.Element;
const mermaid = (await import('mermaid')).default;
mermaid.initialize({ startOnLoad: false });
const files = process.argv.slice(2);
let bad = 0, total = 0;
for (const f of files) {
  const txt = fs.readFileSync(f, 'utf8');
  const blocks = f.endsWith('.mmd') ? [txt] : [...txt.matchAll(/```mermaid\n([\s\S]*?)```/g)].map(m => m[1]);
  let i = 0;
  for (const b of blocks) {
    i++; total++;
    try { await mermaid.parse(b); console.log(`OK    ${f.split('/').slice(-1)[0]} #${i} (${b.split('\n').length} dòng)`); }
    catch (e) { bad++; console.log(`LỖI  ${f} #${i}: ${String(e.message || e).split('\n').slice(0,4).join(' | ')}`); }
  }
}
console.log(`\nTổng ${total} sơ đồ, lỗi ${bad}`);
process.exit(bad ? 1 : 0);
