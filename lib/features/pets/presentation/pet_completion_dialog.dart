import 'package:flutter/material.dart';

import '../../../shared/widgets/dialogs/completion_celebration.dart';
import '../catalog/pet_catalog.dart';

abstract final class PetCompletionDialog {
  static Future<void> show(BuildContext context, PetDefinition pet) {
    final spanish = Localizations.localeOf(context).languageCode == 'es';
    final name = spanish ? pet.nameEs : pet.nameEn;
    return CompletionCelebration.show(
      context,
      name: name,
      image: Image.asset(
        pet.constructionAsset,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
      ),
    );
  }
}
