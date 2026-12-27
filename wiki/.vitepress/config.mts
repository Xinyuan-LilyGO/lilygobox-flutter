import { defineConfig } from 'vitepress'

const zhSidebar = [
  {
    text: '快速开始',
    collapsed: false,
    items: [
      { text: '概览', link: '/' },
      { text: '下载与安装', link: '/guide/installation' },
      { text: '5 分钟上手', link: '/guide/quick-start' },
    ],
  },
  {
    text: 'AI 工作流与对话',
    collapsed: false,
    items: [
      { text: '智能体工作流画布', link: '/ai/workspaces' },
      { text: '模型服务与参数', link: '/ai/models' },
      { text: '任务计划与工具权限', link: '/ai/permissions' },
      { text: '记忆、压缩与数据备份', link: '/ai/memory-storage' },
      { text: '聊天搜索与角色卡', link: '/ai/chat-search' },
    ],
  },
  {
    text: '硬件设备',
    collapsed: false,
    items: [
      { text: '支持的设备与控制', link: '/devices/overview' },
      { text: '配网、配对与固件更新', link: '/devices/connection' },
    ],
  },
  {
    text: '离线语音（Windows）',
    collapsed: false,
    items: [
      { text: '模型导入与聊天语音', link: '/voice/offline-voice' },
      { text: '回声消除与音频增强', link: '/voice/aec' },
    ],
  },
  {
    text: '账户与设置',
    collapsed: false,
    items: [
      { text: 'GitHub 登录', link: '/settings/account' },
      { text: '设置、存储与更新', link: '/settings/storage-and-config' },
      { text: '剪贴板、窗口与快捷键', link: '/settings/clipboard-and-shortcuts' },
    ],
  },
  {
    text: '帮助与参考',
    collapsed: false,
    items: [
      { text: '常见问题（FAQ）', link: '/faq' },
      { text: '从源码构建与开发参考', link: '/contributing' },
    ],
  },
]

const enSidebar = [
  {
    text: 'Get Started',
    collapsed: false,
    items: [
      { text: 'Overview', link: '/en/' },
      { text: 'Download & Install', link: '/en/guide/installation' },
      { text: 'Quick Start', link: '/en/guide/quick-start' },
    ],
  },
  {
    text: 'AI Workflows & Chat',
    collapsed: false,
    items: [
      { text: 'Agent Workflow Canvas', link: '/en/ai/workspaces' },
      { text: 'Model Services & Params', link: '/en/ai/models' },
      { text: 'Task Plans & Tool Permissions', link: '/en/ai/permissions' },
      { text: 'Memory, Compaction & Backups', link: '/en/ai/memory-storage' },
      { text: 'Chat Search & Character Cards', link: '/en/ai/chat-search' },
    ],
  },
  {
    text: 'Hardware Devices',
    collapsed: false,
    items: [
      { text: 'Supported Devices & Controls', link: '/en/devices/overview' },
      { text: 'Provisioning, Pairing & OTA', link: '/en/devices/connection' },
    ],
  },
  {
    text: 'Offline Speech (Windows)',
    collapsed: false,
    items: [
      { text: 'Models & Chat Speech', link: '/en/voice/offline-voice' },
      { text: 'Echo Cancellation & Audio', link: '/en/voice/aec' },
    ],
  },
  {
    text: 'Account & Settings',
    collapsed: false,
    items: [
      { text: 'GitHub Sign-In', link: '/en/settings/account' },
      { text: 'Settings, Storage & Updates', link: '/en/settings/storage-and-config' },
      { text: 'Clipboard, Window & Shortcuts', link: '/en/settings/clipboard-and-shortcuts' },
    ],
  },
  {
    text: 'Help & Reference',
    collapsed: false,
    items: [
      { text: 'FAQ', link: '/en/faq' },
      { text: 'Build from Source', link: '/en/contributing' },
    ],
  },
]

