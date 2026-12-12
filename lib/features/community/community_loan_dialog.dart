import 'package:flutter/material.dart';

import '../../home_simulation.dart';
import '../../home_bounces.dart';
import '../../artwork_panel.dart';
import '../../factory_chrome.dart';
import '../../fruit_palette.dart';
import 'community_inventory.dart';

Future<void> showCommunityLoanDialog(
  BuildContext context,
  CommunityInventory inventory,
  String room,
) async {
  final es = Localizations.localeOf(context).languageCode == 'es';

  String t(String en, String sp) => es ? sp : en;

  const maxBalls = 1000;

  final groups = <(String, int), List<HomeSpecialBall>>{};

  for (final b in inventory.home.availableBalls()) {
    (groups[(b.art.id, b.level)] ??= []).add(b);
  }

  final entries = groups.entries.toList();

  final totalAvailable = entries.fold<int>(
    0,
    (sum, entry) => sum + entry.value.length,
  );

  final selectionLimit = totalAvailable > maxBalls ? maxBalls : totalAvailable;

  final selected = <(String, int), int>{};
  final reservation = inventory.reservation;

  var busy = false;
  String? error;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, update) {
          final count = selected.values.fold<int>(0, (a, b) => a + b);

          final pending = reservation != null && reservation['loan_id'] == null;

          final allSelected = selectionLimit > 0 && count == selectionLimit;

          const style = TextStyle(
            color: FactoryPalette.plaqueText,
            fontWeight: FontWeight.w800,
          );

          // Botones de madera reutilizables.
          Widget button(
            String label,
            VoidCallback? action, {
            double width = 170,
            bool square = false,
            double? fontSize,
          }) {
            return SizedBox(
              width: width,
              child: Opacity(
                opacity: action == null ? .45 : 1,
                child: InkWell(
                  onTap: action,
                  child: WoodPlaque(
                    square: square,
                    child: Text(
                      label,
                      style: style.copyWith(
                        fontSize: fontSize ?? (square ? 22 : 16),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          // Seleccionar o deseleccionar todas las bolas.
          void toggleAll() {
            if (busy) return;

            update(() {
              selected.clear();

              if (allSelected) return;

              var remaining = maxBalls;

              for (final entry in entries) {
                if (remaining <= 0) break;

                final available = entry.value.length;

                final quantity = available > remaining ? remaining : available;

                selected[entry.key] = quantity;
                remaining -= quantity;
              }
            });
          }

          // Seleccionar todas las bolas de un emblema.
          void toggleGroup((String, int) key, int available) {
            if (busy) return;

            final current = selected[key] ?? 0;

            update(() {
              if (current == available) {
                selected.remove(key);
                return;
              }

              final remaining = maxBalls - count + current;

              final quantity = available > remaining ? remaining : available;

              if (quantity > 0) {
                selected[key] = quantity;
              } else {
                selected.remove(key);
              }
            });
          }

          // Confirmar préstamo o recuperar bolas.
          Future<void> run() async {
            if (busy) return;

            update(() {
              busy = true;
              error = null;
            });

            try {
              if (reservation != null) {
                if (pending) {
                  await inventory.reconcile(retryPending: true);
                } else {
                  await inventory.recover();
                }
              } else {
                await inventory.start(room, [
                  for (final e in selected.entries)
                    if (e.value > 0)
                      {
                        'fruit_id': e.key.$1,
                        'level': e.key.$2,
                        'quantity': e.value,
                      },
                ], 24);
              }

              if (ctx.mounted) {
                Navigator.pop(ctx);
              }
            } catch (e) {
              if (ctx.mounted) {
                update(() {
                  busy = false;
                  error = e.toString();
                });
              }
            }
          }

          // Grid de cinco emblemas por fila.
          Widget buildBallGrid() {
            return LayoutBuilder(
              builder: (context, constraints) {
                const columns = 5;
                const spacing = 3.0;

                final cellWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;

                final emblemSize = cellWidth * .64;
                final controlsWidth = cellWidth * .36;
                final controlSize = controlsWidth * .94;

                final cellHeight = emblemSize + 22;

                return GridView.builder(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: entries.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: cellHeight,
                    crossAxisSpacing: spacing,
                    mainAxisSpacing: 10,
                  ),
                  itemBuilder: (context, index) {
                    final entry = entries[index];

                    final key = entry.key;
                    final available = entry.value.length;
                    final q = selected[key] ?? 0;

                    final groupSelected = q == available;

                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        // Emblema y nivel.
                        SizedBox(
                          width: emblemSize,
                          height: emblemSize + 16,
                          child: InkWell(
                            onTap: busy
                                ? null
                                : () => toggleGroup(key, available),
                            borderRadius: BorderRadius.circular(emblemSize / 2),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  right: 0,
                                  height: emblemSize,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      boxShadow: groupSelected
                                          ? [
                                              BoxShadow(
                                                color: FactoryPalette.plaqueText
                                                    .withValues(alpha: .65),
                                                blurRadius: 5,
                                                spreadRadius: 1,
                                              ),
                                            ]
                                          : const [],
                                    ),
                                    child: SpecialFruitBall(
                                      entry.value.first.art,
                                    ),
                                  ),
                                ),

                                // Chip de nivel.
                                Positioned(
                                  bottom: 0,
                                  left: 0,
                                  right: 0,
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: FactoryPalette.woodShadow,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          'Lv ${key.$2}',
                                          style: style.copyWith(fontSize: 9),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Controles verticales.
                        SizedBox(
                          width: controlsWidth,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Agregar una bola.
                              button(
                                '+',
                                busy || q >= available || count >= maxBalls
                                    ? null
                                    : () => update(() {
                                        selected[key] = q + 1;
                                      }),
                                width: controlSize,
                                square: true,
                                fontSize: 20,
                              ),

                              // Cantidad seleccionada.
                              SizedBox(
                                width: controlsWidth,
                                height: 13,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    '$q/$available',
                                    style: style.copyWith(fontSize: 10),
                                  ),
                                ),
                              ),

                              // Quitar una bola.
                              button(
                                '−',
                                busy || q == 0
                                    ? null
                                    : () => update(() {
                                        if (q == 1) {
                                          selected.remove(key);
                                        } else {
                                          selected[key] = q - 1;
                                        }
                                      }),
                                width: controlSize,
                                square: true,
                                fontSize: 20,
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          }

          return PopScope(
            canPop: !busy,
            child: Dialog(
              backgroundColor: Colors.transparent,
              elevation: 0,
              insetPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 16,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: FactoryGrass(
                  shaded: false,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Stack(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 34, 8, 12),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Título.
                                SizedBox(
                                  width: 220,
                                  child: WoodPlaque(
                                    child: Text(
                                      reservation == null
                                          ? t('Add balls', 'Agregar bolas')
                                          : pending
                                          ? t(
                                              'Confirm loan',
                                              'Confirmar préstamo',
                                            )
                                          : t(
                                              'Return balls',
                                              'Recuperar bolas',
                                            ),
                                      style: style.copyWith(fontSize: 20),
                                    ),
                                  ),
                                ),

                                // Recuperación o confirmación.
                                if (reservation != null)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Text(
                                      pending
                                          ? t(
                                              'Retry the pending loan confirmation?',
                                              '¿Reintentar la confirmación del préstamo pendiente?',
                                            )
                                          : t(
                                              'Return your special balls to Home?',
                                              '¿Regresar tus bolas especiales al Hogar?',
                                            ),
                                      textAlign: TextAlign.center,
                                      style: style,
                                    ),
                                  )
                                else ...[
                                  if (groups.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Text(
                                        t(
                                          'No special balls available',
                                          'No hay bolas especiales disponibles',
                                        ),
                                        textAlign: TextAlign.center,
                                        style: style,
                                      ),
                                    )
                                  else ...[
                                    // Selección global.
                                    button(
                                      allSelected
                                          ? t(
                                              'Deselect all',
                                              'Deseleccionar todas',
                                            )
                                          : t(
                                              'Select all',
                                              'Seleccionar todas',
                                            ),
                                      busy ? null : toggleAll,
                                      width: 190,
                                      fontSize: 14,
                                    ),

                                    const SizedBox(height: 2),

                                    // Contador global.
                                    Text(
                                      t(
                                        '$count / $totalAvailable selected',
                                        '$count / $totalAvailable seleccionadas',
                                      ),
                                      textAlign: TextAlign.center,
                                      style: style.copyWith(fontSize: 12),
                                    ),

                                    const SizedBox(height: 12),

                                    // Inventario de bolas.
                                    buildBallGrid(),

                                    const SizedBox(height: 8),
                                  ],
                                ],

                                // Mensaje de error.
                                if (error != null)
                                  Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Text(
                                      error!,
                                      textAlign: TextAlign.center,
                                      style: style,
                                    ),
                                  ),

                                // Confirmación.
                                button(
                                  busy
                                      ? t('Please wait', 'Espera')
                                      : reservation == null
                                      ? t('Add', 'Agregar')
                                      : pending
                                      ? t('Retry', 'Reintentar')
                                      : t('Confirm', 'Confirmar'),
                                  busy || (reservation == null && count == 0)
                                      ? null
                                      : run,
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Botón de cierre.
                        Positioned(
                          top: 8,
                          right: 8,
                          child: button(
                            '×',
                            busy ? null : () => Navigator.pop(ctx),
                            width: 40,
                            square: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
}
