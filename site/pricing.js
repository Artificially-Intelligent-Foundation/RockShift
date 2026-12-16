// Pricing page: the currency switch (remembered; else yuan on the zh-CN page or for a zh-CN browser on the
// English page, US dollars otherwise; the button labels and amounts are in each page's own language), live
// prices from the account server when it answers (docs/account.md, GET /api/openskydive/plans), and
// the checkout links, which sign the buyer in on the website first.
(() => {
  const API = 'https://marsdata.ai';
  const root = document.documentElement;
  document.querySelector('.theme-toggle')?.addEventListener('click', () => {
    const current = root.dataset.theme || (matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark');
    const next = current === 'light' ? 'dark' : 'light';
    root.dataset.theme = next;
    try { localStorage.setItem('theme', next); } catch (e) {}
  });

  let currency = 'usd';
  const page = root.lang;
  try {
    currency = localStorage.getItem('currency')
      || ((page === 'zh-CN' || (page === 'en' && /^zh-(CN|Hans)/i.test(navigator.language))) ? 'cny' : 'usd');
  } catch (e) {}
  const fmt = (v) => (Number(v) % 1 ? Number(v).toFixed(1) : String(Number(v)));

  function render() {
    document.querySelectorAll('.currency button').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.currency === currency)));
    document.querySelectorAll('.plan').forEach((card) => {
      const amount = card.querySelector('.amount');
      amount.textContent = currency === 'cny' ? `¥${fmt(amount.dataset.cny)}` : `US$${fmt(amount.dataset.usd)}`;
      if (card.dataset.plan === 'free') return; // links to Get started, never to checkout
      const q = new URLSearchParams({ plan: card.dataset.plan, currency });
      card.querySelector('.buy').href = `${API}/openskydive/checkout?${q}`;
    });
  }

  document.querySelectorAll('.currency button').forEach((b) => b.addEventListener('click', () => {
    currency = b.dataset.currency;
    try { localStorage.setItem('currency', currency); } catch (e) {}
    render();
  }));
  render();

  // The server is the source of truth for prices; the page keeps its own numbers when it cannot be read.
  fetch(`${API}/api/openskydive/plans`, { mode: 'cors' })
    .then((r) => (r.ok ? r.json() : null))
    .then((data) => {
      for (const p of data?.plans ?? []) {
        const amount = document.querySelector(`.plan[data-plan="${p.id}"] .amount`);
        if (!amount || !(p.usd > 0)) continue;
        amount.dataset.usd = p.usd;
        if (p.cny > 0) amount.dataset.cny = p.cny;
      }
      render();
    })
    .catch(() => {});
})();
