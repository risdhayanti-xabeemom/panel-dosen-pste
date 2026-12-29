/**
 * Panel Dosen PSTE: penerima cadangan Google Sheets.
 * Pasang: buka Google Sheet kosong > Ekstensi > Apps Script > tempel berkas ini >
 * ganti TOKEN > Deploy > Deployment baru > Jenis: Aplikasi web >
 * Jalankan sebagai: Saya, Yang memiliki akses: Siapa saja > Deploy.
 * Salin URL aplikasi web (berakhiran /exec) ke Panel Dosen, tab Data & Cadangan.
 */
const TOKEN = 'GANTI_DENGAN_KATA_RAHASIA_ANDA';
const CHUNK = 40000;       // batas aman karakter per sel
const STORE = '_cadangan'; // sheet data mentah untuk pemulihan

function doPost(e) {
  try {
    const b = JSON.parse(e.postData.contents);
    if (!TOKEN || TOKEN === 'GANTI_DENGAN_KATA_RAHASIA_ANDA') return out({ ok: false, error: 'Ganti TOKEN di Code.gs terlebih dahulu.' });
    if (b.token !== TOKEN) return out({ ok: false, error: 'Token tidak cocok.' });
    const ss = SpreadsheetApp.getActiveSpreadsheet();
    if (b.action === 'save') return out(save(ss, b));
    if (b.action === 'load') return out(load(ss));
    return out({ ok: false, error: 'Aksi tidak dikenal.' });
  } catch (err) {
    return out({ ok: false, error: String(err) });
  }
}

function doGet() { return out({ ok: true, info: 'Panel Dosen PSTE aktif. Gunakan dari aplikasi.' }); }

function save(ss, b) {
  const json = String(b.json || '');
  const chunks = [];
  for (let i = 0; i < json.length; i += CHUNK) chunks.push([json.slice(i, i + CHUNK)]);
  const store = sheet(ss, STORE);
  store.clear();
  store.getRange(1, 1, 1, 2).setValues([['Disimpan', b.at || new Date().toISOString()]]);
  if (chunks.length) store.getRange(2, 1, chunks.length, 1).setValues(chunks);
  store.hideSheet();
  (b.sheets || []).forEach(function (s) {
    const sh = sheet(ss, String(s.name).slice(0, 90));
    sh.clear();
    const rows = (s.rows || []).map(function (r) { return r.map(safe); });
    const w = rows.reduce(function (m, r) { return Math.max(m, r.length); }, 1);
    rows.forEach(function (r) { while (r.length < w) r.push(''); });
    if (rows.length) sh.getRange(1, 1, rows.length, w).setValues(rows);
    sh.setFrozenRows(1);
    sh.getRange(1, 1, 1, w).setFontWeight('bold').setBackground('#efeafb');
  });
  return { ok: true, chunks: chunks.length, sheets: (b.sheets || []).length };
}

function load(ss) {
  const sh = ss.getSheetByName(STORE);
  if (!sh || sh.getLastRow() < 2) return { ok: false, error: 'Belum ada cadangan pada spreadsheet ini.' };
  const v = sh.getRange(2, 1, sh.getLastRow() - 1, 1).getValues();
  return { ok: true, json: v.map(function (r) { return r[0]; }).join(''), at: sh.getRange(1, 2).getValue() };
}

function sheet(ss, name) { return ss.getSheetByName(name) || ss.insertSheet(name); }
// cegah sel diperlakukan sebagai rumus
function safe(v) { return (typeof v === 'string' && /^[=+\-@]/.test(v)) ? "'" + v : v; }
function out(o) { return ContentService.createTextOutput(JSON.stringify(o)).setMimeType(ContentService.MimeType.JSON); }
