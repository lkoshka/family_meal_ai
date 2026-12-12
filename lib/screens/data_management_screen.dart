import 'package:family_meal_ai/localization/app_material.dart';
import 'package:flutter/services.dart';

import '../database/app_database.dart';
import '../services/app_backup_service.dart';
import '../services/backup_file_access.dart';
import '../theme/app_theme.dart';

class DataManagementScreen extends StatefulWidget {
  const DataManagementScreen({super.key});

  @override
  State<DataManagementScreen> createState() => _DataManagementScreenState();
}

class _DataManagementScreenState extends State<DataManagementScreen> {
  final AppBackupService _backup = AppBackupService();
  final BackupFileAccess _files = const BackupFileAccess();

  bool _busy = false;

  Future<void> _exportBackup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final contents = await _backup.createBackup();
      if (_files.supportsFiles) {
        final saved = await _files.saveText(
          fileName: _fileName(),
          contents: contents,
        );
        if (saved && mounted) {
          _showMessage('Резервная копия сохранена в папку загрузок.');
        }
      } else {
        await Clipboard.setData(ClipboardData(text: contents));
        if (mounted) {
          _showMessage('Резервная копия скопирована в буфер обмена.');
        }
      }
    } catch (error) {
      if (mounted) _showMessage('Не удалось создать копию: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final source = _files.supportsFiles
          ? await _files.pickText()
          : await _pasteBackup();
      if (source == null || source.trim().isEmpty || !mounted) return;

      final preview = _backup.inspect(source);
      final hasCurrentData = (await AppDatabase().getAllFamilies()).isNotEmpty;
      if (!mounted) return;
      final confirmed = await _confirmRestore(preview, hasCurrentData);
      if (confirmed != true || !mounted) return;

      final restored = await _backup.restore(source);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => Theme(
          data: AppTheme.brandDark(dialogContext),
          child: AlertDialog(
            icon: const Icon(
              Icons.verified_rounded,
              color: BrandColors.champagne,
              size: 42,
            ),
            title: const Text('Данные восстановлены'),
            content: Text(
              'Семей: ${restored.familyCount}\n'
              'Участников: ${restored.memberCount}\n'
              'Продуктов дома: ${restored.pantryProductCount}',
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Готово'),
              ),
            ],
          ),
        ),
      );
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (error) {
      if (mounted) _showMessage('Не удалось восстановить данные: $error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _pasteBackup() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final controller = TextEditingController(text: clipboard?.text ?? '');
    if (!mounted) return null;
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Theme(
        data: AppTheme.brandDark(dialogContext),
        child: AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 24,
          ),
          title: const Text('Вставьте резервную копию'),
          content: SizedBox(
            width: double.maxFinite,
            child: TextField(
              controller: controller,
              minLines: 8,
              maxLines: 14,
              decoration: const InputDecoration(
                hintText: 'Содержимое файла Family Meal AI',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: const Text('Продолжить'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return value;
  }

  Future<bool?> _confirmRestore(BackupPreview preview, bool hasCurrentData) {
    final date = preview.createdAt.toLocal();
    final dateText =
        '${date.day.toString().padLeft(2, '0')}.'
        '${date.month.toString().padLeft(2, '0')}.${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Theme(
        data: AppTheme.brandDark(dialogContext),
        child: AlertDialog(
          icon: Icon(
            hasCurrentData
                ? Icons.warning_amber_rounded
                : Icons.restore_rounded,
            color: BrandColors.champagne,
            size: 42,
          ),
          title: const Text('Восстановить резервную копию?'),
          content: Text(
            'Копия от $dateText\n'
            'Семьи: ${preview.familyNames.join(', ')}\n'
            'Участников: ${preview.memberCount}\n'
            'Продуктов дома: ${preview.pantryProductCount}'
            '${hasCurrentData ? '\n\nТекущие семейные данные будут заменены.' : ''}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Восстановить'),
            ),
          ],
        ),
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  static String _fileName() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'FamilyMealAI_${now.year}${two(now.month)}${two(now.day)}_'
        '${two(now.hour)}${two(now.minute)}.familymeal';
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.brandDark(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('Резервная копия')),
        body: BrandedPageBackground(
          child: SafeArea(
            child: ResponsivePage(
              maxWidth: 820,
              child: BrandedSingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(26),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            BrandColors.emeraldLight,
                            BrandColors.emerald.withValues(alpha: .88),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(
                          color: BrandColors.champagne.withValues(alpha: .42),
                        ),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            color: BrandColors.champagne,
                            size: 44,
                          ),
                          SizedBox(height: 18),
                          Text(
                            'Ваши данные под защитой',
                            style: TextStyle(
                              color: BrandColors.champagneLight,
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 10),
                          Text(
                            'Копия сохраняет семьи, анкеты, продукты дома, '
                            'недельные меню, настройки приёмов пищи и историю веса.',
                            style: TextStyle(
                              color: BrandColors.mutedOnDark,
                              fontSize: 16,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    _DataActionCard(
                      icon: Icons.download_rounded,
                      title: 'Сохранить резервную копию',
                      description:
                          'Скачайте файл и храните его в надёжном месте.',
                      label: _files.supportsFiles
                          ? 'Скачать копию'
                          : 'Скопировать данные',
                      filled: true,
                      busy: _busy,
                      onPressed: _exportBackup,
                    ),
                    const SizedBox(height: 14),
                    _DataActionCard(
                      icon: Icons.restore_rounded,
                      title: 'Восстановить данные',
                      description:
                          'Выберите ранее сохранённый файл Family Meal AI.',
                      label: _files.supportsFiles
                          ? 'Выбрать файл'
                          : 'Вставить копию',
                      filled: false,
                      busy: _busy,
                      onPressed: _restoreBackup,
                    ),
                    const SizedBox(height: 16),
                    const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          color: BrandColors.champagne,
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Каталог продуктов и встроенные рецепты в копию не '
                            'включаются: приложение восстановит их автоматически.',
                            style: TextStyle(color: BrandColors.mutedOnDark),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DataActionCard extends StatelessWidget {
  const _DataActionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.label,
    required this.filled,
    required this.busy,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String description;
  final String label;
  final bool filled;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final button = filled
        ? FilledButton.icon(
            onPressed: busy ? null : onPressed,
            icon: const Icon(Icons.arrow_downward_rounded),
            label: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: busy ? null : onPressed,
            icon: const Icon(Icons.folder_open_rounded),
            label: Text(label),
          );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .055),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: BrandColors.champagne.withValues(alpha: .3)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final content = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: BrandColors.champagne.withValues(alpha: .14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: BrandColors.champagne),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: BrandColors.champagneLight,
                        fontWeight: FontWeight.w800,
                        fontSize: 19,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      description,
                      style: const TextStyle(
                        color: BrandColors.mutedOnDark,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          if (constraints.maxWidth < 590) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [content, const SizedBox(height: 18), button],
            );
          }
          return Row(
            children: [
              Expanded(child: content),
              const SizedBox(width: 22),
              button,
            ],
          );
        },
      ),
    );
  }
}
