// Generates the five Tide icon concepts as standalone 1024 SVGs.
import { writeFileSync } from 'node:fs';
const dir = new URL('.', import.meta.url).pathname;

// Continuous-corner body: superellipse n=5, 824 wide, centered.
const sq = (() => {
  const n = 5, a = 412, c = 512, pts = [];
  for (let i = 0; i < 360; i++) {
    const t = (i / 360) * 2 * Math.PI, ct = Math.cos(t), st = Math.sin(t);
    pts.push(`${(c + a * Math.sign(ct) * Math.abs(ct) ** (2 / n)).toFixed(1)} ${(c + a * Math.sign(st) * Math.abs(st) ** (2 / n)).toFixed(1)}`);
  }
  return 'M' + pts.join('L') + 'Z';
})();

const arc = (cx, cy, r, a0, a1) => { // degrees, 0 = 12 o'clock, clockwise
  const p = a => [cx + r * Math.sin(a * Math.PI / 180), cy - r * Math.cos(a * Math.PI / 180)].map(v => v.toFixed(1));
  const [x0, y0] = p(a0), [x1, y1] = p(a1);
  return `M${x0} ${y0}A${r} ${r} 0 ${a1 - a0 > 180 ? 1 : 0} 1 ${x1} ${y1}`;
};
const at = (cx, cy, r, a) => [cx + r * Math.sin(a * Math.PI / 180), cy - r * Math.cos(a * Math.PI / 180)];
const swell = (y, amp, wl, phase = 0, x0 = 60, x1 = 980, bottom = 1000) => { // sine line closed to bottom
  let d = `M${x0 - phase} ${y}`;
  d += `Q${x0 - phase + wl / 4} ${y - amp} ${x0 - phase + wl / 2} ${y}`;
  for (let x = x0 - phase + wl; x <= x1 + wl; x += wl / 2) d += `T${x} ${y}`;
  return d + `V${bottom}H${x0 - phase}Z`;
};


// Tapered stroke along cubic segments [[x0,y0,c1x,c1y,c2x,c2y,x1,y1], ...] with radius r(t), t in 0..1.
const bez = (s, t) => { const u = 1 - t; return [0, 1].map(k => u*u*u*s[k] + 3*u*u*t*s[2+k] + 3*u*t*t*s[4+k] + t*t*t*s[6+k]); };
const center = segs => `M${segs[0][0]} ${segs[0][1]}` + segs.map(s => `C${s.slice(2).join(' ')}`).join('');
const taper = (segs, r, n = 60) => {
  const pts = [];
  segs.forEach((s, i) => { for (let j = 0; j < n; j++) pts.push(bez(s, j / n)); if (i === segs.length - 1) pts.push(bez(s, 1)); });
  const L = [], R = [];
  pts.forEach((p, i) => {
    const a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
    let dx = b[0] - a[0], dy = b[1] - a[1]; const m = Math.hypot(dx, dy) || 1; dx /= m; dy /= m;
    const w = r(i / (pts.length - 1));
    L.push([p[0] - dy * w, p[1] + dx * w]); R.push([p[0] + dy * w, p[1] - dx * w]);
  });
  const f = q => q.map(v => v.toFixed(1)).join(' ');
  const r0 = r(0), r1 = r(1);
  return `M${f(L[0])}L${L.slice(1).map(f).join('L')}A${r1} ${r1} 0 0 0 ${f(R[R.length-1])}L${R.reverse().slice(1).map(f).join('L')}A${r0} ${r0} 0 0 0 ${f(L[0])}Z`;
};
const ease = x => x < 0 ? 0 : x > 1 ? 1 : x * x * (3 - 2 * x);

