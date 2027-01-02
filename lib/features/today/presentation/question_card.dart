import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/avatar.dart';
import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/try_save.dart';
import '../../auth/domain/models.dart';
import '../data/today_providers.dart';
import '../domain/daily_question.dart';

/// Today's question: a field for your answer, then both answers.
class QuestionCard extends ConsumerStatefulWidget {
  const QuestionCard({super.key, required this.question});

  final DailyQuestion question;

  @override
  ConsumerState<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends ConsumerState<QuestionCard> {
  final _text = TextEditingController();
  bool _editing = false;
  bool _saving = false;

  @override
  void didUpdateWidget(QuestionCard old) {
    super.didUpdateWidget(old);
    if (old.question.day != widget.question.day) {
      _text.clear();
      _editing = false;
    } else if (widget.question.isOpen) {
      _editing = false;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    if (text.isEmpty || _saving) return;
    setState(() => _saving = true);
    final saved = await trySave(
        context,
        () => ref
            .read(dailyQuestionProvider.notifier)
            .answer(widget.question, text));
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (saved) _editing = false;
    });
    if (saved) FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final question = widget.question;
    final partner = ref.watch(currentPartnerProvider)?.name ?? 'your partner';
    final asking = question.myAnswer == null || _editing;
    return NeuCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(question.question,
              style: AppTextStyles.headlineSm
                  .copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 16),
          if (asking) ...[
            TextField(
              controller: _text,
              minLines: 2,
              maxLines: 6,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
              buildCounter: (_,
                      {required currentLength,
                      required isFocused,
                      required maxLength}) =>
                  null,
              decoration: InputDecoration(
                hintText: 'Your answer',
                filled: true,
                fillColor: NeuColors.surfaceContainerLowest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    question.partnerAnswered
                        ? '$partner has answered. Answer to see it.'
                        : 'You see each other’s answer once you both have.',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurfaceVariant),
                  ),
                ),
                const SizedBox(width: 12),
                ListenableBuilder(
                  listenable: _text,
                  builder: (context, _) => FilledButton(
                    onPressed:
                        _saving || _text.text.trim().isEmpty ? null : _save,
                    child: Text(_saving ? 'Saving' : 'Answer'),
                  ),
                ),
              ],
            ),
          ] else ...[
            Answers(question: question),
            if (!question.isOpen)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() {
                    _text.text = question.myAnswer!;
                    _editing = true;
                  }),
                  child: const Text('Change my answer'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// What you both answered. Where your partner's answer is missing, it says so.
class Answers extends ConsumerWidget {
  const Answers({super.key, required this.question});

  final DailyQuestion question;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final partner = ref.watch(currentPartnerProvider);
    final name = partner?.name ?? 'Your partner';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _answer('You', me, question.myAnswer!),
        const SizedBox(height: 12),
        if (question.partnerAnswer case final answer?)
          FadeIn(child: _answer(name, partner, answer))
        else
          Text('$name hasn’t answered yet.',
              style: AppTextStyles.bodyMd
                  .copyWith(color: NeuColors.onSurfaceVariant)),
      ],
    );
  }

  Widget _answer(String who, OurUser? person, String text) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Avatar(
              name: person?.name,
              color: person?.favoriteColor,
              photo: person?.photo,
              radius: 14),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(who,
                    style: AppTextStyles.bodyMd.copyWith(
                        fontSize: 12, color: NeuColors.onSurfaceVariant)),
                Text(text,
                    style: AppTextStyles.bodyLg
                        .copyWith(color: NeuColors.onSurface)),
              ],
            ),
          ),
        ],
      );
}
