// Draws the App Store screenshots: node AppStore/pictures.mjs [language ...]
// Six big close-ups of the app's own cards, on a night sky that turns to morning, under a few big words
// (AppStore/pictures.json; the app itself is in English, so what's on the cards is too).
// Out: AppStore/screenshots/{iphone,iphone-medium,ipad} in English, and <language>/{iphone,ipad}.
// Keep the cards in step with the app: AppStore/screenshots.sh photographs its real screens.
// Needs Chrome (or CHROME, the path to one) and, in build/pw:
//   npm install --no-save --prefix build/pw playwright-core @fontsource-variable/{inter-tight,nunito} \
//     @fontsource-variable/noto-sans-{jp,kr,sc,tc,thai,arabic}
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync } from 'node:fs';
import { dirname, extname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url)), modules = join(here, '../build/pw/node_modules');
const { chromium } = createRequire(join(modules, 'x.js'))('playwright-core');
const NOTO = { ja: 'JP', ko: 'KR', 'zh-Hans': 'SC', 'zh-Hant': 'TC', th: 'Thai', 'ar-SA': 'Arabic' };
const UI = "'Inter Tight Variable'", ORANGE = '#ff8f28', GREEN = '#34c759', INK = '#141418', GRAY = '#8a8a90';
const W = 1320, H = 2868; // The cards are placed for an iPhone; on an iPad they move and grow together.

