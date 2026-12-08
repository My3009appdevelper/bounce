part 'catalog_data.dart';

class Pigment {
  const Pigment(
    this.name,
    this.label,
    this.englishLabel,
    this.argb,
    this.symbol,
  );

  static const mint = Pigment('mint', 'Menta', 'Mint', 0xff69ead3, 'M');
  static const orange = Pigment('orange', 'Naranja', 'Orange', 0xffffbd75, 'N');
  static const violet = Pigment('violet', 'Violeta', 'Violet', 0xffb79aff, 'V');
  static const pink = Pigment('pink', 'Rosa', 'Pink', 0xffff80ac, 'R');
  static const blue = Pigment('blue', 'Azul', 'Blue', 0xff79baff, 'A');
  static const cherryRed = Pigment(
    'cherryRed',
    'Rojo cereza',
    'Cherry red',
    0xffd83b50,
    'C',
  );
  static const burgundy = Pigment(
    'burgundy',
    'Vino',
    'Burgundy',
    0xff65172f,
    'B',
  );
  static const cherryHighlight = Pigment(
    'cherryHighlight',
    'Rosa claro',
    'Light pink',
    0xffff9d9d,
    'H',
  );

  // Original palette, kept for older drawings and save migrations.
  static const legacy = [
    mint,
    orange,
    violet,
    pink,
    blue,
    cherryRed,
    burgundy,
    cherryHighlight,
  ];

  final String name;
  final String label;
  final String englishLabel;
  final int argb;
  final String symbol;

  String nameIn(bool spanish) => spanish ? label : englishLabel;
}

class PixelArt {
  PixelArt(
    this.id,
    this.title,
    this.englishTitle,
    List<String> rows, {
    this.sides = 3,
    List<Pigment> palette = Pigment.legacy,
  }) : rows = List.unmodifiable(rows),
       _palette = List.unmodifiable(palette);

  Map<Pigment, List<({int x, int y})>> _indexPixels() {
    final symbols = {for (final pigment in _palette) pigment.symbol: pigment};
    final pixels = <Pigment, List<({int x, int y})>>{};
    // Index on first use, preserving row order for the progressive reveal.
    for (var y = 0; y < rows.length; y++) {
      final row = rows[y];
      for (var x = 0; x < row.length; x++) {
        if (row[x] == '.') continue;
        final pigment = symbols[row[x]];
        if (pigment == null) throw FormatException('Unknown pigment in $id');
        pixels.putIfAbsent(pigment, () => []).add((x: x, y: y));
      }
    }
    return Map.unmodifiable({
      for (final pigment in _palette)
        if (pixels[pigment] case final positions?)
          pigment: List<({int x, int y})>.unmodifiable(positions),
    });
  }

  final String id;
  final String title;
  final String englishTitle;
  final int sides;
  String name(bool spanish) => spanish ? title : englishTitle;
  final List<String> rows;
  final List<Pigment> _palette;
  late final int width = rows.fold(
    0,
    (width, row) => row.length > width ? row.length : width,
  );
  late final Map<Pigment, List<({int x, int y})>> pixelsByColor =
      _indexPixels();
  late final Map<Pigment, int> requirements = Map.unmodifiable({
    for (final entry in pixelsByColor.entries) entry.key: entry.value.length,
  });
  late final int pixelCount = requirements.values.fold(
    0,
    (sum, count) => sum + count,
  );
  int get canvasCells => width * rows.length;
  Pigment get mainPigment => _palette.first;

  /// Counts a pigment in the part of the canvas revealed in row order.
  int pigmentInPrefix(Pigment pigment, int cells) {
    final pixels = pixelsByColor[pigment];
    if (pixels == null) return 0;
    var start = 0;
    var end = pixels.length;
    while (start < end) {
      final middle = (start + end) ~/ 2;
      final pixel = pixels[middle];
      if (pixel.y * width + pixel.x < cells) {
        start = middle + 1;
      } else {
        end = middle;
      }
    }
    return start;
  }

  PixelArt _fitCanvas(int targetWidth, int targetHeight) {
    final pixels = pixelsByColor.values.expand((pixels) => pixels);
    final left = pixels.map((p) => p.x).reduce((a, b) => a < b ? a : b);
    final right = pixels.map((p) => p.x).reduce((a, b) => a > b ? a : b);
    final top = pixels.map((p) => p.y).reduce((a, b) => a < b ? a : b);
    final bottom = pixels.map((p) => p.y).reduce((a, b) => a > b ? a : b);
    final sourceWidth = right - left + 1;
    final sourceHeight = bottom - top + 1;
    final widthScale = targetWidth / sourceWidth;
    final heightScale = targetHeight / sourceHeight;
    final scale = widthScale < heightScale ? widthScale : heightScale;
    final drawWidth = (sourceWidth * scale).round();
    final drawHeight = (sourceHeight * scale).round();
    final paddingLeft = (targetWidth - drawWidth) ~/ 2;
    final paddingTop = (targetHeight - drawHeight) ~/ 2;
    return PixelArt(
      id,
      title,
      englishTitle,
      [
        for (var y = 0; y < targetHeight; y++)
          List.generate(targetWidth, (x) {
            final dx = x - paddingLeft;
            final dy = y - paddingTop;
            if (dx < 0 || dx >= drawWidth || dy < 0 || dy >= drawHeight) {
              return '.';
            }
            final sourceY =
                top + ((dy + .5) * sourceHeight / drawHeight).floor();
            final sourceX =
                left + ((dx + .5) * sourceWidth / drawWidth).floor();
            return rows[sourceY][sourceX];
          }).join(),
      ],
      sides: sides,
      palette: _palette,
    );
  }
}

const arenaPalette = [
  Pigment.mint,
  Pigment.orange,
  Pigment.blue,
  Pigment.violet,
  Pigment.pink,
];

final campaignArtwork = List<PixelArt>.unmodifiable(
  _campaignOrder.map(artworkById),
);
final _importedArtworkById = {for (final art in _importedArtwork) art.id: art};
final _lemonCanvas = _importedArtworkById['lemon']!._fitCanvas(36, 26);

PixelArt artworkById(String id) => id == 'lemon'
    ? _lemonCanvas
    : _importedArtworkById[id] ?? (throw StateError('Unknown artwork: $id'));

PixelArt artworkBeforeFullCanvas(PixelArt art) =>
    identical(art, _lemonCanvas) ? _importedArtworkById['lemon']! : art;
