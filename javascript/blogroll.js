(function () {
  'use strict';

  const items   = Array.from(document.querySelectorAll('.blogroll-item'));
  const buttons = Array.from(document.querySelectorAll('.blogroll-filters .filter-btn'));

  if (!items.length || !buttons.length) return;

  // Count items per category and annotate button labels
  const counts = {};
  items.forEach(item => {
    const cat = item.dataset.category;
    counts[cat] = (counts[cat] || 0) + 1;
  });

  buttons.forEach(btn => {
    const filter = btn.dataset.filter;
    if (filter === 'all') {
      btn.textContent = `All (${items.length})`;
    } else if (counts[filter]) {
      btn.textContent = `${btn.textContent} (${counts[filter]})`;
    } else {
      btn.hidden = true; // category in markup but no items
    }
  });

  const status = document.getElementById('blogroll-filter-status');

  // Filter on click
  buttons.forEach(btn => {
    btn.addEventListener('click', () => {
      const filter = btn.dataset.filter;
      buttons.forEach(button => button.setAttribute('aria-pressed', String(button === btn)));
      let count = 0;
      items.forEach(item => {
        item.hidden = filter !== 'all' && item.dataset.category !== filter;
        if (!item.hidden) count++;
      });
      status.textContent = count === 1 ? '1 site shown' : count + ' sites shown';
    });
  });

  // Sync filter from URL hash on load (e.g. blogroll.html#craft)
  const hash = location.hash.slice(1);
  if (hash) {
    const matchBtn = buttons.find(b => !b.hidden && b.dataset.filter === hash);
    if (matchBtn) matchBtn.click();
  }
})();
