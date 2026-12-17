import 'dart:math' as math;

/// El escenario de Rebote como datos: camino, marcos, objetos y casa. Lo arma
/// el Editor Defense y se guarda en JSON. Sin Flutter ni Flame.
///
/// El camino va por casillas y cada cosa dice en qué etapa aparece. La entrada
/// está fija abajo a la derecha y el terreno se destapa hacia arriba y hacia la
/// izquierda: en cada etapa el camino se alarga y la casa se va más lejos.

/// Un marco de madera donde rebotan las bolas.
class ReboteFrame {
  const ReboteFrame(this.id, this.width, this.height, {this.round = false});

  /// Nombre del dibujo en `assets/images/defense/`.
  final String id;

  /// Lo que mide en el terreno (la mitad de los píxeles de su madera).
  final double width, height;
  final bool round;

  String get asset => 'assets/images/defense/$id.webp';
}

const reboteFrames = [
  ReboteFrame('marco_madera_delgado', 112, 90),
  ReboteFrame('cuadrado_128', 60, 60),
  ReboteFrame('cuadrado_256', 124, 124),
  ReboteFrame('cuadrado_512', 252, 252),
  ReboteFrame('rectangular_256x128', 124, 60),
  ReboteFrame('rectangular_128x256', 60, 124),
  ReboteFrame('rectangular_384x256', 188, 124),
  ReboteFrame('rectangular_512x256', 252, 124),
  ReboteFrame('rectangular_256x512', 124, 252),
  ReboteFrame('circular_128', 60, 60, round: true),
  ReboteFrame('circular_256', 124, 124, round: true),
  ReboteFrame('circular_512', 252, 252, round: true),
];

ReboteFrame reboteFrame(String id) => reboteFrames.firstWhere(
  (frame) => frame.id == id,
  orElse: () => reboteFrames.first,
);

/// Una casilla del camino.
class RebotePathCell {
  const RebotePathCell(this.col, this.row, [this.stage = 1]);

  final int col, row, stage;

  bool at(int col, int row) => this.col == col && this.row == row;
}

class ReboteZone {
  const ReboteZone(this.frame, this.x, this.y, [this.stage = 1]);

  final String frame;

  /// Centro del marco.
  final double x, y;
  final int stage;

  ReboteFrame get shape => reboteFrame(frame);

  bool contains(double px, double py) {
    final dx = px - x, dy = py - y;
    if (shape.round) {
      return math.sqrt(dx * dx + dy * dy) <= shape.width / 2;
    }
    return dx.abs() <= shape.width / 2 && dy.abs() <= shape.height / 2;
  }

  ReboteZone moved(double x, double y) => ReboteZone(frame, x, y, stage);
}

/// Un adorno: su dibujo, su centro y qué tan alto se ve.
class ReboteObject {
  const ReboteObject(this.image, this.x, this.y, this.height, [this.stage = 1]);

  final String image;
  final double x, y, height;
  final int stage;

  ReboteObject copyWith({double? x, double? y, double? height}) => ReboteObject(
    image,
    x ?? this.x,
    y ?? this.y,
    height ?? this.height,
    stage,
  );
}

class ReboteScenario {
  ReboteScenario({
    required this.ground,
    required this.house,
    this.path = const [],
    List<ReboteZone> zones = const [],
    this.objects = const [],
  }) // Por etapa, para que al crecer no cambie el orden de las que ya están.
  : zones = [
         for (var stage = 1; stage <= stages; stage++)
           for (final zone in zones)
             if (zone.stage == stage) zone,
       ];

  static const stages = 6;

  /// Lado de una casilla del camino.
  static const cell = 60.0;

  /// Grosor de la madera de los marcos.
  static const border = 6.0;

  final String ground;

  /// Dibujo de mi casa, al final del camino de la etapa abierta.
  final String house;

  /// De la entrada a la casa.
  final List<RebotePathCell> path;
  final List<ReboteZone> zones;
  final List<ReboteObject> objects;

