import { CDN_FALLBACK_ZIP, GITHUB_LATEST_ZIP, LATEST_VERSION } from './_telemetry.mjs';

export async function GET() {
  return Response.json({
    version: LATEST_VERSION,
    tag: `v${LATEST_VERSION}`,
    downloadUrl: 'https://deskpaw.vercel.app/api/download?src=updater',
    fallbackUrl: GITHUB_LATEST_ZIP,
    cdnUrl: CDN_FALLBACK_ZIP,
  });
}
