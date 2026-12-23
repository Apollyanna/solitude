import { config } from '../config.js';

function headersFor(token, extra) {
  return {
    apikey: config.supabaseAnonKey,
    Authorization: `Bearer ${token || config.supabaseAnonKey}`,
    Accept: 'application/json',
    ...extra,
  };
}

export async function supaRequest(path, { method = 'GET', body, headers = {}, token } = {}) {
  const url = config.supabaseUrl + path;
  const h = headersFor(token, headers);
  if (body !== undefined) h['Content-Type'] = 'application/json';
  try {
    const res = await fetch(url, {
      method,
      headers: h,
      body: body !== undefined ? JSON.stringify(body) : undefined,
    });
    const text = await res.text();
    let data = null;
    try {
      data = text ? JSON.parse(text) : null;
    } catch {
      data = text;
    }
    return { ok: res.ok, status: res.status, data, error: res.ok ? null : data };
  } catch (err) {
    return { ok: false, status: 0, data: null, error: { message: String((err && err.message) || err), code: 'NETWORK' } };
  }
}

export async function sbSelect(table, params = {}) {
  const sp = new URLSearchParams();
  sp.set('select', params.select || '*');
  for (const [k, v] of Object.entries(params)) {
    if (k === 'select' || v === undefined || v === null || v === '') continue;
    sp.set(k, String(v));
  }
  return supaRequest(`/rest/v1/${table}?${sp.toString()}`, { headers: { Prefer: 'count=exact' } });
}

export function isMissingSchema(result) {
  if (!result) return false;
  const code = result.error && result.error.code;
  const msg = String((result.error && result.error.message) || '');
  return (
    result.status === 404 ||
    code === 'PGRST205' ||
    code === '42P01' ||
    /Could not find the table|does not exist/i.test(msg)
  );
}

export function storagePublicUrl(bucket, objectPath) {
  if (!objectPath) return '';
  const clean = String(objectPath).replace(/^\/+/, '');
  return `${config.supabaseUrl}/storage/v1/object/public/${bucket}/${clean}`;
}

export function countFromResult(result) {
  // Supabase returns the total count in Content-Range; supaRequest does not
  // expose headers, so callers fall back to data length. Kept for extension.
  return Array.isArray(result?.data) ? result.data.length : 0;
}
