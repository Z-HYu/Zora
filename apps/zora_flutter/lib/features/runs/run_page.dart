/// Runs 中栏页面：Home 欢迎台 / 选中 run 详情 + 底部 Composer。
///
/// # 本文件包含
/// - 根据 [RunViewModel.selectedRunId] 切换 [WelcomeHomeConsole] 与 [RunDetailPane]
/// - 可选挂载 [RunComposer]（settings/skills 打开时可隐藏）
///
/// # 未来扩展
/// - 多 tab（Timeline / Files / Diff）在本页加 TabBar，子页放 `widgets/`
/// - 路由化后由 `app/router` 传入 runId，仍只依赖 ViewModel
/// - 勿在此直接调用 AgentClient
library;

import 'package:flutter/material.dart';

import '../../ui/pages/pages.dart';
import 'run_view_model.dart';
import 'widgets/run_composer.dart';
import 'widgets/run_detail_pane.dart';

/// Central workspace for the runs feature: home / detail + composer.
class RunPage extends StatelessWidget {
  final RunViewModel viewModel;
  final GlobalKey<RunComposerState> composerKey;
  final bool showComposer;

  const RunPage({
    super.key,
    required this.viewModel,
    required this.composerKey,
    this.showComposer = true,
  });

  @override
  Widget build(BuildContext context) {
    final selectedId = viewModel.selectedRunId;

    return Column(
      children: [
        Expanded(
          child: selectedId == null
              ? WelcomeHomeConsole(
                  onSuggestionClick: (prompt) {
                    composerKey.currentState?.setPrompt(prompt);
                  },
                )
              : RunDetailPane(
                  viewModel: viewModel,
                  runId: selectedId,
                ),
        ),
        if (showComposer)
          RunComposer(
            key: composerKey,
            viewModel: viewModel,
          ),
      ],
    );
  }
}
