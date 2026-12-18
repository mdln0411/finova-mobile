import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../domain/finance_transaction.dart';
import '../../domain/transaction_receipt.dart';

/// Menampilkan foto bukti transaksi dalam dialog. [load] dipanggil sekali.
Future<void> showReceiptDialog(
  BuildContext context,
  Future<ReceiptImage?> Function() load, {
  String title = 'Foto bukti transaksi',
}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    clipBehavior: Clip.antiAlias,
    insetPadding: const EdgeInsets.all(16),
    child: _ReceiptDialogBody(load: load, title: title),
  ),
);

class _ReceiptDialogBody extends StatefulWidget {
  const _ReceiptDialogBody({required this.load, required this.title});
  final Future<ReceiptImage?> Function() load;
  final String title;

  @override
  State<_ReceiptDialogBody> createState() => _ReceiptDialogBodyState();
}

// Isi dialog: FutureBuilder memuat foto, menampilkan loading, error, atau gambarnya.
class _ReceiptDialogBodyState extends State<_ReceiptDialogBody> {
  late final Future<ReceiptImage?> _future = widget.load();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Tutup',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
      ),
      Flexible(
        child: FutureBuilder<ReceiptImage?>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final receipt = snapshot.data;
            if (snapshot.hasError || receipt == null) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  snapshot.error is TransactionFailure
                      ? (snapshot.error! as TransactionFailure).message
                      : 'Foto bukti tidak ditemukan.',
                  style: const TextStyle(color: AppColors.muted),
                ),
              );
            }
            return InteractiveViewer(
              maxScale: 5,
              child: Image.memory(
                receipt.bytes,
                fit: BoxFit.contain,
                semanticLabel: 'Foto bukti transaksi',
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Foto bukti tidak dapat ditampilkan.'),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}
