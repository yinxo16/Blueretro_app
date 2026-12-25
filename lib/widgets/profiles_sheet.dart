import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../providers/blueretro_provider.dart';

/// Hoja modal para guardar y aplicar perfiles favoritos de los 4 puertos.
class ProfilesSheet extends StatefulWidget {
  const ProfilesSheet({super.key});

  @override
  State<ProfilesSheet> createState() => _ProfilesSheetState();
}

class _ProfilesSheetState extends State<ProfilesSheet> {
  final _nameController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile(BlueRetroProvider provider) async {
    final name = _nameController.text.trim();
    if (name.isEmpty) return;

    await provider.saveCurrentAsProfile(name);
    _nameController.clear();
    if (mounted) {
      final s = AppStrings.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.profileSavedSnack(name))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Consumer<BlueRetroProvider>(
          builder: (context, provider, _) {
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 12,
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    s.profilesTitle,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.profilesSubtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _nameController,
                          decoration: InputDecoration(
                            hintText: s.profilesNameHint,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            isDense: true,
                          ),
                          onSubmitted: (_) => _saveProfile(provider),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () => _saveProfile(provider),
                        icon: const Icon(Icons.save_rounded, size: 18),
                        label: Text(s.save),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      itemCount: provider.savedProfiles.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final profile = provider.savedProfiles[index];
                        final summary = profile.ports
                            .map((p) => p.isBluetoothActive
                                ? '${p.shortLabel}:${p.preset.label}'
                                : '${p.shortLabel}:${s.wiredShort}')
                            .join(' · ');

                        return Card(
                          margin: EdgeInsets.zero,
                          child: ListTile(
                            title: Text(
                              profile.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Text(
                              summary,
                              style: const TextStyle(fontSize: 12),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: s.tooltipDeleteProfile,
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () =>
                                      provider.deleteProfile(profile.id),
                                ),
                                FilledButton.tonal(
                                  onPressed: provider.isConnected
                                      ? () async {
                                          Navigator.of(context).pop();
                                          await provider.applyProfile(profile);
                                        }
                                      : null,
                                  child: Text(s.apply),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
