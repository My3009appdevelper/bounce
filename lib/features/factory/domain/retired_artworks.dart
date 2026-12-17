/// Productos que se cambiaron por otro. Lo que una partida tenía del viejo
/// pasa al nuevo. Estos ids no se vuelven a usar: cuando entre el piso de
/// Cereales, su trigo y su maíz llevarán otros.
const retiredArtworks = {'wheat': 'garlic', 'corn': 'beet'};

/// [value] (una partida guardada) con los ids viejos cambiados.
Object? renameRetiredArtworks(Object? value) => switch (value) {
  final String text => retiredArtworks[text] ?? text,
  final List<dynamic> list => [
    for (final item in list) renameRetiredArtworks(item),
  ],
  final Map<dynamic, dynamic> map => <String, dynamic>{
    for (final entry in map.entries)
      renameRetiredArtworks(entry.key) as String: renameRetiredArtworks(
        entry.value,
      ),
  },
  _ => value,
};
