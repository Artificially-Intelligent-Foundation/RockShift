// Stats and chart rows slide in from the left, and their bars grow left to right, as they scroll into view.
// Without IntersectionObserver or with reduced motion nothing is hidden, so the data always shows.
if ('IntersectionObserver' in window && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
  const rows = document.querySelectorAll('.stats > div, .bars > li');
  if (rows.length) {
    document.documentElement.classList.add('reveal');
    const io = new IntersectionObserver((entries) => {
      for (const e of entries) if (e.isIntersecting) { e.target.classList.add('in'); io.unobserve(e.target); }
    }, { rootMargin: '0px 0px -8% 0px' });
    rows.forEach((row) => io.observe(row));
  }
}
