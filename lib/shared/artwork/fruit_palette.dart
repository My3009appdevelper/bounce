import 'package:flutter/material.dart';
import 'pixel_art.dart';

abstract final class FactoryPalette {
  static const plaqueText = Color(0xffffe7b3);
  static const hudTitle = Color(0xffffb83d);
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
    'garlic': Color(0xffebdcc3),
    'radish': Color(0xffd8455e),
    'carrot': Color(0xfff08a24),
    'potato': Color(0xffc19a5b),
    'onion': Color(0xffb8649a),
    'lettuce': Color(0xff7cb342),
    'cucumber': Color(0xff3e8e41),
    'tomato': Color(0xffe5402f),
    'peas': Color(0xff8bc34a),
    'red-pepper': Color(0xffd62828),
    'eggplant': Color(0xff6a3d9a),
    'broccoli': Color(0xff4e8f3a),
    'cauliflower': Color(0xffe8e2c4),
    'beet': Color(0xffa3275c),
    'pumpkin': Color(0xffee7b23),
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
