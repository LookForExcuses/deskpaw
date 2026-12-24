import { put } from '@vercel/blob';
import vercelFunctions from '@vercel/functions';

const { geolocation, metric, waitUntil } = vercelFunctions || {};

export function trackMetric(...args) {
  try {
    if (typeof metric === 'function') metric(...args);
  } catch (_) {}
}

export function deferTask(promise) {
  try {
    if (typeof waitUntil === 'function') waitUntil(promise);
  } catch (_) {}
}

export const LATEST_VERSION = '1.0.0';
export const GITHUB_REPO = 'LookForExcuses/deskpaw';
export const GITHUB_LATEST_ZIP = `https://github.com/${GITHUB_REPO}/releases/latest/download/DeskPaw-${LATEST_VERSION}.zip`;
export const CDN_FALLBACK_ZIP = `https://deskpaw.vercel.app/downloads/DeskPaw-${LATEST_VERSION}.zip`;

export function cleanTag(raw, fallback = 'unknown', maxLen = 28) {
  if (typeof raw !== 'string') return fallback;
  const cleaned = raw.trim().replace(/[^a-zA-Z0-9._-]/g, '').slice(0, maxLen);
  return cleaned || fallback;
}

export function detectCountry(request) {
  try {
    const geo = geolocation(request);
    if (geo && geo.country) return cleanTag(geo.country.toUpperCase(), 'XX', 4);
  } catch (_) {}
  const hdr = request.headers.get('x-vercel-ip-country');
  return hdr ? cleanTag(hdr.toUpperCase(), 'XX', 4) : 'XX';
}

export async function recordEvent(kind, segments, payload = {}) {
  if (!process.env.BLOB_READ_WRITE_TOKEN) return;
  const day = new Date().toISOString().slice(0, 10);
  const safeSegs = segments.map((s) => cleanTag(String(s), 'na', 28));
  const pathname = `telemetry/${kind}/${day}/${safeSegs.join('/')}/${Date.now()}.json`;
  await put(pathname, JSON.stringify({ ts: new Date().toISOString(), kind, ...payload }), {
    access: 'private',
    addRandomSuffix: true,
    contentType: 'application/json',
  });
}
