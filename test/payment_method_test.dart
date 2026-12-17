import 'package:finova/features/ai_assist/domain/payment_method.dart';
import 'package:finova/features/chart_of_accounts/domain/cash_bank_account.dart';
import 'package:finova/features/chart_of_accounts/domain/default_chart_of_accounts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PaymentMethod.detect', () {
    test('tunai dan kembalian dikenali sebagai kas', () {
      final method = PaymentMethod.detect('TOTAL BAYAR 865.000\nTUNAI 900.000');
      expect(method?.kind, PaymentMethodKind.cash);
    });

    test('non tunai bukan kas', () {
      expect(PaymentMethod.detect('TOTAL 50.000\nNON TUNAI 50.000'), isNull);
    });

    test('transfer dan nama bank dikenali sebagai bank', () {
      final method = PaymentMethod.detect('Pembayaran : Transfer BCA');
      expect(method?.kind, PaymentMethodKind.bank);
      expect(method?.evidence, 'bca');
    });

    test('merek e-wallet didahulukan dari tunai', () {
      final method = PaymentMethod.detect('DANA 25.000\nKEMBALI 0');
      expect(method?.kind, PaymentMethodKind.eWallet);
      expect(method?.evidence, 'dana');
    });

    test('QRIS dianggap e-wallet', () {
      expect(
        PaymentMethod.detect('QRIS 1.340.000')?.kind,
        PaymentMethodKind.eWallet,
      );
    });

    test('ajakan promosi tidak dihitung', () {
      final method = PaymentMethod.detect(
        'TUNAI 20.000\nBayar pakai OVO dapat cashback 10%',
      );
      expect(method?.kind, PaymentMethodKind.cash);
    });

    test('Danamon bukan DANA', () {
      expect(
        PaymentMethod.detect('Debit Danamon 80.000')?.kind,
        PaymentMethodKind.bank,
      );
    });
  });

  group('PaymentMethod.pickAccount', () {
    final accounts = [
      ...defaultChartOfAccounts,
      newCashBankAccount(code: '1201', name: 'Bank BCA'),
      newCashBankAccount(code: '1202', name: 'DANA Operasional'),
    ];

    test('tunai memilih Kas', () {
      expect(
        PaymentMethod.detect('TUNAI 5.000')!.pickAccount(accounts)?.code,
        '1100',
      );
    });

    test('bank memilih rekening yang namanya cocok', () {
      expect(
        PaymentMethod.detect('Transfer BCA')!.pickAccount(accounts)?.code,
        '1201',
      );
    });

    test('bank tanpa nama cocok memilih Bank default', () {
      expect(
        PaymentMethod.detect('Transfer BRI')!.pickAccount(accounts)?.code,
        '1200',
      );
    });

    test('e-wallet memilih rekening e-wallet yang cocok', () {
      expect(
        PaymentMethod.detect('Bayar DANA')!.pickAccount(accounts)?.code,
        '1202',
      );
      expect(
        PaymentMethod.detect('OVO 15.000')!.pickAccount(accounts)?.code,
        '1210',
      );
    });
  });
}
