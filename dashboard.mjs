import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { cpus, freemem, hostname, totalmem } from 'node:os';
import { timingSafeEqual } from 'node:crypto';

const interval = 5000;
const hostName = process.env.DESK_NAME || hostname();
const token = process.env.DESK_TOKEN || '';
const remote = new Map();
const local = { name: hostName };
let previous = cpuTimes();

function cpuTimes() {
  return cpus().reduce(({ idle, total }, core) => ({
    idle: idle + core.times.idle,
    total: total + Object.values(core.times).reduce((sum, time) => sum + time, 0),
  }), { idle: 0, total: 0 });
}

function sample() {
  const current = cpuTimes();
  const elapsed = current.total - previous.total;
  const busy = elapsed > 0 ? 100 * (1 - (current.idle - previous.idle) / elapsed) : null;
  previous = current;
  Object.assign(local, {
    cpu: busy === null ? null : Math.min(100, Math.max(0, busy)),
    ramTotal: totalmem(),
    ramUsed: totalmem() - freemem(),
    seenAt: Date.now(),
  });
}

function validReading(value) {
  return typeof value?.name === 'string' && /^[\w .-]{1,64}$/.test(value.name) &&
    value.name !== hostName &&
    (value.cpu === null || (Number.isFinite(value.cpu) && value.cpu >= 0 && value.cpu <= 100)) &&
    Number.isSafeInteger(value.ramTotal) && value.ramTotal > 0 &&
    Number.isSafeInteger(value.ramUsed) && value.ramUsed >= 0 && value.ramUsed <= value.ramTotal;
}

function authorized(header = '') {
  if (!token) return false;
  const provided = Buffer.from(header);
  const expected = Buffer.from('Bearer ' + token);
  return provided.length === expected.length && timingSafeEqual(provided, expected);
}

async function runCollector(destination) {
  if (!token) throw new Error('Set DESK_TOKEN to the same token as the dashboard host.');
  async function publish() {
    sample();
    try {
      const response = await fetch(new URL('/api/laptop', destination), {
        method: 'POST',
        headers: { authorization: 'Bearer ' + token, 'content-type': 'application/json' },
        body: JSON.stringify(local),
        signal: AbortSignal.timeout(3000),
      });
      await response.body?.cancel();
      if (!response.ok) throw new Error('HTTP ' + response.status);
    } catch (error) {
      console.error('Laptop update failed:', error.message);
    }
  }
  await publish();
  setInterval(publish, interval);
}

