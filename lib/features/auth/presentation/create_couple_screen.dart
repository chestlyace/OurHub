import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../features/auth/data/couple_repository.dart';
import '../../../core/network/error_message.dart';
import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';

class CreateCoupleScreen extends ConsumerStatefulWidget {
  const CreateCoupleScreen({super.key});

  @override
  ConsumerState<CreateCoupleScreen> createState() => _CreateCoupleScreenState();
}

class _CreateCoupleScreenState extends ConsumerState<CreateCoupleScreen> {
  final _nameController = TextEditingController();
  final _pinController = TextEditingController();
  String _selectedColor = '#adc6ff';
  bool _isLoading = false;
  String? _error;

  final _colors = [
    '#adc6ff',
    '#ff8a80',
    '#b9f6ca',
    '#ffe57f',
    '#ea80fc',
    '#80d8ff',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _createCouple() async {
    if (_nameController.text.isEmpty) {
      setState(() => _error = 'Please enter your name');
      return;
    }

    if (_pinController.text.length != 4) {
      setState(() => _error = 'PIN must be 4 digits');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      await ref.read(coupleRepositoryProvider).create(
        name: _nameController.text,
        accentColor: _selectedColor,
        pin: _pinController.text,
      );

      ref.invalidate(coupleWithUserProvider);

      if (mounted) {
        context.go('/pin-lock');
      }
    } catch (e) {
      setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NeuColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => context.go('/onboarding'),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Create your couple',
                style: TextStyle(
                  color: NeuColors.onBackground,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 32),
              TextField(
                controller: _nameController,
                style: TextStyle(color: NeuColors.onBackground),
                decoration: InputDecoration(
                  labelText: 'Your name',
                  labelStyle: TextStyle(color: NeuColors.onSurfaceVariant),
                  filled: true,
                  fillColor: NeuColors.surfaceContainer,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Accent color',
                style: TextStyle(
                  color: NeuColors.onBackground,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                children: _colors.map((color) {
                  final isSelected = color == _selectedColor;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedColor = color),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: Color(int.parse(color.substring(1), radix: 16) + 0xFF000000),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected ? Colors.white : Colors.transparent,
                          width: 3,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _pinController,
                style: TextStyle(color: NeuColors.onBackground),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                maxLength: 4,
                decoration: InputDecoration(
                  labelText: '4-digit PIN',
                  labelStyle: TextStyle(color: NeuColors.onSurfaceVariant),
                  filled: true,
                  fillColor: NeuColors.surfaceContainer,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  counterText: '',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 16),
                Text(
                  _error!,
                  style: const TextStyle(color: Colors.red),
                ),
              ],
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: _isLoading ? null : _createCouple,
                style: ElevatedButton.styleFrom(
                  backgroundColor: NeuColors.primary,
                  foregroundColor: NeuColors.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: _isLoading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : const Text(
                        'Create couple',
                        style: TextStyle(fontSize: 16),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
