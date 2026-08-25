import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/firestore_refs.dart';
import '../../data/session.dart';
import '../../models/customer.dart';

class CustomerService {
  CustomerService(this.ref);
  final Ref ref;

  StoreRefs get _refs {
    final r = ref.read(refsProvider);
    if (r == null) throw StateError('لا يوجد محل — أعد تسجيل الدخول');
    return r;
  }

  // ————— الزبائن —————

  Future<String> saveCustomer(Customer c) async {
    final doc = c.id.isEmpty ? _refs.customers.doc() : _refs.customers.doc(c.id);
    await doc.set(c.toMap(), SetOptions(merge: true));
    return doc.id;
  }

  Future<void> deleteCustomer(String id) => _refs.customers.doc(id).delete();
}

final customerServiceProvider =
    Provider<CustomerService>(CustomerService.new);
