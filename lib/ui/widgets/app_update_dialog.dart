import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/services/app_update_service.dart';
import '../../l10n/app_localizations.dart';
import '../../preference/user_preferences.dart';
import '../../util/platform_detection.dart';
import 'track_selector_dialog.dart';

/// Checks for an update and shows the dialog or an appropriate snackbar.
Future<void> checkAndShowUpdateResult(BuildContext context) async {
  final result =
      await GetIt.instance<AppUpdateService>().checkForUpdateNowDetailed();
  if (!context.mounted) return;

  final update = result.update;
  if (update != null) {
    await showAppUpdateDialog(context, update);
    return;
  }

  final l10n = AppLocalizations.of(context);
  final message = switch (result.status) {
    DesktopUpdateCheckStatus.upToDate => l10n.youAreUpToDate,
    DesktopUpdateCheckStatus.checkFailed => l10n.couldNotCheckForUpdates,
    DesktopUpdateCheckStatus.unsupportedPlatform => l10n.updateChecksNotSupported,
    DesktopUpdateCheckStatus.managedByStore => l10n.updateChecksNotSupported,
    DesktopUpdateCheckStatus.disabledByPreference => l10n.updateNotificationsDisabled,
    DesktopUpdateCheckStatus.rateLimited => l10n.pleaseWaitBeforeChecking,
    DesktopUpdateCheckStatus.alreadyNotified => l10n.latestUpdateAlreadyShown,
    DesktopUpdateCheckStatus.updateAvailable => l10n.updateAvailable,
  };
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), duration: const Duration(seconds: 4)),
  );
}

Future<void> showAppUpdateDialog(
  BuildContext context,
  DesktopUpdateInfo update,
) async {
  final l10n = AppLocalizations.of(context);

  final choice = await showStyledPlayerDialog<String>(
    context,
    title: l10n.updateAvailableTitle(update.version),
    showCancel: true,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // A TV has no browser for the release page or a download link, so it
        // only gets Download when the app installs the APK itself.
        if (!PlatformDetection.isTV || update.installsInApp)
          _UpdateOption(
            icon: Icons.download_rounded,
            label: l10n.download,
            value: 'download',
            autofocus: true,
          ),
        if (!update.installsInApp)
          _UpdateOption(
            icon: Icons.article_outlined,
            label: l10n.readReleaseNotes,
            value: 'notes',
          ),
      ],
    ),
  );

  if (choice == null || !context.mounted) return;

  if (choice == 'download' && update.installsInApp && Platform.isAndroid) {
    await _downloadAndInstallAndroidUpdate(context, update);
    return;
  }

  if (choice == 'download' &&
      Platform.isWindows &&
      update.downloadUri.isScheme('https')) {
    await _downloadAndInstallWindowsUpdate(context, update);
    return;
  }

  final uri =
      choice == 'notes' ? Uri.parse(update.releaseNotesUrl) : update.downloadUri;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

const _apkInstallChannel = MethodChannel('com.moonfin/apk_install');

/// Downloads the feed's APK into the cache and hands it to Android's
/// installer. Android asks once for permission to install apps; until it is
/// given, this opens that setting instead and asks the user to try again.
Future<void> _downloadAndInstallAndroidUpdate(
  BuildContext context,
  DesktopUpdateInfo update,
) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);

  final canInstall =
      await _apkInstallChannel.invokeMethod<bool>('canInstall') ?? false;
  if (!canInstall) {
    await _apkInstallChannel.invokeMethod<bool>('openInstallSettings');
    messenger?.showSnackBar(
      SnackBar(
        content: Text(l10n.updateAllowInstallApps),
        duration: const Duration(seconds: 6),
      ),
    );
    return;
  }

  if (!context.mounted) return;
  final cacheDir = await getApplicationCacheDirectory();
  if (!context.mounted) return;
  await _downloadUpdate(
    context,
    update,
    destination: File('${cacheDir.path}/updates/moonfin-update.apk'),
    onDownloaded: (file, closeProgress) async {
      closeProgress();
      final started = await _apkInstallChannel.invokeMethod<bool>(
        'install',
        {'path': file.path},
      );
      if (started != true) throw Exception('No installer accepted the APK');
    },
  );
}

