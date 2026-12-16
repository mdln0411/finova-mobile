import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/date_format.dart';
import '../../../core/utils/rupiah.dart';
import '../../../core/widgets/motion.dart';
import '../../../core/widgets/page_header.dart';
import '../../../core/widgets/squircle_icon_badge.dart';
import '../application/approval_updates_controller.dart';
import '../domain/approval_update.dart';

/// Kotak masuk kabar persetujuan transaksi milik pengguna.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.controller});
  final ApprovalUpdatesController controller;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  /// Kabar yang belum dibaca saat halaman dibuka; penandanya tetap terlihat
  /// selama halaman ini terbuka walau sudah ditandai dibaca.
  final _fresh = <String>{};

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    _onChanged();
  }

  void _onChanged() {
    final controller = widget.controller;
    final unread = controller.updates.where(controller.isUnread);
    if (unread.isEmpty) return;
    _fresh.addAll(unread.map((u) => u.id));
    // Ditunda: lencana di beranda ikut diperbarui, jangan saat fase build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controller.markAllRead();
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Notifikasi')),
    body: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final updates = widget.controller.updates;
        if (updates.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(20),
            child: EmptyState(
              message: 'Belum ada kabar persetujuan.',
              hint:
                  'Kabar muncul di sini saat Manager menyetujui atau menolak '
                  'transaksi yang Anda ajukan. Manager juga mendapat kabar '
                  'saat ada transaksi baru yang perlu disetujui.',
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          itemCount: updates.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) => FadeSlideIn(
            delay: staggerDelay(i.clamp(0, 6)),
            child: _UpdateTile(
              update: updates[i],
              fresh: _fresh.contains(updates[i].id),
              onTap: () => context.go(
                updates[i].awaitingApproval ? '/approvals' : '/transactions',
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _UpdateTile extends StatelessWidget {
  const _UpdateTile({
    required this.update,
    required this.fresh,
    required this.onTap,
  });
  final ApprovalUpdate update;
  final bool fresh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tx = update.transaction;
    final color = update.awaitingApproval
        ? AppColors.purple
        : update.approved
        ? AppColors.mint
        : AppColors.pink;
    final reason = tx.rejectReason?.trim() ?? '';
    return Material(
      key: ValueKey('notice-${update.id}'),
      color: fresh ? const Color(0xFFEEF1FF) : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SquircleIconBadge(
                icon: update.awaitingApproval
                    ? Icons.hourglass_top_rounded
                    : update.approved
                    ? Icons.check_circle_rounded
                    : Icons.cancel_rounded,
                bgColor: color,
                size: 42,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            update.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppColors.text,
                            ),
                          ),
                        ),
                        if (fresh)
                          Container(
                            key: ValueKey('notice-new-${update.id}'),
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tx.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${tx.type.label} ${formatRupiah(tx.amount)}'
                      ' · ${formatShortDate(update.at.toLocal())}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                    if (!update.approved && reason.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Alasan: $reason',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.pink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