  /// Orilla derecha y de abajo, en casillas: no cambian al crecer.
  static const maxCol = 1, maxRow = -1;

  /// Primera columna y primera fila de cada etapa. Suma cuatro filas por etapa
  /// y cuatro columnas cada dos, para que lo destapado siga siendo vertical
  /// como el teléfono.
  static int minCol(int stage) => -(5 + 4 * (stage ~/ 2));
  static int minRow(int stage) => -(4 * stage + 5);

  /// Esquina de arriba a la izquierda del terreno en esa etapa.
  static (double, double) originOf(int stage) =>
      ((minCol(stage) - .5) * cell, (minRow(stage) - .5) * cell);

  /// Ancho y alto del terreno en esa etapa.
  static (double, double) sizeOf(int stage) => (
    (maxCol - minCol(stage) + 1) * cell,
    (maxRow - minRow(stage) + 1) * cell,
  );

  static (double, double) centerOf(int col, int row) =>
      (col * cell, row * cell);

  static (int, int) cellAt(double x, double y) =>
      ((x / cell).round(), (y / cell).round());

  /// La última etapa que agrega camino o marcos.
  int get lastStage => [
    1,
    for (final step in path) step.stage,
    for (final zone in zones) zone.stage,
  ].reduce(math.max);

  List<RebotePathCell> pathAt(int stage) => [
    for (final step in path)
      if (step.stage <= stage) step,
  ];

  List<ReboteZone> zonesAt(int stage) => [
    for (final zone in zones)
      if (zone.stage <= stage) zone,
  ];

  /// Hacia dónde sale del terreno la entrada, si está en la orilla.
  (int, int)? entranceExit(int stage) {
    final steps = pathAt(stage);
    if (steps.isEmpty) return null;
    final entrance = steps.first;
    if (entrance.row >= maxRow) return (0, 1);
    if (entrance.row <= minRow(stage)) return (0, -1);
    if (entrance.col <= minCol(stage)) return (-1, 0);
    if (entrance.col >= maxCol) return (1, 0);
    return null;
  }

  /// Los puntos que recorren las mascotas, de la entrada a la casa. Si la
  /// entrada está en la orilla, aparecen desde una casilla más afuera.
  List<(double, double)> route(int stage) {
    final steps = pathAt(stage);
    final exit = entranceExit(stage);
    return [
      if (exit != null)
        centerOf(steps.first.col + exit.$1, steps.first.row + exit.$2),
      for (final step in steps) centerOf(step.col, step.row),
    ];
  }

  /// Qué pieza de camino va en cada casilla: 1 arriba, 2 derecha, 4 abajo y
  /// 8 izquierda, según con quién se conecta.
  Map<(int, int), int> tiles(int stage) {
    final steps = pathAt(stage);
    final masks = <(int, int), int>{
      for (final step in steps) (step.col, step.row): 0,
    };
    void link(int col, int row, int dx, int dy) {
      final bit = dy < 0
          ? 1
          : dx > 0
          ? 2
          : dy > 0
          ? 4
          : 8;
      masks[(col, row)] = (masks[(col, row)] ?? 0) | bit;
    }

    for (var i = 1; i < steps.length; i++) {
      final a = steps[i - 1], b = steps[i];
      link(a.col, a.row, b.col - a.col, b.row - a.row);
      link(b.col, b.row, a.col - b.col, a.row - b.row);
    }
    if (entranceExit(stage) case (final dx, final dy)) {
      link(steps.first.col, steps.first.row, dx, dy);
    }
    return masks;
  }

  /// Lo que falta para poder jugarlo, o `null` si está completo.
  String? get problem {
    if (pathAt(1).length < 2) return 'path';
    if (zonesAt(1).isEmpty) return 'zones';
    return null;
  }

