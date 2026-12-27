(() => {
  'use strict';

  const heroSection = document.querySelector('.hero-stage');
  const field = document.querySelector('.current');
  const silk = document.querySelector('#silk');
  const wind = document.querySelector('#wind');
  if (!heroSection || !field || !silk || !wind) return;

  const back = silk.getContext('2d');
  const front = wind.getContext('2d');
  if (!back || !front) return;

  // Restrained accent palette for hero micro-dust on crisp white paper
  const palette = [
    '#5e35e5',
    '#7950f7',
    '#9b76f7',
    '#4c7ef3',
    '#3aa6e8',
    '#b874e6'
  ];

  const narrow = matchMedia('(max-aspect-ratio: 9/10), (max-width: 700px)');
  const clamp = (v, min = 0, max = 1) => Math.max(min, Math.min(max, v));
  const smoothstep = x => {
    const a = clamp(x);
    return a * a * (3 - 2 * a);
  };

  let width = 0;
  let height = 0;
  let small = false;
  let headH = 68;
  let clearings = [];
  let seed = 20261226;
  let frame = 0;
  let time = 0;
  let previous = null;
  let heroVisible = true;

  const mouse = { x: 0, y: 0, tx: 0, ty: 0, force: 0, over: false };
  const ribbons = [];
  const motes = [];
  let cachedStrandGrads = [];

  function rand() {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return seed / 4294967296;
  }

  function curveY(nx, offsetNorm, t, smallScreen) {
    if (smallScreen) {
      return (
        0.54 +
        Math.sin(nx * Math.PI * 1.45 - 0.5 + t * 0.22) * 0.13 +
        Math.cos(nx * Math.PI * 2.3 + t * 0.16) * 0.045 +
        offsetNorm
      );
    }
    return (
      0.60 -
      0.24 * smoothstep((nx - 0.08) / 0.84) +
      Math.sin(nx * Math.PI * 1.85 - 0.65 + t * 0.24) * 0.125 +
      Math.cos(nx * Math.PI * 3.1 + t * 0.14) * 0.035 +
      offsetNorm
    );
  }

  function fieldMask(x, y) {
    if (x < -12 || x > width + 12 || y < headH * 0.55 || y > height + 12) return 0;
    const dxCenter = Math.abs(x - width * 0.5);
    let minGap = Infinity;
    for (let i = 0; i < clearings.length; i++) {
      const r = clearings[i];
      const gap = Math.max(dxCenter - r.width * 0.52, r.top - y, y - r.bottom);
      if (gap < minGap) minGap = gap;
    }
    const textHalo = smoothstep((minGap + 12) / Math.min(width * 0.14, 150));
    const topFade = smoothstep((y - headH * 0.72) / (headH * 0.95));
    const bottomFade = smoothstep((height - y) / 72);
    const edgeFade = smoothstep(Math.min(x, width - x) / 48);
    const centerVeil = small ? 1 : 0.28 + 0.72 * smoothstep(dxCenter / (width * 0.3));
    return textHalo * topFade * bottomFade * (0.35 + 0.65 * edgeFade) * centerVeil;
  }

  // Zero ctx.filter blur() — pure GPU-friendly soft radial gradients painted once per resize
  function paintStaticAurora() {
    back.save();
    back.setTransform(1, 0, 0, 1, 0, 0);
    back.clearRect(0, 0, back.canvas.width, back.canvas.height);
    back.restore();
    const blobs = small
      ? [
          { x: 0.20, y: 0.34, rx: 0.52, ry: 0.32, c: 'rgba(116, 86, 245, 0.085)' },
          { x: 0.80, y: 0.66, rx: 0.54, ry: 0.34, c: 'rgba(72, 141, 248, 0.08)' },
          { x: 0.52, y: 0.76, rx: 0.46, ry: 0.28, c: 'rgba(199, 121, 232, 0.06)' }
        ]
      : [
          { x: 0.15, y: 0.58, rx: 0.38, ry: 0.34, c: 'rgba(96, 62, 235, 0.075)' },
          { x: 0.44, y: 0.72, rx: 0.36, ry: 0.28, c: 'rgba(199, 121, 232, 0.055)' },
          { x: 0.80, y: 0.36, rx: 0.38, ry: 0.36, c: 'rgba(72, 141, 248, 0.075)' },
          { x: 0.88, y: 0.64, rx: 0.30, ry: 0.28, c: 'rgba(130, 96, 246, 0.055)' }
        ];

    for (let i = 0; i < blobs.length; i++) {
      const b = blobs[i];
      const cx = b.x * width;
      const cy = b.y * height;
      const r = Math.max(b.rx * width, b.ry * height);
      const grad = back.createRadialGradient(cx, cy, 0, cx, cy, r);
      grad.addColorStop(0, b.c);
      grad.addColorStop(0.55, b.c.replace(/[\d.]+\)$/, m => `${(parseFloat(m) * 0.35).toFixed(3)})`));
      grad.addColorStop(1, 'rgba(255, 255, 255, 0)');
      back.fillStyle = grad;
      back.beginPath();
      back.arc(cx, cy, r, 0, Math.PI * 2);
      back.fill();
    }
  }

  function renderFrame(dt) {
    time += dt;

    const follow = 1 - Math.exp(-dt * 6.5);
    mouse.x += (mouse.tx - mouse.x) * follow;
    mouse.y += (mouse.ty - mouse.y) * follow;
    mouse.force += (Number(mouse.over) - mouse.force) * follow;

    // Clear the full physical backing store so fractional DPR (e.g. 1.5x) never leaves a 1px residue streak.
    front.save();
    front.setTransform(1, 0, 0, 1, 0, 0);
    front.clearRect(0, 0, front.canvas.width, front.canvas.height);
    front.restore();

    // Layer A: Smooth C-infinity continuous silk strands with cached gradients
    const strandSteps = small ? 42 : 64;
    const sigma2 = small ? 90 * 90 : 125 * 125;
    const cutoff2 = sigma2 * 6;
    const pts = new Float32Array((strandSteps + 1) * 2);
    front.lineCap = 'round';
    front.lineJoin = 'round';

    for (let rIdx = 0; rIdx < ribbons.length; rIdx++) {
      const r = ribbons[rIdx];
      for (let i = 0; i <= strandSteps; i++) {
        const nx = i / strandSteps;
        let x = nx * (width + 40) - 20;
        const harmonic =
          Math.sin(nx * r.freq + time * r.speed + r.phase) * r.amp +
          Math.cos(nx * (r.freq * 0.6) - time * (r.speed * 0.7)) * (r.amp * 0.45);
        let y = curveY(nx, r.offset + harmonic, time * 0.45, small) * height;

        if (mouse.force > 0.01) {
          const dx = x - mouse.x;
          const dy = y - mouse.y;
          const d2 = dx * dx + dy * dy;
          if (d2 < cutoff2) {
            const push = 0.22 * mouse.force * Math.exp(-d2 / (2 * sigma2));
            x += dx * push;
            y += dy * push;
          }
        }
        pts[i * 2] = x;
        pts[i * 2 + 1] = y;
      }

      front.strokeStyle = cachedStrandGrads[rIdx];
      front.lineWidth = r.width;
      front.beginPath();
      front.moveTo(pts[0], pts[1]);
      for (let i = 2; i < pts.length - 2; i += 2) {
        const midX = (pts[i] + pts[i + 2]) * 0.5;
        const midY = (pts[i + 1] + pts[i + 3]) * 0.5;
        front.quadraticCurveTo(pts[i], pts[i + 1], midX, midY);
      }
      front.lineTo(pts[pts.length - 2], pts[pts.length - 1]);
      front.stroke();
    }

    // Layer B: Crisp circular micro-dust with gentle optical glow
    const pushR = small ? 130 : 185;
    const pushR2 = pushR * pushR;

    for (let i = 0; i < motes.length; i++) {
      const m = motes[i];
      m.nx += m.speed * dt;
      if (m.nx > 1.04) m.nx -= 1.08;

      const wave =
        Math.sin(m.nx * Math.PI * 3.2 + time * m.wobbleSpeed + m.phase) * m.wobbleAmp +
        Math.cos(time * 0.65 + m.phase) * 0.008;

      let x = m.nx * width + Math.sin(time * 0.45 + m.phase) * 4;
      let y = curveY(m.nx, m.offset + wave, time * 0.45, small) * height;

      let boost = 0;
      if (mouse.force > 0.01) {
        const dx = x - mouse.x;
        const dy = y - mouse.y;
        const d2 = dx * dx + dy * dy;
        if (d2 < pushR2 && d2 > 0.01) {
          const d = Math.sqrt(d2);
          const factor = smoothstep(1 - d / pushR) * mouse.force;
          const inv = 1 / d;
          const rx = dx * inv;
          const ry = dy * inv;
          x += (rx * 24 - ry * 14) * factor;
          y += (ry * 24 + rx * 14) * factor;
          boost = factor;
        }
      }

      const vis = fieldMask(x, y);
      if (vis < 0.025) continue;

      const twinkle = 0.75 + 0.25 * Math.sin(time * m.twinkleSpeed + m.phase);
      const alpha = Math.min(0.84, vis * m.alpha * twinkle * (1 + boost * 0.55));
      if (alpha < 0.025) continue;

      front.fillStyle = m.color;
      if (m.bokeh) {
        front.globalAlpha = alpha * 0.14;
        front.beginPath();
        front.arc(x, y, m.radius * (2.6 + boost * 0.6), 0, Math.PI * 2);
        front.fill();
      }
      front.globalAlpha = alpha;
      front.beginPath();
      front.arc(x, y, m.radius * (1 + boost * 0.24), 0, Math.PI * 2);
      front.fill();
    }
    front.globalAlpha = 1;
  }

  function buildGradients() {
    cachedStrandGrads = ribbons.map(r => {
      const grad = front.createLinearGradient(0, height * 0.5, width, height * 0.5);
      grad.addColorStop(0, 'rgba(105, 66, 219, 0)');
      grad.addColorStop(0.22, r.c1);
      grad.addColorStop(0.55, r.c2);
      grad.addColorStop(0.84, r.c3);
      grad.addColorStop(1, 'rgba(72, 141, 248, 0)');
      return grad;
    });
  }

  function resize() {
    const box = field.getBoundingClientRect();
    width = box.width;
    height = box.height;
    if (!width || !height) return;

    small = narrow.matches;
    const headerEl = document.querySelector('.site-header');
    headH = headerEl ? headerEl.getBoundingClientRect().height : 68;

    clearings = ['.hero-pill', '.headline', '.hero-intro', '.hero-actions']
      .map(sel => {
        const el = document.querySelector(sel);
        if (!el) return null;
        const r = el.getBoundingClientRect();
        return { width: r.width, top: r.top - box.top, bottom: r.bottom - box.top };
      })
      .filter(Boolean);

    // Cap DPR at 1.5 for crisp visuals with ~44% less GPU pixel fill than DPR 2.0
    const dpi = Math.min(window.devicePixelRatio || 1, 1.5);
    for (const ctx of [back, front]) {
      ctx.canvas.width = Math.ceil(width * dpi);
      ctx.canvas.height = Math.ceil(height * dpi);
      ctx.setTransform(dpi, 0, 0, dpi, 0, 0);
    }

    mouse.tx = mouse.x = width * 0.5;
    mouse.ty = mouse.y = height * 0.5;
    mouse.force = 0;

    seed = 20261226;
    ribbons.length = 0;
    motes.length = 0;

    const strandCount = small ? 8 : 12;
    for (let i = 0; i < strandCount; i++) {
      const t = i / Math.max(1, strandCount - 1) - 0.5;
      ribbons.push({
        offset: t * (small ? 0.24 : 0.29),
        amp: 0.015 + rand() * 0.028,
        freq: 3.4 + rand() * 3.8,
        speed: (0.16 + rand() * 0.20) * (i % 2 === 0 ? 1 : -1),
        phase: rand() * Math.PI * 2,
        width: 0.65 + rand() * 0.55,
        c1: i % 3 === 0 ? 'rgba(92, 55, 229, 0.13)' : 'rgba(72, 141, 248, 0.11)',
        c2: i % 2 === 0 ? 'rgba(130, 92, 248, 0.16)' : 'rgba(199, 121, 232, 0.12)',
        c3: 'rgba(69, 185, 223, 0.11)'
      });
    }

    const moteCount = small ? 85 : 145;
    for (let i = 0; i < moteCount; i++) {
      const ambient = i % 5 === 0;
      const spread = ambient ? 0.36 : 0.15;
      const gaussian = (rand() + rand() - 1) * spread;
      const radius = ambient ? 0.8 + rand() * 1.0 : 0.85 + Math.pow(rand(), 1.65) * 1.55;
      motes.push({
        nx: rand() * 1.08 - 0.04,
        offset: gaussian,
        speed: 0.007 + rand() * 0.013,
        wobbleSpeed: 0.32 + rand() * 0.5,
        wobbleAmp: 0.011 + rand() * 0.022,
        twinkleSpeed: 0.8 + rand() * 1.4,
        phase: rand() * Math.PI * 2,
        radius,
        bokeh: radius > 1.7,
        color: palette[Math.floor(rand() * palette.length)],
        alpha: ambient ? 0.20 + rand() * 0.24 : 0.32 + rand() * 0.44
      });
    }

    buildGradients();
    paintStaticAurora();
    renderFrame(0);
  }

  const shouldAnimate = () => !document.hidden && heroVisible && window.LilySite?.motion;

  function tick(stamp) {
    frame = 0;
    if (!shouldAnimate()) return;
    if (previous == null) previous = stamp;
    const dt = Math.min(stamp - previous, 50) / 1000;
    previous = stamp;
    renderFrame(dt);
    frame = requestAnimationFrame(tick);
  }

  function sync() {
    if (frame) cancelAnimationFrame(frame);
    frame = 0;
    previous = null;
    if (shouldAnimate()) {
      frame = requestAnimationFrame(tick);
    }
  }

  // Completely stop Canvas redraws once the hero scrolls out of viewport!
  if ('IntersectionObserver' in window) {
    const io = new IntersectionObserver(entries => {
      heroVisible = entries[0]?.isIntersecting ?? true;
      sync();
    }, { threshold: 0 });
    io.observe(heroSection);
  }

  window.addEventListener('pointermove', event => {
    if (event.pointerType === 'touch' || !heroVisible || !window.LilySite?.motion) return;
    const box = field.getBoundingClientRect();
    if (event.clientY > box.bottom) {
      mouse.over = false;
      return;
    }
    mouse.over = true;
    mouse.tx = event.clientX - box.left;
    mouse.ty = event.clientY - box.top;
  }, { passive: true });

  document.documentElement.addEventListener('pointerleave', () => {
    mouse.over = false;
  });

  window.addEventListener('lily:motion', sync);
  window.addEventListener('lily:lang', resize);
  new ResizeObserver(resize).observe(field);
  sync();
})();
