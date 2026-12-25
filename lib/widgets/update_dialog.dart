import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_strings.dart';
import '../services/update_service.dart';

/// Muestra el diálogo de actualización disponible.
///
/// - Si [update.isMandatory] es `false` (por defecto): actualización opcional,
///   con botones "Más tarde" y "Actualizar" y cierre tocando fuera/atrás.
/// - Si [update.isMandatory] es `true` (cuando la versión dice "obligatorio actualizar"):
///   diálogo bloqueante sin opción de omitir.
Future<void> showAppUpdateDialog(
  BuildContext context,
  AppUpdateInfo update,
) async {
  await showDialog<void>(
    context: context,
    barrierDismissible: !update.isMandatory,
    builder: (ctx) {
      final s = AppStrings.of(ctx);
      return PopScope(
        canPop: !update.isMandatory,
        child: AlertDialog(
          title: Row(
            children: [
              Icon(
                update.isMandatory
                    ? Icons.system_security_update_warning_rounded
                    : Icons.system_update_rounded,
                color: update.isMandatory
                    ? Colors.amberAccent
                    : const Color(0xFF448AFF),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  update.isMandatory
                      ? s.updateMandatoryTitle
                      : s.updateAvailableTitle,
                  style: const TextStyle(fontSize: 18),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      s.updateVersionCompare(
                        update.currentVersion,
                        update.latestVersion,
                      ),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  if (update.isMandatory) ...[
                    const SizedBox(height: 10),
                    Text(
                      s.updateMandatoryMessage,
                      style: const TextStyle(
                        color: Colors.amberAccent,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  if (update.releaseNotes.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      s.updateReleaseNotesLabel,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      update.releaseNotes,
                      style: const TextStyle(fontSize: 13, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            if (!update.isMandatory)
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(s.updateLater),
              ),
            FilledButton.icon(
              onPressed: () async {
                final uri = Uri.tryParse(update.downloadUrl) ??
                    Uri.tryParse(update.releasePageUrl);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
                if (!update.isMandatory && ctx.mounted) {
                  Navigator.of(ctx).pop();
                }
              },
              icon: const Icon(Icons.download_rounded, size: 18),
              label: Text(
                update.isMandatory ? s.updateNow : s.updateAction,
              ),
            ),
          ],
        ),
      );
    },
  );
}
