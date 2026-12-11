import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../domain/cost_center.dart';

class FirebaseCostCentersRepository implements CostCentersRepository {
  FirebaseCostCentersRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _providedStore = firestore,
       _providedAuth = auth;
  final FirebaseFirestore? _providedStore;
  final FirebaseAuth? _providedAuth;
  FirebaseFirestore get _store => _providedStore ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _providedAuth ?? FirebaseAuth.instance;
  static const _timeout = Duration(seconds: 25);

  String _uid(String companyId) {
    if (companyId.isEmpty ||
        companyId.contains('/') ||
        companyId == '.' ||
        companyId == '..') {
      throw const CostCenterFailure('Identitas perusahaan tidak valid.');
    }
    final user = _auth.currentUser;
    if (user == null) {
      throw const CostCenterFailure('Sesi berakhir. Silakan masuk kembali.');
    }
    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> _collection(String companyId) =>
      _store.collection('companies').doc(companyId).collection('cost_centers');

  CostCenterFailure _failure(Object error) {
    if (error is CostCenterFailure) return error;
    if (error is TimeoutException) {
      return const CostCenterFailure(
        'Server belum merespons. Periksa koneksi lalu coba lagi.',
      );
    }
    if (error is FirebaseException && error.code == 'permission-denied') {
      return const CostCenterFailure(
        'Akses ditolak. Hanya Manager yang dapat mengelola cost center.',
      );
    }
    return const CostCenterFailure(
      'Cost center belum dapat diproses. Periksa koneksi dan coba lagi.',
    );
  }

  @override
  Stream<List<CostCenter>> watchCostCenters(String companyId) {
    try {
      _uid(companyId);
      return _collection(companyId)
          .snapshots()
          .map((snapshot) {
            final items =
                [
                  for (final doc in snapshot.docs)
                    if (doc.data()['name'] is String)
                      CostCenter(
                        id: doc.id,
                        name: doc.data()['name'] as String,
                        isActive: doc.data()['isActive'] == true,
                      ),
                ]..sort(
                  (a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                );
            return List<CostCenter>.unmodifiable(items);
          })
          .transform(
            StreamTransformer<List<CostCenter>, List<CostCenter>>.fromHandlers(
              handleError: (error, stack, sink) =>
                  sink.addError(_failure(error), stack),
            ),
          );
    } catch (error) {
      return Stream.error(_failure(error));
    }
  }

  @override
  Future<void> create(String companyId, String name) async {
    try {
      final uid = _uid(companyId);
      final error = validateCostCenterName(name);
      if (error != null) throw CostCenterFailure(error);
      await _collection(companyId)
          .doc()
          .set({
            'name': name.trim(),
            'isActive': true,
            'createdBy': uid,
            'createdAt': FieldValue.serverTimestamp(),
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(_timeout);
    } catch (error) {
      throw _failure(error);
    }
  }

  @override
  Future<void> setActive(String companyId, String id, bool isActive) async {
    try {
      _uid(companyId);
      if (id.isEmpty || id.contains('/')) {
        throw const CostCenterFailure('Cost center tidak valid.');
      }
      await _collection(companyId)
          .doc(id)
          .update({
            'isActive': isActive,
            'updatedAt': FieldValue.serverTimestamp(),
          })
          .timeout(_timeout);
    } catch (error) {
      throw _failure(error);
    }
  }
}
