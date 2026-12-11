/// Cost center: pengelompokan transaksi per divisi, proyek, atau cabang.
/// Disimpan di `companies/{companyId}/cost_centers/{id}`.
class CostCenter {
  const CostCenter({
    required this.id,
    required this.name,
    required this.isActive,
  });

  final String id;
  final String name;
  final bool isActive;
}

/// Batas sama dengan Firestore Rules (`validCostCenterName`).
abstract final class CostCenterLimits {
  static const minName = 2;
  static const maxName = 60;
}

String? validateCostCenterName(String? value) {
  final text = value?.trim() ?? '';
  if (text.length < CostCenterLimits.minName) {
    return 'Nama minimal ${CostCenterLimits.minName} karakter.';
  }
  if (text.length > CostCenterLimits.maxName) {
    return 'Nama maksimal ${CostCenterLimits.maxName} karakter.';
  }
  if (text.contains(RegExp(r'[\r\n\t]'))) {
    return 'Nama tidak boleh berisi baris baru.';
  }
  return null;
}

class CostCenterFailure implements Exception {
  const CostCenterFailure(this.message);
  final String message;
}

abstract interface class CostCentersRepository {
  /// Semua cost center perusahaan, urut nama.
  Stream<List<CostCenter>> watchCostCenters(String companyId);

  /// Hanya Manager (ditegakkan Rules).
  Future<void> create(String companyId, String name);
  Future<void> setActive(String companyId, String id, bool isActive);
}
