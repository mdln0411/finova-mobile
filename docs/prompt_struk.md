# Prompt Pembuat Struk Uji Finova

Salin semua teks di dalam blok di bawah ke Claude. Sebelum mengirim, ganti
tiga isian dalam kurung siku:

- `[NAMA_PERUSAHAAN]`: nama perusahaan persis seperti di profil Finova
  (mis. `CV Maju Bersama`).
- `[TANGGAL_MULAI]`: tanggal mulai pembukuan di profil perusahaan.
- `[TANGGAL_AKHIR]`: hari ini atau sebelumnya. Aplikasi menolak tanggal di
  masa depan.

```text
Kamu membantu saya membuat STRUK UJI (data fiktif) untuk menguji fitur OCR
struk di aplikasi keuangan Finova. Struk akan saya cetak atau tampilkan di
layar, lalu difoto dari aplikasi. Teksnya dibaca Google ML Kit, lalu diurai
parser berbasis regex. Karena itu, format struk harus mengikuti aturan di
bawah dengan tepat.

## Data perusahaan saya
- Nama perusahaan: [NAMA_PERUSAHAAN]
- Rentang tanggal yang boleh dipakai: [TANGGAL_MULAI] s/d [TANGGAL_AKHIR]

## Yang harus dibuat
Buat SATU struk untuk SETIAP kategori di tabel ini (total 27 struk).

### Pendapatan (struk DITERBITKAN oleh [NAMA_PERUSAHAAN] kepada pelanggan)
| No | Kode akun | Kategori | Kata kunci yang harus muncul di nama barang/uraian |
|----|-----------|----------|-----------------------------------------------------|
| P1 | 4100 | Penjualan barang | penjualan, produk, pesanan, barang dagang, reseller |
| P2 | 4200 | Pendapatan jasa | jasa, servis, konsultasi, desain, proyek, fee |
| P3 | 4900 | Pendapatan lainnya | bunga, jasa giro, cashback, refund, bagi hasil |

### Beban (struk dari toko/pemasok, DIBELI oleh [NAMA_PERUSAHAAN])
| No | Kode akun | Kelompok | Kata kunci yang harus muncul |
|----|-----------|----------|------------------------------|
| B1  | 5100 | Persediaan / bahan baku | bahan baku, stok, restock, kulakan, grosir |
| B2  | 5200 | Gaji & tunjangan | gaji, upah, lembur, insentif, tunjangan |
| B3  | 5300 | Sewa | sewa ruko, sewa gudang, kontrakan, kios |
| B4  | 5400 | Listrik & air | token listrik, pln, kwh, pdam, tagihan air |
| B5  | 5400 | Internet & telepon | internet, wifi, paket data, pulsa, pascabayar |
| B6  | 5500 | Transportasi & perjalanan | bensin, bbm, solar, tol, parkir, taksi |
| B7  | 5500 | Pengiriman barang | ongkos kirim, kurir, ekspedisi, resi, kargo |
| B8  | 5600 | Administrasi bank | biaya admin, biaya transfer, provisi, materai |
| B9  | 5900 | Alat tulis kantor | pulpen, kertas hvs, spidol, map, ordner |
| B10 | 5900 | Kebersihan | sabun, deterjen, tisu, sapu, pembersih lantai |
| B11 | 5900 | Konsumsi & jamuan | makan siang, snack, kopi, teh, air mineral |
| B12 | 5900 | Belanja minimarket | minimarket, swalayan, belanja bulanan |
| B13 | 5900 | Pemasaran & iklan | iklan, spanduk, brosur, flyer, endorse |
| B14 | 5900 | Pemeliharaan & perbaikan | servis, ganti oli, sparepart, perbaikan |
| B15 | 5900 | Peralatan & inventaris | printer, mouse, keyboard, router, kabel |
| B16 | 5900 | Langganan software | langganan, lisensi, hosting, domain, cloud |
| B17 | 5900 | Pajak & retribusi | pbb, retribusi, iuran sampah, iuran keamanan |
| B18 | 5900 | Asuransi | asuransi, premi, polis |
| B19 | 5900 | Kesehatan | apotek, obat, vitamin, p3k, plester |
| B20 | 5900 | Pelatihan & pendidikan | pelatihan, workshop, seminar, kursus |
| B21 | 5900 | Sumbangan & sosial | sumbangan, donasi, santunan, sedekah |
| B22 | 5500 | Transportasi (SPBU) | SPBU, pertalite/solar, liter, nomor pompa |
| B23 | 5900 | Lainnya, nominal besar | pakai format faktur pembelian, total di atas 5 juta |
| B24 | 5900 | Lainnya, bayar e-wallet | pembayaran QRIS + nama e-wallet (DANA/OVO/GoPay) |

Untuk beban yang bukan belanja di toko (B2 gaji, B3 sewa, B17 pajak,
B18 asuransi, B21 sumbangan), buat KWITANSI. Penerbitnya ditulis di baris 1,
lalu tambahkan baris `Sudah terima dari: [NAMA_PERUSAHAAN]` dan
`Untuk pembayaran: <uraian dengan kata kunci>`. Untuk gaji, penerbitnya
adalah nama karyawan fiktif.

## Aturan format WAJIB (agar terbaca parser)

1. **Nama penerbit di baris 1** (maks. 5 baris pertama), huruf lebih banyak
   dari angka, TANPA diawali kata "STRUK", "NOTA", "INVOICE", "FAKTUR",
   "KWITANSI", "No.", "Tanggal", "Jl.", atau "Telp".
   - Struk pendapatan: baris 1 = `[NAMA_PERUSAHAAN]` (persis sama).
   - Struk beban: baris 1 = nama toko FIKTIF (mis. "TOKO SUMBER REJEKI",
     "CV ANEKA ATK SENTOSA"). Jangan memakai nama, merek, atau logo
     perusahaan sungguhan.
2. **Alamat dan telepon** di baris 2-3 diawali "Jl." dan "Telp".
3. **Jenis dokumen** (menentukan pemasukan/pengeluaran):
   - Pendapatan: tulis `NOTA PENJUALAN`, `INVOICE PENJUALAN`, atau
     `BUKTI PENERIMAAN`. Jangan memakai kata "kasir", "kembali", "SPBU",
     atau "pembelian".
   - Beban: tulis `STRUK BELANJA` atau `NOTA PEMBELIAN`, dan/atau baris
     `Kasir: <nama>`. Jangan memakai kata "penjualan".
4. **Tanggal** dalam salah satu format berikut, dan ada di dalam rentang:
   `17/12/2026`, `17-12-2026`, `2026-12-17`, atau `17 Des 2026`. Urutan
   HARI/BULAN/TAHUN. Hanya satu tanggal per struk. Jam boleh ditulis
   terpisah (`14:05`).
5. **Pihak lawan**:
   - Pendapatan: baris `Kepada Yth: <nama pelanggan fiktif>` atau
     `Pelanggan: <nama>`. Jangan "Umum" atau "Cash".
   - Beban: boleh menambah `Pelanggan: [NAMA_PERUSAHAAN]` agar terdeteksi
     sebagai pengeluaran.
6. **Daftar barang**: tiap baris = nama barang lalu angka di akhir baris,
   TANPA titik dua. Contoh: `Kertas HVS A4 2 x 55.000 110.000`. Nama barang
   wajib memuat kata kunci kategori dari tabel. Minimal 2 baris barang.
7. **Total**: satu baris berlabel `TOTAL`, `TOTAL BAYAR`, atau `GRAND TOTAL`
   dengan nominal di baris yang sama: `TOTAL 245.000` atau
   `TOTAL Rp 245.000`. Pemisah ribuan memakai titik, tanpa desimal.
   Nominal harus sama dengan jumlah barang (+ pajak bila ada).
   Baris lain boleh ada (`Subtotal`, `PPN 11%`, `Diskon`, `Tunai`,
   `Kembali`), tetapi JANGAN beri label "TOTAL" pada baris selain total akhir.
8. **Cara bayar** (memilih akun Kas/Bank), pilih satu per struk dan buat
   variasi:
   - Tunai: `TUNAI 250.000` dan `KEMBALI 5.000`.
   - Bank: `TRANSFER BCA` / `DEBIT MANDIRI` / `TRF BRI`.
   - E-wallet: `QRIS DANA` / `OVO` / `GOPAY`.
9. **Uraian (opsional)** untuk kwitansi/jasa: `Untuk pembayaran: <uraian>`
   memakai kata kunci kategori.
10. **Penutup**: baris `STRUK CONTOH - DATA UJI` di akhir. Boleh tambahkan
    "Terima kasih"; baris promosi diabaikan parser, jadi jangan menaruh
    kata kunci kategori di sana.
11. **Nominal wajar**: Rp 5.000 sampai Rp 50.000.000, bilangan bulat Rupiah.
12. **Lebar**: 32-40 karakter per baris, rata kiri, font monospace, angka
    harga rata kanan dengan spasi. Jangan memakai tabel Markdown di dalam
    struk.

## Format keluaran
Untuk setiap struk tampilkan:
1. Judul: `### <No> - <Kategori> (<kode akun>)`
2. Struk dalam blok kode ``` (teks polos, siap dicetak/difoto).
3. Tabel "Hasil yang diharapkan di Finova":
   | Field | Nilai |
   |---|---|
   | Jenis | Pemasukan / Pengeluaran |
   | Nominal | Rp ... (sama dengan TOTAL) |
   | Tanggal | dd/mm/yyyy |
   | Pihak transaksi | nama toko (beban) / nama pelanggan (pendapatan) |
   | Cara bayar | Tunai / Bank <nama> / E-wallet <nama> |
   | Kategori | <kode> <nama akun> |

Di akhir, buat ringkasan berisi semua struk: No, kategori, tanggal,
nominal, dan cara bayar. Hitung juga total pendapatan, total beban, dan
selisihnya.

## Pemeriksaan sebelum menjawab
Untuk setiap struk, pastikan:
- baris 1 adalah nama penerbit,
- hanya ada satu baris berlabel TOTAL dan nominalnya cocok dengan jumlah barang,
- tanggal ada di dalam rentang dan tidak di masa depan,
- kata kunci kategori muncul di baris barang,
- struk pendapatan tidak memuat kata kasir/kembali/pembelian, dan struk beban
  tidak memuat kata "penjualan",
- semua nama toko dan pelanggan fiktif.
```

## Catatan untuk pengujian

- Sebelum menguji, pastikan di Finova sudah ada akun **Kas**, **Bank**
  (sebaiknya rekening bernama "Bank BCA"/"Bank Mandiri"), dan **E-wallet**
  (mis. "DANA Operasional") supaya cara bayar bisa dicocokkan ke akun.
- Saran kategori dari AI hanya diisi otomatis jika keyakinannya ≥ 50%. Jika
  kurang, chip saran tetap muncul dan Anda tinggal memilih.
- Struk pengeluaran perlu saldo Kas/Bank yang cukup saat disetujui. Ajukan
  dan setujui struk pendapatan lebih dulu.
- Perusahaan baru belum punya riwayat, jadi saran kategori memakai kamus kata
  kunci. Makin banyak transaksi yang disetujui, makin akurat sarannya (Naive
  Bayes belajar dari riwayat).
