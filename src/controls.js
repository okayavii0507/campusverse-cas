// CampusVerse CAS — emergency switches (downloads / music / WhatsApp) and light traffic logging.
// The switches live in Supabase (site_settings, key 'controls') and are changed from Admin → Traffic & controls.
// Everything here fails quietly: if migration 011 has not been run yet, the site simply behaves as before.

const DEFAULTS = {
  downloads: true, music: true, share: true, music_lazy: true,
  message: 'Downloads are paused for a short while because of heavy traffic. Please try again in a few minutes.'
};
let C = { ...DEFAULTS };
let client = null;
const root = document.documentElement;

export const controls = () => C;

const css = document.createElement('style');
css.textContent = `
.cv-noshare a[href^="https://wa.me"]{display:none!important}
.cv-nodl [data-dl]{opacity:.45;cursor:not-allowed}
#cvNotice{background:#fff7e0;border-bottom:1px solid #ecd28a;color:#6a4b00;padding:10px 18px;text-align:center;font:600 14px/1.4 var(--sans,system-ui,sans-serif)}
#cvToast{position:fixed;left:50%;bottom:26px;transform:translateX(-50%);background:#0a1f47;color:#fff;padding:12px 18px;border-left:4px solid #d99a1b;max-width:min(92vw,440px);z-index:9999;font:600 14px/1.4 var(--sans,system-ui,sans-serif);box-shadow:0 8px 24px #0004}
`;
document.head.appendChild(css);

/** Small message at the bottom of the screen (used instead of a browser pop-up). */
export function notify(msg) {
  let t = document.getElementById('cvToast');
  if (!t) { t = document.createElement('div'); t.id = 'cvToast'; t.setAttribute('role', 'status'); document.body.appendChild(t); }
  t.textContent = msg; t.style.display = '';
  clearTimeout(notify.t); notify.t = setTimeout(() => { t.style.display = 'none'; }, 6000);
}

function apply() {
  root.classList.toggle('cv-nodl', C.downloads === false);
  root.classList.toggle('cv-noshare', C.share === false);
  let b = document.getElementById('cvNotice');
  if (C.downloads === false) {
    if (!b) {
      b = document.createElement('div'); b.id = 'cvNotice'; b.setAttribute('role', 'status');
      const app = document.getElementById('app');
      if (app) app.before(b); else document.body.prepend(b);
    }
    b.textContent = C.message || DEFAULTS.message;
  } else if (b) b.remove();
  window.dispatchEvent(new CustomEvent('cv-controls', { detail: C }));
}

/** Read the switches. Safe to call often (one tiny row). */
export async function refreshControls() {
  if (!client) return C;
  try {
    const r = await client.from('site_settings').select('value').eq('key', 'controls').maybeSingle();
    if (!r.error) C = { ...DEFAULTS, ...(r.data?.value || {}) };
  } catch (e) { /* keep the last known switches */ }
  apply();
  return C;
}

/** Call once, before the first page is drawn. Then checks again every minute while the tab is open. */
export async function initControls(supabase) {
  client = supabase;
  await refreshControls();
  setInterval(() => { if (!document.hidden) refreshControls(); }, 60000);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) refreshControls(); });
  // Files that are served from public storage (notice attachments) cannot be blocked by the database,
  // so while downloads are paused the site stops offering them.
  document.addEventListener('click', e => {
    if (C.downloads !== false) return;
    const t = e.target.closest('[data-pdfprev], a[href*="/storage/v1/object/public/"]');
    if (!t) return;
    e.preventDefault(); e.stopPropagation(); notify(C.message || DEFAULTS.message);
  }, true);
}

/** Fire-and-forget: tells the database that a file was opened/downloaded or a song started. */
export function logTraffic(kind, ref) {
  if (!client || !ref) return;
  try { Promise.resolve(client.rpc('log_traffic', { p_kind: kind, p_ref: String(ref) })).then(() => {}, () => {}); } catch (e) { /* ignore */ }
}
