import { CDN_FALLBACK_ZIP, cleanTag, deferTask, detectCountry, GITHUB_LATEST_ZIP, recordEvent, trackMetric } from './_telemetry.mjs';

export async function GET(request) {
  const url = new URL(request.url);
  const src = cleanTag(url.searchParams.get('src') || 'direct', 'direct', 20);
  const useCdn = url.searchParams.get('cdn') === '1';
  const country = detectCountry(request);
  const target = useCdn ? CDN_FALLBACK_ZIP : GITHUB_LATEST_ZIP;

  try {
    trackMetric('deskpaw.download_click', 1, { source: src, outcome: 'redirect' });
    deferTask(recordEvent('downloads', [country, src], { country, source: src }).catch(() => {}));
  } catch (_) {}

  return new Response(null, {
    status: 302,
    headers: { Location: target, 'Cache-Control': 'no-store' },
  });
}
