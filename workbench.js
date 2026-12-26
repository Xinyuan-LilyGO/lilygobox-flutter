(() => {
  'use strict';

  const showcase = document.querySelector('#showcase');
  if (!showcase) return;

  // --- Showcase Mode Tabs (Live Screenshot vs Interactive Canvas) ---
  const modeButtons = Array.from(showcase.querySelectorAll('[data-stage-tab]'));
  const themeButtons = Array.from(showcase.querySelectorAll('[data-shot-theme]'));
  const shotImg = showcase.querySelector('#live-shot');
  const stagePanel = showcase.querySelector('.stage-shell');
  let shotTheme = 'light';

  function updateScreenshot() {
    if (!shotImg) return;
    const langCode = window.LilySite?.en ? 'en' : 'zh';
    const nextSrc = `assets/screenshots/desktop-${langCode}-${shotTheme}.png`;
    if (shotImg.getAttribute('src') !== nextSrc) {
      shotImg.setAttribute('src', nextSrc);
    }
    const altZh = shotTheme === 'light'
      ? 'LilygoBox 浅色桌面应用完整窗口，展示智能体工作流画布与侧边导航'
      : 'LilygoBox 深色桌面应用完整窗口，展示智能体工作流画布与侧边导航';
    const altEn = shotTheme === 'light'
      ? 'LilygoBox light desktop window showing the agent workflow canvas and navigation'
      : 'LilygoBox dark desktop window showing the agent workflow canvas and navigation';
    shotImg.alt = window.LilySite?.t(altZh, altEn) || altZh;
  }

  for (const btn of modeButtons) {
    btn.addEventListener('click', () => {
      const mode = btn.dataset.stageTab;
      stagePanel.dataset.tab = mode;
      for (const b of modeButtons) b.setAttribute('aria-pressed', String(b === btn));
      if (mode === 'interactive') {
        requestAnimationFrame(() => resetLayout());
      }
    });
  }

  for (const btn of themeButtons) {
    btn.addEventListener('click', () => {
      shotTheme = btn.dataset.shotTheme || 'light';
      for (const b of themeButtons) b.setAttribute('aria-pressed', String(b === btn));
      updateScreenshot();
    });
  }

  window.addEventListener('lily:lang', () => {
    updateScreenshot();
    relabel();
    draw();
  });

  // --- Interactive Agent Workflow + T-Display-P4 Demo (from Study C, light-themed) ---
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

  function updateCamera() {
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
  }

  function resetLayout() {
    stopDrag();
    Object.assign(view, homeView);
    for (const node of nodes) {
      node.style.removeProperty('left');
      node.style.removeProperty('top');
    }
    updateCamera();
    draw();
  }

  for (const control of scaleControls) control.addEventListener('click', () => {
    const step = +control.dataset.scale;
    if (step) view.scale = clamp(view.scale + step, 70, 140);
    else Object.assign(view, homeView);
    updateCamera();
  });
  for (const button of all('[data-mode]')) button.addEventListener('click', () => setTool(button.dataset.mode));
  $('#reset').addEventListener('click', () => { setTool('select'); resetLayout(); });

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

  function toggleCommands(trigger) {
    const open = !!trigger;
    commands.hidden = !open;
    for (const button of all('.ask')) button.setAttribute('aria-expanded', String(open));
    for (const piece of all('.scene,.tools,.stage-head,.device-controls')) piece.inert = open;
    if (open) {
      lastTrigger = trigger;
      commands.querySelector('[data-preset]').focus({ preventScroll: true });
    } else if (lastTrigger) {
      lastTrigger.focus({ preventScroll: true });
      lastTrigger = null;
    }
  }

  function showPage(name) {
    stopDrag();
    if (!commands.hidden) toggleCommands();
    const keepFocus = scene.contains(document.activeElement) && document.activeElement !== hardware;
    app.dataset.view = name;
    for (const button of all('.rail [data-page]')) button.setAttribute('aria-pressed', String(button.dataset.page === name));
    if (keepFocus) $('.swap').focus({ preventScroll: true });
    setTool(mode);
    updateCamera();
    draw();
    relabel();
  }

  for (const button of all('button[data-page]')) button.addEventListener('click', () => showPage(button.dataset.page));
  $('.swap').addEventListener('click', () => showPage(inFlow() ? 'device' : 'flow'));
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

  new ResizeObserver(resetLayout).observe(stage);
  updateScreenshot();
  setBrightness(brightness);
  relabel();
  resetLayout();
})();
