import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'factory_chrome.dart';
import 'wood_plaque.dart';
import 'wood_plaque_config.dart';

/// Shared floating snackbar displayed on a long wooden plaque.
class WoodPlaqueSnackBar extends StatelessWidget {
  const WoodPlaqueSnackBar({required this.message, super.key});

  final String message;

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 4),
    bool replaceCurrent = false,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    if (replaceCurrent) messenger.hideCurrentSnackBar();
    return messenger.showSnackBar(
      SnackBar(
        content: WoodPlaqueSnackBar(message: message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        duration: duration,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final availableWidth = constraints.maxWidth.isFinite
          ? constraints.maxWidth
          : MediaQuery.sizeOf(context).width - 24;
      final width = math.min(520.0, availableWidth);
      if (width <= 0) return const SizedBox.shrink();

      final height = width / 5;
      final textStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(
        color: factoryPlaqueText,
        fontWeight: FontWeight.w700,
        shadows: const [
          Shadow(color: Color(0xFF542D12), blurRadius: 2, offset: Offset(0, 1)),
        ],
      );

      return Center(
        child: WoodPlaque(
          size: WoodPlaqueSize.mega,
          variant: WoodPlaqueConfig.snackbar,
          dimensions: Size(width, height),
          contentInsets: EdgeInsets.symmetric(
            horizontal: width * .09,
            vertical: height * .15,
          ),
          fitChild: false,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: Color(0xFFFFD16A),
                size: 22,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  message,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: textStyle,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
