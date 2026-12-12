import 'package:family_meal_ai/localization/app_material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../services/app_backup_service.dart';
import '../theme/app_theme.dart';
import 'family_members_screen.dart';

class CreateFamilyScreen extends StatefulWidget {
  const CreateFamilyScreen({super.key});

  @override
  State<CreateFamilyScreen> createState() => _CreateFamilyScreenState();
}

class _CreateFamilyScreenState extends State<CreateFamilyScreen> {
  final TextEditingController _familyNameController = TextEditingController();

  final AppDatabase _database = AppDatabase();

  bool _saving = false;

  @override
  void dispose() {
    _familyNameController.dispose();
    super.dispose();
  }

  Future<void> _createFamily() async {
    final familyName = _familyNameController.text.trim();

    if (familyName.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Введите название семьи')));
      return;
    }

    setState(() {
      _saving = true;
    });

    try {
      final familyId = await _database.createFamily(familyName);
      final preferences = await SharedPreferences.getInstance();
      await preferences.setInt(
        AppBackupService.lastFamilyPreferenceKey,
        familyId,
      );

      if (!mounted) {
        return;
      }

      FocusManager.instance.primaryFocus?.unfocus();
      await Future<void>.delayed(const Duration(milliseconds: 120));

      if (!mounted) {
        return;
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) =>
              FamilyMembersScreen(familyId: familyId, familyName: familyName),
        ),
      );
    } catch (e) {
      if (!mounted) {
        return;
      }

      setState(() {
        _saving = false;
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Не удалось сохранить семью: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.brandDark(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('Создание семьи')),
        body: BrandedPageBackground(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Container(
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: BrandColors.emeraldLight.withValues(alpha: .72),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: BrandColors.champagne.withValues(alpha: .4),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.groups_2_rounded,
                          size: 52,
                          color: BrandColors.champagne,
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Создадим вашу семью',
                          style: TextStyle(
                            color: BrandColors.champagneLight,
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Введите название семьи. Его можно будет изменить позже.',
                          style: TextStyle(
                            color: BrandColors.mutedOnDark,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 28),
                        TextField(
                          controller: _familyNameController,
                          decoration: InputDecoration(
                            labelText: context.tr('Название семьи'),
                            hintText: context.tr('Например: Наша семья'),
                            prefixIcon: const Icon(Icons.home_outlined),
                          ),
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: _saving ? null : _createFamily,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: _saving
                                  ? const SizedBox(
                                      height: 22,
                                      width: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text(
                                      'Сохранить и продолжить',
                                      style: TextStyle(fontSize: 18),
                                    ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
