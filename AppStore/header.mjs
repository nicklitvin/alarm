// Draws the picture for the top of the product page and for search results (iOS 27 and later):
//   node AppStore/header.mjs [language ...]      Out: AppStore/header/<language>.png
// Apple's "universal asset": 5244 x 2950, PNG, no transparency. Apple crops it differently from place to
// place, so whatever matters stays inside SAFE. The words are the first screenshot's caption.
// Needs Chrome and playwright-core (npm install --no-save --prefix build/pw playwright-core).
import { createRequire } from 'node:module';
import { existsSync, mkdirSync, readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const { chromium } = createRequire(join(here, '../build/pw/package.json'))('playwright-core');
const W = 5244, H = 2950, SAFE = { x: 1921, y: 660, w: 1402, h: 962 };
const cx = SAFE.x + SAFE.w / 2, cy = SAFE.y + SAFE.h / 2;
const ENGLISH = ['Skip your alarm before it rings', 'Up early? Let everyone else sleep.'];

// The app icon's clock (1024 x 1024, its centre at 512, 542), big enough for the words to fit inside.
const S = 3.2;
const clock = `<g transform="translate(${cx} ${cy}) scale(${S}) translate(-512 -542)">
  <mask id="gap" maskUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><rect width="1024" height="1024" fill="#fff"/><circle cx="512" cy="542" r="322"/></mask>
  <g mask="url(#gap)"><path d="M330 776L287 830M694 776L737 830" stroke="#fff" stroke-width="48" stroke-linecap="round"/>
  <circle cx="304" cy="311" r="120" fill="#fff"/><circle cx="720" cy="311" r="120" fill="#fff"/></g>
  <circle cx="512" cy="542" r="265" fill="url(#face)" stroke="#fff" stroke-width="50"/></g>`;
// A sleeping street: every window dark but one.
const house = (x, y, s, lit) => `<g transform="translate(${x} ${y}) scale(${s})"><path d="M-130 0V-170L0 -290L130 -170V0Z"/><rect x="62" y="-290" width="38" height="100"/>
  <g fill="${lit ? '#FFE3A1' : '#5F1B30'}"><rect x="-80" y="-150" width="62" height="62" rx="8"/></g><g fill="#5F1B30"><rect x="18" y="-150" width="62" height="62" rx="8"/><rect x="-28" y="-66" width="56" height="66" rx="8"/></g></g>`;
const cloud = (x, y, s, o) => `<g transform="translate(${x} ${y}) scale(${s})" fill="#fff" opacity="${o}"><rect x="-260" y="-70" width="520" height="140" rx="70"/><circle cx="-70" cy="-80" r="120"/><circle cx="90" cy="-60" r="90"/></g>`;
const zzz = (x, y, s) => `<g transform="translate(${x} ${y}) scale(${s})" fill="none" stroke="#fff" stroke-linecap="round" stroke-linejoin="round" opacity=".85">
  <path d="M0 0H60L0 70H60" stroke-width="18"/><path d="M95 -95H140L95 -42H140" stroke-width="14"/><path d="M170 -165H202L170 -127H202" stroke-width="11"/></g>`;
const art = `<svg width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">
  <defs>
    <linearGradient id="sky" x2="0" y2="1"><stop stop-color="#FF9F0A"/><stop offset=".8" stop-color="#FF5E3A"/></linearGradient>
    <linearGradient id="face" x2="0" y2="1"><stop stop-color="#EE6413"/><stop offset="1" stop-color="#D63F22"/></linearGradient>
    <radialGradient id="glow" gradientUnits="userSpaceOnUse" cx="${cx}" cy="${cy + 200}" r="2300"><stop stop-color="#FFE08A" stop-opacity=".75"/><stop offset="1" stop-color="#FFE08A" stop-opacity="0"/></radialGradient>
  </defs>
  <rect width="${W}" height="${H}" fill="url(#sky)"/><rect width="${W}" height="${H}" fill="url(#glow)"/>
  ${cloud(560, 620, 1.25, 0.28)}${cloud(1240, 1240, 0.8, 0.2)}${cloud(4560, 480, 1.1, 0.26)}${cloud(4020, 1080, 0.75, 0.2)}
  <path d="M0 2060Q700 1760 1500 2010T3100 2040T4300 1890T${W} 2000V${H}H0Z" fill="#EF5233"/>
  <path d="M0 2330Q900 2040 1900 2150T3400 2130T${W} 2240V${H}H0Z" fill="#C93A33"/>
  <g fill="#8E2A3A">${house(520, 2230, 1.15)}${house(980, 2165, 0.95)}${house(1400, 2152, 1.05)}${house(3850, 2165, 1)}${house(4270, 2180, 1.2, true)}${house(4760, 2215, 1)}</g>
  ${zzz(660, 1760, 1.3)}${zzz(1250, 1700, 1.1)}${zzz(4860, 1780, 1.2)}
  <path d="M0 2640Q1300 2330 2700 2420T${W} 2540V${H}H0Z" fill="#A32F37"/>
  ${clock}</svg>`;

const wanted = process.argv.slice(2);
const languages = ['en-US', ...readdirSync(here).filter((l) => existsSync(join(here, l, 'captions.json')))].filter((l) => !wanted.length || wanted.includes(l));
mkdirSync(join(here, 'header'), { recursive: true });
const browser = await chromium.launch({ channel: 'chrome' });
const page = await browser.newPage({ viewport: { width: W, height: H } });
for (const lang of languages) {
  const words = lang === 'en-US' ? ENGLISH : JSON.parse(readFileSync(join(here, lang, 'captions.json'), 'utf8'))['01-skip'];
  // The card is the app's own, and the app is in English everywhere.
  await page.setContent(`<html lang="${lang}"><style>
    * { margin: 0; box-sizing: border-box }
    body { width: ${W}px; height: ${H}px; overflow: hidden; color: #fff; text-align: center;
      font-family: -apple-system, "Segoe UI", "Yu Gothic UI", "Malgun Gothic", "Microsoft YaHei UI", "Leelawadee UI", sans-serif }
    :lang(zh-Hant) body { font-family: -apple-system, "Microsoft JhengHei UI", sans-serif }
    :lang(zh-Hans) body { font-family: -apple-system, "Microsoft YaHei UI", sans-serif }
    svg { position: absolute; inset: 0 }
    .in { position: absolute; left: ${SAFE.x}px; width: ${SAFE.w}px }
    h1 { top: ${SAFE.y}px; height: 430px; padding: 0 110px; display: flex; align-items: center; justify-content: center; font-weight: 700; line-height: 1.14 }
    h1 span { text-wrap: balance; word-break: auto-phrase }
    :lang(ko) h1 span { word-break: keep-all }
    :lang(zh-Hans) h1 span, :lang(zh-Hant) h1 span { white-space: nowrap }
    .card { top: ${SAFE.y + 468}px; height: 290px; left: ${SAFE.x + 71}px; width: ${SAFE.w - 142}px; background: #fff; color: #000; border-radius: 88px; padding: 0 60px;
      display: flex; align-items: center; gap: 44px; text-align: left; font-family: -apple-system, "Segoe UI", sans-serif; box-shadow: 0 30px 90px #6b1a0a55 }
    .card svg { position: static; flex: none }
    .card b { display: block; font-size: 82px; font-weight: 700; line-height: 1.2 } .card i { font-style: normal; font-size: 62px; color: #6c6c72 }
    .card u { margin-left: auto; text-decoration: none; background: #FF8F1F; color: #fff; font-weight: 700; font-size: 82px; padding: 28px 64px 34px; border-radius: 99px }
    p { top: ${SAFE.y + 800}px; height: 150px; padding: 0 110px; display: flex; align-items: center; justify-content: center; font-weight: 600; white-space: nowrap }
  </style><body>${art}<h1 class="in"><span dir="auto"></span></h1>
  <div class="in card" dir="ltr"><svg width="150" height="150" viewBox="0 0 150 150"><circle cx="75" cy="75" r="75" fill="#FFE9D6"/><g transform="translate(75 78) scale(.155) translate(-512 -542)" fill="#FF8F1F">
    <circle cx="304" cy="311" r="120"/><circle cx="720" cy="311" r="120"/><circle cx="512" cy="542" r="330" fill="#FFE9D6"/><circle cx="512" cy="542" r="290"/><path d="M400 478L512 542V390" fill="none" stroke="#fff" stroke-width="46" stroke-linecap="round" stroke-linejoin="round"/></g></svg>
    <div><b>Wake up</b><i>6:45 AM · in 9h 3m</i></div><u>Skip</u></div>
  <p class="in"><span dir="auto"></span></p></body></html>`);
  const fits = await page.evaluate(([headline, line]) => {
    const [h1, p] = ['h1', 'p'].map((t) => document.querySelector(t)), [a, b] = ['h1 span', 'p span'].map((t) => document.querySelector(t));
    a.textContent = headline; b.textContent = line;
    const room = (e) => { const c = getComputedStyle(e); return e.clientWidth - parseFloat(c.paddingLeft) * 2; };
    // Two lines and inside the clock: the first line sits where the face is narrower.
    let size = 170, small = 66;
    const lines = () => Math.round(a.offsetHeight / (size * 1.14));
    for (h1.style.fontSize = `${size}px`; size > 100 && (lines() > 2 || a.offsetWidth > room(h1)); ) h1.style.fontSize = `${size -= 2}px`;
    for (p.style.fontSize = `${small}px`; small > 44 && b.offsetWidth > room(p); ) p.style.fontSize = `${small -= 1}px`;
    return lines() <= 2 && a.offsetWidth <= room(h1) && b.offsetWidth <= room(p);
  }, words);
  if (!fits) throw new Error(`${lang}: the words don't fit`);
  await page.screenshot({ path: join(here, 'header', `${lang}.png`) });
  console.log(lang);
}
await browser.close();