// The app's pieces.
const box = (x, y, w, r, html, css = '') => `<div style="position:absolute;left:${x}px;top:${y}px;width:${w}px;transform:rotate(${r}deg);background:#fff;border-radius:84px;padding:56px 60px;box-shadow:0 46px 90px #0000003d;color:${INK};font:500 60px/1.2 ${UI};${css}">${html}</div>`;
const row = (...parts) => `<div style="display:flex;align-items:center;justify-content:space-between;gap:36px">${parts.join('')}</div>`;
const CLOCK = (face, body, hand) => `<g stroke-linecap="round" stroke-linejoin="round"><path d="M-52 66l-20 26M52 66l20 26" stroke="${body}" stroke-width="17"/><path d="M-92-46a40 40 0 0 1 54-46zM92-46a40 40 0 0 0-54-46z" fill="${body}" stroke="${body}" stroke-width="10"/><circle r="78" fill="${face}" stroke="${body}" stroke-width="17"/><path d="M-46 0H0l-15 32" fill="none" stroke="${hand}" stroke-width="13"/></g>`;
const WAVES = (c) => `<path d="M-108 12q-8 24 4 46M108 12q8 24-4 46" fill="none" stroke="${c}" stroke-width="8" stroke-linecap="round"/>`;
const toggle = `<span style="flex:none;width:232px;height:104px;border-radius:60px;background:${GREEN};position:relative"><i style="position:absolute;top:8px;right:8px;width:142px;height:88px;border-radius:50px;background:#fff"></i></span>`;
const check = (done, s) => done ? `<svg viewBox="0 0 24 24" style="flex:none;width:${s}px"><circle cx="12" cy="12" r="11.5" fill="${ORANGE}"/><path d="M7 12.4l3.4 3.4L17 9" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>` : `<span style="flex:none;width:${s}px;height:${s}px;border-radius:50%;border:7px solid #a4a4aa"></span>`;
const DONE = `text-decoration:line-through;color:${GRAY}`;
const dial = (x, y, s, time, label, left) => box(x, y, s, 0, `<svg viewBox="0 0 100 100" style="position:absolute;inset:0"><circle cx="50" cy="50" r="43" fill="none" stroke="#ffe3c8" stroke-width="6"/><circle cx="50" cy="50" r="43" fill="none" stroke="${ORANGE}" stroke-width="6" stroke-linecap="round" stroke-dasharray="${270 * left} 400" transform="rotate(-90 50 50)"/></svg><div style="font:300 ${s * 0.25}px/1 ${UI};letter-spacing:-4px">${time}<div style="font:600 ${s * 0.1}px/1.2 ${UI};letter-spacing:0;color:${GRAY};margin-top:${s * 0.03}px">${label}</div></div>`, `height:${s}px;padding:0;border-radius:50%;display:grid;place-items:center;text-align:center`);
const day = (y, name, skipped) => box(skipped ? 40 : 90, y, skipped ? 1240 : 1140, skipped ? -3 : 0, row(`<b style="font-size:84px">${name}</b>`, skipped ? `<b style="font-size:62px;color:#fff;background:${ORANGE};border-radius:90px;padding:18px 44px">Skipped</b>` : `<span style="display:flex;align-items:center;gap:30px;font-size:84px;font-weight:400">6:45 AM<i style="width:34px;height:34px;border-radius:50%;background:${GREEN}"></i></span>`), 'padding:42px 60px;border-radius:76px');
const todo = (y, title, due, done) => box(40, y, 1240, 0, `<div style="display:flex;align-items:center;gap:44px">${check(done, 92)}<div style="font-size:80px;font-weight:600;line-height:1.1;${done ? DONE : ''}">${title}${due ? `<div style="display:flex;align-items:center;gap:18px;font-size:54px;font-weight:500;color:${GRAY};margin-top:14px"><svg viewBox="0 0 24 24" style="width:50px" fill="none" stroke="${GRAY}" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="10"/><path d="M12 6v6H8"/></svg>${due}</div>` : ''}</div></div>`, 'padding:58px 56px');
const note = (x, y, w, r, title, items) => box(x, y, w, r, `<div style="font:800 100px/1.1 ${UI};letter-spacing:-2px;margin-bottom:44px">${title}</div>${items.map(([t, done]) => `<div style="display:flex;align-items:center;gap:36px;font-size:76px;margin-top:36px;${done ? DONE : ''}">${check(done, 78)}${t}</div>`).join('')}`, 'padding:76px 72px 90px');
const KEYS = [['AC', '⁺∕₋', '%', '÷'], ['7', '8', '9', '×'], ['4', '5', '6', '−'], ['1', '2', '3', '+'], ['⌫', '0', '.', '=']];
const key = (t, i, j) => { const [bg, c] = i === 3 ? [ORANGE, '#fff'] : j === 0 || t === '⌫' ? ['#e4e4ea', ORANGE] : ['#fff', INK]; return `<div style="position:absolute;left:${50 + i * 314}px;top:${1310 + j * 280}px;width:278px;height:246px;border-radius:64px;background:${bg};color:${c};display:grid;place-items:center;font:500 116px/1 ${UI};box-shadow:0 20px 40px #0000002e">${t === '⌫' ? `<svg viewBox="0 0 24 24" style="width:130px" fill="none" stroke="${ORANGE}" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M8.500 5H20a1.500 1.500 0 0 1 1.500 1.500v11A1.500 1.500 0 0 1 20 19H8.500L2.500 12zM11.500 9.500l5 5m0-5l-5 5"/></svg>` : t}</div>`; };

// Everything sits between y = 860 and 2720.
const PICTURES = [
  ['1-skip', () => box(50, 900, 1220, -4, row(`<svg viewBox="-125 -125 250 250" style="flex:none;width:200px;border-radius:50%;background:#ffecd9">${`<g transform="scale(.72)">${CLOCK(ORANGE, ORANGE, '#fff')}${WAVES(ORANGE)}</g>`}</svg>`, `<div style="flex:1;white-space:nowrap"><b style="font-size:90px">Wake up</b><div style="color:${GRAY};font-size:58px">6:45 AM · in 9h 4m</div></div>`, `<b style="background:${ORANGE};color:#fff;border-radius:200px;padding:44px 66px;font-size:104px;line-height:1;box-shadow:0 24px 50px #ff8f2880">Skip</b>`), 'padding:76px 56px')
    + `<svg viewBox="-110 -115 220 225" style="position:absolute;left:80px;top:1500px;width:1160px;transform:rotate(9deg);overflow:visible;filter:drop-shadow(0 40px 50px #0004)">${CLOCK('#fff', '#ffb03b', INK)}${WAVES('#fff')}</svg>`],
  ['2-skipped', () => box(50, 860, 1220, 0, row(`<div><div style="font:300 200px/1 ${UI};letter-spacing:-6px">6:45<span style="font-size:88px;font-weight:400;letter-spacing:0"> AM</span></div><div style="color:${GRAY};margin-top:16px">Wake up, Weekdays</div></div>`, toggle)) + [['Thursday', 1], ['Friday'], ['Monday'], ['Tuesday'], ['Wednesday']].map(([d, s], i) => day(1330 + i * 270 + (i && 20), d, s)).join('')],
  ['3-timers', () => dial(40, 860, 800, '6:14', 'Pasta', 0.62) + dial(560, 1500, 760, '30:37', 'Laundry', 0.68) + dial(-10, 1990, 740, '11:52', 'Bread', 0.35)],
  ['4-todos', () => box(60, 850, 1200, 3, `<div style="display:flex;gap:40px;align-items:center"><svg viewBox="-150 -145 300 300" style="flex:none;width:150px;border-radius:36px;background:linear-gradient(#ffa21a,#ff6a35)">${CLOCK('#ff8a26', '#fff', '#fff')}</svg><div style="font-size:62px"><b>Pay electricity bill</b><div style="color:${GRAY}">Due now</div></div></div>`, 'padding:44px 48px;border-radius:76px')
    + todo(1210, 'Pay electricity bill', '6:00 PM') + todo(1580, 'Pick up the parcel', 'Tomorrow 4:30 PM') + todo(1950, 'Team lunch', 'Sun 12:30 PM') + todo(2320, 'Buy groceries', '', true)],
  ['5-notes', () => note(40, 880, 1180, -4, 'Weekend trip', [['Book the cabin', 1], ['Pack hiking boots'], ['Download offline maps'], ['Charge the camera']]) + note(150, 1820, 1130, 4, 'Gift list', [['Mom: a cozy scarf', 1], ['Sam: board game'], ['Alex: tickets']])],
  ['6-calculator', () => box(50, 850, 1220, 0, `<div style="text-align:right"><span style="color:${GRAY};font-size:80px">86.4 ÷ 4 =</span><div style="font:300 270px/1 ${UI};letter-spacing:-8px">21.6</div></div>`, 'padding:36px 60px 34px') + KEYS.map((r, j) => r.map((t, i) => key(t, i, j)).join('')).join('')],
];
const SKY = [['#0a1040', '#33307f'], ['#141650', '#5a3a94'], ['#2a1f66', '#96468f'], ['#46256f', '#d3597c'], ['#7a2f74', '#f58a5c'], ['#b8456a', '#ffc163']];
const sky = (i, w, h) => { let seed = 5 + i; const rnd = () => (seed = seed * 16807 % 2147483647) / 2147483647; rnd();
  return `<svg width="${w}" height="${h}" style="position:absolute;inset:0"><linearGradient id="s" x2="0" y2="1"><stop stop-color="${SKY[i][0]}"/><stop offset="1" stop-color="${SKY[i][1]}"/></linearGradient><rect width="${w}" height="${h}" fill="url(#s)"/>${Array.from({ length: Math.round(w * h / 42000) }, () => `<circle cx="${(rnd() * w).toFixed()}" cy="${(rnd() * h * 0.75).toFixed()}" r="${(2 + rnd() * 5).toFixed(1)}" fill="#fff" opacity="${(rnd() * (1 - i * 0.16)).toFixed(2)}"/>`).join('')}${[[1.14, 0.07], [0.87, 0.09], [0.61, 0.12]].map(([r, o]) => `<circle cx="${w / 2}" cy="${h + 300}" r="${w * r}" fill="#fff" opacity="${o}"/>`).join('')}</svg>`; };

// Where the words and the cards go: [folder, width, height, words: top, size, tallest, then the cards: top, scale].
const DEVICES = [['iphone', W, H, 150, 196, 600, 860, 1], ['iphone-medium', 1206, 2622, 137, 179, 548, 786, 1206 / W], ['ipad', 2064, 2752, 130, 180, 250, 440, 1.2]];
const words = JSON.parse(readFileSync(join(here, 'pictures.json'), 'utf8')), wanted = process.argv.slice(2);
const jobs = Object.keys(words).filter((l) => !wanted.length || wanted.includes(l)).flatMap((l) => DEVICES.filter(([d]) => l === 'en-US' || d !== 'iphone-medium').map((d) => [l, d]));
const browser = await chromium.launch(process.env.CHROME ? { executablePath: process.env.CHROME } : { channel: 'chrome' });
try {
  await Promise.all([0, 1, 2].map(async () => {
    const page = await browser.newPage();
    await page.route('http://fonts/**', (r) => { const f = join(modules, new URL(r.request().url()).pathname); r.fulfill(f.endsWith('/') || !extname(f) ? { contentType: 'text/html', body: '' } : { body: readFileSync(f), contentType: f.endsWith('css') ? 'text/css' : 'font/woff2' }); });
    await page.goto('http://fonts/');
    for (let job; (job = jobs.shift());) {
      const [lang, [device, w, h, top, size, tallest, y, scale]] = job, noto = NOTO[lang], out = join(here, 'screenshots', lang === 'en-US' ? '' : lang, device);
      mkdirSync(out, { recursive: true }); await page.setViewportSize({ width: w, height: h });
      for (const [i, [name, draw]] of PICTURES.entries()) {
        await page.setContent(`<html lang="${lang}">${['inter-tight', 'nunito', noto && `noto-sans-${noto.toLowerCase()}`].filter(Boolean).map((f) => `<link rel="stylesheet" href="http://fonts/@fontsource-variable/${f}/index.css">`).join('')}<style>
          * { margin: 0; box-sizing: border-box } body { width: ${w}px; height: ${h}px; overflow: hidden; position: relative }
          h1 { position: absolute; left: 4%; width: 92%; top: ${top}px; text-align: center; text-wrap: balance; white-space: ${device === 'ipad' ? 'nowrap' : 'pre-line'}; color: #fff; font: 900 ${size}px/${noto ? 1.2 : 1.04} ${noto ? `"Noto Sans ${noto} Variable",` : ''} "Nunito Variable"; letter-spacing: ${noto ? 0 : -0.025}em; text-shadow: 0 .05em 0 #0000001f }
          :lang(ko) h1 { word-break: keep-all } .cards { position: absolute; left: ${(w - W * scale) / 2}px; top: ${y - 860 * scale}px; width: ${W}px; transform: scale(${scale}); transform-origin: 0 0 }
        </style>${sky(i, w, h)}<h1 dir="auto"></h1><div class="cards">${draw()}</div></html>`);
        const small = await page.evaluate(async ([t, full, tallest]) => {
          const e = document.querySelector('h1'); e.textContent = t; await document.fonts.ready;
          let s = full; while (s > 40 && (e.scrollWidth > e.clientWidth || e.offsetHeight > tallest)) e.style.fontSize = `${s -= 2}px`; return s / full;
        }, [device === 'ipad' ? words[lang][i].replace(/\n/g, lang === 'ko' ? ' ' : '') : words[lang][i], size, tallest]);
        if (small < 0.55) throw new Error(`${lang}/${device}/${name}: the words are too long`);
        await page.screenshot({ path: join(out, `${name}.jpg`), type: 'jpeg', quality: 92 });
      }
      console.log(`${lang}/${device}`);
    }
    await page.close();
  }));
} finally { await browser.close(); }
