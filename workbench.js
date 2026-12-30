(() => {
  'use strict';

  const showcase = document.querySelector('#showcase');
  if (!showcase) return;

  // --- Showcase Mode Tabs (Live Screenshot vs Interactive Canvas) ---
  const modeButtons = Array.from(showcase.querySelectorAll('[data-stage-tab]'));
  const themeButtons = Array.from(showcase.querySelectorAll('[data-shot-theme]'));
  const segGroups = Array.from(showcase.querySelectorAll('.segmented'));
  const shotImg = showcase.querySelector('#live-shot');
  const shotFrame = showcase.querySelector('.shot-frame');
  const stagePanel = showcase.querySelector('.stage-shell');
  let shotTheme = 'light';
  let swapToken = 0;
  stagePanel.dataset.theme = shotTheme;

  // --- Sliding pill thumb for segmented controls ---
  function syncThumb(group, instant = false) {
    const active = group.querySelector('button[aria-pressed="true"]');
    const thumb = group.querySelector('.seg-thumb');
    if (!active || !thumb) return;
    if (instant) group.classList.remove('seg-ready');
    thumb.style.width = `${active.offsetWidth}px`;
    thumb.style.transform = `translate3d(${active.offsetLeft}px, 0, 0)`;
    if (instant) {
      void thumb.offsetWidth;
      requestAnimationFrame(() => group.classList.add('seg-ready'));
    }
  }

  for (const group of segGroups) {
    const thumb = document.createElement('span');
    thumb.className = 'seg-thumb';
    thumb.setAttribute('aria-hidden', 'true');
    group.prepend(thumb);
    group.classList.add('has-thumb');
    syncThumb(group, true);
  }

  function syncAllThumbs(instant = false) {
    for (const group of segGroups) syncThumb(group, instant);
  }

  window.addEventListener('resize', () => {
    syncAllThumbs(true);
    syncToolThumb(true);
  }, { passive: true });
  if (document.fonts && document.fonts.ready) {
    document.fonts.ready.then(() => {
      syncAllThumbs(true);
      syncToolThumb(true);
    });
  }

  function updateScreenshot(animate = false) {
    if (!shotImg) return;
    const langCode = window.LilySite?.en ? 'en' : 'zh';
    const nextSrc = `assets/screenshots/desktop-${langCode}-${shotTheme}.png`;
    const themeLabel = {
      light: { zh: '浅色', en: 'light' },
      dark: { zh: '深色', en: 'dark' },
      paper: { zh: '纸张', en: 'paper' }
    }[shotTheme];
    const altZh = `LilygoBox ${themeLabel.zh}主题桌面应用完整窗口，展示智能体工作流画布与侧边导航`;
    const altEn = `LilygoBox desktop window in ${themeLabel.en} theme showing the agent workflow canvas and navigation`;
    const nextAlt = window.LilySite?.t(altZh, altEn) || altZh;
    const token = ++swapToken;

    if (shotImg.getAttribute('src') === nextSrc) {
      shotImg.alt = nextAlt;
      return;
    }

    if (!animate || !shotFrame) {
      shotImg.setAttribute('src', nextSrc);
      shotImg.alt = nextAlt;
      return;
    }

    const prevSrc = shotImg.getAttribute('src');
    const preloader = new Image();
    preloader.onload = () => {
      if (token !== swapToken) return;
      for (const old of shotFrame.querySelectorAll('.shot-ghost')) old.remove();
      const ghost = document.createElement('img');
      ghost.className = 'shot-ghost';
      ghost.src = prevSrc;
      ghost.alt = '';
      ghost.setAttribute('aria-hidden', 'true');
      shotFrame.appendChild(ghost);
      shotImg.setAttribute('src', nextSrc);
      shotImg.alt = nextAlt;
      void ghost.offsetWidth;
      requestAnimationFrame(() => ghost.classList.add('is-fading'));
      window.setTimeout(() => {
        if (ghost.parentNode) ghost.remove();
      }, 360);
    };
    preloader.onerror = () => {
      if (token !== swapToken) return;
      shotImg.setAttribute('src', nextSrc);
      shotImg.alt = nextAlt;
    };
    preloader.src = nextSrc;
  }

  for (const btn of modeButtons) {
    btn.addEventListener('click', () => {
      const mode = btn.dataset.stageTab;
      if (stagePanel.dataset.tab === mode) return;
      stagePanel.dataset.tab = mode;
      for (const b of modeButtons) b.setAttribute('aria-pressed', String(b === btn));
      syncAllThumbs(false);
      if (mode === 'interactive') {
        requestAnimationFrame(() => {
          syncAllThumbs(true);
          syncToolThumb(true);
          draw();
        });
      }
    });
  }

  for (const btn of themeButtons) {
    btn.addEventListener('click', () => {
      const nextTheme = btn.dataset.shotTheme || 'light';
      if (shotTheme === nextTheme) return;
      shotTheme = nextTheme;
      stagePanel.dataset.theme = shotTheme;
      for (const b of themeButtons) b.setAttribute('aria-pressed', String(b === btn));
      syncAllThumbs(false);
      updateScreenshot(true);
    });
  }

  window.addEventListener('lily:lang', () => {
    updateScreenshot(true);
    syncAllThumbs(true);
    relabel();
    draw();
  });

  // --- Interactive Agent Workflow + T-Display-P4 Demo ---
  const app = showcase.querySelector('.preview .app');
  if (!app) return;

  const $ = selector => app.querySelector(selector);
  const all = selector => Array.from(app.querySelectorAll(selector));
  const stage = $('.stage');
  const scene = $('.scene');
  const hardware = $('.hardware');
  const commands = $('#commands');
  const nodes = all('.node');
  const routes = all('.wires path');
  const ports = $('#ports');
  const scaleControls = all('[data-scale]');
  const clamp = (value, min, max) => Math.max(min, Math.min(value, max));
  const say = (zh, en) => window.LilySite?.en ? en : zh;
  const inFlow = () => app.dataset.view === 'flow';
  const homeView = { scale: 100, x: 0, y: 0 };
  const view = { ...homeView };
  let mode = 'select';
  let drag = null;
  let lastTrigger;
  let brightness = 80;

  function relabel() {
    hardware.setAttribute('aria-label', inFlow()
      ? say('T-Display-P4：打开设备控制', 'T-Display-P4: open device controls')
      : say('T-Display-P4：切换示例亮度', 'T-Display-P4: cycle brightness presets'));
    for (const b of all('button[aria-label]')) b.title = b.getAttribute('aria-label');
    const dn = $('.display-node');
    if (dn) dn.title = say('拖动滑块调整演示亮度', 'Drag the slider to adjust demo brightness');
  }

  function setBrightness(value) {
    brightness = clamp(+value, 10, 100);
    app.style.setProperty('--level', `${(brightness - 10) / 90 * 100}%`);
    app.style.setProperty('--light', String(.15 + brightness * .011));
    for (const input of all('input[type=range]')) {
      input.value = brightness;
      input.setAttribute('aria-valuetext', `${brightness}%`);
    }
    const bar = $('#p4-level-bar');
    if (bar) bar.setAttribute('width', String((brightness / 100 * 84).toFixed(1)));
    for (const label of all('.percent')) label.textContent = `${brightness}%`;
    for (const button of all('.presets button')) {
      button.setAttribute('aria-pressed', String(+button.dataset.preset === brightness));
    }
  }
  for (const input of all('input[type=range]')) {
    input.addEventListener('input', () => setBrightness(input.value));
  }

  function bounds(element) {
    const origin = scene.getBoundingClientRect();
    const box = element.getBoundingClientRect();
    const k = inFlow() ? view.scale / 100 : 1;
    const left = (box.left - origin.left) / k;
    const top = (box.top - origin.top) / k;
    const w = box.width / k, h = box.height / k;
    return { left, top, w, h, x: left + w / 2, y: top + h / 2 };
  }

  function draw() {
    if (!inFlow() || stagePanel.dataset.tab !== 'interactive') return;
    const compact = getComputedStyle(scene).getPropertyValue('--stack').trim() === '1';
    const [lead, link, light] = nodes.map(bounds);
    const board = bounds(hardware);
    if (!lead.w || !board.w) return;
    const connections = [[lead, link], [lead, light], [link, board], [light, board]];
    const sockets = new Map();
    connections.forEach(([a, b], index) => {
      const vertical = compact && (index === 1 || index === 2);
      const direction = (vertical ? b.y - a.y : b.x - a.x) < 0 ? -1 : 1;
      const x = a.x + (vertical ? 0 : direction * (a.w / 2 + 1));
      const y = a.y + (vertical ? direction * (a.h / 2 + 1) : 0);
      const u = b.x - (vertical ? 0 : direction * (b.w / 2 + (b === board ? -1 : 1)));
      const v = b.y - (vertical ? direction * (b.h / 2 + 1) : 0);
      const bend = direction * Math.max(12, Math.abs(vertical ? v - y : u - x) * .58);
      const path = vertical ? `M${x} ${y}C${x} ${y + bend} ${u} ${v - bend} ${u} ${v}`
                            : `M${x} ${y}C${x + bend} ${y} ${u - bend} ${v} ${u} ${v}`;
      routes[index].setAttribute('d', path);
      sockets.set(`${x},${y}`, [x, y]);
      sockets.set(`${u},${v}`, [u, v]);
    });
    while (ports.childElementCount > sockets.size) ports.lastElementChild.remove();
    let position = 0;
    for (const [x, y] of sockets.values()) {
      const dot = ports.children[position++] || ports.appendChild(document.createElementNS('http://www.w3.org/2000/svg', 'circle'));
      dot.setAttribute('cx', x);
      dot.setAttribute('cy', y);
      dot.setAttribute('r', compact ? '2.7' : '3.4');
    }
  }

  const toolsBar = app.querySelector('.tools');
  const toolThumb = toolsBar ? document.createElement('span') : null;
  if (toolsBar && toolThumb) {
    toolThumb.className = 'tool-thumb';
    toolThumb.setAttribute('aria-hidden', 'true');
    toolsBar.prepend(toolThumb);
    toolsBar.classList.add('has-thumb');
  }

  function syncToolThumb(instant = false) {
    if (!toolsBar || !toolThumb) return;
    const active = toolsBar.querySelector('button[data-mode][aria-pressed="true"]');
    if (!active) return;
    if (instant) toolsBar.classList.remove('seg-ready');
    toolThumb.style.width = `${active.offsetWidth}px`;
    toolThumb.style.transform = `translate3d(${active.offsetLeft}px, 0, 0)`;
    if (instant) {
      void toolThumb.offsetWidth;
      requestAnimationFrame(() => toolsBar.classList.add('seg-ready'));
    }
  }

  let zoomTimer = 0;
  let resetTimer = 0;

  function updateCamera(animate = false) {
    if (animate && inFlow()) {
      scene.classList.add('is-zooming');
      window.clearTimeout(zoomTimer);
      zoomTimer = window.setTimeout(() => scene.classList.remove('is-zooming'), 400);
    } else {
      window.clearTimeout(zoomTimer);
      scene.classList.remove('is-zooming');
    }
    scene.style.transform = inFlow() ? `translate(${view.x}px, ${view.y}px) scale(${view.scale / 100})` : 'none';
    $('#ratio').textContent = `${view.scale}%`;
    for (const control of scaleControls) {
      const step = +control.dataset.scale;
      control.disabled = (step < 0 && view.scale === 70) || (step > 0 && view.scale === 140);
    }
  }

  function setTool(name) {
    mode = name;
    stage.classList.toggle('pan', name === 'pan' && inFlow());
    for (const button of all('[data-mode]')) button.setAttribute('aria-pressed', String(name === button.dataset.mode));
    syncToolThumb(false);
  }

  function resetLayout(animate = false) {
    stopDrag();
    Object.assign(view, homeView);
    if (animate && inFlow()) {
      app.classList.add('is-switching');
      for (const node of nodes) node.classList.add('is-resetting');
      window.clearTimeout(resetTimer);
      resetTimer = window.setTimeout(() => {
        for (const node of nodes) node.classList.remove('is-resetting');
        app.classList.remove('is-switching');
        draw();
      }, 460);
    }
    for (const node of nodes) {
      node.style.removeProperty('left');
      node.style.removeProperty('top');
    }
    updateCamera(animate);
    if (!animate) draw();
  }

  for (const control of scaleControls) control.addEventListener('click', () => {
    const step = +control.dataset.scale;
    if (step) view.scale = clamp(view.scale + step, 70, 140);
    else Object.assign(view, homeView);
    updateCamera(true);
  });
  for (const button of all('[data-mode]')) button.addEventListener('click', () => setTool(button.dataset.mode));
  $('#reset').addEventListener('click', () => { setTool('select'); resetLayout(true); });

  function stopDrag() {
    if (!drag) return;
    const { target, id } = drag;
    drag = null;
    target.classList.remove('dragging');
    scene.classList.remove('dragging');
    if (target.hasPointerCapture(id)) target.releasePointerCapture(id);
  }

  let suppressClick = false;
  scene.addEventListener('pointerdown', event => {
    suppressClick = false;
    if (!inFlow() || drag || !event.isPrimary || event.button !== 0 || event.target.closest('input')) return;
    const target = mode === 'pan' ? scene : event.target.closest('.node');
    if (!target) return;
    scene.classList.remove('is-zooming');
    window.clearTimeout(zoomTimer);
    drag = { target, id: event.pointerId, x: event.clientX, y: event.clientY, cameraX: view.x, cameraY: view.y, box: bounds(target) };
    target.setPointerCapture(event.pointerId);
  });

  scene.addEventListener('pointermove', event => {
    if (!drag || drag.id !== event.pointerId) return;
    const dx = event.clientX - drag.x;
    const dy = event.clientY - drag.y;
    if (!suppressClick && Math.hypot(dx, dy) < 4) return;
    suppressClick = true;
    const { target, box } = drag;
    const w = scene.clientWidth, h = scene.clientHeight;
    scene.classList.add('dragging');
    target.classList.add('dragging');
    if (target === scene) {
      view.x = clamp(drag.cameraX + dx, -w * .5, w * .5);
      view.y = clamp(drag.cameraY + dy, -h * .5, h * .5);
      updateCamera();
    } else {
      const x = clamp(box.x + dx * 100 / view.scale, box.w / 2 + 7, w - box.w / 2 - 7);
      const y = clamp(box.y + dy * 100 / view.scale, box.h / 2 + 42, h - box.h / 2 - 52);
      target.style.left = `${x}px`;
      target.style.top = `${y}px`;
      draw();
    }
  });

  for (const name of ['pointerup', 'pointercancel', 'lostpointercapture']) {
    scene.addEventListener(name, event => {
      if (drag && event.pointerId === drag.id) stopDrag();
    });
  }
  scene.addEventListener('click', event => {
    if (event.detail && suppressClick) {
      suppressClick = false;
      event.stopPropagation();
    }
  }, true);

  let cmdToken = 0;
  let wireTimer = 0;

  function toggleCommands(trigger) {
    const open = !!trigger;
    const token = ++cmdToken;
    for (const button of all('.ask')) button.setAttribute('aria-expanded', String(open));
    for (const piece of all('.scene,.tools,.stage-head,.device-controls')) piece.inert = open;
    if (open) {
      lastTrigger = trigger;
      commands.hidden = false;
      void commands.offsetWidth;
      requestAnimationFrame(() => {
        if (token !== cmdToken) return;
        commands.classList.add('is-open');
        commands.querySelector('[data-preset]').focus({ preventScroll: true });
      });
    } else {
      commands.classList.remove('is-open');
      window.setTimeout(() => {
        if (token !== cmdToken) return;
        commands.hidden = true;
      }, 250);
      if (lastTrigger) {
        lastTrigger.focus({ preventScroll: true });
        lastTrigger = null;
      }
    }
  }

  function showPage(name) {
    if (app.dataset.view === name) return;
    stopDrag();
    if (!commands.hidden) toggleCommands();
    const keepFocus = scene.contains(document.activeElement) && document.activeElement !== hardware;
    app.classList.add('is-switching');
    app.dataset.view = name;
    for (const button of all('.stage-switch [data-page]')) button.setAttribute('aria-pressed', String(button.dataset.page === name));
    syncAllThumbs(false);
    if (keepFocus) {
      app.querySelector(`.stage-switch button[data-page="${name}"]`)?.focus({ preventScroll: true });
    }
    setTool(mode);
    updateCamera(false);
    window.clearTimeout(wireTimer);
    wireTimer = window.setTimeout(() => {
      app.classList.remove('is-switching');
      if (name === 'flow') draw();
    }, 480);
    relabel();
  }

  for (const button of all('button[data-page]')) button.addEventListener('click', () => showPage(button.dataset.page));
  hardware.addEventListener('click', () => {
    if (inFlow()) showPage('device');
    else setBrightness(brightness < 60 ? 60 : brightness < 100 ? 100 : 20);
  });
  for (const button of all('.ask')) button.addEventListener('click', () => toggleCommands(commands.hidden ? button : null));
  for (const button of all('[data-preset]')) button.addEventListener('click', () => {
    setBrightness(button.dataset.preset);
    if (!commands.hidden) toggleCommands();
  });
  commands.addEventListener('click', event => {
    if (event.target === commands || event.target.closest('button[aria-label]')) toggleCommands();
  });
  app.addEventListener('keydown', event => {
    if (event.key !== 'Escape') return;
    if (!commands.hidden) toggleCommands();
    else if (!inFlow()) showPage('flow');
    else setTool('select');
  });

  new ResizeObserver(() => {
    resetLayout(false);
    syncAllThumbs(true);
    syncToolThumb(true);
  }).observe(stage);
  updateScreenshot();
  setBrightness(brightness);
  relabel();
  resetLayout(false);
  syncAllThumbs(true);
  syncToolThumb(true);
})();
