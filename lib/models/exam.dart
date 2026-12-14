import 'dart:convert';

/// Çoktan seçmeli soru.
class ExamQuestion {
  String text;
  List<String> options;
  int correctIndex;
  double points;

  ExamQuestion({
    required this.text,
    required this.options,
    required this.correctIndex,
    this.points = 10,
  });

  factory ExamQuestion.fromJson(Map<String, dynamic> json) => ExamQuestion(
        text: json['text'] as String,
        options: List<String>.from(json['options'] as List),
        correctIndex: (json['correctIndex'] as num).toInt(),
        points: (json['points'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'text': text,
        'options': options,
        'correctIndex': correctIndex,
        'points': points,
      };
}

/// Online sınav. Öğrenci [startAt] - [endAt] aralığında bir kez girebilir ve
/// [durationMinutes] dakika süresi vardır. [componentId] seçilmişse sınav
/// puanı (100'lük) otomatik olarak o not bileşenine (ör. Quiz 1) yazılır.
class OnlineExam {
  final String id;
  String courseId;
  String title;
  String description;
  String startAt;
  String endAt;
  int durationMinutes;
  List<ExamQuestion> questions;
  String? componentId;
  bool showResults;
  String createdAt;

  OnlineExam({
    required this.id,
    required this.courseId,
    required this.title,
    required this.startAt,
    required this.endAt,
    required this.durationMinutes,
    required this.questions,
    this.description = '',
    this.componentId,
    this.showResults = true,
    String? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().toIso8601String();

  double get maxScore => questions.fold(0.0, (s, q) => s + q.points);

  DateTime get start => DateTime.parse(startAt);
  DateTime get end => DateTime.parse(endAt);

  bool isOpenAt(DateTime now) => now.isAfter(start) && now.isBefore(end);

  /// 'Yaklaşan', 'Açık', 'Sona erdi'
  String statusAt(DateTime now) {
    if (now.isBefore(start)) return 'Yaklaşan';
    if (now.isAfter(end)) return 'Sona erdi';
    return 'Açık';
  }

  factory OnlineExam.fromMap(Map<String, dynamic> map) {
    final qs = jsonDecode(map['questions'] as String) as List;
    return OnlineExam(
      id: map['id'] as String,
      courseId: map['courseId'] as String,
      title: map['title'] as String,
      description: (map['description'] as String?) ?? '',
      startAt: map['startAt'] as String,
      endAt: map['endAt'] as String,
      durationMinutes: (map['durationMinutes'] as num).toInt(),
      questions: qs
          .map((q) => ExamQuestion.fromJson(q as Map<String, dynamic>))
          .toList(),
      componentId: map['componentId'] as String?,
      showResults: map['showResults'] == 1 || map['showResults'] == true,
      createdAt: map['createdAt'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'courseId': courseId,
      'title': title,
      'description': description,
      'startAt': startAt,
      'endAt': endAt,
      'durationMinutes': durationMinutes,
      'questions': jsonEncode(questions.map((q) => q.toJson()).toList()),
      'componentId': componentId,
      'showResults': showResults ? 1 : 0,
      'createdAt': createdAt,
    };
  }
}

/// Öğrencinin sınav cevapları ve otomatik hesaplanan puanı.
class ExamSubmission {
  final String examId;
  final String studentId;

  /// Her soru için seçilen şık (-1 = boş).
  final List<int> answers;
  final double score;
  final double maxScore;
  final String startedAt;
  final String submittedAt;

  ExamSubmission({
    required this.examId,
    required this.studentId,
    required this.answers,
    required this.score,
    required this.maxScore,
    required this.startedAt,
    required this.submittedAt,
  });

  String get id => '${examId}_$studentId';

  /// 100'lük sisteme çevrilmiş puan.
  double get percent => maxScore == 0 ? 0 : score * 100 / maxScore;

  factory ExamSubmission.fromMap(Map<String, dynamic> map) {
    return ExamSubmission(
      examId: map['examId'] as String,
      studentId: map['studentId'] as String,
      answers: List<int>.from(jsonDecode(map['answers'] as String) as List),
      score: (map['score'] as num).toDouble(),
      maxScore: (map['maxScore'] as num).toDouble(),
      startedAt: map['startedAt'] as String,
      submittedAt: map['submittedAt'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'examId': examId,
      'studentId': studentId,
      'answers': jsonEncode(answers),
      'score': score,
      'maxScore': maxScore,
      'startedAt': startedAt,
      'submittedAt': submittedAt,
    };
  }
}
