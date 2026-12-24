import { cleanTag, deferTask, detectCountry, LATEST_VERSION, recordEvent, trackMetric } from './_telemetry.mjs';

export async function POST(request) {
  let body = {};
  try {
    body = await request.json();
  } catch (_) {
    return Response.json({ ok: false, error: 'invalid_json' }, { status: 400 });
  }
  const event = cleanTag(body.event || 'active', 'active', 24);
  const country = detectCountry(request);
  const appVersion = cleanTag(body.appVersion || LATEST_VERSION, LATEST_VERSION, 16);

  try {
    trackMetric('deskpaw.telemetry_event', 1, { event, outcome: 'success' });
    deferTask(recordEvent('app_events', [country, event], { country, event, appVersion }).catch(() => {}));
    return Response.json({ ok: true, recorded: event });
  } catch (_) {
    return Response.json({ ok: false, error: 'server_error' }, { status: 500 });
  }
}