const icon = (defs, art) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
<defs>
<path id="sq" d="${sq}"/>
<clipPath id="clip"><use href="#sq"/></clipPath>
<filter id="drop" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="14" stdDeviation="16" flood-color="#000" flood-opacity="0.32"/></filter>
<linearGradient id="rim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".30"/><stop offset=".35" stop-color="#fff" stop-opacity=".06"/><stop offset="1" stop-color="#fff" stop-opacity=".10"/></linearGradient>
<filter id="soft" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="14"/></filter>
<filter id="blur6" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="6"/></filter>
<filter id="blur3" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="3"/></filter>
${defs}
</defs>
<use href="#sq" fill="#000" filter="url(#drop)"/>
<g clip-path="url(#clip)">
${art}
<use href="#sq" fill="none" stroke="url(#rim)" stroke-width="6"/>
</g>
</svg>`;

const out = {};

// A — Riptide Dial: a glossy orange wave breaks inside a timer dial (deep sea).
{
  const C = 512, R = 286;
  const lipSegs = [[170,704, 330,694, 410,612, 450,502],[450,502, 490,420, 550,385, 632,392],[632,392, 726,400, 764,500, 714,556],[714,556, 676,598, 612,582, 614,534],[614,534, 616,508, 640,498, 662,508]];
  const lip = taper(lipSegs, t => t < .28 ? 6 + 40 * ease(t / .28) : 14 + 32 * (1 - ease((t - .4) / .6)));
  const body = 'M150 900V704H170C330 694 410 612 450 502L496 452C530 470 528 560 584 612C646 664 760 662 880 630V900H150Z';
  out['a-riptide-dial'] = icon(`
<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#23768F"/><stop offset=".55" stop-color="#0D3D53"/><stop offset="1" stop-color="#061E2B"/></linearGradient>
<radialGradient id="sheen" cx=".3" cy=".08" r=".75"><stop offset="0" stop-color="#9FE6F5" stop-opacity=".28"/><stop offset="1" stop-color="#9FE6F5" stop-opacity="0"/></radialGradient>
<linearGradient id="bezel" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#6FC0D4" stop-opacity=".6"/><stop offset=".5" stop-color="#16536B" stop-opacity=".3"/><stop offset="1" stop-color="#02121B" stop-opacity=".6"/></linearGradient>
<radialGradient id="face" cx=".5" cy=".25" r=".85"><stop offset="0" stop-color="#11506B"/><stop offset="1" stop-color="#03141E"/></radialGradient>
<linearGradient id="orange" gradientUnits="userSpaceOnUse" x1="0" y1="380" x2="0" y2="800"><stop offset="0" stop-color="#FFA764"/><stop offset=".35" stop-color="#FF6526"/><stop offset="1" stop-color="#C2330A"/></linearGradient>
<linearGradient id="rimLight" gradientUnits="userSpaceOnUse" x1="0" y1="380" x2="0" y2="620"><stop offset="0" stop-color="#FFF0DE" stop-opacity=".95"/><stop offset="1" stop-color="#FFF0DE" stop-opacity="0"/></linearGradient>
<linearGradient id="teal" gradientUnits="userSpaceOnUse" x1="0" y1="430" x2="0" y2="800"><stop offset="0" stop-color="#3BA3BC"/><stop offset="1" stop-color="#0E4A62"/></linearGradient>
<clipPath id="faceClip"><circle cx="${C}" cy="${C}" r="${R}"/></clipPath>
<mask id="waveMask"><path d="${body}" fill="#fff"/><path d="${lip}" fill="#fff"/></mask>
<linearGradient id="glass" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".14"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></linearGradient>`, `
<rect width="1024" height="1024" fill="url(#bg)"/>
<rect width="1024" height="1024" fill="url(#sheen)"/>
<circle cx="${C}" cy="${C + 18}" r="${R + 46}" fill="#000" opacity=".35" filter="url(#soft)"/>
<circle cx="${C}" cy="${C}" r="${R + 44}" fill="url(#bezel)"/>
<circle cx="${C}" cy="${C}" r="${R + 22}" fill="none" stroke="#021019" stroke-opacity=".55" stroke-width="26"/>
<path d="${arc(C, C, R + 22, 0, 285)}" fill="none" stroke="#FFF4E8" stroke-opacity=".5" stroke-width="26" stroke-linecap="round" filter="url(#blur6)"/>
<path d="${arc(C, C, R + 22, 0, 285)}" fill="none" stroke="#FFF1E2" stroke-width="22" stroke-linecap="round"/>
<circle cx="${C}" cy="${C}" r="${R}" fill="url(#face)"/>
<g clip-path="url(#faceClip)">
  <path d="${swell(500, 26, 300, 40, 150, 900, 900)}" fill="url(#teal)" opacity=".55"/>
  <path d="${swell(560, 18, 220, 0, 150, 900, 900)}" fill="#0B3B50" opacity=".7"/>
  <g transform="translate(0 18)" opacity=".55" filter="url(#blur6)"><path d="${body}"/><path d="${lip}"/></g>
  <g mask="url(#waveMask)">
    <rect width="1024" height="1024" fill="url(#orange)"/>
    <path d="M510 480C534 530 540 580 584 612C646 664 760 662 880 630" fill="none" stroke="#6E1A02" stroke-width="40" opacity=".45" filter="url(#blur6)"/>
    <path d="${center(lipSegs)}" fill="none" stroke="url(#rimLight)" stroke-width="12" stroke-linecap="round" transform="translate(-8 -24)" filter="url(#blur3)"/>
      </g>
  <circle cx="${C}" cy="${C}" r="${R}" fill="none" stroke="#000" stroke-opacity=".55" stroke-width="30" filter="url(#blur6)"/>
  <ellipse cx="${C}" cy="${C - 160}" rx="230" ry="120" fill="url(#glass)"/>
