/// Okuldaki derslik. Dersin kontenjanı dersliğin kapasitesini aşamaz.
class Classroom {
  static const List<String> types = ['Derslik', 'Amfi', 'Laboratuvar', 'Seminer'];

  final String id;
  String name;
  String building;
  int capacity;
  String type;

  Classroom({
    required this.id,
    required this.name,
    required this.building,
    required this.capacity,
    this.type = 'Derslik',
  });

  factory Classroom.fromMap(Map<String, dynamic> map) {
    return Classroom(
      id: map['id'] as String,
      name: map['name'] as String,
      building: (map['building'] as String?) ?? '',
      capacity: (map['capacity'] as num).toInt(),
      type: (map['type'] as String?) ?? 'Derslik',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'building': building,
      'capacity': capacity,
      'type': type,
    };
  }
}
