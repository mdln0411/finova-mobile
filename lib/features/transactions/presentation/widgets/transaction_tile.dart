import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/rupiah.dart';
import '../../../../core/widgets/finova_card.dart';
import '../../domain/finance_transaction.dart';
import '../../../../core/widgets/squircle_icon_badge.dart';
import '../../../../core/constants/app_icons.dart';

// Kartu satu transaksi: jenis, deskripsi, nominal, akun, tanggal, status, dan tombol lihat bukti.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.transaction,
    required this.accountName,
    this.onTap,
    this.footer,
    this.costCenterName,
    this.onViewReceipt,
  });
  final FinanceTransaction transaction;
  final String Function(String code) accountName;
  final VoidCallback? onTap;
  final Widget? footer;

  /// Nama cost center transaksi, bila ada.
  final String? costCenterName;

  /// Membuka foto bukti; tombol tampil hanya bila transaksi punya bukti.
  final VoidCallback? onViewReceipt;

  @override
  Widget build(BuildContext context) {
    final tx = transaction;
    final income = tx.type == TransactionType.income;
    return FinovaCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SquircleIconBadge(
                    icon: income ? AppIcons.income : AppIcons.expense,
                    bgColor: income ? AppColors.mint : AppColors.pink,
                    size: 44,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tx.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (tx.counterparty != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.storefront_rounded,
                                  size: 13,
                                  color: AppColors.muted,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    tx.counterparty!,
                                    key: const ValueKey('tx-counterparty'),
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          '${formatShortDate(tx.date)} · ${accountName(tx.categoryAccountId)}',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          accountName(tx.cashAccountId),
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        if (costCenterName != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  AppIcons.costCenter,
                                  size: 13,
                                  color: AppColors.sky,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    costCenterName!,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: AppColors.muted,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${income ? '+' : '-'}${formatRupiah(tx.amount)}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: income ? AppColors.mint : AppColors.text,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (tx.isSyncing) ...[
                        const SyncingBadge(),
                        const SizedBox(width: 6),
                      ],
                      StatusBadge(status: tx.status),
                    ],
                  ),
                ],
              ),
              if (tx.hasReceipt && onViewReceipt != null) ...[
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: onViewReceipt,
                  icon: const Icon(AppIcons.receipt, size: 18),
                  label: const Text('Lihat foto bukti'),
                ),
              ],
              if (tx.status == TransactionStatus.rejected &&
                  tx.rejectReason != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Alasan: ${tx.rejectReason}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF991B1B),
                  ),
                ),
              ],
              if (footer != null) ...[const SizedBox(height: 12), footer!],
            ],
          ),
        ),
      ),
    );
  }
}

// Lencana status transaksi: Menunggu, Disetujui, atau Ditolak dengan warna berbeda.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status});
  final TransactionStatus status;
  @override
  Widget build(BuildContext context) {
    final (color, foreground, icon) = switch (status) {
      TransactionStatus.pending => (
        AppColors.yellow,
        const Color(0xFF854D0E),
        Icons.hourglass_top_rounded,
      ),
      TransactionStatus.approved => (
        AppColors.mint,
        const Color(0xFF0B6B52),
        Icons.check_circle_rounded,
      ),
      TransactionStatus.rejected => (
        AppColors.pink,
        const Color(0xFFA3174F),
        Icons.cancel_rounded,
      ),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(
        color: AppColors.soft(color, .22),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              color: foreground,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Transaksi yang tersimpan offline dan belum diterima server.
class SyncingBadge extends StatelessWidget {
  const SyncingBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
    decoration: BoxDecoration(
      color: AppColors.soft(AppColors.orange, .18),
      borderRadius: BorderRadius.circular(999),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.cloud_upload_rounded, size: 14, color: Color(0xFF9A3412)),
        SizedBox(width: 4),
        Text(
          'Menunggu sinyal',
          style: TextStyle(
            color: Color(0xFF9A3412),
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