</g>
<circle cx="${at(C, C, R + 22, 285)[0]}" cy="${at(C, C, R + 22, 285)[1]}" r="21" fill="#FF6526" stroke="#FFF1E2" stroke-width="8"/>`);
}

// B — Harvest Moon: an orange moon with a timer ring pulls the tide up beneath it.
{
  const M = [512, 350], r = 160;
  out['b-harvest-moon'] = icon(`
<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#174C66"/><stop offset=".55" stop-color="#0A2C3E"/><stop offset="1" stop-color="#04131C"/></linearGradient>
<radialGradient id="halo" gradientUnits="userSpaceOnUse" cx="${M[0]}" cy="${M[1]}" r="380"><stop offset="0" stop-color="#FF7A35" stop-opacity=".5"/><stop offset=".5" stop-color="#FF7A35" stop-opacity=".12"/><stop offset="1" stop-color="#FF7A35" stop-opacity="0"/></radialGradient>
<radialGradient id="moon" gradientUnits="userSpaceOnUse" cx="${M[0] - 55}" cy="${M[1] - 65}" r="${r * 1.55}"><stop offset="0" stop-color="#FFD7A8"/><stop offset=".45" stop-color="#FF7E38"/><stop offset="1" stop-color="#D23C0A"/></radialGradient>
<linearGradient id="sea1" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2D90AC"/><stop offset=".5" stop-color="#0C3C52"/></linearGradient>
<linearGradient id="sea2" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#1A6884"/><stop offset=".6" stop-color="#072536"/></linearGradient>
<linearGradient id="sea3" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#10506B"/><stop offset=".6" stop-color="#03111A"/></linearGradient>
<radialGradient id="pool" gradientUnits="userSpaceOnUse" cx="512" cy="640" r="260" gradientTransform="translate(512 640) scale(1 .45) translate(-512 -640)"><stop offset="0" stop-color="#FF7A35" stop-opacity=".45"/><stop offset="1" stop-color="#FF7A35" stop-opacity="0"/></radialGradient>
<linearGradient id="glint" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#FFC08E" stop-opacity="0"/><stop offset=".5" stop-color="#FFC08E"/><stop offset="1" stop-color="#FFC08E" stop-opacity="0"/></linearGradient>
<clipPath id="moonClip"><circle cx="${M[0]}" cy="${M[1]}" r="${r}"/></clipPath>`, `
<rect width="1024" height="1024" fill="url(#bg)"/>
<rect width="1024" height="1024" fill="url(#halo)"/>
<circle cx="${M[0]}" cy="${M[1]}" r="${r + 50}" fill="none" stroke="#FFF1E2" stroke-opacity=".13" stroke-width="18"/>
<path d="${arc(M[0], M[1], r + 50, 0, 250)}" fill="none" stroke="#FFF1E2" stroke-opacity=".6" stroke-width="20" stroke-linecap="round" filter="url(#blur6)"/>
<path d="${arc(M[0], M[1], r + 50, 0, 250)}" fill="none" stroke="#FFF1E2" stroke-width="18" stroke-linecap="round"/>
<circle cx="${M[0]}" cy="${M[1] + 14}" r="${r}" fill="#000" opacity=".35" filter="url(#soft)"/>
<circle cx="${M[0]}" cy="${M[1]}" r="${r}" fill="url(#moon)"/>
<g clip-path="url(#moonClip)" fill="#B8360A">
  <circle cx="${M[0] + 50}" cy="${M[1] - 34}" r="32" opacity=".22"/><circle cx="${M[0] - 44}" cy="${M[1] + 52}" r="44" opacity=".18"/><circle cx="${M[0] + 76}" cy="${M[1] + 66}" r="19" opacity=".2"/><circle cx="${M[0] - 76}" cy="${M[1] - 44}" r="15" opacity=".16"/>
  <circle cx="${M[0] + 16}" cy="${M[1] + 20}" r="${r}" fill="none" stroke="#7A1E02" stroke-opacity=".35" stroke-width="40" filter="url(#blur6)"/>
