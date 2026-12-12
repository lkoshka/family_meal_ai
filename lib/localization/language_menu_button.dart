import 'package:family_meal_ai/localization/app_material.dart';

import 'app_locale_controller.dart';

class LanguageMenuButton extends StatelessWidget {
  const LanguageMenuButton({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final controller = AppLocaleController.instance;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final selected = controller.locale?.languageCode ?? 'system';
        return PopupMenuButton<String>(
          tooltip: context.tr('Язык приложения'),
          initialValue: selected,
          onSelected: (value) {
            controller.setLocale(value == 'system' ? null : Locale(value));
          },
          itemBuilder: (context) => [
            _item('system', 'Автоматически', selected),
            _item('ru', 'Русский', selected),
            _item('he', 'עברית', selected),
            _item('en', 'English', selected),
          ],
          child: compact
              ? const Padding(
                  padding: EdgeInsets.all(10),
                  child: Icon(Icons.language_rounded),
                )
              : IgnorePointer(
                  child: OutlinedButton.icon(
                    onPressed: () {},
                    icon: const Icon(Icons.language_rounded),
                    label: Text(_languageLabel(selected)),
                  ),
                ),
        );
      },
    );
  }

  static PopupMenuItem<String> _item(
    String value,
    String label,
    String selected,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: value == selected
                ? const Icon(Icons.check_rounded, size: 20)
                : null,
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
  }

  static String _languageLabel(String code) => switch (code) {
    'ru' => 'Русский',
    'he' => 'עברית',
    'en' => 'English',
    _ => 'Автоматически',
  };
}
