import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../agent_client/agent_client.dart';
import '../widgets/run_timeline.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _isConnected = false;
  late StreamSubscription<bool> _connectionSub;

  @override
  void initState() {
    super.initState();
    _isConnected = AgentClient().isConnected;
    _connectionSub = AgentClient().connectionStatus.listen((connected) {
      if (mounted) {
        setState(() {
          _isConnected = connected;
        });
      }
    });
  }

  @override
  void dispose() {
    _connectionSub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Zora Node Status',
                      style: ShadTheme.of(context).textTheme.h2,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Colors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Active & Listening',
                            style: ShadTheme.of(context).textTheme.small,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              ShadBadge(
                backgroundColor: _isConnected ? Colors.green[800] : Colors.red[800],
                child: Text(_isConnected ? 'Runtime Connected' : 'Runtime Offline'),
              ),
            ],
          ),
          const SizedBox(height: 32),
          Text('Quick Stats', style: ShadTheme.of(context).textTheme.h3),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final useSingleColumn = constraints.maxWidth < 550;
              final gridColumnCount = useSingleColumn ? 1 : 3;
              final childAspectRatio = useSingleColumn ? 3.5 : 1.5;

              return GridView.count(
                physics: const NeverScrollableScrollPhysics(),
                shrinkWrap: true,
                crossAxisCount: gridColumnCount,
                crossAxisSpacing: 16,
                mainAxisSpacing: 16,
                childAspectRatio: childAspectRatio,
                children: [
                  _buildStatCard('Active Runs', '2', Icons.play_circle_outline),
                  _buildStatCard(
                    'Pending Approvals',
                    '0',
                    Icons.playlist_add_check,
                  ),
                  _buildStatCard('Connected Devices', '4', Icons.devices),
                ],
              );
            },
          ),
          const SizedBox(height: 32),
          Text(
            'Recent Operations Log',
            style: ShadTheme.of(context).textTheme.h3,
          ),
          const SizedBox(height: 16),
          ShadCard(
            child: Column(
              children: [
                _buildLogItem(
                  '2026-05-28 17:00',
                  'Initialized zora_core FFI context',
                  Colors.blue,
                ),
                const Divider(),
                _buildLogItem(
                  '2026-05-28 17:01',
                  'Remote device pairing request received from iPhone 15',
                  Colors.amber,
                ),
                const Divider(),
                _buildLogItem(
                  '2026-05-28 17:02',
                  'Policy Engine initialized with default boundaries',
                  Colors.green,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String title, String value, IconData icon) {
    return ShadCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: Colors.grey[400], fontSize: 13),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(icon, size: 32, color: Colors.blue[400]),
          ],
        ),
      ),
    );
  }

  Widget _buildLogItem(String time, String message, Color statusColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 4),
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: statusColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message, style: const TextStyle(fontSize: 14)),
                const SizedBox(height: 4),
                Text(
                  time,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class RunsPage extends StatefulWidget {
  const RunsPage({super.key});

  @override
  State<RunsPage> createState() => _RunsPageState();
}

class _RunsPageState extends State<RunsPage> {
  List<dynamic> _runs = [];
  String? _selectedRunId;
  final _inputController = TextEditingController();
  StreamSubscription<ZoraEvent>? _eventSub;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    
    // Subscribe to WebSocket events
    _eventSub = AgentClient().events.listen((event) {
      if (event.type == 'run.list_response') {
        if (mounted) {
          setState(() {
            _runs = event.payload['runs'] as List<dynamic>;
            _isLoading = false;
          });
        }
      } else if (event.type == 'run.started') {
        // Refresh list
        AgentClient().fetchRuns();
        // Automatically switch selection to newly started run
        if (mounted) {
          setState(() {
            _selectedRunId = event.runId;
          });
          if (event.runId != null) {
            AgentClient().replayRun(event.runId!);
          }
        }
      } else if (event.type == 'run.completed' ||
                 event.type == 'run.failed' ||
                 event.type == 'run.status_changed') {
        // Refresh list to show updated status
        AgentClient().fetchRuns();
      }
    });

    // Request initial list
    AgentClient().fetchRuns();
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _inputController.dispose();
    super.dispose();
  }

  void _submitPrompt() {
    final prompt = _inputController.text.trim();
    if (prompt.isEmpty) return;
    
    AgentClient().createRun(prompt);
    _inputController.clear();
  }

  String _formatTime(int milliseconds) {
    final dt = DateTime.fromMillisecondsSinceEpoch(milliseconds);
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    final second = dt.second.toString().padLeft(2, '0');
    return '${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} $hour:$minute:$second';
  }

  Widget _buildStatusIcon(String status) {
    switch (status) {
      case 'completed':
        return const Icon(Icons.check_circle_outline, color: Colors.green, size: 16);
      case 'failed':
        return const Icon(Icons.error_outline, color: Colors.red, size: 16);
      case 'waiting_for_approval':
        return const Icon(Icons.shield_outlined, color: Colors.amber, size: 16);
      case 'running':
        return const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation(Colors.blue),
          ),
        );
      default:
        return const Icon(Icons.help_outline, color: Colors.grey, size: 16);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final isLight = theme.colorScheme.background == const Color(0xFFF8FAFC);

    return Row(
      children: [
        // Left Column: Runs list
        Container(
          width: 320,
          decoration: BoxDecoration(
            color: isLight ? const Color(0xFFF1F5F9) : theme.colorScheme.card.withOpacity(0.5),
            border: Border(
              right: BorderSide(color: theme.colorScheme.border),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Task Executions',
                      style: theme.textTheme.h4,
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh, size: 18),
                      onPressed: () {
                        setState(() {
                          _isLoading = true;
                        });
                        AgentClient().fetchRuns();
                      },
                      tooltip: 'Refresh tasks',
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // List
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : _runs.isEmpty
                        ? Center(
                            child: Text(
                              'No execution history.',
                              style: TextStyle(color: theme.colorScheme.mutedForeground, fontSize: 13),
                            ),
                          )
                        : ListView.builder(
                            itemCount: _runs.length,
                            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                            itemBuilder: (context, index) {
                              final run = _runs[index];
                              final isSelected = run['id'] == _selectedRunId;
                              final createdAt = run['createdAt'] as int;

                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: InkWell(
                                  onTap: () {
                                    if (_selectedRunId != run['id']) {
                                      setState(() {
                                        _selectedRunId = run['id'] as String;
                                      });
                                      AgentClient().replayRun(run['id'] as String);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Ink(
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? theme.colorScheme.primary.withOpacity(0.08)
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isSelected
                                            ? theme.colorScheme.primary.withOpacity(0.3)
                                            : Colors.transparent,
                                      ),
                                    ),
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            _buildStatusIcon(run['status'] as String),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                run['title'] as String? ?? 'Untitled Run',
                                                style: TextStyle(
                                                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                                                  fontSize: 13.5,
                                                  color: theme.colorScheme.foreground,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              _formatTime(createdAt),
                                              style: TextStyle(
                                                color: theme.colorScheme.mutedForeground,
                                                fontSize: 11,
                                              ),
                                            ),
                                            ShadBadge(
                                              backgroundColor: isSelected
                                                  ? theme.colorScheme.primary.withOpacity(0.2)
                                                  : theme.colorScheme.muted,
                                              child: Text(
                                                (run['status'] as String).toUpperCase(),
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  color: isSelected
                                                      ? theme.colorScheme.primary
                                                      : theme.colorScheme.mutedForeground,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
        // Right Column: Active timeline & Chat area
        Expanded(
          child: _selectedRunId == null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.terminal_outlined,
                        size: 48,
                        color: theme.colorScheme.mutedForeground.withOpacity(0.5),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Select an execution to view details\nor start a new run below',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: theme.colorScheme.mutedForeground,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 32),
                      Container(
                        constraints: const BoxConstraints(maxWidth: 500),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildInputPanel(theme, isLight),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    // Header for active run
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: theme.colorScheme.border),
                        ),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _runs.firstWhere(
                                        (r) => r['id'] == _selectedRunId,
                                        orElse: () => {'title': 'Execution Timeline'},
                                      )['title'] as String,
                                  style: theme.textTheme.h4,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Run ID: $_selectedRunId',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: theme.colorScheme.mutedForeground,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ShadButton.outline(
                            size: ShadButtonSize.sm,
                            onPressed: () {
                              setState(() {
                                _selectedRunId = null;
                              });
                            },
                            child: const Text('Back to Home'),
                          ),
                        ],
                      ),
                    ),
                    // Timeline
                    Expanded(
                      child: RunTimeline(
                        key: ValueKey(_selectedRunId),
                        filterRunId: _selectedRunId,
                      ),
                    ),
                    // Input panel
                    _buildInputPanel(theme, isLight),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildInputPanel(ShadThemeData theme, bool isLight) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.background,
        border: Border(
          top: BorderSide(color: theme.colorScheme.border),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.card,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: theme.colorScheme.border),
                boxShadow: [
                  BoxShadow(
                    color: isLight ? Colors.black.withOpacity(0.02) : Colors.black.withOpacity(0.2),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _inputController,
                      decoration: const InputDecoration(
                        hintText: 'Ask Zora to run local actions...',
                        hintStyle: TextStyle(fontSize: 14),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        color: theme.colorScheme.foreground,
                      ),
                      onSubmitted: (_) => _submitPrompt(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: Icon(Icons.send_rounded, color: theme.colorScheme.primary, size: 20),
                    onPressed: _submitPrompt,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class ApprovalsPage extends StatelessWidget {
  const ApprovalsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        'Approvals Page (Pending user decisions for high-risk actions)',
      ),
    );
  }
}

class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Devices Page (Paired local and remote hardware nodes)'),
    );
  }
}

class ModelsPage extends StatefulWidget {
  const ModelsPage({super.key});

  @override
  State<ModelsPage> createState() => _ModelsPageState();
}

class _ModelsPageState extends State<ModelsPage> {
  List<dynamic> _models = [];
  bool _isLoading = true;

  final _nameController = TextEditingController();
  final _endpointController = TextEditingController();
  final _apiKeyController = TextEditingController();
  final _modelIdController = TextEditingController();
  
  StreamSubscription<ZoraEvent>? _eventSub;

  @override
  void initState() {
    super.initState();
    
    // Subscribe to WebSocket model events
    _eventSub = AgentClient().events.listen((event) {
      if (event.type == 'model.list_response') {
        if (mounted) {
          setState(() {
            _models = event.payload['models'] as List<dynamic>;
            _isLoading = false;
          });
        }
      }
    });

    // Request initial list
    AgentClient().fetchModels();
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _nameController.dispose();
    _endpointController.dispose();
    _apiKeyController.dispose();
    _modelIdController.dispose();
    super.dispose();
  }

  void _submitModel() {
    final name = _nameController.text.trim();
    final endpoint = _endpointController.text.trim();
    final apiKey = _apiKeyController.text.trim();
    final modelId = _modelIdController.text.trim();

    if (name.isEmpty || endpoint.isEmpty || apiKey.isEmpty || modelId.isEmpty) {
      ShadToaster.of(context).show(
        const ShadToast(
          description: Text('Please fill out all fields.'),
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    AgentClient().addModel(name, endpoint, apiKey, modelId);
    
    _nameController.clear();
    _endpointController.clear();
    _apiKeyController.clear();
    _modelIdController.clear();

    ShadToaster.of(context).show(
      ShadToast(
        description: Text('Adding cloud endpoint "$name"...'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final isLight = theme.colorScheme.background == const Color(0xFFF8FAFC);

    return Row(
      children: [
        // Left Column: Configuration Form
        Container(
          width: 360,
          decoration: BoxDecoration(
            color: isLight ? const Color(0xFFF1F5F9) : theme.colorScheme.card.withOpacity(0.5),
            border: Border(
              right: BorderSide(color: theme.colorScheme.border),
            ),
          ),
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Add Cloud Endpoint',
                  style: theme.textTheme.h4,
                ),
                const SizedBox(height: 8),
                Text(
                  'Register an OpenAI-compatible remote LLM backend (e.g. DeepSeek, OpenRouter, or local LM Studio).',
                  style: TextStyle(
                    color: theme.colorScheme.mutedForeground,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 24),
                // Name
                Text('Provider/Name', style: theme.textTheme.small),
                const SizedBox(height: 6),
                ShadInput(
                  controller: _nameController,
                  placeholder: const Text('e.g. DeepSeek Cloud'),
                ),
                const SizedBox(height: 16),
                // Endpoint URL
                Text('Base URL (Endpoint)', style: theme.textTheme.small),
                const SizedBox(height: 6),
                ShadInput(
                  controller: _endpointController,
                  placeholder: const Text('https://api.deepseek.com/v1'),
                ),
                const SizedBox(height: 16),
                // API Key
                Text('API Key', style: theme.textTheme.small),
                const SizedBox(height: 6),
                ShadInput(
                  controller: _apiKeyController,
                  placeholder: const Text('sk-...'),
                  obscureText: true,
                ),
                const SizedBox(height: 16),
                // Model ID
                Text('Model ID', style: theme.textTheme.small),
                const SizedBox(height: 6),
                ShadInput(
                  controller: _modelIdController,
                  placeholder: const Text('deepseek-chat'),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ShadButton(
                    onPressed: _submitModel,
                    child: const Text('Add Endpoint'),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Right Column: Active and configured endpoints list
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Model Backends Router', style: theme.textTheme.h3),
                    IconButton(
                      icon: const Icon(Icons.refresh, size: 20),
                      onPressed: () {
                        setState(() {
                          _isLoading = true;
                        });
                        AgentClient().fetchModels();
                      },
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : ListView.builder(
                        itemCount: _models.length,
                        padding: const EdgeInsets.all(24),
                        itemBuilder: (context, index) {
                          final model = _models[index];
                          final isActive = model['isActive'] == 1;
                          final isMock = model['type'] == 'mock';

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Container(
                              decoration: BoxDecoration(
                                color: theme.colorScheme.card,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isActive
                                      ? theme.colorScheme.primary.withOpacity(0.5)
                                      : theme.colorScheme.border,
                                  width: isActive ? 2 : 1,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.01),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              padding: const EdgeInsets.all(20),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    isMock ? Icons.laptop_windows : Icons.cloud_queue,
                                    size: 32,
                                    color: isActive
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.mutedForeground,
                                  ),
                                  const SizedBox(width: 20),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              model['name'] as String,
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            ShadBadge(
                                              backgroundColor: isActive
                                                  ? Colors.green.withOpacity(0.15)
                                                  : theme.colorScheme.muted,
                                              child: Text(
                                                isActive ? 'ACTIVE' : 'INACTIVE',
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.bold,
                                                  color: isActive
                                                      ? Colors.green[700]
                                                      : theme.colorScheme.mutedForeground,
                                                ),
                                              ),
                                            ),
                                            if (isMock) ...[
                                              const SizedBox(width: 8),
                                              const ShadBadge(
                                                child: Text(
                                                  'LOCAL FALLBACK',
                                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Endpoint: ${model['endpoint']}',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            color: theme.colorScheme.mutedForeground,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Model ID: ${model['modelId']}',
                                          style: TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            color: theme.colorScheme.mutedForeground,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Column(
                                    children: [
                                      if (!isActive)
                                        ShadButton.outline(
                                          size: ShadButtonSize.sm,
                                          onPressed: () {
                                            AgentClient().activateModel(model['id'] as String);
                                          },
                                          child: const Text('Activate'),
                                        )
                                      else
                                        const Text(
                                          'Using',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.green,
                                          ),
                                        ),
                                      if (!isMock) ...[
                                        const SizedBox(height: 8),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                                          onPressed: () {
                                            AgentClient().deleteModel(model['id'] as String);
                                          },
                                          tooltip: 'Delete Configuration',
                                        ),
                                      ],
                                    ],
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
        ),
      ],
    );
  }
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text('Settings Page (General preferences, accounts, theme)'),
    );
  }
}