Future<void> _downloadAndInstallWindowsUpdate(
  BuildContext context,
  DesktopUpdateInfo update,
) async {
  final tempDir = await getTemporaryDirectory();
  if (!context.mounted) return;
  await _downloadUpdate(
    context,
    update,
    destination: File(
      '${tempDir.path}${Platform.pathSeparator}moonfin_updater.exe',
    ),
    onDownloaded: (file, _) async {
      await Process.start(file.path, [], mode: ProcessStartMode.detached);
      exit(0);
    },
  );
}

/// Shows a progress dialog while [update] downloads to [destination], then
/// runs [onDownloaded]. A failure in either step turns the dialog into an
/// error message with a Close button.
Future<void> _downloadUpdate(
  BuildContext context,
  DesktopUpdateInfo update, {
  required File destination,
  required Future<void> Function(File file, VoidCallback closeProgress)
      onDownloaded,
}) async {
  final l10n = AppLocalizations.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final valueNotifier = ValueNotifier<double>(0.0);
  final errorNotifier = ValueNotifier<String?>(null);
  var progressOpen = true;

  showStyledPlayerDialog<void>(
    context,
    title: l10n.updating,
    barrierDismissible: false,
    builder: (dialogContext) => PopScope(
      canPop: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: AnimatedBuilder(
          animation: Listenable.merge([valueNotifier, errorNotifier]),
          builder: (context, child) {
            final error = errorNotifier.value;
            if (error != null) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    error,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: TextButton(
                      autofocus: true,
                      onPressed: () {
                        progressOpen = false;
                        Navigator.of(dialogContext).pop();
                      },
                      child: Text(
                        l10n.close,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ],
              );
            }

            final progress = valueNotifier.value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LinearProgressIndicator(
                  value: progress,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.blueAccent),
                ),
                const SizedBox(height: 12),
                Text(
                  '${(progress * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  void closeProgress() {
    if (!progressOpen) return;
    progressOpen = false;
    navigator.pop();
  }

  try {
    await destination.parent.create(recursive: true);
    if (await destination.exists()) {
      await destination.delete();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);

    try {
      final request = await client.getUrl(update.downloadUri);
      final response = await request.close();

      if (response.statusCode != 200) {
        throw Exception('Server returned status code ${response.statusCode}');
      }

      final contentLength = response.contentLength;
      var downloaded = 0;
      final sink = destination.openWrite();

      await for (final chunk in response) {
        sink.add(chunk);
        downloaded += chunk.length;
        if (contentLength > 0) {
          valueNotifier.value = downloaded / contentLength;
        }
      }
      await sink.flush();
      await sink.close();
    } finally {
      client.close();
    }

    await onDownloaded(destination, closeProgress);
  } catch (e) {
    debugPrint('In-app update failed: $e');
    if (progressOpen) {
      errorNotifier.value = l10n.updateDownloadFailed;
    } else {
      messenger?.showSnackBar(
        SnackBar(content: Text(l10n.updateDownloadFailed)),
      );
    }
  }
}

class _UpdateOption extends StatefulWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool autofocus;

  const _UpdateOption({
    required this.icon,
    required this.label,
    required this.value,
    this.autofocus = false,
  });

  @override
  State<_UpdateOption> createState() => _UpdateOptionState();
}

class _UpdateOptionState extends State<_UpdateOption> {
  final _focusNode = FocusNode();
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(
      () => setState(() => _isFocused = _focusNode.hasFocus),
    );
    if (widget.autofocus) {
      // The dialog route claims focus after autofocus would resolve, so take
      // it back on the next frame, as the player's track rows do.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _choose() => Navigator.of(context).pop(widget.value);

  @override
  Widget build(BuildContext context) {
    // Drawn from the focus state itself, like the player's track rows, so the
    // focused row shows before the first remote press switches Flutter into
    // keyboard highlight mode.
    final focusColor = Color(
      GetIt.instance<UserPreferences>().get(UserPreferences.focusColor).colorValue,
    );
    return Focus(
      focusNode: _focusNode,
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.enter)) {
          _choose();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: _choose,
        child: Container(
          width: double.infinity,
          color: _isFocused
              ? focusColor.withValues(alpha: 0.2)
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Row(
            children: [
              Icon(widget.icon, size: 22, color: Colors.white70),
              const SizedBox(width: 16),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.white.withValues(alpha: _isFocused ? 1 : 0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