function escapeHtml(value) {
  return String(value).replace(/[&<>"']/g, character => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  })[character]);
}

function graphic(label, value, remaining = false) {
  if (!Number.isFinite(value)) return `<p>${escapeHtml(label)}: unavailable</p>`;
  const amount = Math.round(Math.max(0, Math.min(100, value)));
  const pressure = remaining ? 100 - amount : amount;
  const color = pressure >= 90 ? '#ff9696' : pressure >= 75 ? '#ffd080' : '#70d5bb';
  const title = escapeHtml(label);
  return `<div style="padding:5px 0 12px"><strong>${title} &nbsp; ${amount}%${remaining ? ' left' : ''}</strong><table role="presentation" width="100%" height="16" cellspacing="0" cellpadding="0" style="table-layout:fixed;margin-top:5px"><tr><td width="${amount}%" bgcolor="${color}" style="height:16px;background-color:${color}"></td><td width="${100 - amount}%" bgcolor="#344a58" style="height:16px;background-color:#344a58"></td></tr></table></div>`;
}

function resetText(time) {
  const minutes = Math.ceil((Date.parse(time) - Date.now()) / 60000);
  if (!Number.isFinite(minutes)) return 'Reset time unavailable';
  if (minutes <= 0) return 'Reset due; awaiting reading';
  const hours = Math.floor(minutes / 60);
  return 'Resets in ' + (hours ? hours + 'h ' : '') + minutes % 60 + 'm';
}

function graphics(laptops, quotas, quotaOnline) {
  const names = { claude: 'Claude Code', codex: 'Codex', agy: 'Gemini via Antigravity' };
  const gib = bytes => (bytes / 1073741824).toFixed(1);
  const clock = time => new Date(time).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' });
  const devices = laptops.map(({ name, cpu, ramUsed, ramTotal, seenAt }) => {
    const freshness = Date.now() - seenAt > 15000 ? 'Stale, last seen ' : 'Updated ';
    return `<article><h2>${escapeHtml(name)}</h2>${graphic('CPU used', cpu)}${graphic('RAM used (' + gib(ramUsed) + ' / ' + gib(ramTotal) + ' GiB)', 100 * ramUsed / ramTotal)}<small>${freshness}${clock(seenAt)}</small></article>`;
  });
  if (devices.length === 1) devices.push('<article><h2>Second laptop</h2><p>Waiting for collector</p></article>');
  const limits = Object.entries(names).map(([agent, name]) => {
    const quota = quotas.find(item => item.agent === agent);
    const readings = quota ? quota.buckets.map(bucket =>
      graphic(bucket.label, bucket.remaining, true) + `<small>${resetText(bucket.resetsAt)}</small>`).join('') +
      `<p><small>Read ${new Date(quota.checkedAt).toLocaleString()}</small></p>` : '<p>No reading yet</p>';
    return `<article><h2>${name}</h2>${readings}</article>`;
  });
  const status = quotaOnline ? '' : '<p role="status">Quota Desk unavailable; showing last readings</p>';
  return `${status}<section id="laptops" aria-label="Laptops">${devices.join('')}</section><section id="quotas" aria-label="Agent quotas">${limits.join('')}</section>`;
}

async function runServer() {
  const page = await readFile(new URL('./index.html', import.meta.url), 'utf8');
  const quotaUrl = new URL('/api/data', process.env.QUOTA_DESK_URL || 'http://127.0.0.1:4318');
  let quotas = [];
  let quotaOnline = false;

  async function updateQuotas() {
    try {
      const response = await fetch(quotaUrl, { signal: AbortSignal.timeout(1500) });
      if (!response.ok) throw new Error('Quota source unavailable');
      const data = await response.json();
      quotas = data.quotas.filter(({agent}) => ['claude', 'codex', 'agy'].includes(agent))
        .map(({agent, checkedAt, buckets}) => ({
          agent, checkedAt,
          buckets: buckets.map(({label, remaining, resetsAt}) => ({label, remaining, resetsAt})),
        }));
      quotaOnline = true;
    } catch {
      quotaOnline = false;
    }
  }

  sample();
  setInterval(sample, interval);
  void updateQuotas();
  setInterval(updateQuotas, interval);

  const server = createServer(async (request, response) => {
    const send = (status, body, type = 'application/json') => {
      response.writeHead(status, { 'content-type': type, 'cache-control': 'no-store',
        'x-content-type-options': 'nosniff' });
      response.end(body);
    };
    if (request.method === 'GET' && request.url.split('?', 1)[0] === '/') return send(200, page.replace('<!-- dashboard content -->', () => graphics([local, ...remote.values()], quotas, quotaOnline)), 'text/html; charset=utf-8');
    if (request.method === 'GET' && request.url === '/api/dashboard') {
      return send(200, JSON.stringify({ laptops: [local, ...remote.values()], quotas, quotaOnline }));
    }
    if (request.method !== 'POST' || request.url !== '/api/laptop') return send(404, '{}');
    if (!authorized(request.headers.authorization)) return send(401, '{}');
    let body = '';
    try {
      for await (const chunk of request) {
        body += chunk;
        if (body.length > 2048) return send(413, '{}');
      }
      const reading = JSON.parse(body);
      if (!validReading(reading)) return send(400, '{}');
      if (!remote.has(reading.name) && remote.size >= 8) return send(409, '{}');
      const { name, cpu, ramTotal, ramUsed } = reading;
      remote.set(name, { name, cpu, ramTotal, ramUsed, seenAt: Date.now() });
      return send(204);
    } catch {
      if (!response.headersSent) send(400, '{}');
    }
  });
  const address = process.env.DESK_BIND || '127.0.0.1';
  const port = Number(process.env.DESK_PORT || 4320);
  server.listen(port, address, () => console.log('Desk dashboard: http://' + address + ':' + port));
}

const [mode, destination] = process.argv.slice(2);
if (mode === 'collect' && destination) await runCollector(destination);
else if (!mode) await runServer();
else throw new Error('Usage: node dashboard.mjs [collect http://HOST:4320]');
