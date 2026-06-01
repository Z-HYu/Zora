import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../agent_client/agent_client.dart';
import 'pages/pages.dart';
import 'widgets/voice_input.dart';
import 'widgets/run_timeline.dart';

class ZoraAppShell extends StatefulWidget {
  const ZoraAppShell({super.key});

  @override
  State<ZoraAppShell> createState() => _ZoraAppShellState();
}

class _ZoraAppShellState extends State<ZoraAppShell> {
  int _desktopSelectedIndex = 0;

  final List<Widget> _pages = [
    const HomePage(),
    const RunsPage(),
    const ApprovalsPage(),
    const DevicesPage(),
    const ModelsPage(),
    const SettingsPage(),
  ];

  final List<String> _pageTitles = const [
    'Home Dashboard',
    'Task Executions',
    'Action Approvals',
    'Paired Devices',
    'Model Configurations',
    'Node Settings',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF020617), // slate-950
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final isMobile = width < 700;
          final showInspector = width >= 1100;

          if (isMobile) {
            return _buildMobileLayout();
          } else {
            return _buildDesktopLayout(showInspector);
          }
        },
      ),
    );
  }

  void _startMobileRun(String prompt) {
    // Send command to Bun runtime via websocket
    AgentClient().createRun(prompt);

    // Show live run execution sheet
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0F172A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return DraggableScrollableSheet(
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.5,
          expand: false,
          builder: (context, scrollController) {
            return Column(
              children: [
                // Drag handle bar
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Zora Task Console',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      ShadButton.ghost(
                        size: ShadButtonSize.sm,
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
                const Divider(color: Colors.white10),
                const Expanded(
                  child: RunTimeline(),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildMobileLayout() {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          child: VoiceInputWidget(
            onSubmitted: _startMobileRun,
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(bool showInspector) {
    return Row(
      children: [
        // Left Sidebar Navigation
        Container(
          width: 240,
          decoration: BoxDecoration(
            color: ShadTheme.of(context).colorScheme.secondary,
            border: Border(right: BorderSide(color: ShadTheme.of(context).colorScheme.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome, color: Colors.blue, size: 28),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'ZORA NODE',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                          color: ShadTheme.of(context).colorScheme.foreground,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _buildSidebarItem(0, 'Home', Icons.home_outlined),
                    _buildSidebarItem(1, 'Runs', Icons.play_arrow_outlined),
                    _buildSidebarItem(2, 'Approvals', Icons.playlist_add_check),
                    _buildSidebarItem(3, 'Devices', Icons.devices_outlined),
                    _buildSidebarItem(4, 'Models', Icons.tune_outlined),
                    _buildSidebarItem(5, 'Settings', Icons.settings_outlined),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 16,
                      backgroundColor: Colors.blue,
                      child: Text(
                        'U',
                        style: TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Administrator',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: ShadTheme.of(context).colorScheme.foreground,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Local Mode',
                            style: TextStyle(
                              color: Colors.grey[500],
                              fontSize: 11,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Central Main Content Pane
        Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top title bar
              Container(
                height: 70,
                padding: const EdgeInsets.symmetric(horizontal: 24),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: ShadTheme.of(context).colorScheme.border)),
                ),
                alignment: Alignment.centerLeft,
                child: Text(
                  _pageTitles[_desktopSelectedIndex],
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Container(
                  color: ShadTheme.of(context).colorScheme.background,
                  child: _pages[_desktopSelectedIndex],
                ),
              ),
            ],
          ),
        ),
        // Right Detail Inspector Panel
        if (showInspector)
          Container(
            width: 300,
            decoration: BoxDecoration(
              color: ShadTheme.of(context).colorScheme.card,
              border: Border(left: BorderSide(color: ShadTheme.of(context).colorScheme.border)),
            ),
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Live Inspector',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'No task currently selected.',
                  style: TextStyle(color: Colors.grey[500], fontSize: 13),
                ),
                const Spacer(),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.security,
                        size: 48,
                        color: Colors.blueGrey,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Policy Engine Active',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Monitoring operations & tools',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey[500], fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildSidebarItem(int index, String label, IconData icon) {
    final isSelected = _desktopSelectedIndex == index;
    final theme = ShadTheme.of(context);
    final selectedColor = theme.colorScheme.primary;
    final unselectedColor = theme.colorScheme.mutedForeground;

    return GestureDetector(
      onTap: () {
        setState(() {
          _desktopSelectedIndex = index;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: isSelected ? selectedColor.withOpacity(0.1) : Colors.transparent,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected ? selectedColor : unselectedColor,
              size: 20,
            ),
            const SizedBox(width: 16),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? selectedColor : unselectedColor,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
