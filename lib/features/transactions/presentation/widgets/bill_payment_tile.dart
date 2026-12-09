import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/rupiah.dart';
import '../../../../core/widgets/finova_card.dart';
import '../../../../core/widgets/page_header.dart';
import '../../domain/finance_transaction.dart';
import 'transaction_tile.dart';

/// Satu pembayaran di riwayat piutang/utang.
class BillPaymentTile extends StatelessWidget {
  const BillPaymentTile({super.key, required this.payment});
  final FinanceTransaction payment;

  @override
  Widget build(BuildContext context) {
    final income = payment.type == TransactionType.income;
    return FinovaCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBubble(
            icon: Icons.payments_outlined,
            color: income ? AppColors.mint : AppColors.pink,
            filled: false,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatRupiah(payment.amount),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatShortDate(payment.date)} · ${payment.description}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 8),
                StatusBadge(status: payment.status),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
