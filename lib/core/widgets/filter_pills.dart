import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// Satu pilihan filter.
class FilterOption<T> {
  const FilterOption(this.value, this.label);
  final T value;
  final String label;
}

/// Tombol filter satu baris yang bisa digeser ke samping. Warna solid dan
/// teks tebal agar tetap jelas terbaca, juga di layar yang terkena cahaya.
class FilterPills<T> extends StatelessWidget {
  const FilterPills({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.color = AppColors.primary,
  });
  final List<FilterOption<T>> options;
  final T selected;
  final ValueChanged<T> onSelected;
  final Color color;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    // Pill boleh menempel tepi layar saat digeser, tetapi awalnya sejajar.
    clipBehavior: Clip.none,
    child: Row(
      children: [
        for (final (i, option) in options.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          _Pill(
            label: option.label,
            active: option.value == selected,
            color: color,
            onTap: () => onSelected(option.value),
          ),
        ],
      ],
    ),
  );
}

// Satu tombol pil; berwarna solid saat terpilih, polos saat tidak.
class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: active,
    child: Material(
      color: active ? color : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: active ? color : const Color(0xFFC5CBE8),
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (active) ...[
                const Icon(Icons.check_rounded, size: 16, color: Colors.white),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: active ? Colors.white : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
