import 'package:ourhub/core/models/uuid.dart';
/// Category of a quiz question.
enum QuizCategory { scripture, knowledge, fun }

/// Domain entity for a quiz question.
class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.category,
    required this.question,
    required this.options,
    required this.answer,
  });

  final String id;
  final QuizCategory category;
  final String question;
  final List<String> options;
  final String answer;
}

/// DTO for [QuizQuestion].
class QuizQuestionModel {
  const QuizQuestionModel._();

  static QuizCategory _category(String s) => switch (s) {
        'scripture' => QuizCategory.scripture,
        'knowledge' => QuizCategory.knowledge,
        _ => QuizCategory.fun,
      };

  static QuizQuestion fromJson(Map<String, dynamic> json) => QuizQuestion(
        id: json['id'] as String,
        category: _category(json['category'] as String),
        question: json['question'] as String,
        options: (json['options'] as List).cast<String>(),
        answer: json['answer'] as String,
      );

  static Map<String, dynamic> toJson(QuizQuestion q) => {
        'id': q.id,
        'category': q.category.name,
        'question': q.question,
        'options': q.options,
        'answer': q.answer,
      };

  static Map<String, dynamic> createJson({
    required QuizCategory category,
    required String question,
    required List<String> options,
    required String answer,
  }) =>
      {
        'id': newUuid(),
        'category': category.name,
        'question': question,
        'options': options,
        'answer': answer,
      };
}
