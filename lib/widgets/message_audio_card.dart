import 'package:flutter/material.dart';
import '../models/voice_models.dart';
import '../theme/app_colors.dart';

/// Spoken + written message card with explicit user transcript display,
/// audio controls, data source badges, inline leaf photo prompt, and confirmation buttons.
class MessageAudioCard extends StatelessWidget {
  final VoiceChatMessage message;
  final bool isSpeaking;
  final double speechRate;
  final bool isEnglish;
  final VoidCallback onToggleSpeak;
  final VoidCallback onToggleSpeed;
  final VoidCallback? onUploadPhoto;
  final VoidCallback? onSwitchToDemo;
  final VoidCallback? onConfirmPartial;
  final VoidCallback? onRetryVoice;

  const MessageAudioCard({
    super.key,
    required this.message,
    required this.isSpeaking,
    required this.speechRate,
    this.isEnglish = false,
    required this.onToggleSpeak,
    required this.onToggleSpeed,
    this.onUploadPhoto,
    this.onSwitchToDemo,
    this.onConfirmPartial,
    this.onRetryVoice,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == 'user';
    final isKeyNotSet = message.dataSource == 'key_not_set';
    final isDemo = message.dataSource == 'demo';

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.88,
        ),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isUser
              ? AppColors.primaryTint
              : (isKeyNotSet ? AppColors.warningBg : AppColors.surface),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isUser
                ? AppColors.primary.withValues(alpha: 0.35)
                : (isKeyNotSet
                    ? AppColors.warning.withValues(alpha: 0.45)
                    : AppColors.border),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isUser) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    message.fromVoice
                        ? Icons.graphic_eq_rounded
                        : Icons.chat_bubble_outline_rounded,
                    size: 14,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    isEnglish
                        ? (message.fromVoice
                            ? 'Voice Transcript • You asked'
                            : 'You asked')
                        : (message.fromVoice
                            ? 'Voice Transcript • आपने पूछा'
                            : 'आपने पूछा'),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
            ] else ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _Badge(
                    icon: isKeyNotSet
                        ? Icons.key_off_rounded
                        : (isDemo
                            ? Icons.science_rounded
                            : Icons.verified_rounded),
                    label: isKeyNotSet
                        ? 'key not set'
                        : (isDemo
                            ? 'Demo Data (Not Live)'
                            : (message.dataSource == 'live_gemini_and_openmeteo'
                                ? 'Live AI + Weather'
                                : 'Live AI')),
                    color: isKeyNotSet
                        ? AppColors.warning
                        : (isDemo ? AppColors.info : AppColors.success),
                    bgColor: isKeyNotSet
                        ? Colors.white
                        : (isDemo ? AppColors.infoBg : AppColors.successBg),
                  ),
                  if (message.intent != null && message.intent!.isNotEmpty)
                    _Badge(
                      icon: Icons.label_outline_rounded,
                      label: message.intent!.replaceAll('_', ' '),
                      color: AppColors.textSecondary,
                      bgColor: AppColors.background,
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],

            if (message.imageBytes != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  message.imageBytes!,
                  height: 140,
                  width: 220,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 8),
            ],

            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isUser && message.fromVoice) ...[
                  const Padding(
                    padding: EdgeInsets.only(top: 2, right: 6),
                    child: Icon(
                      Icons.mic_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                  ),
                ],
                Flexible(
                  child: Text(
                    isUser && message.imageBytes == null
                        ? (isEnglish
                            ? 'You asked: "${message.text}"'
                            : 'आपने पूछा: "${message.text}"')
                        : message.text,
                    style: const TextStyle(
                      fontSize: 15.5,
                      height: 1.45,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),

            if (!isUser && message.isPartialConfirmation) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: onConfirmPartial,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(isEnglish ? 'Yes, ask this' : 'हाँ, यही पूछना है'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: onRetryVoice,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(isEnglish ? 'Speak again' : 'दोबारा बोलें'),
                  ),
                ],
              ),
            ],

            if (!isUser) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  InkWell(
                    onTap: onToggleSpeak,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isSpeaking
                            ? AppColors.primary
                            : AppColors.primaryTint,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isSpeaking
                                ? Icons.stop_rounded
                                : Icons.volume_up_rounded,
                            size: 18,
                            color: isSpeaking
                                ? Colors.white
                                : AppColors.primaryDark,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isSpeaking
                                ? (isEnglish ? 'Stop' : 'रोकें (Stop)')
                                : (isEnglish ? 'Listen' : 'सुनें (Listen)'),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: isSpeaking
                                  ? Colors.white
                                  : AppColors.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: onToggleSpeed,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        speechRate < 0.48
                            ? (isEnglish ? '0.8x Slow' : '0.8x धीमा')
                            : (isEnglish ? '1.0x Normal' : '1.0x सामान्य'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  if (message.needsPhoto && onUploadPhoto != null)
                    ElevatedButton.icon(
                      onPressed: onUploadPhoto,
                      icon: const Icon(Icons.camera_alt_rounded, size: 18),
                      label: Text(
                        isEnglish ? 'Send Leaf Photo' : 'पत्तों की फोटो भेजें',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryDark,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                  if (isKeyNotSet && onSwitchToDemo != null)
                    ElevatedButton.icon(
                      onPressed: onSwitchToDemo,
                      icon: const Icon(Icons.play_circle_outline_rounded,
                          size: 18),
                      label: Text(
                        isEnglish ? 'Run Demo Mode' : 'Demo Mode चलाएं',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.info,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color bgColor;

  const _Badge({
    required this.icon,
    required this.label,
    required this.color,
    required this.bgColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
