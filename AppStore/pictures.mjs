// Draws the App Store screenshots: node AppStore/pictures.mjs [language ...]
// Five big close-ups of the alarm and skipping it, then one of the paid Extra Tabs: the app's own cards, on a
// night sky that turns to morning, under a few big words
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
const day = (y, name, skipped) => box(skipped ? 40 : 90, y, skipped ? 1240 : 1140, skipped ? -3 : 0, row(`<b style="font-size:84px">${name}</b>`, skipped ? `<b style="font-size:62px;color:#fff;background:${ORANGE};border-radius:90px;padding:18px 44px">Skipped</b>` : `<span style="display:flex;align-items:center;gap:30px;font-size:84px;font-weight:400">6:45 AM<i style="width:34px;height:34px;border-radius:50%;background:${GREEN}"></i></span>`), 'padding:42px 60px;border-radius:76px');
const alarm = (y, time, half, label, badge) => box(50, y, 1220, 0, row(`<div><div style="font:300 190px/1 ${UI};letter-spacing:-6px">${time}<span style="font-size:84px;font-weight:400;letter-spacing:0"> ${half}</span></div><div style="color:${GRAY};margin-top:14px">${label}</div>${badge ? `<b style="display:inline-block;margin-top:22px;font-size:54px;color:#e8730c;background:#ffeede;border-radius:60px;padding:14px 36px">${badge}</b>` : ''}</div>`, toggle), 'padding:50px 60px');
const ZZZ = (s) => `<svg viewBox="0 0 24 24" style="flex:none;width:${s}px;display:block" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"><path d="M3 4h7l-7 8h7M14 8h6l-6 6.500h6M8.500 16h5l-5 5.500h5"/></svg>`;
const ICON = (s) => `<svg viewBox="-150 -145 300 300" style="flex:none;width:${s}px;border-radius:${s * 0.24}px;background:linear-gradient(#ffa21a,#ff6a35)">${CLOCK('#ff8a26', '#fff', '#fff')}</svg>`;
const tab = (x, y, name, inside) => box(x, y, 600, 0, `<b style="font-size:78px">${name}</b><div style="flex:1;display:grid;place-items:center;align-content:center">${inside}</div>`, 'height:700px;padding:52px 56px;display:flex;flex-direction:column');

