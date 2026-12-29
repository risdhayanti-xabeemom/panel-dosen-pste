# Panel Dosen PSTE

Aplikasi Streamlit untuk dosen Program Studi Teknik Elektronika, Politeknik Negeri Malang: rekap kelas dan CPMK (rubrik 0–4 per kriteria), DPA, dan bimbingan proyek akhir D3/D4 dengan logbook dan nilai pembimbing.

CPMK, IK, CPL, dan bobot mengikuti master dari [RPS Builder](https://github.com/risdhayanti-xabeemom/rps-builder-pste). Dosen memilih mata kuliah, lalu hanya mencocokkan bobot tiap CPMK ke komponen penilaian.

## Penyimpanan

- **Tanpa konfigurasi:** data tersimpan di peramban tiap dosen; cadangan lewat berkas JSON (tab Data & Cadangan).
- **Dengan Supabase:** dosen masuk dengan email dan kata sandi, data tersimpan di cloud per akun dan dilindungi RLS.

## Mengaktifkan Supabase

1. Buat proyek di supabase.com, lalu jalankan `supabase/schema.sql` di SQL Editor.
2. Authentication → Providers → Email aktif. Untuk percobaan cepat, matikan *Confirm email*.
3. Settings → API: salin **Project URL** dan **anon public key**.
4. Streamlit Community Cloud → app → Settings → Secrets:

```toml
[supabase]
url = "https://xxxx.supabase.co"
anon_key = "eyJ..."
```

Jangan memakai `service_role key`. RLS membatasi tiap akun pada datanya sendiri.

## Menjalankan lokal

```bash
pip install -r requirements.txt
streamlit run app.py
```

## Deploy

Streamlit Community Cloud → New app → repo ini, branch `main`, file `app.py`.

## Memperbarui katalog RPS

Katalog mata kuliah tertanam di `panel_dosen/index.html`. Setelah master di RPS Builder berubah, jalankan `tools/export_panel_catalog.py` dari folder RPS Builder untuk membuat `mk.json`, lalu tanamkan ulang isinya pada tag `<script id="mkdata">`.
