import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class VoiceInputWidget extends StatefulWidget {
  final ValueChanged<String>? onSubmitted;
  const VoiceInputWidget({super.key, this.onSubmitted});

  @override
  State<VoiceInputWidget> createState() => _VoiceInputWidgetState();
}

class _VoiceInputWidgetState extends State<VoiceInputWidget>
    with SingleTickerProviderStateMixin {
  bool _isListening = false;
  late AnimationController _animationController;
  final TextEditingController _textController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _toggleListening() {
    setState(() {
      _isListening = !_isListening;
      if (_isListening) {
        _animationController.repeat(reverse: true);
      } else {
        _animationController.stop();
        _textController.text = "Tell Zora to search the web for 'agent skills'";
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            // Voice pulse animations
            AnimatedBuilder(
              animation: _animationController,
              builder: (context, child) {
                return Container(
                  width: 120 + (_animationController.value * 40),
                  height: 120 + (_animationController.value * 40),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.blue.withOpacity(
                      _isListening
                          ? (0.2 * (1 - _animationController.value))
                          : 0.0,
                    ),
                  ),
                );
              },
            ),
            AnimatedBuilder(
              animation: _animationController,
              builder: (context, child) {
                return Container(
                  width: 90 + (_animationController.value * 20),
                  height: 90 + (_animationController.value * 20),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.blue.withOpacity(
                      _isListening
                          ? (0.4 * (1 - _animationController.value))
                          : 0.0,
                    ),
                  ),
                );
              },
            ),
            // Recording Button
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: _toggleListening,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _isListening ? Colors.red[600] : Colors.blue[600],
                    boxShadow: [
                      BoxShadow(
                        color: (_isListening ? Colors.red : Colors.blue)
                            .withOpacity(0.5),
                        blurRadius: 15,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Icon(
                    _isListening ? Icons.mic : Icons.mic_none,
                    size: 40,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 32),
        Text(
          _isListening ? 'Listening...' : 'Tap the microphone to speak',
          style: ShadTheme.of(context).textTheme.large,
        ),
        const SizedBox(height: 8),
        Text(
          _isListening
              ? 'Speak your command clearly'
              : 'Or type your command below',
          style: ShadTheme.of(context).textTheme.muted,
        ),
        const SizedBox(height: 48),
        // Command input box
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF1E293B),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      controller: _textController,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'Enter command for Zora...',
                        hintStyle: TextStyle(color: Colors.grey),
                      ),
                      onSubmitted: (val) {
                        if (val.isNotEmpty) {
                          widget.onSubmitted?.call(val);
                          _textController.clear();
                        }
                      },
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send, color: Colors.blue),
                  mouseCursor: SystemMouseCursors.click,
                  onPressed: () {
                    if (_textController.text.isNotEmpty) {
                      widget.onSubmitted?.call(_textController.text);
                      _textController.clear();
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