  ReboteScenario copyWith({
    String? ground,
    String? house,
    List<RebotePathCell>? path,
    List<ReboteZone>? zones,
    List<ReboteObject>? objects,
  }) => ReboteScenario(
    ground: ground ?? this.ground,
    house: house ?? this.house,
    path: path ?? this.path,
    zones: zones ?? this.zones,
    objects: objects ?? this.objects,
  );

  Map<String, dynamic> toJson() => {
    'schema_version': 1,
    'ground': ground,
    'house': house,
    'path': [
      for (final step in path) [step.col, step.row, step.stage],
    ],
    'zones': [
      for (final zone in zones)
        {'frame': zone.frame, 'x': zone.x, 'y': zone.y, 'stage': zone.stage},
    ],
    'objects': [
      for (final object in objects)
        {
          'image': object.image,
          'x': object.x,
          'y': object.y,
          'height': object.height,
          'stage': object.stage,
        },
    ],
  };

  factory ReboteScenario.fromJson(Map<String, dynamic> json) {
    if (json['schema_version'] != 1) {
      throw const FormatException('Unsupported Rebote scenario version');
    }
    double number(Object? value) => (value as num).toDouble();
    return ReboteScenario(
      ground: json['ground'] as String,
      house: json['house'] as String,
      path: [
        for (final step in json['path'] as List)
          RebotePathCell(
            (step as List)[0] as int,
            step[1] as int,
            step[2] as int,
          ),
      ],
      zones: [
        for (final zone in json['zones'] as List)
          ReboteZone(
            (zone as Map)['frame'] as String,
            number(zone['x']),
            number(zone['y']),
            zone['stage'] as int,
          ),
      ],
      objects: [
        for (final object in json['objects'] as List)
          ReboteObject(
            (object as Map)['image'] as String,
            number(object['x']),
            number(object['y']),
            number(object['height']),
            object['stage'] as int,
          ),
      ],
    );
  }

