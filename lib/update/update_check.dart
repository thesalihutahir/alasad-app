import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io' show Platform;

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';
import 'package:ota_update/ota_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/site.dart' show agencyStyle;
import '../ui/theme.dart';

/// Where the release manifests live, with `{app}` standing for 'public' or
/// 'admin'. Set at build time by CI; empty means updates are off.
const _manifestUrl = String.fromEnvironment('UPDATE_MANIFEST_URL');

/// One published build of an app, as written by tool/publish_release.mjs.
class AppRelease {
  AppRelease({required this.versionCode, required this.versionName, required this.notes, required this.apkUrl, this.arm32Url, this.sha256, this.arm32Sha256, this.minVersionCode = 0});

  factory AppRelease.fromJson(Map<String, dynamic> j) => AppRelease(
    versionCode: (j['versionCode'] as num).toInt(),
    versionName: '${j['versionName'] ?? ''}',
    notes: '${j['notes'] ?? ''}',
    apkUrl: '${j['apkUrl']}',
    arm32Url: j['arm32Url'] as String?,
    sha256: j['sha256'] as String?,
    arm32Sha256: j['arm32Sha256'] as String?,
    minVersionCode: (j['minVersionCode'] as num?)?.toInt() ?? 0,
  );

  final int versionCode;
  final String versionName;
  final String notes;
  final String apkUrl;
  final String? arm32Url;
  final String? sha256;
  final String? arm32Sha256;
  final int minVersionCode;
}

/// The installed build number without the per-ABI offset that split APKs add
/// (Flutter adds 1000 for armeabi-v7a and 2000 for arm64-v8a).
int installedBase(int versionCode) {
  if (versionCode >= 2000 && Abi.current() == Abi.androidArm64) return versionCode - 2000;
  if (versionCode >= 1000 && Abi.current() == Abi.androidArm) return versionCode - 1000;
  return versionCode;
}

bool _busy = false;

/// Checks for a newer build of [app] ('public' or 'admin') and, if there is
/// one, asks the person to update. A required update covers the app until it
/// is installed. Runs on every launch; on return to the app at most every
/// 2 minutes. Quiet on any error, so with no internet the app stays usable
/// (offline listening) and the check runs again once it is back.
Future<void> checkForUpdate(BuildContext context, {required String app, bool force = false}) async {
  if (!Platform.isAndroid || _manifestUrl.isEmpty || _busy) return;
  _busy = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    final key = 'update_checked_$app';
    final last = DateTime.fromMillisecondsSinceEpoch(prefs.getInt(key) ?? 0);
    if (!force && DateTime.now().difference(last) < const Duration(minutes: 2)) return;

    final res = await http.get(Uri.parse(_manifestUrl.replaceAll('{app}', app))).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) return;
    final release = AppRelease.fromJson(Map<String, dynamic>.from(jsonDecode(res.body) as Map));
    await prefs.setInt(key, DateTime.now().millisecondsSinceEpoch);

    final info = await PackageInfo.fromPlatform();
    final installed = installedBase(int.tryParse(info.buildNumber) ?? 0);
    if (release.versionCode <= installed) return;
    final forced = installed < release.minVersionCode;
    if (!forced && prefs.getInt('update_skipped_$app') == release.versionCode) return;
    if (!context.mounted) return;
    final later = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: !forced,
      enableDrag: !forced,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PopScope(
        canPop: !forced,
        child: _UpdateSheet(release: release, forced: forced),
      ),
    );
    if (later == true) await prefs.setInt('update_skipped_$app', release.versionCode);
  } catch (_) {
    // No network or no manifest yet: try again next time.
  } finally {
    _busy = false;
  }
}

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet({required this.release, required this.forced});
  final AppRelease release;
  final bool forced;
  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  double? _progress;
  String? _status;
  bool _running = false;
  StreamSubscription<OtaEvent>? _sub;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _start() {
    final r = widget.release;
    final arm32 = Abi.current() == Abi.androidArm && r.arm32Url != null;
    setState(() {
      _running = true;
      _progress = 0;
      _status = 'Downloading the update…';
    });
    _sub = OtaUpdate()
        .execute(arm32 ? r.arm32Url! : r.apkUrl, destinationFilename: 'al-asad-update.apk', sha256checksum: arm32 ? r.arm32Sha256 : r.sha256)
        .listen(
          (e) {
            if (!mounted) return;
            setState(() {
              switch (e.status) {
                case OtaStatus.DOWNLOADING:
                  _progress = (double.tryParse(e.value ?? '') ?? 0) / 100;
                case OtaStatus.INSTALLING:
                  _progress = 1;
                  _status = 'Tap "Update" on the next screen to finish.';
                  _running = false;
                case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
                  _fail('Allow "Install unknown apps" for this app, then tap Update again.');
                case OtaStatus.CHECKSUM_ERROR:
                  _fail('The download was damaged. Please try again.');
                case OtaStatus.INSTALLATION_DONE:
                  _status = 'Updated.';
                  _running = false;
                case OtaStatus.ALREADY_RUNNING_ERROR:
                  _status = 'The update is already downloading.';
                default:
                  _fail('The update could not be downloaded. Check your connection and try again.');
              }
            });
          },
          onError: (_) {
            if (mounted) setState(() => _fail('The update could not be downloaded. Check your connection and try again.'));
          },
        );
  }

  void _fail(String msg) {
    _status = msg;
    _running = false;
    _progress = null;
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.release;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: EdgeInsets.fromLTRB(22, 14, 22, 18 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(28)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.forced)
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: Brand.line, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: Brand.gold.withValues(alpha: 0.12), shape: BoxShape.circle),
                child: const Icon(Icons.system_update_rounded, color: Brand.gold),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.forced ? 'Update required' : 'Update available', style: agencyStyle(24)),
                    if (r.versionName.isNotEmpty) Text('Version ${r.versionName}', style: const TextStyle(fontSize: 12.5, color: Brand.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(r.notes.isNotEmpty ? r.notes : 'A new version of the app is ready with improvements and fixes.', style: const TextStyle(fontSize: 13.5, height: 1.55, color: Brand.gray)),
          if (_progress != null) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: _progress, minHeight: 6, color: Brand.gold, backgroundColor: Brand.beige),
            ),
          ],
          if (_status != null) ...[const SizedBox(height: 10), Text(_status!, style: const TextStyle(fontSize: 12.5, color: Brand.brown))],
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder()),
              onPressed: _running ? null : _start,
              child: Text(_running ? 'Downloading…' : 'Update now', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ),
          if (!widget.forced)
            Center(
              child: TextButton(
                onPressed: _running ? null : () => Navigator.pop(context, true),
                child: const Text(
                  'Later',
                  style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