</g>
<path d="M60 660C270 660 380 566 512 566C644 566 754 660 964 660V1000H60Z" fill="url(#sea1)"/>
<path d="M60 660C270 660 380 566 512 566C644 566 754 660 964 660" fill="none" stroke="#A8E8F5" stroke-opacity=".55" stroke-width="6"/>
<path d="M60 720C250 708 370 662 512 662C654 662 774 708 964 720V1000H60Z" fill="url(#sea2)"/>
<path d="M60 720C250 708 370 662 512 662C654 662 774 708 964 720" fill="none" stroke="#6CC4DA" stroke-opacity=".4" stroke-width="5"/>
<path d="M60 800C240 790 380 752 512 754C644 756 784 790 964 800V1000H60Z" fill="url(#sea3)"/>
<path d="M60 800C240 790 380 752 512 754C644 756 784 790 964 800" fill="none" stroke="#4BA6BF" stroke-opacity=".35" stroke-width="5"/>
<rect x="200" y="560" width="624" height="300" fill="url(#pool)"/>
<g fill="url(#glint)">
  <rect x="396" y="598" width="232" height="13" rx="6.5"/><rect x="430" y="630" width="164" height="10" rx="5" opacity=".85"/>
  <rect x="380" y="690" width="264" height="12" rx="6" opacity=".8"/><rect x="438" y="722" width="148" height="9" rx="4.5" opacity=".6"/>
  <rect x="404" y="782" width="216" height="10" rx="5" opacity=".55"/><rect x="456" y="818" width="112" height="8" rx="4" opacity=".4"/>
</g>
<circle cx="${at(M[0], M[1], r + 50, 250)[0]}" cy="${at(M[0], M[1], r + 50, 250)[1]}" r="17" fill="#FFF1E2"/>`);
}

// C — Paper Dial: paper-cut tide layers rise inside a dusk clock face (plum).
{
  const C = 512, R = 292;
  const ticks = Array.from({ length: 60 }, (_, i) => {
    const a = i * 6, major = i % 5 === 0, done = i < 42;
    const [x0, y0] = at(C, C, R + 34, a), [x1, y1] = at(C, C, R + (major ? 72 : 56), a);
    return `<line x1="${x0.toFixed(1)}" y1="${y0.toFixed(1)}" x2="${x1.toFixed(1)}" y2="${y1.toFixed(1)}" stroke="${done ? '#FF7A35' : '#F4D9C6'}" stroke-opacity="${done ? 1 : .28}" stroke-width="${major ? 13 : 7}" stroke-linecap="round"/>`;
  }).join('');
  const layers = [
    [438, 24, 300, 0, '#FF9A55'], [500, 28, 260, 90, '#FF6E2C'], [562, 30, 300, 40, '#EE4E16'],
    [624, 28, 280, 130, '#BE300F'], [688, 26, 320, 60, '#841D36'], [752, 22, 300, 160, '#4A1438'],
  ].map(([y, amp, wl, ph, col]) => `<path d="${swell(y, amp, wl, ph, 180, 860, 860)}" fill="${col}" stroke="#FFE6CF" stroke-opacity=".4" stroke-width="3" filter="url(#paper)"/>`).join('');
  out['c-paper-dial'] = icon(`
