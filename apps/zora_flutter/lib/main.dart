/// 应用入口。
///
/// # 本文件包含
/// - 全局主题相关 [ValueNotifier]（mode / Material You / 取色图）
/// - `main()`：SharedPreferences 恢复主题、桌面 sidecar、[AppBootstrap.initialize]、[runApp]
/// - [MyApp]：组装 [ShadApp] + [ZoraAppShell]
///
/// # 未来扩展
/// - 主题 notifier 迁到 `app/theme_controller.dart`，本文件只 bootstrap
/// - AppBootstrap owns the root Riverpod container; Shell borrows its ViewModel.
/// - 多窗口 / 深度链接：在此初始化 router
///
/// 目录说明见 `lib/README.md`。
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'agent_client/agent_client.dart';
import 'app/app_bootstrap.dart';
import 'features/devices/devices_repository.dart';
import 'sidecar/agent_sidecar.dart';
import 'theme.dart';
import 'ui/app_shell.dart';

// ---------------------------------------------------------------------------
// 全局主题状态（临时放在 main；后续应迁到 app/theme_controller.dart）
// ---------------------------------------------------------------------------
final themeModeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);
final userLightSchemeNotifier = ValueNotifier<ColorScheme?>(null);
final userDarkSchemeNotifier = ValueNotifier<ColorScheme?>(null);
final userSelectedImagePathNotifier = ValueNotifier<String?>(null);
final useMaterialYouNotifier = ValueNotifier<bool>(false);

/// 从本地图片提取 Material You 浅/深配色并写入全局 notifier。
///
/// 返回是否成功。失败时不修改现有 scheme（路径也不会写入）。
Future<bool> applyMaterialYouFromImagePath(String imagePath) async {
  try {
    final file = File(imagePath);
    if (!await file.exists()) {
      debugPrint('Material You image not found: $imagePath');
      return false;
    }
    final provider = FileImage(file);
    final lightScheme = await ColorScheme.fromImageProvider(
      provider: provider,
      brightness: Brightness.light,
    );
    final darkScheme = await ColorScheme.fromImageProvider(
      provider: provider,
      brightness: Brightness.dark,
    );
    userLightSchemeNotifier.value = lightScheme;
    userDarkSchemeNotifier.value = darkScheme;
    userSelectedImagePathNotifier.value = imagePath;
    return true;
  } catch (e) {
    debugPrint('Failed to extract color scheme from image: $e');
    return false;
  }
}

/// 清除用户自定义取色图与配色。
void clearMaterialYouImage() {
  userLightSchemeNotifier.value = null;
  userDarkSchemeNotifier.value = null;
  userSelectedImagePathNotifier.value = null;
}

/// 首次启动使用浅绿色主题，保留用户明确选择的深色模式和动态取色。
Future<void> restoreThemePreferences(SharedPreferences prefs) async {
  themeModeNotifier.value = prefs.getString('theme_mode') == 'dark'
      ? ThemeMode.dark
      : ThemeMode.light;
  final imagePath = prefs.getString('user_image_path');
  final hasImage = imagePath != null && imagePath.isNotEmpty;
  useMaterialYouNotifier.value = prefs.getBool('use_material_you') ?? hasImage;
  if (hasImage && !await applyMaterialYouFromImagePath(imagePath)) {
    debugPrint('Failed to restore custom color scheme from cache');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  await restoreThemePreferences(prefs);

  // 监听状态变化并自动保存
  themeModeNotifier.addListener(() {
    final val = themeModeNotifier.value;
    prefs.setString('theme_mode', val == ThemeMode.light ? 'light' : 'dark');
  });

  userSelectedImagePathNotifier.addListener(() {
    final path = userSelectedImagePathNotifier.value;
    if (path != null && path.isNotEmpty) {
      prefs.setString('user_image_path', path);
    } else {
      prefs.remove('user_image_path');
    }
  });

  useMaterialYouNotifier.addListener(() {
    prefs.setBool('use_material_you', useMaterialYouNotifier.value);
  });

  final storedAgentUrl = prefs.getString(AgentEndpoint.prefsKey);
  var agentUrl = storedAgentUrl ?? AgentEndpoint.defaultUrl();
  if (AgentSidecar.supported) {
    WidgetsBinding.instance.addObserver(AgentSidecar.instance);
    agentUrl = await AgentSidecar.instance.ensureStarted(
      preferredUrl: storedAgentUrl,
    );
  }
  final client = AgentClient();
  await DevicesRepository(client: client).restore();
  final bootstrap = AppBootstrap.initialize(
    prefs: prefs,
    transport: client,
    agentUrl: AgentEndpoint.normalize(agentUrl),
  );
  runApp(
    UncontrolledProviderScope(
      container: bootstrap.container,
      child: AppRoot(bootstrap: bootstrap, child: const MyApp()),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (ColorScheme? lightDynamic, ColorScheme? darkDynamic) {
        return ValueListenableBuilder<ThemeMode>(
          valueListenable: themeModeNotifier,
          builder: (context, themeMode, child) {
            return ValueListenableBuilder<bool>(
              valueListenable: useMaterialYouNotifier,
              builder: (context, useMaterialYou, child) {
                return ValueListenableBuilder<ColorScheme?>(
                  valueListenable: userLightSchemeNotifier,
                  builder: (context, userLight, child) {
                    return ValueListenableBuilder<ColorScheme?>(
                      valueListenable: userDarkSchemeNotifier,
                      builder: (context, userDark, child) {
                        final dynamicLight = useMaterialYou
                            ? (userLight ?? lightDynamic)
                            : null;
                        final dynamicDark = useMaterialYou
                            ? (userDark ?? darkDynamic)
                            : null;
                        return ShadApp(
                          title: 'Zora',
                          theme: ZoraTheme.getLightTheme(
                            dynamicScheme: dynamicLight,
                          ),
                          darkTheme: ZoraTheme.getDarkTheme(
                            dynamicScheme: dynamicDark,
                          ),
                          materialThemeBuilder: ZoraTheme.buildMaterialTheme,
                          themeMode: themeMode,
                          home: const ZoraAppShell(),
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
