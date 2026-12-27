(() => {
  'use strict';

  const root = document.documentElement;
  const params = new URLSearchParams(location.search);
  const repo = 'https://github.com/Xinyuan-LilyGO/lilygobox-flutter';
  const systemMotion = matchMedia('(prefers-reduced-motion: reduce)');

  // Built-in fallback only used before/if GitHub Releases API is unreachable.
  // Once hosted over HTTP(S) (e.g. github.io), syncRemoteRelease() updates everything automatically.
  const latest = {
    version: 'v1.0.0-beta.11',
    date: '2026-12-19',
    fileName: 'LilygoBox-windows-x64-setup-1.0.0-beta.11.exe',
    size: '20.4 MB',
    url: `${repo}/releases/download/v1.0.0-beta.11/LilygoBox-windows-x64-setup-1.0.0-beta.11.exe`,
    notesUrl: `${repo}/releases`,
    sha: ''
  };

  // Language priority: URL ?lang= -> /docs/en/ path -> saved manual preference -> browser locale
  function detectInitialEnglish() {
    const q = params.get('lang');
    if (q === 'en') return true;
    if (q === 'zh' || q === 'zh-CN') return false;
    if (/\/docs\/en(\/|$)/.test(location.pathname)) return true;
    try {
      const saved = localStorage.getItem('lbx_lang');
      if (saved === 'en') return true;
      if (saved === 'zh') return false;
    } catch {}
    const browserLang = (navigator.languages && navigator.languages[0]) || navigator.language || 'en';
    return !/^zh\b/i.test(browserLang);
  }

  let en = detectInitialEnglish();
  let animate = params.has('motion') ? params.get('motion') !== 'off' : !systemMotion.matches;
  let manualMotion = params.has('motion');
  let activeModal = '';
  let lastFocus = null;

  const $all = (selector, scope = document) => Array.from(scope.querySelectorAll(selector));
  const t = (zh, eng) => (en ? eng : zh);

  const icons = {
    windows: '<path stroke="none" fill="currentColor" d="M2 2h9.42v9.42H2zM12.58 2H22v9.42h-9.42zM2 12.58h9.42V22H2zM12.58 12.58H22V22h-9.42z"/>',
    github: '<path stroke="none" fill="currentColor" d="M12 .8a11.4 11.4 0 0 0-3.6 22.22c.57.1.78-.24.78-.55v-2.13c-3.17.69-3.84-1.35-3.84-1.35-.52-1.32-1.27-1.67-1.27-1.67-1.03-.71.08-.7.08-.7 1.14.08 1.75 1.17 1.75 1.17 1.02 1.75 2.67 1.24 3.32.95.1-.74.4-1.24.73-1.52-2.53-.29-5.2-1.27-5.2-5.64 0-1.25.45-2.27 1.18-3.06-.12-.29-.51-1.45.11-3.02 0 0 .96-.31 3.14 1.16a10.9 10.9 0 0 1 5.71 0c2.17-1.47 3.13-1.16 3.13-1.16.63 1.57.24 2.73.12 3.02.73.79 1.17 1.81 1.17 3.06 0 4.38-2.67 5.35-5.21 5.63.41.36.77 1.05.77 2.11v3.15c0 .31.21.66.79.55A11.4 11.4 0 0 0 12 .8Z"/>',
    'arrow-up-right': '<path d="M5 19 19 5M6.5 5H19v12.5"/>',
    'arrow-right': '<path d="M4 12h16m-7-7 7 7-7 7"/>',
    'arrow-down': '<path d="M12 4v15m-6-6 6 6 6-6"/>',
    download: '<path d="M12 3v12m-5-5 5 5 5-5M4 16v3c0 1.1.9 2 2 2h12a2 2 0 0 0 2-2v-3"/>',
    menu: '<path d="M3 7.5h18M3 16.5h18"/>',
    globe: '<circle cx="12" cy="12" r="9.5"/><ellipse cx="12" cy="12" rx="4.3" ry="9.5"/><path d="M2.5 12h19"/>',
    'chevron-down': '<path d="m5 9 7 7 7-7"/>',
    'chevron-right': '<path d="m9 5 7 7-7 7"/>',
    play: '<path fill="currentColor" d="M6.7 4.7a.7.7 0 0 1 1.08-.6l11.4 7.29a.72.72 0 0 1 0 1.22L7.78 19.9a.7.7 0 0 1-1.08-.6Z"/>',
    pause: '<path stroke-width="3.4" d="M8 5v14M16 5v14"/>',
    copy: '<rect x="8.2" y="8.2" width="12.8" height="12.8" rx="2.4"/><path d="M15 5V4a1.6 1.6 0 0 0-1.6-1.6H4A1.6 1.6 0 0 0 2.4 4v9.4A1.6 1.6 0 0 0 4 15h1"/>',
    close: '<path d="M6 6l12 12M6 18 18 6"/>',
    home: '<path d="M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5.5v-6h-5v6H4a1 1 0 0 1-1-1z"/>',
    agents: '<rect x="8" y="2.5" width="8" height="6" rx="2"/><rect x="2" y="15.5" width="8" height="6" rx="2"/><rect x="14" y="15.5" width="8" height="6" rx="2"/><path d="M12 8.5V12M6 15v-2a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v2"/>',
    devices: '<rect x="5" y="2.5" width="14" height="19" rx="3"/><path d="M10 18h4"/>',
    voice: '<path d="M3 10v4m4.5-7v10M12 3v18M16.5 6v12M21 10v4"/>',
    shield: '<path d="M12 2.5 19.5 5.5v6c0 5.1-3.2 8.9-7.5 10.5-4.3-1.6-7.5-5.4-7.5-10.5v-6Z"/>',
    book: '<path d="M5 19V5a2 2 0 0 1 2-2h12v18H7a2 2 0 1 1 0-4h12M9 7h6"/>',
    sparkles: '<path d="M12 3l1.7 4.7L18.5 9.5l-4.8 1.8L12 16l-1.7-4.7-4.8-1.8 4.8-1.8Z"/><path d="M19 16l.8 2.2 2.2.8-2.2.8-.8 2.2-.8-2.2-2.2-.8 2.2-.8Z"/>',
    check: '<path d="m5 12 5 5L20 6"/>',
    expand: '<path d="M3 9V3h6M15 3h6v6M21 15v6h-6M9 21H3v-6"/>'
  };

  function svg(name) {
    return `<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">${icons[name] || ''}</svg>`;
  }

  function icon(name) {
    return `<i data-icon="${name}" aria-hidden="true">${svg(name)}</i>`;
  }

  function fillIcons(scope = document) {
    $all('[data-icon]', scope).forEach(el => {
      if (!icons[el.dataset.icon] || el.querySelector('svg')) return;
      el.setAttribute('aria-hidden', 'true');
      el.innerHTML = svg(el.dataset.icon);
    });
  }

  function pageHref(file) {
    const query = new URLSearchParams();
    if (en) query.set('lang', 'en');
    if (manualMotion) query.set('motion', animate ? 'on' : 'off');
    const qs = query.toString();
    return qs ? `${file}?${qs}` : file;
  }

  function syncInternalLinks() {
    $all('a[data-page]').forEach(el => {
      const hash = el.dataset.hash ? `#${el.dataset.hash}` : '';
      el.href = pageHref(el.dataset.page) + hash;
    });
    $all('a[data-docs-link]').forEach(el => {
      el.href = en ? 'docs/en/' : 'docs/';
    });
  }

  const canMove = () => animate && !document.hidden && !activeModal;

  function updateMotion() {
    root.dataset.motion = animate ? 'on' : 'off';
    $all('[data-action="motion"]').forEach(el => {
      const state = animate ? 'pause' : 'play';
      if (el.dataset.state !== state) {
        el.innerHTML = icon(state);
        el.dataset.state = state;
      }
      const label = animate ? t('暂停背景动效', 'Pause motion') : t('开启背景动效', 'Play motion');
      el.title = label;
      el.setAttribute('aria-label', label);
      el.setAttribute('aria-pressed', String(!animate));
    });
    window.dispatchEvent(new CustomEvent('lily:motion', { detail: { motion: canMove(), enabled: animate } }));
  }

  function updateLanguage() {
    root.lang = en ? 'en' : 'zh-CN';
    $all('[data-en]').forEach(el => {
      if (el.dataset.zh === undefined) el.dataset.zh = el.textContent;
      const next = en ? el.dataset.en : el.dataset.zh;
      if (el.textContent !== next) el.textContent = next;
    });
    for (const key of ['label', 'title', 'alt', 'src']) {
      const real = key === 'label' ? 'aria-label' : key;
      $all(`[data-en-${key}]`).forEach(el => {
        if (!el.hasAttribute(`data-zh-${key}`)) el.setAttribute(`data-zh-${key}`, el.getAttribute(real) || '');
        el.setAttribute(real, el.getAttribute(`data-${en ? 'en' : 'zh'}-${key}`));
      });
    }
    $all('[data-action="lang"]').forEach(el => {
      const label = t('Switch to English', '切换为简体中文');
      el.title = label;
      el.setAttribute('aria-label', label);
    });
    const isPre = /(alpha|beta|rc|pre)/i.test(latest.version);
    $all('[data-version]').forEach(el => { el.textContent = latest.version; });
    $all('[data-size]').forEach(el => { el.textContent = latest.size; });
    $all('[data-date]').forEach(el => { el.textContent = latest.date; });
    $all('[data-download-link]').forEach(el => { el.href = latest.url; });
    $all('[data-notes-link]').forEach(el => { el.href = latest.notesUrl; });
    $all('[data-release-badge]').forEach(el => {
      el.textContent = isPre
        ? t('当前推荐测试版（Beta）', 'Latest Beta Release')
        : t('当前推荐正式版', 'Latest Stable Release');
    });
    $all('[data-release-pill]').forEach(el => {
      el.textContent = isPre
        ? t('最新测试版已发布 · 查看更新说明', 'Latest beta release available — view release notes')
        : t('最新正式版已发布 · 查看更新说明', 'Latest stable release available — view release notes');
    });
    $all('[data-release-summary]').forEach(el => {
      el.textContent = isPre
        ? t(
          '下载适用于 Windows x64 的最新测试版安装包（非正式稳定版）；完整更新日志、校验信息与历史版本请前往 GitHub Releases 查看。',
          'Download the latest Windows x64 Beta test build below (not a stable release). Release notes, checksums, and older versions are maintained on GitHub Releases.'
        )
        : t(
          '下载适用于 Windows x64 的最新正式版安装包；完整更新日志、校验信息与历史版本请前往 GitHub Releases 查看。',
          'Download the latest Windows x64 stable installer below. Release notes, checksums, and older versions are maintained on GitHub Releases.'
        );
    });
    $all('[data-prerelease-only]').forEach(el => { el.hidden = !isPre; });
    syncInternalLinks();
    updateMotion();
    if (activeModal) showModal(activeModal);
    window.dispatchEvent(new CustomEvent('lily:lang', { detail: { en, lang: root.lang } }));
  }

  function persistState() {
    try {
      localStorage.setItem('lbx_lang', en ? 'en' : 'zh');
      const url = new URL(location.href);
      if (en) url.searchParams.set('lang', 'en');
      else url.searchParams.set('lang', 'zh');
      if (manualMotion) url.searchParams.set('motion', animate ? 'on' : 'off');
      else url.searchParams.delete('motion');
      history.replaceState(null, '', url.href);
    } catch {}
  }

  // Shared modal sheet for fast download + mobile nav drawer.
  const sheet = document.createElement('dialog');
  sheet.className = 'lbx-sheet';
  sheet.setAttribute('aria-labelledby', 'lbx-sheet-title');
  document.body.append(sheet);

  function showModal(kind) {
    if (!kind) return;
    if (!sheet.open) lastFocus = document.activeElement;
    activeModal = kind;

    const closeLabel = t('关闭', 'Close');
    let body = '';

    if (kind === 'download') {
      const isMobile = /iP(ad|hone|od)|Android/i.test(navigator.userAgent) ||
        (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
      body = `
        <h2 id="lbx-sheet-title">${t('下载 LilygoBox for Windows', 'Download LilygoBox for Windows')}</h2>
        <p>${isMobile
          ? t('这是 Windows x64 桌面应用。请复制安装包链接到电脑打开。', 'LilygoBox is a Windows x64 desktop app. Copy this link to open it on your PC.')
          : t('安装包托管于 GitHub Releases，兼容 Windows 10/11 (x64)。升级前请等待设备固件更新结束并从系统托盘完全退出。', 'Hosted on GitHub Releases for Windows 10/11 (x64). Quit from the system tray before upgrading.')}</p>
        <div class="lbx-panel">
          ${icon('windows')}
          <div>
            <strong>${latest.fileName}</strong>
            <p>${latest.version} · Windows x64 · ${latest.size} · ${latest.date}</p>
          </div>
        </div>
        <div class="lbx-mini">
          <a href="${pageHref('download.html')}">${t('查看下载页与安装说明', 'Download page & install guide')}${icon('chevron-right')}</a>
          <a href="${latest.notesUrl}" target="_blank" rel="noopener noreferrer">${t('GitHub Release 页面', 'Release notes')}${icon('arrow-up-right')}</a>
        </div>
        <div class="lbx-actions">
          <a class="btn-primary" href="${latest.url}" target="_blank" rel="noopener noreferrer">${icon('download')}${t('立即下载安装包', 'Download installer')}</a>
          <button type="button" class="btn-secondary" data-action="copy-dl">${icon('copy')}${t('复制链接', 'Copy link')}</button>
        </div>
        <p class="lbx-note" role="status"></p>
      `;
    } else if (kind === 'menu') {
      const items = [
        ['index.html', 'home', t('首页', 'Overview')],
        ['features.html', 'agents', t('功能介绍', 'Features')],
        ['devices.html', 'devices', t('支持设备', 'Devices')],
        ['download.html', 'download', t('下载与版本', 'Releases')]
      ];
      body = `
        <h2 id="lbx-sheet-title">${t('导航菜单', 'Menu')}</h2>
        <div class="lbx-list">
          ${items.map(([page, ic, text]) => `<a href="${pageHref(page)}">${icon(ic)}<span>${text}</span>${icon('chevron-right')}</a>`).join('')}
          <a href="${en ? 'docs/en/' : 'docs/'}">${icon('book')}<span>${t('文档', 'Docs')}</span>${icon('chevron-right')}</a>
          <button type="button" data-action="lang">${icon('globe')}<span>${t('Switch to English', '切换为简体中文')}</span>${icon('chevron-right')}</button>
          <a href="${repo}" target="_blank" rel="noopener noreferrer">${icon('github')}<span>GitHub</span>${icon('arrow-up-right')}</a>
        </div>
        <div class="lbx-actions">
          <button type="button" class="btn-primary" data-action="download">${icon('windows')}${t('下载 Windows 版', 'Download for Windows')}</button>
        </div>
      `;
    }

    if (!body) return;
    sheet.innerHTML = `
      <div class="lbx-top">
        <div class="lbx-product"><img src="assets/logo.svg" alt="" width="28" height="28">LilygoBox</div>
        <button type="button" class="lbx-x" data-action="close" aria-label="${closeLabel}" title="${closeLabel}" autofocus>${icon('close')}</button>
      </div>
      ${body}
    `;
    if (!sheet.open) sheet.showModal();
    sheet.scrollTop = 0;
    sheet.querySelector('.lbx-x')?.focus({ preventScroll: true });
    updateMotion();
  }

  function hideModal() {
    if (sheet.open) sheet.close();
  }

  sheet.addEventListener('close', () => {
    if (sheet.open) return;
    activeModal = '';
    updateMotion();
    if (lastFocus?.isConnected) lastFocus.focus({ preventScroll: true });
  });

  sheet.addEventListener('click', e => {
    if (e.target !== sheet) return;
    const r = sheet.getBoundingClientRect();
    if (e.clientX < r.left || e.clientX > r.right || e.clientY < r.top || e.clientY > r.bottom) hideModal();
  });

  async function copyText(text, noteEl, okZh, okEn) {
    let ok = false;
    try {
      await navigator.clipboard.writeText(text);
      ok = true;
    } catch {}
    if (!ok) {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.style.position = 'fixed';
      ta.style.opacity = '0';
      document.body.append(ta);
      ta.select();
      try { ok = document.execCommand('copy'); } catch {}
      ta.remove();
    }
    if (noteEl && ok) noteEl.textContent = t(okZh, okEn);
  }

  document.addEventListener('click', e => {
    const btn = e.target.closest('[data-action]');
    if (!btn) return;
    const action = btn.dataset.action;
    if (action === 'lang') {
      e.preventDefault();
      if (activeModal === 'menu') { hideModal(); activeModal = ''; }
      en = !en;
      persistState();
      updateLanguage();
    } else if (action === 'motion') {
      e.preventDefault();
      manualMotion = true;
      animate = !animate;
      persistState();
      updateMotion();
      syncInternalLinks();
    } else if (action === 'download' || action === 'menu') {
      e.preventDefault();
      showModal(action);
    } else if (action === 'close') {
      e.preventDefault();
      hideModal();
    } else if (action === 'copy-dl') {
      e.preventDefault();
      const noteEl = btn.closest('.lbx-sheet')?.querySelector('.lbx-note') || document.getElementById('dl-copy-note');
      copyText(latest.url, noteEl, '安装包下载链接已复制', 'Installer URL copied');
    } else if (action === 'copy-sha') {
      e.preventDefault();
      const targetNote = document.getElementById(btn.dataset.noteId || '');
      copyText(btn.dataset.sha || '', targetNote, 'SHA-256 校验值已复制', 'SHA-256 checksum copied');
    }
  });

  // Damped inertia scrolling (mouse wheel) + weighted section depth transitions
  const header = document.querySelector('.site-header');
  const stageShell = document.querySelector('.showcase-section .stage-shell');
  const heroInner = document.querySelector('.hero-inner');
  const flowSections = $all('main > section:not(.hero-stage)');

  let targetY = window.scrollY;
  let currentY = window.scrollY;
  let dampingRaf = 0;
  let wheelActive = false;

  function applyScrollTransforms(y) {
    if (header) header.classList.toggle('is-scrolled', y > 12);
    document.body.classList.toggle('is-scrolled', y > 36);

    if (!animate || systemMotion.matches) {
      if (heroInner) { heroInner.style.transform = ''; heroInner.style.opacity = ''; }
      if (stageShell) stageShell.style.transform = '';
      flowSections.forEach(s => { s.style.transform = ''; s.style.opacity = ''; });
      return;
    }

    const vh = window.innerHeight || 900;

    // Gentle Hero exit drift & fade as user scrolls down into the showcase
    if (heroInner) {
      const hp = Math.max(0, Math.min(1, y / (vh * 0.78)));
      const he = hp * hp * (3 - 2 * hp);
      heroInner.style.transform = `translate3d(0, ${(he * 42).toFixed(1)}px, 0) scale(${(1 - he * 0.035).toFixed(4)})`;
      heroInner.style.opacity = String((1 - he * 0.82).toFixed(3));
    }

    // Damped scale-in for the main product showcase frame
    if (stageShell) {
      const rect = stageShell.getBoundingClientRect();
      const progress = Math.max(0, Math.min(1, (vh - rect.top) / (vh * 0.78)));
      const eased = 1 - Math.pow(1 - progress, 3);
      const s = 0.94 + 0.06 * eased;
      const ty = (1 - eased) * 28;
      stageShell.style.transform = `translate3d(0, ${ty.toFixed(1)}px, 0) scale(${s.toFixed(4)})`;
    }

    // Keep section blocks at crisp full opacity (no dim ghosting while scrolling)
    for (let i = 0; i < flowSections.length; i++) {
      const sec = flowSections[i];
      sec.style.opacity = '';
      sec.style.transform = '';
    }
  }

  function stepDamping() {
    dampingRaf = 0;
    const diff = targetY - currentY;
    if (Math.abs(diff) < 0.6) {
      currentY = targetY;
      window.scrollTo({ top: Math.round(currentY), behavior: 'instant' });
      applyScrollTransforms(currentY);
      wheelActive = false;
      return;
    }
    currentY += diff * 0.11;
    window.scrollTo({ top: currentY, behavior: 'instant' });
    applyScrollTransforms(currentY);
    dampingRaf = requestAnimationFrame(stepDamping);
  }

  const showcaseSection = document.querySelector('#showcase');
  let glideLock = false;
  let glideRaf = 0;
  let glideUnlockTimer = 0;

  function getShowcaseTarget() {
    if (!showcaseSection) return 0;
    const navH = header?.offsetHeight || 68;
    return Math.max(0, showcaseSection.offsetTop - navH + 8);
  }

  function smoothGlideTo(destY, duration = 680) {
    if (dampingRaf) { cancelAnimationFrame(dampingRaf); dampingRaf = 0; }
    if (glideRaf) { cancelAnimationFrame(glideRaf); glideRaf = 0; }
    clearTimeout(glideUnlockTimer);

    const startY = window.scrollY;
    const delta = destY - startY;
    if (Math.abs(delta) < 2) {
      glideLock = false;
      wheelActive = false;
      return;
    }

    glideLock = true;
    wheelActive = true;
    const startTime = performance.now();

    function step(now) {
      const t = Math.min(1, (now - startTime) / duration);
      // Smooth weighted ease-out-quart glide
      const eased = 1 - Math.pow(1 - t, 3.6);
      currentY = startY + delta * eased;
      targetY = currentY;
      window.scrollTo({ top: currentY, behavior: 'instant' });
      applyScrollTransforms(currentY);

      if (t < 1) {
        glideRaf = requestAnimationFrame(step);
      } else {
        glideRaf = 0;
        currentY = destY;
        targetY = destY;
        window.scrollTo({ top: Math.round(destY), behavior: 'instant' });
        applyScrollTransforms(currentY);
        wheelActive = false;
        glideUnlockTimer = setTimeout(() => { glideLock = false; }, 160);
      }
    }
    glideRaf = requestAnimationFrame(step);
  }

  // Share the exact same glide for `向下探索` and `体验产品与交互演示` anchor links
  $all('a[href="#showcase"]').forEach(link => {
    link.addEventListener('click', e => {
      if (!showcaseSection || !animate || systemMotion.matches) return;
      e.preventDefault();
      smoothGlideTo(getShowcaseTarget());
    });
  });

  // Hero <-> Showcase single-gesture snap + smooth damped wheel scrolling below Showcase
  window.addEventListener('wheel', e => {
    if (!animate || systemMotion.matches || activeModal) return;
    if (e.ctrlKey || e.metaKey || e.shiftKey || e.defaultPrevented) return;
    if (e.target.closest('dialog, pre, .spec-table-wrap, .preview .app')) return;
    if (glideLock) { e.preventDefault(); return; }

    const dir = e.deltaY;
    if (showcaseSection && Math.abs(dir) >= 12) {
      const showcaseTop = getShowcaseTarget();
      const y = window.scrollY;
      if (dir > 0 && y < showcaseTop * 0.65) {
        e.preventDefault();
        smoothGlideTo(showcaseTop);
        return;
      }
      if (dir < 0 && y > 12 && y <= showcaseTop + 64) {
        e.preventDefault();
        smoothGlideTo(0);
        return;
      }
    }

    // Ignore tiny high-frequency trackpad micro-deltas below Showcase so native inertia stays crisp
    if (Math.abs(dir) < 40 && e.deltaMode === 0) return;

    const maxScroll = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
    if (!wheelActive) {
      currentY = window.scrollY;
      targetY = currentY;
      wheelActive = true;
    }
    const delta = e.deltaMode === 1 ? dir * 32 : dir;
    targetY = Math.max(0, Math.min(maxScroll, targetY + delta * 0.88));
    e.preventDefault();
    if (!dampingRaf) dampingRaf = requestAnimationFrame(stepDamping);
  }, { passive: false });

  window.addEventListener('scroll', () => {
    if (!wheelActive) {
      currentY = window.scrollY;
      targetY = currentY;
      applyScrollTransforms(currentY);
    }
  }, { passive: true });
  window.addEventListener('resize', () => applyScrollTransforms(window.scrollY), { passive: true });
  window.addEventListener('lily:motion', () => applyScrollTransforms(window.scrollY));
  applyScrollTransforms(window.scrollY);

  // Staggered reveal animation on scroll for sibling grids
  $all('.bento-grid, .stage-highlights, .steps-grid, .device-grid, .proto-grid').forEach(group => {
    $all(':scope > [data-reveal]', group).forEach((el, idx) => {
      el.style.setProperty('--reveal-delay', `${Math.min(idx * 70, 280)}ms`);
    });
  });

  const reveals = $all('[data-reveal]');
  if (reveals.length && 'IntersectionObserver' in window) {
    const observer = new IntersectionObserver(entries => {
      for (const entry of entries) {
        if (!entry.isIntersecting) continue;
        entry.target.classList.add('is-visible');
        observer.unobserve(entry.target);
      }
    }, { threshold: 0.08, rootMargin: '0px 0px -24px 0px' });
    reveals.forEach(el => observer.observe(el));
  } else {
    reveals.forEach(el => el.classList.add('is-visible'));
  }

  // Fully automatic GitHub Releases sync with 15-min sessionStorage cache (no manual page edits needed).
  async function syncRemoteRelease() {
    if (location.protocol !== 'http:' && location.protocol !== 'https:') return;
    const cacheKey = 'lbx_latest_release_v1';
    const ttlMs = 15 * 60 * 1000;
    try {
      const cached = JSON.parse(sessionStorage.getItem(cacheKey) || 'null');
      if (cached && cached.ts && (Date.now() - cached.ts) < ttlMs && cached.data?.url) {
        Object.assign(latest, cached.data);
        updateLanguage();
        return;
      }
    } catch {}

    try {
      const res = await fetch('https://api.github.com/repos/Xinyuan-LilyGO/lilygobox-flutter/releases?per_page=10', {
        headers: { Accept: 'application/vnd.github+json' }
      });
      if (!res.ok) return;
      const list = await res.json();
      if (!Array.isArray(list)) return;
      const top = list.find(r => !r.draft && (r.assets || []).some(a => /\.exe$/i.test(a.name)));
      if (!top) return;
      const exeAsset = (top.assets || []).find(a => /\.exe$/i.test(a.name));
      if (!exeAsset) return;
      const next = {
        version: top.tag_name,
        fileName: exeAsset.name,
        url: exeAsset.browser_download_url,
        notesUrl: top.html_url || `${repo}/releases`,
        date: (top.published_at || '').slice(0, 10) || latest.date,
        size: `${(exeAsset.size / (1024 * 1024)).toFixed(1)} MB`
      };
      Object.assign(latest, next);
      try { sessionStorage.setItem(cacheKey, JSON.stringify({ ts: Date.now(), data: next })); } catch {}
      updateLanguage();
    } catch {}
  }

  document.addEventListener('visibilitychange', updateMotion);
  systemMotion.addEventListener('change', () => {
    if (!manualMotion) {
      animate = !systemMotion.matches;
      updateMotion();
      syncInternalLinks();
    }
  });

  window.LilySite = Object.freeze({
    get en() { return en; },
    get motion() { return canMove(); },
    repo,
    latest,
    t,
    pageHref,
    icon,
    fillIcons
  });

  // Inject the 3rd magenta orbital aurora orb cleanly into dark aurora cards
  $all('.cta-card, .mini-node.is-lead').forEach(card => {
    if (card.querySelector('.aurora-orb')) return;
    const orb = document.createElement('i');
    orb.className = 'aurora-orb';
    orb.setAttribute('aria-hidden', 'true');
    card.append(orb);
  });

  fillIcons();
  updateLanguage();
  syncRemoteRelease();
})();