<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#6E2F5B"/><stop offset=".55" stop-color="#3E1739"/><stop offset="1" stop-color="#230C24"/></linearGradient>
<radialGradient id="glow" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#FF7A35" stop-opacity=".3"/><stop offset="1" stop-color="#FF7A35" stop-opacity="0"/></radialGradient>
<linearGradient id="sky" gradientUnits="userSpaceOnUse" x1="0" y1="220" x2="0" y2="520"><stop offset="0" stop-color="#FFF6EC"/><stop offset="1" stop-color="#FFD9B8"/></linearGradient>
<radialGradient id="sun" cx=".4" cy=".35" r=".7"><stop offset="0" stop-color="#FFB27A"/><stop offset="1" stop-color="#FF5A1F"/></radialGradient>
<radialGradient id="sunGlow" cx=".5" cy=".5" r=".5"><stop offset="0" stop-color="#FF8A3D" stop-opacity=".5"/><stop offset="1" stop-color="#FF8A3D" stop-opacity="0"/></radialGradient>
<filter id="paper" x="-10%" y="-30%" width="120%" height="160%"><feDropShadow dx="0" dy="-7" stdDeviation="8" flood-color="#2A0A1A" flood-opacity=".5"/></filter>
<filter id="lift" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="10" stdDeviation="12" flood-color="#12030F" flood-opacity=".6"/></filter>
<clipPath id="faceClip"><circle cx="${C}" cy="${C}" r="${R}"/></clipPath>`, `
<rect width="1024" height="1024" fill="url(#bg)"/>
<circle cx="${C}" cy="${C}" r="430" fill="url(#glow)"/>
${ticks}
<circle cx="${C}" cy="${C}" r="${R + 8}" fill="#FFF3E6" filter="url(#lift)"/>
<circle cx="${C}" cy="${C}" r="${R}" fill="url(#sky)"/>
<g clip-path="url(#faceClip)">
  <circle cx="${C}" cy="380" r="180" fill="url(#sunGlow)"/>
  <circle cx="${C}" cy="392" r="104" fill="url(#sun)"/>
  ${layers}
  <circle cx="${C}" cy="${C}" r="${R}" fill="none" stroke="#3A0F25" stroke-opacity=".35" stroke-width="22" filter="url(#blur6)"/>
</g>`);
}

// D — Notch Spill: a glossy orange tide pours out of the notch and curls into a timer sweep (near-black).
{
  const segs = [[512,196, 512,300, 318,330, 300,500],[300,500, 282,670, 420,780, 580,766],[580,766, 730,752, 800,630, 764,520],[764,520, 736,436, 630,430, 606,500],[606,500, 590,548, 630,580, 670,556]];
  const tube = taper(segs, t => t < .12 ? 74 - 54 * ease(t / .12) : t < .5 ? 20 + 52 * ease((t - .12) / .38) : 72 - 46 * ((t - .5) / .5) ** 1.2);
  const line = center(segs);
  out['d-notch-spill'] = icon(`
<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2E2E35"/><stop offset=".6" stop-color="#141417"/><stop offset="1" stop-color="#070708"/></linearGradient>
<radialGradient id="glow" gradientUnits="userSpaceOnUse" cx="540" cy="580" r="380"><stop offset="0" stop-color="#FF5A1F" stop-opacity=".32"/><stop offset="1" stop-color="#FF5A1F" stop-opacity="0"/></radialGradient>
<linearGradient id="tube" gradientUnits="userSpaceOnUse" x1="300" y1="200" x2="760" y2="800"><stop offset="0" stop-color="#FFA060"/><stop offset=".5" stop-color="#FF5A1F"/><stop offset="1" stop-color="#D93C08"/></linearGradient>
<linearGradient id="notchRim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#fff" stop-opacity=".22"/></linearGradient>
<mask id="tubeMask"><path d="${tube}" fill="#fff"/><path d="${line}" fill="none" stroke="#fff" stroke-width="44" stroke-linecap="round"/></mask>`, `
<rect width="1024" height="1024" fill="url(#bg)"/>
<rect width="1024" height="1024" fill="url(#glow)"/>
<path d="${tube}" fill="#000" opacity=".6" transform="translate(0 24)" filter="url(#soft)"/>
<g mask="url(#tubeMask)">
  <rect width="1024" height="1024" fill="#B02C06"/>
  <g transform="translate(-6 -8)" filter="url(#blur6)"><path d="${tube}" fill="url(#tube)"/><path d="${line}" fill="none" stroke="url(#tube)" stroke-width="44" stroke-linecap="round"/></g>
  <path d="${line}" pathLength="1" stroke-dasharray="0 .1 .78 1" fill="none" stroke="#FFE3C6" stroke-width="14" stroke-linecap="round" opacity=".8" transform="translate(-18 -20)" filter="url(#blur3)"/>
  <path d="${line}" fill="none" stroke="#6E1500" stroke-width="34" stroke-linecap="round" opacity=".45" transform="translate(26 30)" filter="url(#blur6)"/>
