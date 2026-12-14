import 'dart:convert';

/// Bir değerlendirme bileşeni: Vize, Final, Ödev 1, Proje...
class GradeComponent {
  static const Map<String, String> typeLabels = {
    'vize': 'Vize',
    'final': 'Final',
    'odev': 'Ödev',
    'proje': 'Proje',
    'quiz': 'Quiz',
  };

  final String id;
  String type;
  String name;

  /// Başarı notuna etkisi (%). Tüm bileşenlerin toplamı 100 olmalı.
  double weight;

  GradeComponent({
    required this.id,
    required this.type,
    required this.name,
    required this.weight,
  });

  GradeComponent copy() =>
      GradeComponent(id: id, type: type, name: name, weight: weight);

  factory GradeComponent.fromJson(Map<String, dynamic> json) => GradeComponent(
        id: json['id'] as String,
        type: json['type'] as String,
        name: json['name'] as String,
        weight: (json['weight'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'type': type, 'name': name, 'weight': weight};
}

/// Harf notu aralığı: ortalama >= [min] ise [letter] verilir.
class LetterRange {
  final String letter;
  double min;

  LetterRange(this.letter, this.min);

  LetterRange copy() => LetterRange(letter, min);

  factory LetterRange.fromJson(Map<String, dynamic> json) =>
      LetterRange(json['letter'] as String, (json['min'] as num).toDouble());

  Map<String, dynamic> toJson() => {'letter': letter, 'min': min};
}

/// Bir dersin değerlendirme planı: bileşenler + yüzdeler, harf aralıkları
/// ("çan"), final ve ortalama barajları, notların ilan durumu.
class GradingScheme {
  /// İMÜ Lisans Eğitim-Öğretim ve Sınav Yönetmeliği (RG 13.08.2025, 32985)
  /// mutlak değerlendirme tablosu: AA 90-100, BA 85-89, BB 80-84, CB 70-79,
  /// CC 60-69, DC 55-59, DD 50-54, FF 0-49. Hoca ders bazında değiştirebilir.
  static List<LetterRange> defaultScale() => [
        LetterRange('AA', 90),
        LetterRange('BA', 85),
        LetterRange('BB', 80),
        LetterRange('CB', 70),
        LetterRange('CC', 60),
        LetterRange('DC', 55),
        LetterRange('DD', 50),
      ];

  /// Bütünleme notunun anahtarı (finalin yerine geçer).
  static const String butunlemeId = 'but';

  final String courseId;
  List<GradeComponent> components;
  List<LetterRange> scale;

  /// Finalden en az bu puan alınmazsa ortalamaya bakılmaksızın FF.
  double finalMin;

  /// Ortalama bunun altındaysa FF.
  double averageMin;

  /// Ders sonuçlandırıldı mı (harf notları ilan edildi mi)? Bundan sonra
  /// notlar ancak "not düzeltme" başvurusuyla değişebilir.
  bool published;
  String? publishedAt;

  /// Tek tek ilan edilen sınavlar: bileşenId -> ilan zamanı (ISO).
  /// İlan edilen sınavın notları öğrenciye açılır ve hücreler kilitlenir.
  Map<String, String> publishedComponents;

  GradingScheme({
    required this.courseId,
    required this.components,
    required this.scale,
    this.finalMin = 50,
    this.averageMin = 40,
    this.published = false,
    this.publishedAt,
    Map<String, String>? publishedComponents,
  }) : publishedComponents = publishedComponents ?? {};

  bool isPublished(String componentId) =>
      published || publishedComponents.containsKey(componentId);

  /// Herhangi bir sınav ilan edildiyse yüzdeler artık değiştirilemez.
  bool get anyPublished => published || publishedComponents.isNotEmpty;

  /// Planın yönetmeliğe uygunluğu; uygunsa null.
  String? validate({bool enforceFinalWeight = true}) {
    if (!isWeightValid) {
      return 'Bileşen yüzdelerinin toplamı 100 olmalı '
          '(şu an ${totalWeight.toStringAsFixed(totalWeight % 1 == 0 ? 0 : 1)}).';
    }
    final finals = components.where((c) => c.type == 'final').toList();
    if (finals.length != 1) return 'Planda tam olarak bir final (yarıyıl sonu) olmalı.';
    if (components.length < 2) {
      return 'Her derste en az bir yarıyıl içi değerlendirme (ara sınav, ödev, '
          'proje...) ve bir final olmalı.';
    }
    if (components.any((c) => c.weight <= 0)) return 'Yüzdeler 0\'dan büyük olmalı.';
    final w = finals.first.weight;
    if (enforceFinalWeight && (w < 40 || w > 60)) {
      return 'Yönetmelik gereği final, başarı notunun %40-%60\'ı olmalı '
          '(şu an %${w.toStringAsFixed(0)}).';
    }
    return null;
  }

  /// "En başta bir vize ve bir final": %40 vize, %60 final.
  factory GradingScheme.defaults(String courseId) => GradingScheme(
        courseId: courseId,
        components: [
          GradeComponent(id: 'vize1', type: 'vize', name: 'Vize', weight: 40),
          GradeComponent(id: 'final', type: 'final', name: 'Final', weight: 60),
        ],
        scale: defaultScale(),
      );

  double get totalWeight =>
      components.fold(0.0, (sum, c) => sum + c.weight);

  bool get isWeightValid => (totalWeight - 100).abs() < 0.001;

  GradeComponent? get finalComponent {
    for (final c in components) {
      if (c.type == 'final') return c;
    }
    return null;
  }

  GradingScheme copy() => GradingScheme(
        courseId: courseId,
        components: components.map((c) => c.copy()).toList(),
        scale: scale.map((r) => r.copy()).toList(),
        finalMin: finalMin,
        averageMin: averageMin,
        published: published,
        publishedAt: publishedAt,
        publishedComponents: Map.of(publishedComponents),
      );

  factory GradingScheme.fromMap(Map<String, dynamic> map) {
    final comps = jsonDecode(map['components'] as String) as List;
    final scale = jsonDecode(map['scale'] as String) as List;
    return GradingScheme(
      courseId: map['id'] as String,
      components: comps
          .map((c) => GradeComponent.fromJson(c as Map<String, dynamic>))
          .toList(),
      scale: scale
          .map((r) => LetterRange.fromJson(r as Map<String, dynamic>))
          .toList(),
      finalMin: (map['finalMin'] as num?)?.toDouble() ?? 50,
      averageMin: (map['averageMin'] as num?)?.toDouble() ?? 40,
      published: map['published'] == 1 || map['published'] == true,
      publishedAt: map['publishedAt'] as String?,
      publishedComponents: (map['publishedComponents'] as String?)?.isNotEmpty ==
              true
          ? Map<String, String>.from(
              jsonDecode(map['publishedComponents'] as String) as Map)
          : {},
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': courseId,
      'components': jsonEncode(components.map((c) => c.toJson()).toList()),
      'scale': jsonEncode(scale.map((r) => r.toJson()).toList()),
      'finalMin': finalMin,
      'averageMin': averageMin,
      'published': published ? 1 : 0,
      'publishedAt': publishedAt,
      'publishedComponents': jsonEncode(publishedComponents),
    };
  }
}
