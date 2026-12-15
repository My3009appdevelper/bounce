import 'package:flutter/material.dart';

import 'wood_plaque_slider.dart';

/// Scroll rail with a draggable, vertically oriented wooden plaque thumb.
class WoodPlaqueScrollbar extends StatefulWidget {
  const WoodPlaqueScrollbar({
    required this.controller,
    required this.child,
    super.key,
  });

  final ScrollController controller;
  final Widget child;

  @override
  State<WoodPlaqueScrollbar> createState() => _WoodPlaqueScrollbarState();
}

class _WoodPlaqueScrollbarState extends State<WoodPlaqueScrollbar> {
  static const _railWidth = 38.0;
  static const _trackInset = 8.0;

  bool _metricsUpdateScheduled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_handleScroll);
  }

  @override
  void didUpdateWidget(covariant WoodPlaqueScrollbar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_handleScroll);
      widget.controller.addListener(_handleScroll);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleScroll);
    super.dispose();
  }

  void _handleScroll() {
    if (mounted) setState(() {});
  }

  bool _handleMetrics(ScrollMetricsNotification notification) {
    if (!_metricsUpdateScheduled) {
      _metricsUpdateScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _metricsUpdateScheduled = false;
        if (mounted) setState(() {});
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollMetricsNotification>(
        onNotification: _handleMetrics,
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (!constraints.hasBoundedHeight ||
                !widget.controller.hasClients) {
              return widget.child;
            }

            final position = widget.controller.position;
            final maxScrollExtent = position.maxScrollExtent;
            final trackHeight = constraints.maxHeight - _trackInset * 2;
            if (!position.hasContentDimensions ||
                maxScrollExtent <= 0 ||
                trackHeight <= 0) {
              return widget.child;
            }

            final scrollProgress = (position.pixels / maxScrollExtent)
                .clamp(0.0, 1.0)
                .toDouble();

            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned.fill(right: _railWidth, child: widget.child),
                Positioned(
                  top: _trackInset,
                  bottom: _trackInset,
                  right: (_railWidth - 30) / 2,
                  width: 30,
                  child: WoodPlaqueSlider(
                    value: 1 - scrollProgress,
                    min: 0,
                    max: 1,
                    axis: Axis.vertical,
                    verticalExtent: trackHeight,
                    onChanged: (value) {
                      if (!widget.controller.hasClients) return;
                      final position = widget.controller.position;
                      widget.controller.jumpTo(
                        (position.maxScrollExtent * (1 - value))
                            .clamp(0.0, position.maxScrollExtent)
                            .toDouble(),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      );
}