</g>
<path d="M332 60H692V150C692 186 668 210 632 210H392C356 210 332 186 332 150Z" fill="#000"/>
<path d="M332 150C332 186 356 210 392 210H632C668 210 692 186 692 150" fill="none" stroke="url(#notchRim)" stroke-width="4"/>
<ellipse cx="512" cy="214" rx="60" ry="10" fill="#FF7A35" opacity=".35" filter="url(#blur6)"/>
<circle cx="636" cy="146" r="10" fill="#1B2A3A"/><circle cx="633" cy="143" r="3" fill="#5D7A99"/>`);
}

// E — Ink Wave: a woodblock-print wave rolls in from the right edge under an ink-ringed sun (cream paper).
{
  const segs = [[1060,380, 900,250, 700,226, 590,272],[590,272, 480,316, 420,400, 432,480],[432,480, 444,560, 530,590, 572,540],[572,540, 592,512, 586,488, 562,484]];
  const lip = taper(segs, t => 14 + 44 * (1 - ease((t - .3) / .7)));
  const body = 'M960 288V960H80V880C260 870 420 800 520 700C590 630 624 560 640 480C660 400 720 330 800 306C870 290 920 288 960 288Z';
  out['e-ink-wave'] = icon(`
<linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FAF4EA"/><stop offset="1" stop-color="#E8D9C2"/></linearGradient>
<filter id="grain"><feTurbulence type="fractalNoise" baseFrequency=".9" numOctaves="2" seed="4"/><feColorMatrix values="0 0 0 0 .35  0 0 0 0 .25  0 0 0 0 .15  0 0 0 .09 0"/></filter>
<linearGradient id="orange" gradientUnits="userSpaceOnUse" x1="0" y1="240" x2="0" y2="900"><stop offset="0" stop-color="#FF9A55"/><stop offset=".45" stop-color="#FF5A1F"/><stop offset="1" stop-color="#C8360A"/></linearGradient>
<radialGradient id="sun" cx=".4" cy=".35" r=".7"><stop offset="0" stop-color="#FF8A3D"/><stop offset="1" stop-color="#E2400A"/></radialGradient>`, `
<rect width="1024" height="1024" fill="url(#bg)"/>
<rect width="1024" height="1024" filter="url(#grain)"/>
<circle cx="292" cy="300" r="80" fill="url(#sun)" stroke="#23202A" stroke-width="16"/>
<path d="${arc(292, 300, 124, 0, 260)}" fill="none" stroke="#23202A" stroke-width="18" stroke-linecap="round"/>
<circle cx="${at(292, 300, 124, 260)[0]}" cy="${at(292, 300, 124, 260)[1]}" r="20" fill="#23202A"/>
<g fill="#23202A" stroke="#23202A" stroke-width="36" stroke-linejoin="round"><path d="${body}"/><path d="${lip}"/></g>
<g fill="url(#orange)"><path d="${body}"/><path d="${lip}"/></g>
<path d="${center(segs)}" pathLength="1" stroke-dasharray=".8 1" fill="none" stroke="#FFE7CF" stroke-width="14" stroke-linecap="round" opacity=".9" transform="translate(4 -6)"/>
<g fill="none" stroke-linecap="round">
  <path d="M960 450C880 452 780 458 730 510C690 552 690 630 640 700C590 770 470 830 330 870" stroke="#FFE7CF" stroke-width="14" opacity=".85"/>
  <path d="M960 560C890 566 820 586 790 640C760 700 740 770 660 830C610 868 540 900 480 920" stroke="#A82A06" stroke-width="16" opacity=".5"/>
  </g>`);
}

for (const [name, svg] of Object.entries(out)) writeFileSync(`${dir}${name}.svg`, svg);
console.log(Object.keys(out).join('\n'));
