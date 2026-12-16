enum LostFoundType { lost, found }

/// Model representing a Lost & Found report matching `public.lost_found` in Supabase.
class LostFoundEntry {
  const LostFoundEntry({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.description,
    required this.category,
    required this.location,
    required this.incidentDate,
    required this.taluka,
    required this.status,
    this.contactName = '',
    this.contactPhone = '',
    this.contactPreference = 'Phone Call',
    this.imageUrl = '',
    this.imagePath = '',
    this.remarks = '',
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String userId;
  final LostFoundType type;
  final String title;
  final String description;
  final String category;
  final String location;
  final String incidentDate;
  final String taluka;
  final String status;
  final String contactName;
  final String contactPhone;
  final String contactPreference;
  final String imageUrl;
  final String imagePath;
  final String remarks;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  static const List<String> categories = [
    'Document',
    'Mobile',
    'Wallet',
    'Bag',
    'Jewellery',
    'Vehicle',
    'Missing Person',
    'Pet',
    'Other',
  ];

  static const List<String> contactPreferences = [
    'Phone Call',
    'WhatsApp',
    'SMS',
  ];

  String get typeDbValue => type == LostFoundType.lost ? 'LOST' : 'FOUND';

  String get reportedAtLabel {
    if (createdAt == null) return incidentDate;
    final local = createdAt!.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${local.day} ${months[local.month - 1]} ${local.year}';
  }

  /// Masks phone digits slightly for public list cards while preserving full
  /// contact action via phone/SMS/WhatsApp when initiated by the citizen.
  String get maskedContactPhone {
    final trimmed = contactPhone.trim();
    if (trimmed.length <= 4) return trimmed;
    final visible = trimmed.substring(trimmed.length - 4);
    return '••••••$visible';
  }

  factory LostFoundEntry.fromSupabase(Map<String, dynamic> raw) {
    final rawType = (raw['type'] ?? 'LOST').toString().trim().toUpperCase();
    final parsedType =
        rawType == 'FOUND' ? LostFoundType.found : LostFoundType.lost;

    final createdAt = DateTime.tryParse((raw['created_at'] ?? '').toString());
    final updatedAt = DateTime.tryParse((raw['updated_at'] ?? '').toString());
    final rawDate = (raw['incident_date'] ?? '').toString().trim();
    final incidentDate = rawDate.isNotEmpty
        ? rawDate
        : (createdAt != null
            ? createdAt.toIso8601String().split('T').first
            : '');

    return LostFoundEntry(
      id: (raw['id'] ?? '').toString(),
      userId: (raw['user_id'] ?? '').toString(),
      type: parsedType,
      title: (raw['title'] ?? '').toString(),
      description: (raw['description'] ?? '').toString(),
      category: (raw['category'] ?? 'Other').toString(),
      location: (raw['location'] ?? raw['location_details'] ?? '').toString(),
      incidentDate: incidentDate,
      taluka: (raw['taluka'] ?? 'Chiplun').toString(),
      status: (raw['status'] ?? 'OPEN').toString().toUpperCase(),
      contactName: (raw['contact_name'] ?? '').toString(),
      contactPhone: (raw['contact_phone'] ?? '').toString(),
      contactPreference:
          (raw['contact_preference'] ?? 'Phone Call').toString(),
      imageUrl: (raw['image_url'] ?? raw['photo_url'] ?? '').toString(),
      imagePath: (raw['image_path'] ?? '').toString(),
      remarks: (raw['remarks'] ?? '').toString(),
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'type': typeDbValue,
        'title': title,
        'description': description,
        'category': category,
        'location': location,
        'incident_date': incidentDate,
        'taluka': taluka,
        'status': status,
        'contact_name': contactName,
        'contact_phone': contactPhone,
        'contact_preference': contactPreference,
        'image_url': imageUrl,
        'image_path': imagePath,
        'remarks': remarks,
        if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
        if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
      };
}
