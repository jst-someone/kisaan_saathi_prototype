import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Large, thumb-friendly microphone button with animated listening & thinking ripples.
class PulsingMicButton extends StatefulWidget {
  final bool isListening;
  final bool isBusy;
  final VoidCallback onTap;

  const PulsingMicButton({
    super.key,
    required this.isListening,
    required this.isBusy,
    required this.onTap,
  });

  @override
  State<PulsingMicButton> createState() => _PulsingMicButtonState();
}

class _PulsingMicButtonState extends State<PulsingMicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1250),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.isListening
        ? AppColors.error
        : (widget.isBusy ? AppColors.warning : AppColors.primary);
    final showPulse = widget.isListening || widget.isBusy;

    return GestureDetector(
      key: const Key('hero_mic_button'),
      onTap: widget.isBusy ? null : widget.onTap,
      child: SizedBox(
        width: 112,
        height: 112,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (showPulse)
              AnimatedBuilder(
                animation: _controller,
                builder: (context, _) {
                  final scale = 1.0 + (_controller.value * 0.44);
                  final opacity = (1.0 - _controller.value) * 0.48;
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: activeColor.withValues(alpha: opacity),
                      ),
                    ),
                  );
                },
              ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: widget.isListening
                      ? [const Color(0xFFEF4444), const Color(0xFFB91C1C)]
                      : (widget.isBusy
                          ? [AppColors.harvestOrange, AppColors.warning]
                          : [AppColors.primaryMedium, AppColors.primaryDark]),
                ),
                boxShadow: [
                  BoxShadow(
                    color: activeColor.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
                border: Border.all(
                  color: showPulse ? AppColors.harvestGold : Colors.white,
                  width: 3,
                ),
              ),
              child: widget.isBusy
                  ? const Center(
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 3,
                        ),
                      ),
                    )
                  : Icon(
                      widget.isListening
                          ? Icons.stop_rounded
                          : Icons.mic_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
