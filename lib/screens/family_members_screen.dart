import 'package:family_meal_ai/localization/app_material.dart';

import '../database/app_database.dart';
import '../services/app_backup_service.dart';
import '../theme/app_theme.dart';
import 'family_summary_screen.dart';
import 'member_profile_screen.dart';
import 'pantry_screen.dart';

class FamilyMembersScreen extends StatefulWidget {
  final int familyId;
  final String familyName;
  final AppDatabase? database;

  const FamilyMembersScreen({
    super.key,
    required this.familyId,
    required this.familyName,
    this.database,
  });

  @override
  State<FamilyMembersScreen> createState() => _FamilyMembersScreenState();
}

class _FamilyMembersScreenState extends State<FamilyMembersScreen> {
  late final AppDatabase _database = widget.database ?? AppDatabase();
  final AppBackupService _backup = AppBackupService();

  List<FamilyMember> _members = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    final members = await _database.getFamilyMembers(widget.familyId);

    if (!mounted) {
      return;
    }

    setState(() {
      _members = members;
      _isLoading = false;
    });
  }

  bool _isProfileComplete(FamilyMember member) {
    return member.birthDate != null &&
        member.gender != null &&
        member.heightCm != null &&
        member.weightKg != null &&
        member.goal != null &&
        member.activity != null &&
        member.dietType != null;
  }

  int get _completedProfilesCount {
    return _members.where(_isProfileComplete).length;
  }

  List<FamilyMember> get _incompleteMembers {
    return _members.where((member) => !_isProfileComplete(member)).toList();
  }

  Future<void> _addMember() async {
    if (_members.length >= 8) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Можно добавить максимум 8 членов семьи.'),
        ),
      );
      return;
    }

    final dialogTheme = AppTheme.brandDark(context);
    final name = await showDialog<String>(
      context: context,
      builder: (_) {
        return Theme(data: dialogTheme, child: const _AddFamilyMemberDialog());
      },
    );

    if (!mounted || name == null) {
      return;
    }

    await _database.addFamilyMember(familyId: widget.familyId, name: name);

    if (!mounted) {
      return;
    }

    await _loadMembers();
  }

  Future<void> _confirmRemoveMember(FamilyMember member) async {
    final dialogTheme = AppTheme.brandDark(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return Theme(
          data: dialogTheme,
          child: AlertDialog(
            title: const Text('Удалить члена семьи?'),
            content: Text(
              'Удалить ${member.name} и все сохранённые данные анкеты?',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(dialogContext, false);
                },
                child: const Text('Отмена'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Удалить'),
              ),
            ],
          ),
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    await _backup.removeMemberLocalData(
      familyId: widget.familyId,
      memberId: member.id,
    );
    await _database.deleteFamilyMember(member.id);

    if (!mounted) {
      return;
    }

    await _loadMembers();
  }

  Future<void> _openMember(FamilyMember member) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            MemberProfileScreen(memberId: member.id, memberName: member.name),
      ),
    );

    if (!mounted) {
      return;
    }

    await _loadMembers();
  }

  void _continue() {
    if (_members.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Добавьте минимум двух членов семьи.')),
      );
      return;
    }

    final incomplete = _incompleteMembers;

    if (incomplete.isNotEmpty) {
      final names = incomplete.map((member) => member.name).join(', ');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Сначала заполните анкеты: $names')),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => FamilySummaryScreen(
          familyId: widget.familyId,
          familyName: widget.familyName,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.brandDark(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('Профили семьи')),
        body: BrandedPageBackground(
          child: SafeArea(
            child: ResponsivePage(
              child: BrandedSingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            BrandColors.emeraldLight,
                            BrandColors.emerald.withValues(alpha: .88),
                          ],
                        ),
                        border: Border.all(
                          color: BrandColors.champagne.withValues(alpha: .42),
                        ),
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 66,
                            height: 66,
                            decoration: BoxDecoration(
                              color: BrandColors.champagneLight,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: const Icon(
                              Icons.groups_2_rounded,
                              color: BrandColors.emeraldDeep,
                              size: 36,
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.familyName,
                                  style: const TextStyle(
                                    color: BrandColors.champagneLight,
                                    fontSize: 28,
                                    height: 1.12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -.7,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '$_completedProfilesCount из ${_members.length} профилей готовы',
                                  style: const TextStyle(
                                    color: BrandColors.mutedOnDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton.filledTonal(
                            tooltip: context.tr('Продукты дома'),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    PantryScreen(familyId: widget.familyId),
                              ),
                            ),
                            icon: const Icon(Icons.kitchen_outlined),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    const Text(
                      'Члены семьи',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Нажмите на профиль, чтобы изменить цели, предпочтения и ограничения.',
                      style: TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 20),

                    _isLoading
                        ? const Center(child: CircularProgressIndicator())
                        : _members.isEmpty
                        ? const Center(
                            child: Text(
                              'Пока никого нет.\n'
                              'Добавьте первого члена семьи.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 17),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _members.length,
                            itemBuilder: (context, index) {
                              final member = _members[index];
                              final complete = _isProfileComplete(member);

                              return Card(
                                margin: const EdgeInsets.only(bottom: 12),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 10,
                                  ),
                                  leading: Container(
                                    width: 50,
                                    height: 50,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: index.isEven
                                          ? AppColors.coralSoft
                                          : AppColors.sageSoft,
                                      borderRadius: BorderRadius.circular(17),
                                    ),
                                    child: Text(
                                      member.name.isEmpty
                                          ? '?'
                                          : member.name[0].toUpperCase(),
                                      style: const TextStyle(
                                        color: BrandColors.emeraldDeep,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 20,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    member.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    complete
                                        ? 'Анкета заполнена'
                                        : 'Нужно заполнить анкету',
                                  ),
                                  onTap: () => _openMember(member),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        complete
                                            ? Icons.check_circle
                                            : Icons.pending_outlined,
                                        color: complete
                                            ? BrandColors.champagne
                                            : BrandColors.mutedOnDark,
                                      ),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        tooltip: context.tr(
                                          'Редактировать профиль',
                                        ),
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () => _openMember(member),
                                      ),
                                      IconButton(
                                        tooltip: context.tr('Удалить'),
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () =>
                                            _confirmRemoveMember(member),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _members.length >= 8 ? null : _addMember,
                        icon: const Icon(Icons.person_add),
                        label: Text(
                          _members.length >= 8
                              ? 'Достигнут максимум — 8 человек'
                              : 'Добавить члена семьи',
                          style: const TextStyle(fontSize: 17),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _members.length >= 2 ? _continue : null,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 14),
                          child: Text(
                            'Продолжить',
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
    );
  }
}

class _AddFamilyMemberDialog extends StatefulWidget {
  const _AddFamilyMemberDialog();

  @override
  State<_AddFamilyMemberDialog> createState() => _AddFamilyMemberDialogState();
}

class _AddFamilyMemberDialogState extends State<_AddFamilyMemberDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();

    if (name.isEmpty) {
      return;
    }

    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Добавить члена семьи'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: context.tr('Имя'),
          hintText: context.tr('Например, Анна'),
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('Отмена'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Добавить')),
      ],
    );
  }
}
