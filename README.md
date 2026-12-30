# Panel Dosen PSTE

Aplikasi Streamlit untuk dosen Program Studi Teknik Elektronika, Politeknik Negeri Malang: rekap kelas dan CPMK (rubrik 0–4 per kriteria), DPA, dan bimbingan proyek akhir D3/D4 dengan logbook dan nilai pembimbing.

CPMK, IK, CPL, dan bobot mengikuti master dari [RPS Builder](https://rps-builder-pste.streamlit.app/) (kode: [GitHub](https://github.com/risdhayanti-xabeemom/rps-builder-pste)). Dosen memilih mata kuliah, lalu hanya mencocokkan bobot tiap CPMK ke komponen penilaian.

## Akses dosen dan mahasiswa

- **Dosen** login dengan email dan kata sandi (Supabase). Data kelas, DPA, nilai, dan bimbingan tersimpan di akun masing-masing dan tidak terlihat dosen lain.
- **Mahasiswa tidak perlu akun.** Di halaman detail mahasiswa proyek akhir, dosen menyalin **tautan pribadi** lalu mengirimkannya (WhatsApp/email). Dengan tautan itu mahasiswa melihat progres, menulis logbook, dan membalas tanggapan dosen. Nilai pembimbing tidak ditampilkan ke mahasiswa.
- Tautan bisa dicabut kapan saja dengan **Buat tautan baru**. Siapa pun yang memegang tautan dapat membukanya, jadi jangan dibagikan ke orang lain.
- **Tanpa Supabase:** tidak ada login dan tidak ada tautan mahasiswa. Data tersimpan di peramban satu perangkat saja, dan aplikasi menampilkan peringatan.

## Dokumen, ujian, dan penguji

Setiap akun dosen dapat berperan sebagai pembimbing (tab Proyek D3/D4) dan penguji (tab **Menguji**).

- **Penguji** menambahkan sendiri mahasiswa yang diujinya, tanpa didaftarkan pembimbing, lalu mengisi jadwal dan nilai ujian proposal/ujian akhir. Penguji mengirim tautan pribadi agar mahasiswa mengunggah naskah dan revisi kepadanya.
- **Mahasiswa** mengunggah dokumen (maks. 10 MB) lewat tautan dari pembimbing atau tautan dari penguji. Dokumen hanya terlihat oleh dosen pemilik tautan. Nilai ujian tidak ditampilkan ke mahasiswa.
- **Dosen** (pembimbing atau penguji) dapat melampirkan berkas hasil review pada tanggapannya; mahasiswa mengunduhnya dari halamannya. Tautan unduhnya bertanda tangan dan berlaku 5 tahun atau sampai dokumen dihapus.
- Data dan nilai pembimbing dan penguji terpisah; masing-masing hanya terlihat di akunnya.
- **Pemasangan lama:** jalankan ulang seluruh `supabase/schema.sql` di SQL Editor. Skrip aman dijalankan berulang dan tidak menghapus data.
- Berkas disimpan di bucket privat `pdte-docs`. Berkas tidak ikut dalam cadangan Google Sheets.

## Mengaktifkan Supabase

1. Buat proyek di supabase.com, lalu jalankan seluruh isi `supabase/schema.sql` di SQL Editor.
2. Authentication → Providers → Email aktif. Pertahankan *Confirm email* menyala agar akun dosen memakai email yang benar-benar dimiliki.
3. Authentication → URL Configuration → *Site URL*: isi alamat aplikasi Streamlit Anda (agar tautan konfirmasi email membuka aplikasi).
4. Settings → API: salin **Project URL** dan **anon public key**.
5. Streamlit Community Cloud → app → Settings → Secrets:

```toml
[supabase]
url = "https://xxxx.supabase.co"
anon_key = "eyJ..."
```

Jangan memakai `service_role key`. Setelah semua dosen mendaftar, Anda dapat mematikan pendaftaran baru di Authentication → Sign In / Providers → *Allow new users to sign up*.

Catatan keamanan: tabel hanya dapat diakses akun dosen pemiliknya (RLS). Mahasiswa hanya bisa memanggil fungsi `pdte_mhs_get`, `pdte_log_put`, dan `pdte_dok_put` dengan token pribadi; fungsi itu hanya mengizinkan menambah entri logbook, dokumen, dan balasan miliknya.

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