export default defineConfig({
  base: '/lilygobox-flutter/docs/',
  title: 'LilygoBox Docs',
  description: '面向 LILYGO 硬件的开源 Windows AI 工作空间使用文档与教程',
  cleanUrls: true,
  lastUpdated: true,
  head: [
    ['link', { rel: 'icon', href: '/lilygobox-flutter/docs/branding/lilygobox_app_icon.png' }],
    ['link', { rel: 'preload', as: 'font', type: 'font/woff2', crossorigin: '', href: '/lilygobox-flutter/docs/fonts/GoogleSansFlex.woff2' }],
    ['link', { rel: 'preload', as: 'font', type: 'font/woff2', crossorigin: '', href: '/lilygobox-flutter/docs/fonts/Inter.woff2' }],
    ['script', {}, `(() => {
      const base = '/lilygobox-flutter/docs/';
      const enBase = base + 'en/';
      const path = location.pathname;
      const isEnPath = path === base + 'en' || path.startsWith(enBase);
      let saved = '';
      try { saved = localStorage.getItem('lbx_lang') || ''; } catch {}
      document.addEventListener('click', (e) => {
        const link = e.target && e.target.closest ? e.target.closest('.VPNavBarTranslations a, .VPNavScreenTranslations a') : null;
        if (!link) return;
        try {
          const dest = new URL(link.getAttribute('href') || '', location.href).pathname;
          const nextEn = dest === base + 'en' || dest.startsWith(enBase);
          localStorage.setItem('lbx_lang', nextEn ? 'en' : 'zh');
        } catch {}
      }, true);
      if (isEnPath || !path.startsWith(base)) return;
      if (saved === 'zh') return;
      const browserLang = (navigator.languages && navigator.languages[0]) || navigator.language || '';
      const preferEn = saved === 'en' || !/^zh\\b/i.test(browserLang);
      if (!preferEn) return;
      const rest = path.slice(base.length);
      location.replace(enBase + rest + location.search + location.hash);
    })()`],
  ],
  themeConfig: {
    i18nRouting: true,
    logo: {
      light: '/branding/logo.svg',
      dark: '/branding/logo-light.svg',
      alt: 'LilygoBox',
    },
    siteTitle: 'LilygoBox',
    search: {
      provider: 'local',
      options: {
        locales: {
          root: {
            translations: {
              button: { buttonText: '搜索文档', buttonAriaLabel: '搜索文档' },
              modal: {
                noResultsText: '未找到相关内容',
                resetButtonTitle: '清除搜索条件',
                footer: { selectText: '选择', navigateText: '切换', closeText: '关闭' },
              },
            },
          },
        },
      },
    },
    socialLinks: [
      { icon: 'github', link: 'https://github.com/Xinyuan-LilyGO/lilygobox-flutter' },
    ],
    editLink: {
      pattern: 'https://github.com/Xinyuan-LilyGO/lilygobox-flutter/edit/master/wiki/:path',
      text: '在 GitHub 上编辑此页',
    },
  },
  locales: {
    root: {
      label: '简体中文',
      lang: 'zh-CN',
      title: 'LilygoBox 文档',
      description: '面向 LILYGO 硬件的开源 Windows AI 工作空间使用文档与维基教程',
      themeConfig: {
        nav: [
          { text: '官网', link: 'https://xinyuan-lilygo.github.io/lilygobox-flutter/' },
        ],
        sidebar: zhSidebar,
        outline: { level: [2, 3], label: '本页目录' },
        docFooter: { prev: '上一篇', next: '下一篇' },
        lastUpdated: { text: '最后更新于' },
        returnToTopLabel: '返回顶部',
        sidebarMenuLabel: '目录',
        darkModeSwitchLabel: '外观',
        lightModeSwitchTitle: '切换到浅色模式',
        darkModeSwitchTitle: '切换到深色模式',
        langMenuLabel: '切换语言',
        notFound: {
          code: '404',
          title: '找不到页面',
          quote: '该文档链接可能已失效或地址有误，请返回文档首页或使用顶部搜索查找内容。',
          linkLabel: '返回文档首页',
          linkText: '返回文档首页',
        },
        footer: {
          message: '基于 AGPL-3.0 协议开源 · 与 LILYGO 硬件生态联动',
          copyright: 'Copyright © Xinyuan-LilyGO',
        },
      },
    },
    en: {
      label: 'English',
      lang: 'en-US',
      link: '/en/',
      title: 'LilygoBox Docs',
      description: 'User documentation and guides for LilygoBox on Windows',
      themeConfig: {
        nav: [
          { text: 'Website', link: 'https://xinyuan-lilygo.github.io/lilygobox-flutter/' },
        ],
        sidebar: enSidebar,
        outline: { level: [2, 3], label: 'On this page' },
        docFooter: { prev: 'Previous', next: 'Next' },
        lastUpdated: { text: 'Last updated' },
        returnToTopLabel: 'Back to top',
        sidebarMenuLabel: 'Menu',
        darkModeSwitchLabel: 'Appearance',
        lightModeSwitchTitle: 'Switch to light theme',
        darkModeSwitchTitle: 'Switch to dark theme',
        langMenuLabel: 'Change language',
        notFound: {
          code: '404',
          title: 'Page Not Found',
          quote: 'This documentation link may be outdated or mistyped. Return home or use search above.',
          linkLabel: 'Go to docs home',
          linkText: 'Back to docs home',
        },
        editLink: {
          pattern: 'https://github.com/Xinyuan-LilyGO/lilygobox-flutter/edit/master/wiki/:path',
          text: 'Edit this page on GitHub',
        },
        footer: {
          message: 'Released under AGPL-3.0 · Built for the LILYGO hardware ecosystem',
          copyright: 'Copyright © Xinyuan-LilyGO',
        },
      },
    },
  },
})