// Everything sits between y = 860 and 2720.
const PICTURES = [
  ['1-skip', () => box(50, 900, 1220, -4, row(`<svg viewBox="-125 -125 250 250" style="flex:none;width:200px;border-radius:50%;background:#ffecd9">${`<g transform="scale(.72)">${CLOCK(ORANGE, ORANGE, '#fff')}${WAVES(ORANGE)}</g>`}</svg>`, `<div style="flex:1;white-space:nowrap"><b style="font-size:90px">Wake up</b><div style="color:${GRAY};font-size:58px">6:45 AM · in 9h 4m</div></div>`, `<b style="background:${ORANGE};color:#fff;border-radius:200px;padding:44px 66px;font-size:104px;line-height:1;box-shadow:0 24px 50px #ff8f2880">Skip</b>`), 'padding:76px 56px')
    + `<svg viewBox="-110 -115 220 225" style="position:absolute;left:80px;top:1500px;width:1160px;transform:rotate(9deg);overflow:visible;filter:drop-shadow(0 40px 50px #0004)">${CLOCK('#fff', '#ffb03b', INK)}${WAVES('#fff')}</svg>`],
  ['2-skipped', () => box(50, 860, 1220, 0, row(`<div><div style="font:300 200px/1 ${UI};letter-spacing:-6px">6:45<span style="font-size:88px;font-weight:400;letter-spacing:0"> AM</span></div><div style="color:${GRAY};margin-top:16px">Wake up, Weekdays</div></div>`, toggle)) + [['Thursday', 1], ['Friday'], ['Monday'], ['Tuesday'], ['Wednesday']].map(([d, s], i) => day(1330 + i * 270 + (i && 20), d, s)).join('')],
  ['3-undo', () => box(50, 900, 1220, -3, row(`<span style="flex:none;width:190px;height:190px;border-radius:50%;background:#ececf0;color:${GRAY};display:grid;place-items:center">${ZZZ(118)}</span>`, `<div style="flex:1;white-space:nowrap"><b style="font-size:90px">Wake up</b><div style="color:${GRAY};font-size:52px">Skipped tomorrow, 6:45 AM</div></div>`), 'padding:70px 56px')
    + `<div style="position:absolute;left:150px;top:1330px;width:1020px;height:330px;border-radius:200px;background:${ORANGE};color:#fff;display:flex;align-items:center;justify-content:center;gap:50px;font:800 160px/1 ${UI};box-shadow:0 46px 90px #0000004d"><svg viewBox="0 0 24 24" style="width:170px" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M8 4L3.500 8.500 8 13M4 8.500h10a6 6 0 0 1 0 12H9"/></svg>Undo</div>`
    + alarm(1750, '6:45', 'AM', 'Wake up, Weekdays', 'Skipped tomorrow') + alarm(2290, '8:30', 'AM', 'Weekend run, Weekends')],
  ['4-heads-up', () => box(40, 900, 1240, 0, `<div style="display:flex;gap:44px;align-items:center">${ICON(210)}<div style="flex:1;font-size:70px;line-height:1.22"><b style="font-size:84px">Alarm in 1 hour</b><div style="font-weight:600">Wake up</div>Rings at 6:45 AM</div></div>`, 'padding:64px 60px')
    + box(40, 1370, 980, 0, row(`<b style="font-size:104px;color:#ff3b30">Skip Alarm</b>`, `<svg viewBox="-110 -110 220 220" style="width:130px">${CLOCK('#ff3b30', '#ff3b30', '#fff')}</svg>`), 'padding:72px 70px;border-radius:84px')
    + `<svg viewBox="-125 -115 250 225" style="position:absolute;left:250px;top:1760px;width:1040px;transform:rotate(-8deg);overflow:visible;filter:drop-shadow(0 40px 50px #0004)">${CLOCK('#fff', '#ffb03b', INK)}</svg>`],
  ['5-widget', () => box(130, 900, 1060, -3, `<div style="display:flex;align-items:center;justify-content:space-between;font-size:72px;font-weight:700;color:${GRAY}"><svg viewBox="-110 -110 220 220" style="width:150px">${CLOCK(ORANGE, ORANGE, '#fff')}</svg>in 9h 4m</div><div style="font:750 310px/1 'Nunito Variable';letter-spacing:-10px;margin:44px 0 10px;white-space:nowrap">6:45<span style="font:700 120px/1 ${UI};letter-spacing:0"> AM</span></div><div style="font-size:84px;font-weight:600;color:${GRAY}">Wake up</div><div style="margin-top:70px;background:${ORANGE};color:#fff;border-radius:200px;padding:62px;text-align:center;font:800 130px/1 ${UI}">Skip</div>`, 'height:1060px;padding:76px 72px;border-radius:200px')
    + [0, 1, 2, 3, 4, 5, 6, 7].map((k) => `<span style="position:absolute;left:${90 + (k % 4) * 300}px;top:${2120 + (k >> 2) * 310}px;width:240px;height:240px;border-radius:64px;background:#ffffff${k % 3 ? '33' : '4d'}"></span>`).join('')],
  ['6-extra-tabs', () => tab(40, 860, 'Timers', `<svg viewBox="0 0 100 100" style="width:330px"><circle cx="50" cy="50" r="43" fill="none" stroke="#ffe3c8" stroke-width="7"/><circle cx="50" cy="50" r="43" fill="none" stroke="${ORANGE}" stroke-width="7" stroke-linecap="round" stroke-dasharray="167 400" transform="rotate(-90 50 50)"/><text x="50" y="59" text-anchor="middle" font-family="${UI}" font-size="26" fill="${INK}">6:14</text></svg>`)
    + tab(680, 860, 'To-Do', [['Pay bill', 1], ['Call dentist'], ['Buy gifts']].map(([t, d]) => `<div style="display:flex;align-items:center;gap:26px;font-size:62px;margin:18px 0;width:440px;white-space:nowrap;${d ? DONE : ''}">${check(d, 72)}${t}</div>`).join(''))
    + tab(40, 1610, 'Notes', `<div style="width:440px"><b style="font-size:66px">Weekend trip</b>${[92, 78, 60].map((w) => `<i style="display:block;height:26px;border-radius:20px;width:${w}%;background:#dcdce2;margin-top:38px"></i>`).join('')}</div>`)
    + tab(680, 1610, 'Calculator', `<div style="display:grid;grid-template-columns:repeat(3,132px);gap:18px">${['7', '8', '÷', '4', '5', '×', '1', '2', '='].map((t, k) => `<span style="height:104px;border-radius:34px;display:grid;place-items:center;font:500 62px/1 ${UI};background:${k % 3 === 2 ? ORANGE : '#ececf0'};color:${k % 3 === 2 ? '#fff' : INK}">${t}</span>`).join('')}</div>`)
    + box(40, 2370, 1240, 0, row(`<b style="font-size:88px">Extra Tabs</b>`, `<span style="font-size:64px;font-weight:600;color:${GRAY}">One-time purchase</span>`), 'padding:66px 64px;border-radius:110px')],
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
