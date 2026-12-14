import 'dart:math' as math;

/// How a rational currency calculation is reduced to the game's tenths unit.
enum AmountRounding { floor, ceil, nearest }

/// Parses current decimal-string saves and legacy integer JSON values.
///
/// JSON numbers above JavaScript's exact integer range are deliberately not
/// accepted as doubles: those values may already have lost precision.
BigInt? parseGameAmount(Object? value) {
  if (value is BigInt) return value;
  if (value is int) return BigInt.from(value);
  if (value is String && RegExp(r'^-?\d+$').hasMatch(value)) {
    return BigInt.tryParse(value);
  }
  if (value is double &&
      value.isFinite &&
      value == value.truncateToDouble() &&
      value.abs() <= 9007199254740991) {
    return BigInt.from(value.toInt());
  }
  return null;
}

BigInt requireGameAmount(
  Object? value, {
  String message = 'Cantidad inválida',
}) {
  final parsed = parseGameAmount(value);
  if (parsed == null) throw FormatException(message);
  return parsed;
}

/// A reduced rational built from the decimal spelling of a balance setting.
///
/// Monetary calculations keep their full integer precision while multiplying
/// by the game's (small, user-editable) decimal balance factors.
class DecimalRatio implements Comparable<DecimalRatio> {
  DecimalRatio._(this.numerator, this.denominator);

  factory DecimalRatio(BigInt numerator, [BigInt? denominator]) {
    var n = numerator;
    var d = denominator ?? BigInt.one;
    if (d == BigInt.zero) throw ArgumentError.value(d, 'denominator');
    if (d.isNegative) {
      n = -n;
      d = -d;
    }
    final divisor = _gcd(n.abs(), d);
    return DecimalRatio._(n ~/ divisor, d ~/ divisor);
  }

  factory DecimalRatio.fromBigInt(BigInt value) =>
      DecimalRatio(value, BigInt.one);

  factory DecimalRatio.fromNum(num value) {
    if (!value.isFinite) throw ArgumentError.value(value, 'value');
    return DecimalRatio.parse(value.toString());
  }

  factory DecimalRatio.parse(String value) {
    final match = RegExp(
      r'^([+-]?)(\d+)(?:\.(\d*))?(?:[eE]([+-]?\d+))?$',
    ).firstMatch(value.trim());
    if (match == null) throw ArgumentError.value(value, 'value');

    final sign = match.group(1) == '-' ? -1 : 1;
    final fraction = match.group(3) ?? '';
    final exponent = int.parse(match.group(4) ?? '0');
    var n = BigInt.parse('${match.group(2)}$fraction') * BigInt.from(sign);
    final scale = fraction.length - exponent;
    var d = BigInt.one;
    if (scale > 0) {
      d = BigInt.from(10).pow(scale);
    } else if (scale < 0) {
      n *= BigInt.from(10).pow(-scale);
    }
    return DecimalRatio(n, d);
  }

  static DecimalRatio? tryParse(Object? value) {
    try {
      if (value is DecimalRatio) return value;
      if (value is BigInt) return DecimalRatio.fromBigInt(value);
      if (value is num) return DecimalRatio.fromNum(value);
      if (value is String) return DecimalRatio.parse(value);
    } on ArgumentError {
      return null;
    }
    return null;
  }

  final BigInt numerator;
  final BigInt denominator;

  static final one = DecimalRatio(BigInt.one);

  bool get isInteger => denominator == BigInt.one;

  double toDouble() {
    final value = double.tryParse(toDecimalString());
    if (value == null || !value.isFinite) {
      throw RangeError('Amount cannot be represented as a finite double');
    }
    return value;
  }

