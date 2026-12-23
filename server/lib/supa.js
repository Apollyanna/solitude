import { config } from '../config.js';

export function hasSupabase() {
  return Boolean(config.supabaseUrl && config.supabaseAnonKey);
}

export function hasServiceRole() {
  return Boolean(config.supabaseUrl && config.supabaseServiceKey);
}

function authHeaders(token, service, extra = {}) {
  const key = service ? config.supabaseServiceKey : config.supabaseAnonKey;
  const bearer = token || key;
  return {
    apikey: key,
    Authorization: `Bearer ${bearer}`,
    Accept: 'application/json',
    ...extra,
  };
}

export async function supaRequest(path, { method = 'GET', body, headers = {}, token, service = false, prefer } = {}) {
  if (!hasSupabase()) {
    return { ok: false, status: 503, data: null, error: { message: 'Supabase não configurado no servidor', code: 'SUPABASE_NOT_CONFIGURED' }, count: null };
  }
  if (service && !config.supabaseServiceKey) {
    return { ok: false, status: 503, data: null, error: { message: 'Service role key ausente', code: 'SERVICE_ROLE_NOT_CONFIGURED' }, count: null };
  }
  const extra = { ...headers };
  if (prefer) extra.Prefer = prefer;
  const h = authHeaders(token, service, extra);
  if (body !== undefined) h['Content-Type'] = 'application/json';
  try {
    const res = await fetch(config.supabaseUrl + path, {
      method,
      headers: h,
      body: body !== undefined ? JSON.stringify(body) : undefined,
      signal: AbortSignal.timeout(15000),
    });
    const text = await res.text();
    let data = null;
    try {
      data = text ? JSON.parse(text) : null;
    } catch {
      data = text;
    }
    let count = null;
    const range = res.headers.get('content-range');
    if (range && range.includes('/')) {
      const total = range.split('/')[1];
      count = total === '*' ? (Array.isArray(data) ? data.length : 0) : Number(total);
    }
    return { ok: res.ok, status: res.status, data, error: res.ok ? null : (data ?? { message: text }), count };
  } catch (err) {
    return { ok: false, status: 0, data: null, error: { message: String((err && err.message) || err), code: 'NETWORK' }, count: null };
  }
}

function buildQuery(query = {}) {
  const sp = new URLSearchParams();
  for (const [k, v] of Object.entries(query)) {
    if (v === undefined || v === null || v === '') continue;
    sp.set(k, String(v));
  }
  return sp.toString();
}

export async function sbSelect(table, { select = '*', query = {}, order, limit, offset, token, service = false, countExact = false } = {}) {
  const q = { select, ...query };
  if (order) q.order = order;
  if (limit !== undefined) q.limit = limit;
  if (offset !== undefined) q.offset = offset;
  const qs = buildQuery(q);
  return supaRequest(`/rest/v1/${table}${qs ? `?${qs}` : ''}`, {
    token,
    service,
    headers: countExact ? { Prefer: 'count=exact' } : undefined,
  });
}

export async function sbInsert(table, rows, { token, service = false, onConflict, select } = {}) {
  const qs = buildQuery({ ...(onConflict ? { on_conflict: onConflict } : {}), ...(select ? { select } : {}) });
  return supaRequest(`/rest/v1/${table}${qs ? `?${qs}` : ''}`, {
    method: 'POST',
    body: rows,
    token,
    service,
    prefer: `return=representation${onConflict ? ',resolution=merge-duplicates' : ''}`,
  });
}

export async function sbUpdate(table, match = {}, patch, { token, service = false, select } = {}) {
  const qs = buildQuery({ ...match, ...(select ? { select } : {}) });
  return supaRequest(`/rest/v1/${table}?${qs}`, {
    method: 'PATCH',
    body: patch,
    token,
    service,
    prefer: 'return=representation',
  });
}

export async function sbDelete(table, match = {}, { token, service = false } = {}) {
  const qs = buildQuery(match);
  return supaRequest(`/rest/v1/${table}?${qs}`, { method: 'DELETE', token, service, prefer: 'return=representation' });
}

export async function rpc(fn, args = {}, { token, service = false } = {}) {
  return supaRequest(`/rest/v1/rpc/${fn}`, { method: 'POST', body: args, token, service });
}

// ---------------------------------------------------------------------------
// Auth (GoTrue) — validação do access token do usuário
// ---------------------------------------------------------------------------
const userCache = new Map();

export async function authUser(token) {
  if (!token || typeof token !== 'string' || token.length > 4096) return null;
  const cached = userCache.get(token);
  if (cached && cached.expires > Date.now()) return cached.user;
  const res = await supaRequest('/auth/v1/user', { token, headers: {} });
  if (!res.ok || !res.data || !res.data.id) return null;
  userCache.set(token, { user: res.data, expires: Date.now() + 60000 });
  if (userCache.size > 500) {
    for (const [k, v] of userCache) if (v.expires <= Date.now()) userCache.delete(k);
  }
  return res.data;
}

export function isMissingSchema(result) {
  if (!result) return false;
  const code = result.error && result.error.code;
  const msg = String((result.error && result.error.message) || '');
  return (
    result.status === 503 ||
    result.status === 404 ||
    code === 'PGRST205' ||
    code === '42P01' ||
    code === 'SUPABASE_NOT_CONFIGURED' ||
    /Could not find the table|does not exist|schema cache/i.test(msg)
  );
}

export function storagePublicUrl(bucket, objectPath) {
  if (!objectPath) return '';
  if (/^https?:\/\//i.test(objectPath)) return objectPath;
  const clean = String(objectPath).replace(/^\/+/, '');
  return `${config.supabaseUrl}/storage/v1/object/public/${bucket}/${clean}`;
}

// Registra o resultado de uma chamada de escrita e devolve o erro HTTP apropriado.
export function fail(res) {
  if (res.status === 409) return { status: 409, code: 'CONFLICT', message: 'Registro duplicado.' };
  if (res.status === 401 || res.status === 403) return { status: 403, code: 'FORBIDDEN', message: 'Sem permissão para esta operação.' };
  if (isMissingSchema(res)) return { status: 503, code: 'DB_NOT_READY', message: 'Banco de dados não inicializado. Aplique as migrations do Supabase.' };
  return { status: 502, code: 'DB_ERROR', message: String((res.error && res.error.message) || 'Erro no banco de dados') };
}
