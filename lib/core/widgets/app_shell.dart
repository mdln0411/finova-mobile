import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../constants/app_icons.dart';

// Kerangka utama halaman setelah login: latar dekoratif + konten halaman + bottom navigation melayang.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  // Tab navigasi yang aktif ditentukan dari URL halaman saat ini (location).
  @override
  Widget build(BuildContext context) {
    final index = switch (location) {
      '/' => 0,
      '/transactions' => 1,
      '/approvals' => 2,
      _ => 3,
    };
    return Scaffold(
      backgroundColor: AppColors.background,
      body: DecoratedBox(
        // Rona warna lembut di pojok atas agar latar tidak polos.
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(-1.1, -1.15),
            radius: 1.3,
            colors: [Color(0xFFE4E9FF), AppColors.background],
          ),
        ),
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: child,
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 2, 16, 10),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: DecoratedBox(
              // Navigasi melayang berbentuk pil.
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(30),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: .16),
                    blurRadius: 30,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(30),
                child: NavigationBar(
                  selectedIndex: index,
                  animationDuration: const Duration(milliseconds: 450),
                  labelBehavior:
                      NavigationDestinationLabelBehavior.onlyShowSelected,
                  // Saat tab diketuk, pindah halaman memakai GoRouter (context.go).
                  onDestinationSelected: (index) => context.go(
                    ['/', '/transactions', '/approvals', '/menu'][index],
                  ),
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.home_rounded),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: 'Beranda',
                    ),
                    NavigationDestination(
                      icon: Icon(AppIcons.transactions),
                      selectedIcon: Icon(AppIcons.transactions),
                      label: 'Transaksi',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.fact_check_rounded),
                      selectedIcon: Icon(Icons.fact_check_rounded),
                      label: 'Persetujuan',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.grid_view_rounded),
                      selectedIcon: Icon(Icons.grid_view_rounded),
                      label: 'Menu',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
