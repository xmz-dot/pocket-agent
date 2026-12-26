// Repairs the on-device engine's settings layer without starting the engine.
// A YAML 1.1 loader writes `off` as `false`, which DSH's schema rejects and
// stops the engine before any plugin can load. The app can read the rootfs
// directly (GuestFs), so a repair stays available even when the engine is down.

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../runtime/runtime_state.dart';
import '../share_code/guest_fs.dart';
import 'engine_control.dart';

const _patch = '${GuestFs.dshHome}/profiles/web/cordis.patch.yml';

/// What the repair found and did, in Chinese for the settings dialog.
class EngineConfigRepair {
  const EngineConfigRepair({required this.ok, required this.message, this.restarted = false});

  final bool ok;
  final String message;
  final bool restarted;
}

/// Finds `false:` keys under `reasoningEfforts:` in [text].
List<int> offFalseLines(String text) {
  final lines = text.split('\n');
  final out = <int>[];
  var inEfforts = false;
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final trimmed = line.trim();
    if (trimmed.endsWith('reasoningEfforts:')) {
      inEfforts = true;
      continue;
    }
    if (!inEfforts) continue;
    if (trimmed.isEmpty) {
      inEfforts = false;
      continue;
    }
    final indent = line.length - line.trimLeft().length;
    if (trimmed.startsWith('false:') || trimmed.startsWith("'false':")) {
      out.add(i + 1);
    } else if (!trimmed.contains(':') || indent <= 12) {
      inEfforts = false;
    }
  }
  return out;
}

/// Replaces `false:` with `'off':` under `reasoningEfforts:`, preserving YAML
/// structure. Returns null when no line needs fixing.
String? repairOffFalse(String text) {
  final bad = offFalseLines(text).toSet();
  if (bad.isEmpty) return null;
  final lines = text.split('\n');
  for (final lineNo in bad) {
    final i = lineNo - 1;
    lines[i] = lines[i].replaceFirstMapped(
      RegExp(r"^(\s*)(?:false|'false'):"),
      (m) => "${m[1]}'off':",
    );
  }
  return lines.join('\n');
}

/// Fixes `off→false` in the local engine's settings layer, backs up the broken
/// file, and restarts the engine so the repaired config takes effect.
Future<EngineConfigRepair> repairEngineConfig(ProviderContainer container) async {
  final file = (await container.read(guestFsProvider.future))?.file(_patch);
  if (file == null || !file.existsSync()) {
    return const EngineConfigRepair(ok: false, message: '找不到本机引擎的配置文件，请确认引擎已安装。');
  }
  String text;
  try {
    text = file.readAsStringSync();
  } catch (e) {
    return EngineConfigRepair(ok: false, message: '读取配置失败：$e');
  }
  final fixed = repairOffFalse(text);
  if (fixed == null) {
    return const EngineConfigRepair(ok: true, message: '配置检查通过，没有发现 off 被写成 false 的问题。');
  }
  final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
  try {
    File('${file.path}.bak-off-$stamp').writeAsStringSync(text, flush: true);
    final tmp = File('${file.path}.dsh-go-tmp')..writeAsStringSync(fixed, flush: true);
    tmp.renameSync(file.path);
    if (!container.read(localRuntimeProvider).status.inSafeMode) {
      await EngineControl.restart(container);
      return const EngineConfigRepair(ok: true, message: '已修复 off 键并重启引擎。', restarted: true);
    }
    return const EngineConfigRepair(ok: true, message: '已修复 off 键；当前为安全模式，请退出安全模式后重启引擎。');
  } catch (e) {
    return EngineConfigRepair(ok: false, message: '修复失败：$e');
  }
}
