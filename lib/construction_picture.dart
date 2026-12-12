import 'package:flutter/material.dart';

const constructionShadow = ColorFilter.mode(
  Color(0x7A000000),
  BlendMode.srcATop,
);

class ConstructionClipper extends CustomClipper<Path> {
  const ConstructionClipper(this.width, this.height, this.cells);
  final int width, height, cells;

  @override
  Path getClip(Size size) {
    final rows = cells ~/ width;
    final remainder = cells % width;
    final dy = size.height / height;
    final dx = size.width / width;
    return Path()
      ..addRect(
        Rect.fromLTWH(0, size.height - rows * dy, size.width, rows * dy),
      )
      ..addRect(
        Rect.fromLTWH(0, size.height - (rows + 1) * dy, remainder * dx, dy),
      );
  }

  @override
  bool shouldReclip(ConstructionClipper oldClipper) =>
      width != oldClipper.width ||
      height != oldClipper.height ||
      cells != oldClipper.cells;
}
