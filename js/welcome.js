// Short thank-you animation on the very first start of the iPhone app.
import { inNativeApp, haptic } from './ui.js';

const KEY = 'tf-thanks-shown';

export function showThanksOnce() {
  if (!inNativeApp) return;
  try {
    if (localStorage.getItem(KEY)) return;
    localStorage.setItem(KEY, new Date().toISOString());
  } catch (e) { return; }

  const el = document.createElement('div');
  el.className = 'thanks';
  el.setAttribute('role', 'dialog');
  el.setAttribute('aria-label', 'Danke');
  el.innerHTML = `
    <svg class="thanks-pitch" viewBox="0 0 200 200" aria-hidden="true">
      <line class="th-line" x1="-20" y1="100" x2="220" y2="100" pathLength="1" />
      <circle class="th-ring" cx="100" cy="100" r="56" pathLength="1" transform="rotate(-90 100 100)" />
      <circle class="th-spot" cx="100" cy="100" r="6" />
    </svg>
    <h1 class="thanks-title">Danke!</h1>
    <p class="thanks-text">Schön, dass du Termed Fitness auf dem Handy hast. Lade den Plan von deinem Coach, dann geht es los.</p>
    <button class="btn thanks-go" type="button">Los geht's</button>`;
  document.body.appendChild(el);
  requestAnimationFrame(() => el.classList.add('in'));
  setTimeout(() => haptic('success'), 900);

  const close = () => {
    el.classList.remove('in');
    el.classList.add('out');
    setTimeout(() => el.remove(), 320);
  };
  el.querySelector('.thanks-go').addEventListener('click', close);
}