  /// El escenario de fábrica. La entrada está abajo a la derecha y la primera
  /// etapa son zigzags cortos que acaban en mi casa. Cada etapa sigue desde
  /// donde estaba la casa y la deja otra vez arriba a la izquierda: las pares
  /// bajan y suben por una vuelta nueva a la izquierda, y las impares solo
  /// suman dos vueltas arriba.
  factory ReboteScenario.classic() {
    // Esquinas del tramo que agrega cada etapa, en casillas, desde donde estaba
    // la casa (la primera, desde la entrada).
    List<(int, int)> corners(int stage) {
      if (stage == 1) {
        return const [
          (1, -2),
          (-4, -2),
          (-4, -4),
          (0, -4),
          (0, -6),
          (-4, -6),
          (-4, -8),
        ];
      }
      final col = minCol(stage - 1) + 1, row = -4 * stage;
      // Las dos filas nuevas de arriba.
      final lower = -(4 * stage + 2), upper = -(4 * stage + 4);
      return [
        (col, row),
        if (stage.isEven) ...[
          (col - 2, row),
          (col - 2, maxRow),
          (col - 4, maxRow),
          (col - 4, lower),
        ] else
          (col, lower),
        (0, lower),
        (0, upper),
        (minCol(stage) + 1, upper),
      ];
    }

    List<RebotePathCell> walk(List<(int, int)> corners, int stage) {
      var (col, row) = corners.first;
      final cells = [RebotePathCell(col, row, stage)];
      for (final (toCol, toRow) in corners.skip(1)) {
        while (col != toCol || row != toRow) {
          col += (toCol - col).sign;
          row += (toRow - row).sign;
          cells.add(RebotePathCell(col, row, stage));
        }
      }
      return cells;
    }

    final path = <RebotePathCell>[];
    for (var stage = 1; stage <= stages; stage++) {
      final cells = walk(corners(stage), stage);
      // La primera casilla del tramo es donde estaba la casa.
      path.addAll(stage == 1 ? cells : cells.skip(1));
    }

    const frame = 'marco_madera_delgado';
    const trees = 'assets/images/hogar/arboles';
    const rock = 'assets/images/hogar/rocas/rock_small_01.webp';
    const bigRock = 'assets/images/hogar/rocas/rock_medium_02.webp';
    const lantern = 'assets/images/hogar/linternas/lantern_small_01.webp';
    ReboteZone at(int col, int row, [int stage = 1]) =>
        ReboteZone(frame, col * cell, row * cell, stage);
    ReboteObject object(
      String image,
      int col,
      int row,
      double height, [
      int stage = 1,
    ]) => ReboteObject(image, col * cell, row * cell, height, stage);

    // Los dos marcos que van en la vuelta de la izquierda o, si la etapa solo
    // suma filas, más allá en ellas.
    List<ReboteZone> frames(int stage) {
      final col = minCol(stage - 1) + 1;
      final lower = -(4 * stage + 2), upper = -(4 * stage + 4);
      return [
        if (stage.isEven) ...[
          at(col - 2, -3, stage),
          at(col - 4, -6, stage),
        ] else ...[
          at(col + 2, lower, stage),
          at(col + 3, upper, stage),
        ],
        at(-2, lower, stage),
        at(-2, upper, stage),
      ];
    }

    return ReboteScenario(
      ground: 'assets/images/edificio/suelos/cesped-fruteria.webp',
      house: 'assets/images/hogar/casas/wooden-house1.webp',
      path: path,
      zones: [
        for (final row in const [-2, -4, -6])
          for (final col in const [-3, -1]) at(col, row),
        for (var stage = 2; stage <= stages; stage++) ...frames(stage),
      ],
      objects: [
        object('$trees/apple-tree1.webp', -2, -8, 60),
        object('$trees/oak_tree1.webp', 0, -8, 60),
        object(rock, -1, -8, 28),
        object(lantern, 1, -3, 36),
        object('$trees/pine-tree1.webp', 1, -5, 52),
        object(bigRock, -5, -1, 34),
        object(lantern, -5, -5, 36),
        for (var stage = 2; stage <= stages; stage++) ...[
          object('$trees/oak_tree1.webp', 1, -4 * stage - 1, 60, stage),
          object('$trees/pine-tree1.webp', 1, -4 * stage - 3, 52, stage),
          if (stage.isEven) ...[
            object('$trees/apple-tree1.webp', minCol(stage), -8, 60, stage),
            object('$trees/pine-tree1.webp', minCol(stage), -10, 52, stage),
          ],
        ],
      ],
    );
  }

  // ---- Edición del camino. ----

  /// Se puede dibujar en [stage] mientras no haya camino de etapas siguientes.
  bool canDrawPath(int stage) => path.every((step) => step.stage <= stage);

  /// Alarga el camino hasta la casilla (col, row), casilla por casilla, desde
  /// la entrada o desde la casa. Regresar sobre lo recién dibujado lo borra.
  ReboteScenario extendPath(
    int stage,
    int col,
    int row, {
    required bool fromEntrance,
  }) {
    final steps = [...path];
    var end = fromEntrance ? steps.first : steps.last;
    var (atCol, atRow) = (end.col, end.row);
    while (atCol != col || atRow != row) {
      if (atCol != col) {
        atCol += (col - atCol).sign;
      } else {
        atRow += (row - atRow).sign;
      }
      final last = fromEntrance ? 0 : steps.length - 1;
      final before = fromEntrance ? 1 : steps.length - 2;
      if (steps.length > 1 &&
          steps[before].at(atCol, atRow) &&
          steps[last].stage == stage) {
        steps.removeAt(last);
        continue;
      }
      final step = RebotePathCell(atCol, atRow, stage);
      fromEntrance ? steps.insert(0, step) : steps.add(step);
    }
    return copyWith(path: steps);
  }

  /// Borra el camino de [stage] y de las etapas siguientes.
  ReboteScenario clearPath(int stage) => copyWith(
    path: [
      for (final step in path)
        if (step.stage < stage) step,
    ],
  );
}
