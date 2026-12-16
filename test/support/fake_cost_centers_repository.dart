import 'dart:async';

import 'package:finova/features/cost_centers/domain/cost_center.dart';

class FakeCostCentersRepository implements CostCentersRepository {
  FakeCostCentersRepository([List<CostCenter>? items]) : items = items ?? [];
  List<CostCenter> items;
  final calls = <String>[];
  final _events = StreamController<List<CostCenter>>.broadcast();
  int _seq = 0;

  void _publish() => _events.add(List.unmodifiable(items));

  @override
  Stream<List<CostCenter>> watchCostCenters(String companyId) async* {
    yield List.unmodifiable(items);
    yield* _events.stream;
  }

  @override
  Future<void> create(String companyId, String name) async {
    calls.add('create:$name');
    items = [
      ...items,
      CostCenter(id: 'cc-${++_seq}', name: name.trim(), isActive: true),
    ];
    _publish();
  }

  @override
  Future<void> setActive(String companyId, String id, bool isActive) async {
    calls.add('setActive:$id:$isActive');
    items = [
      for (final c in items)
        c.id == id ? CostCenter(id: c.id, name: c.name, isActive: isActive) : c,
    ];
    _publish();
  }
}
