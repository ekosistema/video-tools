(function () {
  'use strict';

  var motionOk = true;
  var mql = window.matchMedia('(prefers-reduced-motion: reduce)');
  if (mql.matches) motionOk = false;
  mql.addEventListener('change', function (e) { motionOk = !e.matches; });

  // --- Toast ---
  var toastEl = document.getElementById('toast');
  var toastMsg = document.getElementById('toast-message');
  var toastTimer = null;

  function showToast(msg) {
    if (!toastEl || !toastMsg) return;
    clearTimeout(toastTimer);
    toastMsg.textContent = msg;
    toastEl.classList.remove('translate-y-4', 'opacity-0');
    if (motionOk) {
      toastEl.classList.add('translate-y-0', 'opacity-100');
    } else {
      toastEl.classList.add('opacity-100');
    }
    toastTimer = setTimeout(function () {
      toastEl.classList.remove('translate-y-0', 'opacity-100');
      toastEl.classList.add('translate-y-4', 'opacity-0');
    }, 2500);
  }

  // --- Copy ---
  function fallbackCopy(text) {
    var ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    try {
      document.execCommand('copy');
      showToast('Copied!');
    } catch (e) {
      showToast('Select the command manually');
    }
    document.body.removeChild(ta);
  }

  document.addEventListener('click', function (e) {
    var btn = e.target.closest('[data-copy]');
    if (!btn) return;
    var text = btn.getAttribute('data-copy');
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(function () {
        showToast('Copied!');
      }).catch(function () {
        fallbackCopy(text);
      });
    } else {
      fallbackCopy(text);
    }
  });

  // --- Scroll spy (IntersectionObserver: no scroll handler, no layout reads) ---
  var navLinks = Array.prototype.slice.call(document.querySelectorAll('.nav-link'));
  var linkById = {};
  navLinks.forEach(function (link) {
    var href = link.getAttribute('href');
    if (href && href.charAt(0) === '#') linkById[href.slice(1)] = link;
  });

  function setActive(id) {
    navLinks.forEach(function (l) {
      l.classList.remove('text-sky-400');
      l.removeAttribute('aria-current');
    });
    var link = linkById[id];
    if (link) {
      link.classList.add('text-sky-400');
      link.setAttribute('aria-current', 'true');
    }
  }

  if ('IntersectionObserver' in window) {
    var spy = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) setActive(entry.target.id);
      });
    }, { rootMargin: '-40% 0px -55% 0px' });
    Object.keys(linkById).forEach(function (id) {
      var section = document.getElementById(id);
      if (section) spy.observe(section);
    });
  }

  // --- Navbar backdrop (sentinel instead of a scroll listener) ---
  var navbar = document.getElementById('navbar');
  if (navbar && 'IntersectionObserver' in window) {
    var sentinel = document.createElement('div');
    sentinel.setAttribute('aria-hidden', 'true');
    sentinel.style.cssText = 'position:absolute;top:0;left:0;width:1px;height:50px;pointer-events:none';
    document.body.insertBefore(sentinel, document.body.firstChild);
    new IntersectionObserver(function (entries) {
      navbar.classList.toggle('bg-slate-950/95', !entries[0].isIntersecting);
    }).observe(sentinel);
  }

  // --- Install OS tabs (roving tabindex, arrow keys, Home/End) ---
  var tabBtns = Array.prototype.slice.call(document.querySelectorAll('.tab-btn'));
  var tabNames = tabBtns.map(function (b) { return b.getAttribute('data-tab'); });
  var currentTab = tabNames[0];

  function activateTab(name, focus) {
    currentTab = name;
    tabBtns.forEach(function (btn) {
      var selected = btn.getAttribute('data-tab') === name;
      btn.setAttribute('aria-selected', selected ? 'true' : 'false');
      btn.setAttribute('tabindex', selected ? '0' : '-1');
      btn.classList.toggle('text-sky-400', selected);
      btn.classList.toggle('border-sky-400', selected);
      btn.classList.toggle('text-slate-400', !selected);
      btn.classList.toggle('border-transparent', !selected);
      if (selected && focus) btn.focus();
    });
    tabNames.forEach(function (key) {
      var panel = document.getElementById('tab-' + key);
      if (panel) panel.classList.toggle('hidden', key !== name);
    });
  }

  tabBtns.forEach(function (btn) {
    btn.addEventListener('click', function () {
      activateTab(btn.getAttribute('data-tab'));
    });
  });

  var tablist = document.querySelector('[role="tablist"]');
  if (tablist) {
    tablist.addEventListener('keydown', function (e) {
      var idx = tabNames.indexOf(currentTab);
      var next;
      if (e.key === 'ArrowRight') next = (idx + 1) % tabNames.length;
      else if (e.key === 'ArrowLeft') next = (idx - 1 + tabNames.length) % tabNames.length;
      else if (e.key === 'Home') next = 0;
      else if (e.key === 'End') next = tabNames.length - 1;
      else return;
      e.preventDefault();
      activateTab(tabNames[next], true);
    });
  }

  // Pick the tab matching the visitor's system. Windows users run the tool through WSL.
  var platform = (navigator.userAgentData && navigator.userAgentData.platform) || navigator.userAgent || '';
  if (/mac|iphone|ipad/i.test(platform) && tabNames.indexOf('macos') !== -1) currentTab = 'macos';
  else if (/win/i.test(platform) && tabNames.indexOf('wsl') !== -1) currentTab = 'wsl';
  activateTab(currentTab);
})();
