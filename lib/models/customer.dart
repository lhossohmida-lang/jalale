import 'convert.dart';

/// بطاقة زبون. الهاتف هو المفتاح العملي: صاحب المحل يبحث به لا بالاسم
/// لأن الأسماء تتكرّر ويكتبها كلٌّ بهجائه.
class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.phone = '',
    this.address = '',
    this.wilaya = '',
    this.note = '',
    this.createdAt,
  });

  final String id;
  final String name;
  final String phone;
  final String address;
  final String wilaya;
  final String note;
  final DateTime? createdAt;

  factory Customer.fromMap(String id, Map<String, dynamic> m) => Customer(
        id: id,
        name: strOf(m['name']),
        phone: strOf(m['phone']),
        address: strOf(m['address']),
        wilaya: strOf(m['wilaya']),
        note: strOf(m['note']),
        createdAt: dateOf(m['createdAt']),
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'address': address,
        'wilaya': wilaya,
        'note': note,
        'createdAt': (createdAt ?? DateTime.now()).toIso8601String(),
      };

  Customer copyWith({
    String? name,
    String? phone,
    String? address,
    String? wilaya,
    String? note,
  }) =>
      Customer(
        id: id,
        name: name ?? this.name,
        phone: phone ?? this.phone,
        address: address ?? this.address,
        wilaya: wilaya ?? this.wilaya,
        note: note ?? this.note,
        createdAt: createdAt,
      );
}
