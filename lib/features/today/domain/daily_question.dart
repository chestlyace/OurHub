/// The question of one day. Your partner's answer shows once you have given
/// your own.
class DailyQuestion {
  const DailyQuestion({
    required this.day,
    required this.question,
    this.myAnswer,
    this.partnerAnswer,
    this.partnerAnswered = false,
  });

  DailyQuestion.fromJson(Map<String, dynamic> json)
      : day = DateTime.parse(json['day'] as String),
        question = json['question'] as String,
        myAnswer = json['my_answer'] as String?,
        partnerAnswer = json['partner_answer'] as String?,
        partnerAnswered = json['partner_answered'] as bool? ?? false;

  final DateTime day;
  final String question;
  final String? myAnswer;
  final String? partnerAnswer;
  final bool partnerAnswered;

  bool get isOpen => myAnswer != null && partnerAnswered;
}
