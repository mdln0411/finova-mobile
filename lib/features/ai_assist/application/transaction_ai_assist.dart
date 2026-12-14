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
      .map((tx) => LabeledText(tx.description, tx.categoryAccountId)),
);