  String toDecimalString() {
    var rest = denominator;
    var twos = 0;
    var fives = 0;
    while (rest.remainder(BigInt.from(2)) == BigInt.zero) {
      rest ~/= BigInt.from(2);
      twos++;
    }
    while (rest.remainder(BigInt.from(5)) == BigInt.zero) {
      rest ~/= BigInt.from(5);
      fives++;
    }
    if (rest != BigInt.one) return '$numerator/$denominator';
    final scale = math.max(twos, fives);
    final scaled = numerator * BigInt.from(10).pow(scale) ~/ denominator;
    if (scale == 0) return scaled.toString();
    final digits = scaled.abs().toString().padLeft(scale + 1, '0');
    final split = digits.length - scale;
    final whole = digits.substring(0, split);
    final fraction = digits.substring(split).replaceFirst(RegExp(r'0+$'), '');
    final sign = scaled.isNegative ? '-' : '';
    return fraction.isEmpty ? '$sign$whole' : '$sign$whole.$fraction';
  }

  DecimalRatio operator +(DecimalRatio other) => DecimalRatio(
    numerator * other.denominator + other.numerator * denominator,
    denominator * other.denominator,
  );

  DecimalRatio operator -(DecimalRatio other) => DecimalRatio(
    numerator * other.denominator - other.numerator * denominator,
    denominator * other.denominator,
  );

  DecimalRatio operator *(DecimalRatio other) {
    final leftDivisor = _gcd(numerator.abs(), other.denominator);
    final rightDivisor = _gcd(other.numerator.abs(), denominator);
    return DecimalRatio(
      (numerator ~/ leftDivisor) * (other.numerator ~/ rightDivisor),
      (denominator ~/ rightDivisor) * (other.denominator ~/ leftDivisor),
    );
  }

  DecimalRatio operator /(DecimalRatio other) {
    if (other.numerator == BigInt.zero) {
      throw UnsupportedError('Cannot divide by zero');
    }
    return DecimalRatio(
      numerator * other.denominator,
      denominator * other.numerator,
    );
  }

  DecimalRatio divideBy(DecimalRatio other) => this / other;

  DecimalRatio pow(int exponent) {
    if (exponent == 0) return one;
    if (exponent < 0) {
      return DecimalRatio(denominator, numerator).pow(-exponent);
    }
    return DecimalRatio(numerator.pow(exponent), denominator.pow(exponent));
  }

  /// Handles the fractional purchase-price exponent without raising a large
  /// monetary value through `double`; only the bounded fractional factor uses
  /// `math.pow`.
  static DecimalRatio power(num base, double exponent) {
    if (!exponent.isFinite || exponent < 0) {
      throw ArgumentError.value(exponent, 'exponent');
    }
    final whole = exponent.floor();
    final fraction = exponent - whole;
    var result = DecimalRatio.fromNum(base).pow(whole);
    if (fraction > 0) {
      result *= DecimalRatio.fromNum(math.pow(base, fraction).toDouble());
    }
    return result;
  }

  BigInt toBigInt(AmountRounding rounding) {
    final quotient = numerator ~/ denominator;
    final remainder = numerator.remainder(denominator);
    if (remainder == BigInt.zero) return quotient;
    return switch (rounding) {
      AmountRounding.floor =>
        numerator.isNegative ? quotient - BigInt.one : quotient,
      AmountRounding.ceil =>
        numerator.isNegative ? quotient : quotient + BigInt.one,
      AmountRounding.nearest =>
        remainder.abs() * BigInt.from(2) >= denominator
            ? quotient + (numerator.isNegative ? -BigInt.one : BigInt.one)
            : quotient,
    };
  }

  BigInt apply(BigInt amount, AmountRounding rounding) =>
      (DecimalRatio.fromBigInt(amount) * this).toBigInt(rounding);

  @override
  int compareTo(DecimalRatio other) =>
      (numerator * other.denominator).compareTo(other.numerator * denominator);

  static BigInt _gcd(BigInt left, BigInt right) {
    var a = left;
    var b = right;
    while (b != BigInt.zero) {
      final remainder = a.remainder(b);
      a = b;
      b = remainder;
    }
    return a == BigInt.zero ? BigInt.one : a;
  }
}
