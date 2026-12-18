# Fitur Unggulan Finova: Scan Struk Pintar (OCR + AI Kategori)

> **Foto struk, form terisi sendiri.** Finova membaca struk langsung di HP:
> nominal, tanggal, toko, jenis transaksi, cara bayar, sampai kategori
> akuntansinya. Tanpa internet, tanpa API berbayar, dan foto tidak pernah
> dikirim ke server pihak ketiga.

---

## Daftar Isi

1. [Kenapa fitur ini penting](#1-kenapa-fitur-ini-penting)
2. [Apa saja yang dibaca otomatis](#2-apa-saja-yang-dibaca-otomatis)
3. [Arsitektur & alur lengkap](#3-arsitektur--alur-lengkap)
4. [Peta kode: file, fungsi, dan hubungannya](#4-peta-kode-file-fungsi-dan-hubungannya)
5. [Cara kerja tiap tahap (detail teknis)](#5-cara-kerja-tiap-tahap-detail-teknis)
6. [AI Saran Kategori: Naive Bayes + Kamus Kata Kunci](#6-ai-saran-kategori-naive-bayes--kamus-kata-kunci)
7. [Prinsip "AI sebagai asisten, bukan penentu"](#7-prinsip-ai-sebagai-asisten-bukan-penentu)
8. [Penyimpanan foto & keamanan](#8-penyimpanan-foto--keamanan)
9. [Contoh end-to-end](#9-contoh-end-to-end)
10. [Pengujian](#10-pengujian)
11. [Keunggulan dibanding pencatatan manual / solusi lain](#11-keunggulan-dibanding-pencatatan-manual--solusi-lain)
12. [Keterbatasan & pengembangan berikutnya](#12-keterbatasan--pengembangan-berikutnya)
13. [Skrip demo presentasi](#13-skrip-demo-presentasi)
14. [Tanya-jawab untuk dosen](#14-tanya-jawab-untuk-dosen)

---

## 1. Kenapa fitur ini penting

Masalah pencatatan manual di usaha kecil:

- Menyalin nominal dan tanggal dari struk satu per satu memakan waktu dan
  rawan **salah ketik**.
- Staf sering **bingung memilih kategori akun** (beban ATK? beban lainnya?
  transportasi?).
- Bukti transaksi (struk kertas) **mudah hilang**, padahal dibutuhkan saat
  Manager memeriksa.

Scan Struk Pintar menjawab ketiganya: data diisi otomatis, kategori
disarankan beserta alasannya, dan foto struk disimpan sebagai bukti yang bisa
dilihat Manager saat menyetujui.

---

## 2. Apa saja yang dibaca otomatis

| Field di form transaksi | Dibaca dari struk | Contoh |
|---|---|---|
| **Jenis** (pemasukan/pengeluaran) | Nama perusahaan sendiri di struk, atau kata seperti "nota penjualan" / "kasir" | Pengeluaran |
| **Nominal** | Baris `TOTAL` / `GRAND TOTAL` / `TOTAL BAYAR` | Rp 125.000 |
| **Tanggal** | `17/12/2026`, `2026-12-17`, `17 Des 2026` | 17 Des 2026 |
| **Pihak transaksi** | Nama toko (pengeluaran) atau nama pelanggan (pemasukan) | TOKO SUMBER REJEKI |
| **Keterangan** | Ringkasan barang yang dibeli/dijual | "Belanja kertas hvs a4, pulpen hitam" |
| **Akun Kas/Bank** | Cara bayar: tunai, bank (BCA, BRI, ...), e-wallet (DANA, OVO, QRIS) | Bank BCA |
| **Kategori** | AI: Naive Bayes + kamus kata kunci | 5900 Beban lainnya (ATK), 67% |

---

## 3. Arsitektur & alur lengkap

```
┌────────────────────────── TAMPILAN (presentation) ─────────────────────────┐
│ transaction_form_page.dart                                                 │
│  _ReceiptSection ──(Kamera/Galeri)──▶ _pickReceipt()                       │
│                                            │ image_picker: maks 1280 px,   │
│                                            │ kualitas 60, validasi format  │
│                                            ▼                               │
│                                       _readReceipt(path)  ◀── orkestrator  │
└────────────────────────────────────────────┼───────────────────────────────┘
                                             │
 ┌───────────────────────────────────────────▼────────────────────────────────┐
 │ [1] OCR          data/receipt_text_reader.dart                             │
 │     MlKitReceiptTextReader.read()  → Google ML Kit (on-device)             │
 │     _linesInReadingOrder()         → gabung baris yang sejajar             │
 ├────────────────────────────────────────────────────────────────────────────┤
 │ [2] PARSER       domain/receipt_parser.dart                                │
 │     ReceiptParser.parse() → ParsedReceipt                                  │
 │       findTotal · findDate · findMerchant · findCustomer · findPurpose ·   │
 │       findItems · withoutPromotions                                        │
 ├────────────────────────────────────────────────────────────────────────────┤
 │ [3] JENIS        domain/receipt_direction.dart  ReceiptDirection.detect()  │
 │ [4] CARA BAYAR   domain/payment_method.dart     PaymentMethod.detect()     │
 │                                                 .pickAccount()             │
 ├────────────────────────────────────────────────────────────────────────────┤
 │ [5] KATEGORI     domain/category_classifier.dart  CategoryClassifier       │
 │                  domain/keyword_concepts.dart     defaultKeywordConcepts   │
 │                  application/transaction_ai_assist.dart                    │
 │                     trainCategoryClassifier(transaksi approved)            │
 └───────────────────────────────────────────┬────────────────────────────────┘
                                             ▼
┌──────────────────────── Kembali ke TAMPILAN ───────────────────────────────┐
│ Field kosong diisi · _AiBanner (ringkasan apa yang diisi)                  │
│ _CategorySuggestions (chip + % keyakinan) · _ReceiptHint (jika berbeda)    │
└────────────────────────────────────────────┬───────────────────────────────┘
                                             ▼
   Pengguna periksa → Simpan → TransactionsController.create()
   → Firestore: transactions/{id} (PENDING) + transaction_receipts/{id} (foto)
   → Manager melihat foto di halaman Persetujuan → Setujui/Tolak
   → Transaksi disetujui menjadi DATA LATIH baru untuk AI kategori
```

Siklus belajarnya: **transaksi yang disetujui Manager → melatih AI → saran
berikutnya makin cocok dengan kebiasaan perusahaan**.

---

## 4. Peta kode: file, fungsi, dan hubungannya

Semua path relatif dari `lib/features/`. Nomor baris mengacu pada kode saat
dokumen ini dibuat.

### 4.1 Modul inti `ai_assist/` (±1.900 baris, ditulis sendiri kecuali ML Kit)

| Lapisan | File | Isi penting | Dipakai oleh |
|---|---|---|---|
| data | `ai_assist/data/receipt_text_reader.dart` | `ReceiptTextReader` (interface, baris 6), `MlKitReceiptTextReader.read()` (baris 24), `_linesInReadingOrder()` (baris 39) | `transaction_form_page.dart` baris 85 |
| domain | `ai_assist/domain/receipt_parser.dart` | `ParsedReceipt` (baris 2), `ReceiptParser.parse()` (68), `withoutPromotions()` (104), `findTotal()` (142), `parseRupiah()` (195), `findDate()` (253), `findItems()` (312), `findMerchant()` (343), `findCustomer()` (381), `findPurpose()` (416) | `_readReceipt()`, `receipt_direction.dart` |
| domain | `ai_assist/domain/receipt_direction.dart` | `ReceiptDirection.detect()` (baris 21) | `_readReceipt()` |
| domain | `ai_assist/domain/payment_method.dart` | `PaymentMethod.detect()` (79), `pickAccount()` (107) | `_readReceipt()`, `_receiptCashAccount` |
| domain | `ai_assist/domain/category_classifier.dart` | `CategoryClassifier.train()` (62), `suggest()` (105), `_naiveBayes()` (155), `_keywordScores()` (199), `tokenize()` (251), `CategorySuggestion` (26) | form transaksi (`_suggestions`, `_fillCategory`) |
| domain | `ai_assist/domain/keyword_concepts.dart` | `KeywordConcept`, `resolve()` (37), `defaultKeywordConcepts` (24 kelompok transaksi) | `category_classifier.dart` |
| application | `ai_assist/application/transaction_ai_assist.dart` | `trainCategoryClassifier()`: latih dari transaksi **approved** | `transaction_form_page.dart` baris 82 |

### 4.2 Tampilan (UI) yang terhubung

File: `transactions/presentation/transaction_form_page.dart`

| Bagian | Baris | Peran |
|---|---|---|
| `textReader` (parameter widget) | 49 | Pembaca OCR bisa diganti versi palsu saat test |
| `_classifier = trainCategoryClassifier(...)` | 82 | Melatih AI dari transaksi perusahaan saat form dibuka |
| `_reader = ... ?? MlKitReceiptTextReader()` | 85 | Memakai ML Kit di aplikasi asli |
| `_autoFillThreshold = 0.5` | 119 | Kategori diisi otomatis hanya jika keyakinan ≥ 50% |
| `_pickReceipt()` | 174 | Ambil foto, kompres, validasi, lalu panggil `_readReceipt` |
| `_suggestions` | 208 | Saran kategori dari teks keterangan + pihak + hasil OCR |
| **`_readReceipt()`** | 222 | **Orkestrator**: OCR → parse → jenis → nominal → tanggal → cara bayar → keterangan → pihak → kategori |
| `_receiptType`, `_receiptAmount`, `_receiptCashAccount`, `_receiptDate`, `_receiptCounterparty` | 293–324 | Membandingkan isi struk dengan isian pengguna (untuk `_ReceiptHint`) |
| `_receiptNotice()` | 339 | Kalimat ringkasan "diisi: nominal, tanggal, ..." |
| `_fillDescription()`, `_fillCounterparty()`, `_fillCategory()` | 373–396 | Mengisi field hanya jika masih kosong |
| `_changeType()` | 407 | Jenis diganti → isian AI yang belum diubah pengguna disusun ulang |
| `_ReceiptSection` | 809 | UI tombol Kamera/Galeri + pratinjau + hapus |
| `_AiBanner` | 931 | Penanda bahwa field diisi AI |
| `_CategorySuggestions` | 963 | Chip saran kategori + % keyakinan + kata bukti |
| `_ReceiptHint` | 1020 | Saran "Pakai" saat struk berbeda dengan isian |

### 4.3 Modul lain yang terhubung

| File | Hubungannya dengan OCR |
|---|---|
| `transactions/presentation/transactions_page.dart` | Membuka `TransactionFormPage` dan mengirim `companyName` (untuk deteksi jenis) serta daftar akun |
| `transactions/application/transactions_controller.dart` | `create()` / `update()` menyimpan transaksi + foto; `transactions` dipakai sebagai data latih AI |
| `transactions/domain/transaction_receipt.dart` | `ReceiptImage.fromBytes()`: cek format JPG/PNG/WebP dari byte awal, batas ukuran; `ReceiptLimits` (1280 px, kualitas 60, maks ±650 KB) |
| `transactions/domain/finance_transaction.dart` | `TransactionDraft.validate()`: hasil AI tetap divalidasi (nominal, tanggal, akun) |
| `transactions/data/firebase_transactions_repository.dart` | Menyimpan transaksi + foto bukti dalam satu **batch** (atomik) |
| `transactions/presentation/widgets/receipt_viewer.dart` | `showReceiptDialog()`: melihat foto bukti (dipakai juga di halaman Persetujuan) |
| `approvals/presentation/approvals_page.dart` | Manager melihat foto struk sebelum Setujui/Tolak |
| `chart_of_accounts/domain/chart_account.dart` | Daftar akun yang boleh disarankan AI |
| `firestore.rules` → `match /transaction_receipts/{txId}` + `validReceipt()` | Validasi foto di server |
| `pubspec.yaml` | `google_mlkit_text_recognition`, `image_picker` |

### 4.4 Diagram ketergantungan kode

```
transactions_page.dart
   └─▶ TransactionFormPage (transaction_form_page.dart)
          ├─▶ MlKitReceiptTextReader ───────▶ [paket] google_mlkit_text_recognition
          ├─▶ ReceiptParser ◀──────────────── ReceiptDirection
          ├─▶ PaymentMethod ────────────────▶ ChartAccount
          ├─▶ trainCategoryClassifier ──────▶ CategoryClassifier ──▶ KeywordConcept
          ├─▶ ReceiptImage (transaction_receipt.dart)
          └─▶ TransactionsController.create/update
                 └─▶ FirebaseTransactionsRepository ──▶ Firestore
                                                         (transactions + transaction_receipts)
```

---

## 5. Cara kerja tiap tahap (detail teknis)

### Tahap 0: Ambil foto (`_pickReceipt`)
- `ImagePicker().pickImage(maxWidth/maxHeight: 1280, imageQuality: 60)`
  memperkecil foto supaya cepat diproses dan muat disimpan.
- `ReceiptImage.fromBytes()` memeriksa format dari **byte awal file**
  (bukan ekstensi) dan ukurannya.
- Jika valid, `_readReceipt(file.path)` dijalankan **tanpa memblokir UI**
  (`unawaited`), dengan indikator "membaca struk".

### Tahap 1: OCR (`MlKitReceiptTextReader`)
- `TextRecognizer(script: TextRecognitionScript.latin).processImage(...)`.
- **On-device**: model ML Kit ikut terpasang di aplikasi, tanpa internet dan
  tanpa API key.
- **Perbaikan urutan baris** (`_linesInReadingOrder`): ML Kit mengelompokkan
  teks per kolom, sehingga label `TOTAL` (kiri) dan `45.000` (kanan) bisa
  terpisah. Semua baris diurutkan dari atas ke bawah; baris yang tumpang-
  tindih vertikal > 50% digabung jadi satu baris, lalu diurutkan dari kiri ke
  kanan.
- Hanya aktif di Android/iOS (`isSupported`). Di platform lain muncul pesan
  untuk mengisi manual.

### Tahap 2: Parser (`ReceiptParser.parse`)
Murni **aturan/regex** supaya bisa dijelaskan dan dites tanpa HP.

- **Total** (`findTotal`):
  1. Cari label berprioritas: `grand total` → `total bayar/belanja/tagihan` →
     `jumlah bayar` → `total/jumlah/tagihan`.
  2. Lewati baris yang **bukan total**: subtotal, tunai, kembali, PPN, pajak,
     diskon, qty, kartu debit/kredit.
  3. Jika angkanya ada di baris berikutnya (sering terjadi di OCR), ambil dari
     sana.
  4. Cadangan: angka uang terbesar di luar baris tunai/kembalian/tanggal/
     telepon.
- **Angka Rupiah** (`parseRupiah`): `45.000`, `45,000`, `45.000,00`,
  `1.250.000` semuanya jadi `int` → tanpa floating-point.
- **Tanggal** (`findDate`): format ISO, `dd/mm/yyyy` (urutan Indonesia), dan
  nama bulan Indonesia/Inggris (`Des`, `Agustus`, `Oct`). Tanggal mustahil
  seperti 31/02 ditolak.
- **Toko** (`findMerchant`): baris dominan huruf di 5 baris teratas, bukan
  alamat/telepon/"STRUK"/"NOTA".
- **Pelanggan** (`findCustomer`): `Pelanggan:`, `Kepada Yth.`, `Sudah terima
  dari`. "Umum"/"Cash" diabaikan.
- **Barang** (`findItems`): baris nama + harga sebelum baris total.
- **Filter promosi** (`withoutPromotions`): "GRATIS ONGKIR", "Terima kasih",
  "Download aplikasi", dll. dibuang agar tidak mengacaukan kategori.

### Tahap 3: Jenis transaksi (`ReceiptDirection.detect`)
1. **Nama perusahaan sendiri** (paling kuat, dinormalisasi tanpa "PT/CV" dan
   tanda baca):
   - ada di 4 baris kepala struk → perusahaan **menerbitkan** → **Pemasukan**;
   - ada di baris pelanggan → perusahaan **ditagih** → **Pengeluaran**.
2. Kata kunci: `nota/faktur penjualan`, `bukti penerimaan` → pemasukan;
   `kasir`, `kembalian`, `SPBU`, `nota pembelian` → pengeluaran.
3. Bukti bertentangan → `null` (tidak menebak, pengguna yang memilih).
4. Jika pengguna sudah memilih jenis sendiri, AI **hanya memberi peringatan**.

### Tahap 4: Cara bayar (`PaymentMethod`)
- Urutan prioritas: **e-wallet** (DANA, OVO, GoPay, ShopeePay, QRIS) →
  **bank** (BCA, BRI, Mandiri, BNI, transfer, debit, EDC) → **tunai**.
  E-wallet/bank didahulukan karena struk non-tunai sering tetap mencetak
  "TUNAI 0".
- `pickAccount()`: kode **11xx = Kas**, **12xx = Bank/E-wallet**; akun yang
  namanya memuat kata bukti (mis. "Bank **BCA**") didahulukan.

### Tahap 5: Isi form dengan aman (`_readReceipt`)
Urutannya disengaja: **jenis dulu**, baru nominal, tanggal, akun, keterangan,
pihak, dan kategori. Dengan begitu keterangan dan kategori langsung disusun
untuk jenis yang benar. Setiap field **hanya diisi jika masih kosong**.

---

## 6. AI Saran Kategori: Naive Bayes + Kamus Kata Kunci

### 6.1 Kenapa hibrida?
| Metode | Kuat untuk | Lemah untuk |
|---|---|---|
| **Naive Bayes** (belajar dari riwayat) | Kebiasaan khas perusahaan ("Toko Jaya" selalu = bahan baku) | Perusahaan baru tanpa data (*cold start*) |
| **Kamus kata kunci** (24 kelompok) | Langsung bisa dipakai sejak hari pertama | Tidak tahu kebiasaan khusus perusahaan |

Digabung dengan bobot **70% riwayat + 30% kata kunci** (`_historyWeight = 0.7`).

### 6.2 Data latih
`trainCategoryClassifier()` hanya memakai transaksi yang:
- berstatus **approved**, karena kategorinya sudah diperiksa Manager (label
  terpercaya),
- **bukan** pembayaran piutang/utang (kategorinya dipaksa 1300/2100, bukan
  pilihan manusia).

Teks latih = keterangan + pihak transaksi.

### 6.3 Rumus Naive Bayes (`_naiveBayes`)
Untuk setiap kategori *c* dan kata *w* pada teks:

```
skor(c) = log P(c) + Σ log P(w | c)

P(c)     = jumlah transaksi kategori c / total transaksi
P(w | c) = (jumlah kata w di kategori c + 1) / (total kata di c + ukuran kosakata)
            └── +1 = Laplace smoothing, agar kata baru tidak membuat peluang 0
```

Lalu dinormalisasi dengan **softmax** yang stabil secara numerik menjadi
peluang 0–1. Jika tidak ada satu kata pun yang pernah dilihat, model **tidak
menebak** (mengembalikan `null`), karena tanpa bukti tebakan itu tidak jujur.

### 6.4 Skor kata kunci (`_keywordScores`)
- 24 kelompok di `keyword_concepts.dart` (penjualan, jasa, bahan baku, gaji,
  sewa, listrik & air, internet, transportasi, pengiriman, admin bank, ATK,
  kebersihan, konsumsi, minimarket, iklan, perbaikan, peralatan, software,
  pajak, asuransi, kesehatan, pelatihan, sumbangan, ...).
- Bobot: kata biasa = 1, frasa = 2, **merek khas** = 2 (frasa merek = 4).
- Keyakinan dihitung dari **kekuatan bukti**, dengan pseudo-hitungan
  `_keywordPrior = 2` untuk kemungkinan "bukan kategori mana pun":
  1 kata cocok ≈ 33% (hanya saran), 2 kata ≈ 50% (diisi otomatis), 4 kata
  ≈ 67%.
- **Kategori mengikuti akun perusahaan**: jika perusahaan membuat akun
  "Beban konsumsi", kelompok konsumsi diarahkan ke akun itu. Jika tidak ada,
  dipakai akun bawaan (`fallbackCode`). Jadi AI makin rinci saat Bagan Akun
  bertambah, **tanpa mengubah kode**.

### 6.5 Hasil (`suggest`)
- Maksimal **3 saran**, terurut dari yang paling yakin.
- Setiap saran berisi **akun**, **persentase**, **sumber** (riwayat / kata
  kunci / gabungan), dan **kata bukti**, sehingga pengguna tahu alasannya
  (*explainable AI*).
- Hanya akun yang **sah untuk jenis transaksi itu** yang bisa disarankan
  (pemasukan → 4xxx, pengeluaran → 5xxx).
- Diisi otomatis hanya jika keyakinan **≥ 50%**; di bawahnya cukup chip saran.

---

## 7. Prinsip "AI sebagai asisten, bukan penentu"

| Prinsip | Implementasi |
|---|---|
| Tidak menimpa isian pengguna | `_fill...()` hanya mengisi field kosong; `_dateTouched`, `_typeTouched` |
| Perbedaan ditampilkan, bukan dipaksakan | `_ReceiptHint` dengan tombol **Pakai** |
| Transparan | `_AiBanner` menyebut field yang diisi; chip kategori menampilkan % dan kata bukti |
| Tetap divalidasi | `TransactionDraft.validate()` + Firestore Rules `validTransactionBody` |
| Tetap melalui approval | Transaksi selalu disimpan **pending**; Manager melihat fotonya |
| Gagal dengan aman | Pesan "Struk tidak dapat dibaca. Isi form secara manual.", tanpa crash |
| Tidak menebak tanpa bukti | Naive Bayes `null` tanpa kata dikenal; `ReceiptDirection` `null` jika bukti bertentangan |

---

## 8. Penyimpanan foto & keamanan

- **Privasi**: OCR berjalan di HP, jadi teks dan foto **tidak dikirim** ke
  layanan AI pihak ketiga.
- **Penyimpanan bukti**: foto disimpan base64 di Firestore,
  `companies/{companyId}/transaction_receipts/{txId}`, terpisah dari dokumen
  transaksi agar daftar tetap ringan. Tidak memakai Firebase Storage, jadi
  tidak butuh paket berbayar.
- **Atomik**: transaksi + foto ditulis dalam satu `batch`, sehingga tidak ada
  transaksi tanpa foto atau foto tanpa transaksi.
- **Batas ukuran**: 1280 px, kualitas 60, maks ±650 KB (`ReceiptLimits`),
  sama dengan batas di Rules.
- **Rules**: hanya anggota aktif perusahaan yang bisa membaca; hanya pembuat
  selama `pending` yang bisa menulis; listing semua foto ditolak.

---

## 9. Contoh end-to-end

**Struk yang difoto:**
```
TOKO SUMBER REJEKI
Jl. Merdeka 10
STRUK BELANJA          Kasir: Ani
17/12/2026 14:05
Kertas HVS A4   2 x 55.000  110.000
Pulpen Hitam    5 x 3.000    15.000
TOTAL                       125.000
TRANSFER BCA
Terima kasih atas kunjungan Anda
```

**Yang terjadi di kode:**

| Langkah | Fungsi | Hasil |
|---|---|---|
| OCR | `MlKitReceiptTextReader.read` | teks 9 baris (`TOTAL` + `125.000` digabung) |
| Promosi dibuang | `withoutPromotions` | baris "Terima kasih ..." diabaikan |
| Jenis | `ReceiptDirection.detect` | **Pengeluaran** (ada "kasir", "struk belanja") |
| Nominal | `findTotal` | **125000** |
| Tanggal | `findDate` | **17-12-2026** |
| Toko | `findMerchant` | **TOKO SUMBER REJEKI** |
| Barang | `findItems` | "Kertas HVS A4", "Pulpen Hitam" |
| Cara bayar | `PaymentMethod.detect` → `pickAccount` | **Bank** → akun **Bank BCA** |
| Keterangan | `_fillDescription` | "Belanja kertas hvs a4, pulpen hitam" |
| Kategori | `CategoryClassifier.suggest` | kelompok **alat tulis kantor** (kata bukti: kertas, hvs, pulpen) → akun ATK perusahaan, atau 5900 jika belum ada |
| UI | `_AiBanner` | "Diisi dari struk: jenis, nominal, tanggal, akun bank, keterangan, pihak transaksi, kategori" |

Setelah itu pengguna memeriksa, menekan **Simpan** (pending), lalu Manager
menyetujui sambil melihat foto struknya.

---

## 10. Pengujian

| File test | Jumlah test | Yang diuji |
|---|---|---|
| `test/ai_assist_test.dart` | 24 | Parser (total, tanggal, toko, barang, promosi), classifier Naive Bayes & kata kunci |
| `test/ai_assist_form_test.dart` | 6 | Alur di form: OCR palsu → field terisi, tidak menimpa isian, banner & saran |
| `test/payment_method_test.dart` | 11 | Deteksi tunai/bank/e-wallet dan pemilihan akun |
| `test/receipt_direction_test.dart` | 5 | Deteksi pemasukan/pengeluaran |

Karena OCR dibungkus interface `ReceiptTextReader`, test memakai **pembaca
palsu** yang mengembalikan teks struk tertentu, jadi seluruh alur bisa diuji
tanpa kamera dan tanpa ML Kit.

```bash
flutter test test/ai_assist_test.dart test/ai_assist_form_test.dart \
             test/payment_method_test.dart test/receipt_direction_test.dart
```

Struk uji untuk demo bisa dibuat dengan prompt di `docs/prompt_struk.md`.

---

## 11. Keunggulan dibanding pencatatan manual / solusi lain

| Aspek | Manual | OCR berbasis API cloud | **Finova Scan Struk Pintar** |
|---|---|---|---|
| Kecepatan input | Lambat | Cepat | **Cepat** |
| Butuh internet | Tidak | Ya | **Tidak** (OCR & AI di HP) |
| Biaya | Gratis | Bayar per request | **Gratis** |
| Privasi data keuangan | Aman | Foto dikirim ke pihak ketiga | **Aman, tetap di HP** |
| Kategori akuntansi | Pengguna menebak | Umumnya tidak ada | **Saran + % + alasan, belajar dari perusahaan** |
| Bisa dijelaskan/dites | — | Kotak hitam | **Aturan + rumus transparan, 46 test** |
| Kontrol manusia | Penuh | Bervariasi | **Penuh: saran + approval Manager** |

---

## 12. Keterbatasan & pengembangan berikutnya

**Keterbatasan saat ini (jujur saja jika ditanya):**
- Akurasi OCR bergantung pada kualitas foto (buram, kusut, struk thermal pudar).
- Parser berbasis aturan, sehingga format struk yang sangat tidak biasa bisa
  gagal dibaca. Pengguna tetap bisa mengisi manual.
- Hanya huruf Latin, dan hanya di Android/iOS.
- Foto nota piutang/utang disimpan sebagai bukti, tetapi **tidak** dibaca OCR.

**Ide pengembangan:**
- Panduan bingkai kamera dan perbaikan kontras sebelum OCR.
- Membaca nota piutang/utang (nomor faktur, jatuh tempo).
- Memecah satu struk menjadi beberapa kategori (split per barang).
- Deteksi struk ganda (nominal + tanggal + toko sama).

---

## 13. Skrip demo presentasi (± 2 menit)

1. **Masalah** (15 dtk): "Staf keuangan biasanya menyalin struk satu per satu,
   rawan salah, dan bingung memilih kategori."
2. **Demo** (60 dtk): login sebagai Finance → **Transaksi → Tambah** →
   **Kamera** → foto struk → tunjukkan form terisi sendiri, `_AiBanner`, dan
   chip kategori dengan persentase.
3. **Kontrol** (20 dtk): ubah satu field, lalu tunjukkan bahwa AI tidak
   menimpanya; jika struk berbeda, muncul saran "Pakai".
4. **Approval** (20 dtk): login sebagai Manager → **Persetujuan** → lihat
   foto struk → **Setujui** → saldo dan laporan berubah.
5. **Penutup** (10 dtk): "Semua berjalan offline di HP, tanpa API berbayar,
   dan AI-nya makin pintar dari transaksi yang disetujui."

---

## 14. Tanya-jawab untuk dosen

**Q: OCR-nya pakai apa? Ada kodenya?**
A: Membaca huruf dari foto memakai library **Google ML Kit** (on-device).
Semua logika setelahnya (parser, deteksi jenis, cara bayar, dan AI kategori)
**kami tulis sendiri** di folder `lib/features/ai_assist/` (±1.900 baris).

**Q: Pakai API atau internet?**
A: Tidak. ML Kit berjalan di HP, Naive Bayes diimplementasikan sendiri di
Dart. Tidak ada API key atau pemanggilan HTTP.

**Q: Kenapa parser pakai regex, bukan AI?**
A: Data keuangan butuh hasil yang **bisa dijelaskan dan diuji**. Regex
transparan, cepat, dan diuji dengan unit test.

**Q: Bagaimana AI kategori belajar?**
A: Setiap form dibuka, model Naive Bayes dilatih ulang dari transaksi yang
sudah **disetujui Manager**. Datanya kecil per perusahaan, jadi pelatihannya
instan.

**Q: Bagaimana jika perusahaan baru, belum ada data?**
A: Ini masalah *cold start*. Kami pakai kamus 24 kelompok kata kunci
transaksi usaha kecil di Indonesia sampai riwayat cukup.

**Q: Bagaimana kalau AI salah?**
A: Hasilnya hanya saran: tidak menimpa isian, ditandai banner, kategori di
bawah 50% hanya berupa chip, dan transaksi tetap harus disetujui Manager.

**Q: Kenapa nominal tidak salah pembulatan?**
A: `parseRupiah()` langsung mengubah teks menjadi `int` Rupiah. Tidak pernah
memakai `double`.

**Q: Bagaimana menguji tanpa kamera?**
A: OCR dibungkus interface `ReceiptTextReader`. Saat test, kami suntikkan
pembaca palsu (`textReader`) yang mengembalikan teks struk tertentu.

**Q: Fotonya disimpan di mana dan aman?**
A: Base64 di Firestore `transaction_receipts/{txId}`, ditulis atomik bersama
transaksinya, dibatasi ±650 KB, dan dilindungi Firestore Security Rules.
