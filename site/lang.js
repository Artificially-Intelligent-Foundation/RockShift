// Language menu in the nav: a <details> list of the same page in English, Simplified and Traditional Chinese.
// It works without script; this only remembers the choice in localStorage ('lang'), keeps the in-page anchor
// and closes the menu on an outside click or Escape. The site never redirects by browser language: each URL
// keeps one language, so search engines index all three.
(() => {
  const menu = document.querySelector('.lang');
  if (!menu) return;
  menu.querySelectorAll('a[hreflang]').forEach((a) => a.addEventListener('click', () => {
    try { localStorage.setItem('lang', a.hreflang); } catch (e) {}
    if (location.hash && !a.hash) a.hash = location.hash;
  }));
  addEventListener('click', (e) => { if (menu.open && !menu.contains(e.target)) menu.open = false; });
  addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' || !menu.open) return;
    menu.open = false;
    menu.querySelector('summary').focus();
  });
})();
