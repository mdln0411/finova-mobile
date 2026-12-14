import '../../transactions/domain/finance_transaction.dart';
import '../domain/category_classifier.dart';

/// Melatih classifier dari transaksi yang sudah **disetujui**: kategori
/// pada transaksi tersebut sudah diperiksa Manager, sehingga menjadi label
/// yang paling bisa dipercaya. Pembayaran tagihan dilewati karena
/// kategorinya dipaksa ke akun kontrol (1300/2100), bukan pilihan pengguna.
CategoryClassifier trainCategoryClassifier(
  Iterable<FinanceTransaction> transactions,
) => CategoryClassifier.train(
  transactions
      .where(
        (tx) =>
            tx.status == TransactionStatus.approved &&
            tx.receivableId == null &&
            tx.payableId == null,
      )
      // Pihak transaksi ikut dipelajari: "Indomaret" yang selalu dicatat
      // sebagai konsumsi akan disarankan ke konsumsi lagi.
      .map(
        (tx) => LabeledText(
          '${tx.description}\n${tx.counterparty ?? ''}',
          tx.categoryAccountId,
        ),
      ),
);
