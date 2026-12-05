// Text leads to the sound controls without changing copy or intercepting links.
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const bindings = new Map();
function setup() {
  for (const [host, cleanup] of bindings) if (!host.isConnected) { cleanup(); bindings.delete(host); }
  document.querySelectorAll('[data-track]').forEach(button => {
    const host = button.closest('.identity')?.querySelector('.brand') || button.parentElement;
    if (bindings.has(host)) return;
    const node = [...host.childNodes].find(node => node.nodeType === Node.TEXT_NODE && node.textContent.trim());
    if (!node) return;
    const text = document.createElement('span');
    text.className = 'beat-clue-text';
    const label = node.textContent.trim();
    text.textContent = label;
    const fill = document.createElement('span');
    fill.className = 'beat-clue-fill'; fill.textContent = label; fill.setAttribute('aria-hidden', 'true');
    text.append(fill); node.replaceWith(text);
    host.classList.add('beat-clue');
    if (!host.matches('a,button')) host.tabIndex = 0;
    let token = 0, animation;
    const stop = () => {
      token++; animation?.cancel(); animation = undefined;
      delete text.dataset.pass; text.style.removeProperty('color');
      fill.style.removeProperty('color');
    };
    const reveal = () => { button.dataset.revealed = 'true'; button.hidden = false; };
    const start = async () => {
      stop();
      if (reduced.matches) { reveal(); return; }
      const current = token;
      for (let pass = 1; pass <= 3; pass++) {
        text.dataset.pass = String(pass);
        fill.style.color = `var(--charge-${pass})`;
        animation = fill.animate([{clipPath:'inset(0 100% 0 0)'}, {clipPath:'inset(0 0% 0 0)'}], {duration:1000, easing:'linear', fill:'forwards'});
        try { await animation.finished; } catch { return; }
        if (current !== token) return;
        text.style.color = `var(--charge-${pass})`;
        animation.cancel();
      }
      reveal();
      delete text.dataset.pass;
    };
    const leave = () => { if (!host.matches(':focus-within')) stop(); };
    const blur = () => { if (!host.matches(':hover')) stop(); };
    const preference = () => { stop(); if (host.matches(':hover,:focus-within')) reveal(); };
    host.addEventListener('pointerenter', start);
    host.addEventListener('pointerleave', leave);
    host.addEventListener('focusin', start);
    host.addEventListener('focusout', blur);
    reduced.addEventListener('change', preference);
    bindings.set(host, () => { stop(); reduced.removeEventListener('change', preference); });
  });
}
setup();
document.addEventListener('site:navigated', setup);
