import 'package:flutter/material.dart';

/// Un ícono dibujado para el juego, en lugar de los de Material.
class GameIcon extends StatelessWidget {
  const GameIcon(this.asset, {this.size = 24, super.key});

  static const _folder = 'assets/images/materials';
  static const building = '$_folder/edificio.webp';
  static const pets = '$_folder/mascotas.webp';
  static const home = '$_folder/home.webp';
  static const community = '$_folder/comunidad.webp';
  static const friends = '$_folder/amigos.webp';
  static const bloom = '$_folder/florecer.webp';
  static const pixels = '$_folder/pixeles.webp';
  static const speed = '$_folder/velocidad.webp';
  static const up = '$_folder/subir.webp';
  static const down = '$_folder/bajar.webp';
  static const drawer = '$_folder/drawer.webp';
  static const profile = '$_folder/perfil.webp';
  static const spanish = '$_folder/idioma_es.webp';
  static const english = '$_folder/idioma_en.webp';
  static const themeSystem = '$_folder/modo_sistema.webp';
  static const themeLight = '$_folder/modo_claro.webp';
  static const themeDark = '$_folder/modo_oscuro.webp';
  static const check = '$_folder/listo.webp';
  static const save = '$_folder/guardar.webp';
  static const google = '$_folder/google.webp';
  static const undo = '$_folder/revertir_cambios.webp';
  static const land = '$_folder/mejora_terreno.webp';
  static const hide = '$_folder/ocultar.webp';
  static const tabRight = '$_folder/abrir_pestana.webp';
  static const tabLeft = '$_folder/cerrar_pestana.webp';
  static const builder = '$_folder/martillo.webp';
  static const constructions = '$_folder/construcciones.webp';
  static const level = '$_folder/nivel.webp';
  static const settings = '$_folder/configuracion.webp';
  static const options = '$_folder/opciones.webp';
  static const rushHour = '$_folder/hora_punta.webp';
  static const goldRush = '$_folder/fiebre_de_oro.webp';
  static const superProduction = '$_folder/super_produccion.webp';
  static const goldRain = '$_folder/lluvia_de_oro.webp';
  static const fastBuilding = '$_folder/construccion_rapida.webp';
  static const lock = '$_folder/candado.webp';
  static const puzzle = '$_folder/rompecabezas.webp';
  static const star = '$_folder/estrella.webp';
  static const percent = '$_folder/porcentaje.webp';
  static const play = '$_folder/play.webp';
  static const close = '$_folder/cerrar.webp';
  static const customerSale = '$_folder/cliente2_venta.webp';
  static const roomBoost = '$_folder/boost_pixeles_x2.webp';

  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    asset,
    width: size,
    height: size,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.none,
  );
}
