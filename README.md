# Panel Dosen PSTE

Aplikasi Streamlit untuk dosen Program Studi Teknik Elektronika, Politeknik Negeri Malang: rekap kelas dan CPMK (rubrik 0–4 per kriteria), DPA, dan bimbingan proyek akhir D3/D4 dengan logbook dan nilai pembimbing.

CPMK, IK, CPL, dan bobot mengikuti master dari [RPS Builder](https://github.com/risdhayanti-xabeemom/rps-builder-pste). Dosen memilih mata kuliah, lalu hanya mencocokkan bobot tiap CPMK ke komponen penilaian.

## Penyimpanan

- **Tanpa konfigurasi:** data tersimpan di peramban tiap dosen; cadangan dikirim ke Google Sheets milik dosen (tab Data & Cadangan).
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

## Cadangan ke Google Sheets

Dari tab **Data & Cadangan**, satu tombol mengirim data ke Google Sheet milik dosen lewat Google Apps Script. Sheet berisi rekap nilai per kelas, daftar mahasiswa, dan sheet tersembunyi `_cadangan` untuk pemulihan.

1. Buat Google Sheet baru → Ekstensi → Apps Script.
2. Tempel isi `apps_script/Code.gs`, ganti `TOKEN` dengan kata rahasia Anda.
3. Deploy → Deployment baru → Aplikasi web → Jalankan sebagai: **Saya**, Yang memiliki akses: **Siapa saja** → Deploy, lalu izinkan akses.
4. Salin URL berakhiran `/exec` dan token yang sama ke tab Data & Cadangan, lalu klik **Kirim ke Google Sheets**.

Siapa pun yang tahu URL dan token dapat menulis ke sheet itu, jadi pakai token yang panjang dan jangan dibagikan.

## Menjalankan lokal

```bash
pip install -r requirements.txt
streamlit run app.py
```

## Deploy

Streamlit Community Cloud → New app → repo ini, branch `main`, file `app.py`.

## Memperbarui katalog RPS

Katalog mata kuliah tertanam di `panel_dosen/index.html`. Setelah master di RPS Builder berubah, jalankan `tools/export_panel_catalog.py` dari folder RPS Builder untuk membuat `mk.json`, lalu tanamkan ulang isinya pada tag `<script id="mkdata">`.
