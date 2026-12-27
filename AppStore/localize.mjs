// Puts the captions of the other languages (AppStore/<language>/captions.json) on the English pictures
// that frame.py made:  node AppStore/localize.mjs [language ...]
// In: AppStore/screenshots/{iphone,ipad}. Out: AppStore/screenshots/<language>/{iphone,ipad}.
// The browser does the drawing because it knows how to set every script. Needs Chrome and playwright-core
// (npm install --no-save --prefix build/pw playwright-core).
import { createRequire } from 'node:module';
import { existsSync, mkdirSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const { chromium } = createRequire(join(here, '../build/pw/package.json'))('playwright-core');
const shots = join(here, 'screenshots');
// The top of frame.py's background: painted over the English caption, down to just above the device.
const TOP = [255, 160, 10], BOTTOM = [255, 94, 58], COVER = 0.222;
const edge = TOP.map((a, i) => a + (BOTTOM[i] - a) * COVER);

const wanted = process.argv.slice(2);
const languages = readdirSync(here).filter((l) => existsSync(join(here, l, 'captions.json')) && (!wanted.length || wanted.includes(l)));
const browser = await chromium.launch({ channel: 'chrome' });
for (const [device, width, height] of [['iphone', 1320, 2868], ['ipad', 2064, 2752]]) {
  const ipad = device === 'ipad';
  const page = await browser.newPage({ viewport: { width, height } });
  for (const lang of languages) {
    const captions = JSON.parse(readFileSync(join(here, lang, 'captions.json'), 'utf8'));
    mkdirSync(join(shots, lang, device), { recursive: true });
    for (const [name, [headline, line]] of Object.entries(captions)) {
      const picture = readFileSync(join(shots, device, `${name}.png`)).toString('base64');
      await page.setContent(`<html lang="${lang}"><style>
        * { margin: 0; box-sizing: border-box }
        body { width: ${width}px; height: ${height}px; overflow: hidden; color: #fff; text-align: center;
          font-family: -apple-system, "Segoe UI", "Yu Gothic UI", "Malgun Gothic", "Microsoft YaHei UI", "Leelawadee UI", sans-serif }
        :lang(zh-Hant) body { font-family: -apple-system, "Microsoft JhengHei UI", sans-serif }
        :lang(zh-Hans) body { font-family: -apple-system, "Microsoft YaHei UI", sans-serif }
        img { position: absolute; inset: 0; width: 100%; height: 100% }
        .cover { position: absolute; inset: 0 0 auto; height: ${COVER * 100}%; background: linear-gradient(rgb(${TOP}), rgb(${edge})) }
        h1, p { position: absolute; left: 5%; right: 5%; transform: translateY(-50%) }
        h1 { top: ${ipad ? 9.6 : 10.8}%; font-weight: 700; line-height: 1.16; text-wrap: balance; word-break: auto-phrase }
        :lang(ko) h1 { word-break: keep-all }
        p { top: ${ipad ? 20 : 20.3}%; font-weight: 500; white-space: nowrap }
      </style><body><img src="data:image/png;base64,${picture}"><div class="cover"></div>
      <h1 dir="auto"></h1><p dir="auto"></p></body></html>`);
      const fits = await page.evaluate(async ([headline, line, big, small]) => {
        const h1 = document.querySelector('h1'), p = document.querySelector('p');
        h1.textContent = headline; p.textContent = line;
        await document.querySelector('img').decode();
        const lines = () => Math.round(h1.offsetHeight / (parseFloat(h1.style.fontSize) * 1.16));
        let size = big, sub = small;
        for (h1.style.fontSize = `${size}px`; size > big * 0.6 && (lines() > 2 || h1.scrollWidth > h1.clientWidth); ) h1.style.fontSize = `${size -= 2}px`;
        for (p.style.fontSize = `${sub}px`; sub > small * 0.6 && p.scrollWidth > p.clientWidth; ) p.style.fontSize = `${sub -= 1}px`;
        return lines() <= 2 && h1.scrollWidth <= h1.clientWidth && p.scrollWidth <= p.clientWidth;
      }, [headline, line, Math.round(width * (ipad ? 0.075 : 0.105)), Math.round(width * (ipad ? 0.034 : 0.047))]);
      if (!fits) throw new Error(`${lang}/${name}: the caption is too long`);
      await page.screenshot({ path: join(shots, lang, device, `${name}.jpg`), type: 'jpeg', quality: 92 });
    }
    console.log(`${lang}/${device}`);
  }
  await page.close();
}
await browser.close();
