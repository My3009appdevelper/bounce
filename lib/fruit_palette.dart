import 'package:flutter/material.dart';
import 'pixel_art.dart';

abstract final class FactoryPalette {
  static const plaqueText = Color(0xffffe7b3);
  static const plaqueMuted = Color(0xffe1c498);
  static const woodShadow = Color(0xff35170b);
  static const grass = Color(0xff687e2d);
  static const purchaseGlow = Color(0xffffdf80);
  static const fruitColors = <String, Color>{
    'blueberry': Color(0xff5269b9),
    'cherry': Color(0xffe43d50),
    'lemon': Color(0xfff2cc43),
    'green-apple': Color(0xff76af3c),
    'pomegranate': Color(0xffb82d4d),
    'dragon-fruit': Color(0xffd94c94),
    'mango': Color(0xffffa53e),
    'melon': Color(0xffb18a54),
    'grapes': Color(0xff684187),
    'banana': Color(0xffeab536),
    'pomelo': Color(0xffe98b83),
    'pineapple': Color(0xffedb440),
    'papaya': Color(0xfff18c38),
    'watermelon': Color(0xffe85e70),
    'jackfruit': Color(0xffa2a34d),
  };
  static FruitColors fruit(PixelArt art) =>
      FruitColors(fruitColors[art.id] ?? Color(art.mainPigment.argb));
}

class FruitColors {
  const FruitColors(this.accent);
  final Color accent;
  Color get background => Color.lerp(accent, Colors.black, .78)!;
  Color get foreground => Color.lerp(accent, Colors.white, .65)!;
  BoxDecoration get badge => BoxDecoration(
    color: background.withValues(alpha: .75),
    borderRadius: BorderRadius.circular(6),
  );
}
