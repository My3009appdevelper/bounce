import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/widgets/game_icons.dart';
import '../../core/services/auth_service.dart';
import '../../shared/artwork/fruit_palette.dart';
import '../../shared/widgets/buttons/wood_plaque_button.dart';
import '../../shared/widgets/dialogs/bounce_dialog.dart';
import '../../shared/widgets/factory_chrome.dart';
import '../../shared/widgets/wood_plaque.dart';
import '../../shared/widgets/wood_plaque_config.dart';
import '../../shared/widgets/wood_plaque_snackbar.dart';
import '../../shared/widgets/wood_plaque_text_form_field.dart';
import '../home/domain/home_simulation.dart';
import '../materials/domain/home_material.dart';
import '../profile/presentation/google_login_button.dart';
import '../social/social_sync.dart';
import 'friend_home_screen.dart';
import 'friends_repository.dart';

/// Pestaña Amigos: mi código, solicitudes y la lista para visitar.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({
    super.key,
    required this.tabs,
    required this.tabIndex,
    required this.simulation,
    required this.onProgressChanged,
    this.sync,
    this.repository,
    this.signIn = AuthService.continueWithGoogle,
  });

  final TabController tabs;
  final int tabIndex;

  /// Mi casa: ahí caen los materiales de visitas y regalos.
  final HomeSimulation simulation;
  final VoidCallback onProgressChanged;

  /// Avisa cuando hay novedades: con eso se recargan las listas.
  final SocialSync? sync;

  final FriendsRepository? repository;

  /// El mismo ingreso con Google del Perfil.
  final Future<bool> Function() signIn;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  @override
  bool get wantKeepAlive => true;

  late final _repository = widget.repository ?? FriendsRepository();
  StreamSubscription<Object?>? _accountSubscription;
  (int, int, int, int)? _loadedStamp;
  FriendsOverview? _overview;
  Object? _error;
  bool _loading = false;
  bool _acting = false;
  bool _openingGoogle = false;

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String _text(String english, String spanish) => _spanish ? spanish : english;

  bool get _visible =>
      widget.tabs.index == widget.tabIndex && !widget.tabs.indexIsChanging;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.tabs.addListener(_tabChanged);
    _accountSubscription = _repository.accountChanges.listen(
      (_) {
        if (!mounted) return;
        if (!_repository.hasAccount) {
          setState(() => _overview = null);
        } else if (_overview == null) {
          unawaited(_load());
        }
      },
      onError: (Object _) {
        // Cuenta de Google que ya tiene jugador: AuthService entra con ella.
      },
    );
    widget.sync?.addListener(_synced);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.tabs.removeListener(_tabChanged);
    unawaited(_accountSubscription?.cancel());
    widget.sync?.removeListener(_synced);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver de Google (haya entrado o no) el botón vuelve a estar listo.
    if (state != AppLifecycleState.resumed || !_openingGoogle) return;
    setState(() => _openingGoogle = false);
    unawaited(_load());
  }

  Future<void> _signIn() async {
    setState(() => _openingGoogle = true);
    var launched = false;
    try {
      launched = await widget.signIn();
    } catch (error, stackTrace) {
      debugPrint('[FRIENDS][GOOGLE] $error');
      debugPrintStack(stackTrace: stackTrace);
    }
    if (!mounted || launched) return;
    setState(() => _openingGoogle = false);
    WoodPlaqueSnackBar.show(
      context,
      _text(
        'Google could not be opened. Try again.',
        'No se pudo abrir Google. Inténtalo otra vez.',
      ),
      replaceCurrent: true,
    );
  }

  void _tabChanged() {
    if (_visible) unawaited(_load());
  }

  /// Recarga solo si algo de Amigos cambió, o si la última carga falló.
  void _synced() {
    final sync = widget.sync;
    if (!mounted ||
        sync == null ||
        !_visible ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return;
    }
    if (_overview != null &&
        _error == null &&
        sync.summary.friendsStamp == _loadedStamp) {
      return;
    }
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading || !_repository.hasAccount) {
      if (mounted) setState(() {});
      return;
    }
    _loading = true;
    final stamp = widget.sync?.summary.friendsStamp;
    try {
      final overview = await _repository.load();
      if (!mounted) return;
      _loadedStamp = stamp;
      setState(() {
        _overview = overview;
        _error = null;
      });
    } catch (error, stackTrace) {
      debugPrint('[FRIENDS] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) setState(() => _error = error);
    } finally {
      _loading = false;
    }
  }

  /// Hace un cambio en el servidor, avisa el resultado y recarga las listas.
  Future<void> _act(Future<String?> Function() action) async {
    if (_acting) return;
    setState(() => _acting = true);
    String? message;
    try {
      message = await action();
    } catch (error, stackTrace) {
      debugPrint('[FRIENDS] $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) message = friendErrorMessage(error, spanish: _spanish);
    }
    if (!mounted) return;
    if (message != null) {
      WoodPlaqueSnackBar.show(context, message, replaceCurrent: true);
    }
    // Una carga que venía de antes traería las listas viejas.
    while (_loading && mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    await _load();
    // El numerito del menú se pone al día.
    unawaited(widget.sync?.refresh());
    if (mounted) setState(() => _acting = false);
  }

  Future<void> _addByCode() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _FriendCodeDialog(),
    );
    if (code == null || !mounted) return;
    final spanish = _spanish;
    await _act(
      () async => friendRequestMessage(
        await _repository.sendRequest(code),
        spanish: spanish,
      ),
    );
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    WoodPlaqueSnackBar.show(
      context,
      _text('Code copied.', 'Código copiado.'),
      replaceCurrent: true,
    );
  }

  void _visit(FriendPlayer friend) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FriendHomeScreen(
          friend: friend,
          repository: _repository,
          simulation: widget.simulation,
          onProgressChanged: widget.onProgressChanged,
        ),
      ),
    );
  }

  Future<void> _claimGifts() async {
    final spanish = _spanish;
    final simulation = widget.simulation;
    final onProgressChanged = widget.onProgressChanged;
    await _act(() async {
      // El servidor todavía nombra materiales viejos: todo cuenta como diamante.
      var total = 0;
      for (final gift in await _repository.claimGifts()) {
        total += gift.amount;
      }
      if (total == 0) return null;
      simulation.receiveMaterial(HomeMaterial.diamante, total);
      onProgressChanged();
      final name = HomeMaterial.diamante.name(spanish).toLowerCase();
      return spanish
          ? 'Recogiste +$total $name.'
          : 'You collected +$total $name.';
    });
  }

  Future<bool> _confirm(String title, String message, String action) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => BounceAlertDialog(
        maxWidth: 380,
        title: Text(title, textAlign: TextAlign.center),
        content: Text(message, textAlign: TextAlign.center),
        actions: [
          WoodPlaqueDialogButton(
            label: _text('Cancel', 'Cancelar'),
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          WoodPlaqueDialogButton(
            label: action,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    return confirmed == true && mounted;
  }

  Future<void> _manage(FriendPlayer friend) async {
    final remove = _text('Remove', 'Eliminar');
    final block = _text('Block', 'Bloquear');
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => BounceAlertDialog(
        maxWidth: 380,
        title: Text(friend.username, textAlign: TextAlign.center),
        content: Text(
          _text(
            'Blocking also stops new requests from this player.',
            'Bloquear además impide que te vuelva a mandar solicitud.',
          ),
          textAlign: TextAlign.center,
        ),
        actions: [
          WoodPlaqueDialogButton(
            label: remove,
            icon: Icons.person_remove_alt_1_rounded,
            onPressed: () => Navigator.pop(dialogContext, 'remove'),
          ),
          WoodPlaqueDialogButton(
            label: block,
            icon: Icons.block_rounded,
            onPressed: () => Navigator.pop(dialogContext, 'block'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    await _act(() async {
      choice == 'block'
          ? await _repository.block(friend.userId)
          : await _repository.remove(friend.userId);
      return null;
    });
  }

  Future<void> _block(FriendPlayer player) async {
    final confirmed = await _confirm(
      _text('Block ${player.username}?', '¿Bloquear a ${player.username}?'),
      _text(
        'They will not be able to send you requests.',
        'No podrá mandarte solicitudes.',
      ),
      _text('Block', 'Bloquear'),
    );
    if (!confirmed) return;
    await _act(() async {
      await _repository.block(player.userId);
      return null;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FactoryGrass(
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [..._children()],
        ),
      ),
    );
  }

  List<Widget> _children() {
    if (!_repository.hasAccount) {
      return [
        _note(
          _text(
            'Sign in with Google to add friends and visit their Home.',
            'Ingresa con Google para agregar amigos y visitar su Home.',
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: GoogleLoginButton(
            busy: _openingGoogle,
            onPressed: _openingGoogle ? null : _signIn,
          ),
        ),
      ];
    }

    final overview = _overview;
    if (overview == null) {
      if (_error == null) {
        return const [
          SizedBox(height: 80),
          Center(child: CircularProgressIndicator()),
        ];
      }
      return [
        _note(friendErrorMessage(_error!, spanish: _spanish)),
        const SizedBox(height: 12),
        Center(
          child: WoodPlaqueDialogButton(
            label: _text('Retry', 'Reintentar'),
            onPressed: _load,
          ),
        ),
      ];
    }

    return [
      if (overview.gifts.isNotEmpty) ...[
        _title('${_text('Gifts', 'Regalos')} (${overview.gifts.length})'),
        for (final gift in overview.gifts) _giftRow(gift),
        Center(
          child: WoodPlaqueDialogButton(
            label: _text('Collect', 'Recoger'),
            icon: Icons.card_giftcard_rounded,
            onPressed: _acting ? null : _claimGifts,
          ),
        ),
      ],
      _title(_text('Your code', 'Tu código')),
      _codeSign(overview),
      const SizedBox(height: 8),
      Center(
        child: WoodPlaqueDialogButton(
          label: _text('Add with a code', 'Agregar con un código'),
          icon: Icons.person_add_alt_1_rounded,
          onPressed: _acting ? null : _addByCode,
        ),
      ),
      if (overview.incoming.isNotEmpty) ...[
        _title(
          '${_text('Requests', 'Solicitudes')} (${overview.incoming.length})',
        ),
        for (final player in overview.incoming)
          _row(player, [
            _action(
              GameIcon.check,
              _text('Accept', 'Aceptar'),
              () => _act(() async {
                await _repository.respond(player.userId, accept: true);
                return friendRequestMessage((
                  accepted: true,
                  username: player.username,
                ), spanish: _spanish);
              }),
            ),
            _action(
              GameIcon.close,
              _text('Decline', 'Rechazar'),
              () => _act(() async {
                await _repository.respond(player.userId, accept: false);
                return null;
              }),
            ),
            _action(
              Icons.block_rounded,
              _text('Block', 'Bloquear'),
              () => _block(player),
            ),
          ]),
      ],
      _title(
        '${_text('Your friends', 'Tus amigos')} '
        '${overview.friends.length}/${overview.maxFriends}',
      ),
      if (overview.friends.isEmpty)
        _note(
          _text(
            'Share your code to make your first friend.',
            'Comparte tu código para tener tu primer amigo.',
          ),
        ),
      for (final friend in overview.friends)
        _row(friend, [
          _action(
            GameIcon.home,
            _text('Visit', 'Visitar'),
            () => _visit(friend),
          ),
          _action(
            GameIcon.options,
            _text('Remove or block', 'Eliminar o bloquear'),
            () => _manage(friend),
          ),
        ]),
      if (overview.outgoing.isNotEmpty) ...[
        _title(_text('Sent', 'Enviadas')),
        for (final player in overview.outgoing)
          _row(player, [
            _action(
              GameIcon.close,
              _text('Cancel request', 'Cancelar solicitud'),
              () => _act(() async {
                await _repository.remove(player.userId);
                return null;
              }),
            ),
          ]),
      ],
      if (overview.blocked.isNotEmpty) ...[
        _title(_text('Blocked', 'Bloqueados')),
        for (final player in overview.blocked)
          _row(player, [
            _action(
              Icons.lock_open_rounded,
              _text('Unblock', 'Desbloquear'),
              () => _act(() async {
                await _repository.unblock(player.userId);
                return null;
              }),
            ),
          ]),
      ],
    ];
  }

  static const _shadows = [
    Shadow(
      color: FactoryPalette.woodShadow,
      blurRadius: 3,
      offset: Offset(0, 1),
    ),
  ];

  Widget _title(String title) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 6),
    child: Text(
      title,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleLarge?.copyWith(
        color: FactoryPalette.plaqueText,
        fontWeight: FontWeight.w900,
        shadows: _shadows,
      ),
    ),
  );

  Widget _note(String note) => Text(
    note,
    textAlign: TextAlign.center,
    style: const TextStyle(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w700,
      shadows: _shadows,
    ),
  );

  /// Placa larga que ocupa el ancho disponible (hasta 420).
  Widget _sign({required Widget child}) => LayoutBuilder(
    builder: (context, constraints) {
      final width = math.min(420.0, constraints.maxWidth);
      final height = width / 5;
      return WoodPlaque(
        size: WoodPlaqueSize.mega,
        variant: WoodPlaqueConfig.snackbar,
        dimensions: Size(width, height),
        contentInsets: EdgeInsets.symmetric(
          horizontal: width * .08,
          vertical: height * .12,
        ),
        fitChild: false,
        child: child,
      );
    },
  );

  Widget _codeSign(FriendsOverview overview) => _sign(
    child: Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              overview.formattedCode,
              key: const ValueKey('friend-code'),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: FactoryPalette.plaqueText,
                fontWeight: FontWeight.w900,
                letterSpacing: 2,
                shadows: _shadows,
              ),
            ),
          ),
        ),
        _action(
          Icons.copy_rounded,
          _text('Copy code', 'Copiar código'),
          () => _copyCode(overview.formattedCode),
          always: true,
        ),
      ],
    ),
  );

  Widget _giftRow(FriendGift gift) {
    const material = HomeMaterial.diamante;
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      color: FactoryPalette.plaqueText,
      fontWeight: FontWeight.w800,
      shadows: _shadows,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: _sign(
        child: Row(
          children: [
            Expanded(
              child: Text(
                gift.username,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            Text('+${gift.amount}', style: style),
            const SizedBox(width: 6),
            Image.asset(
              material.asset,
              width: 32,
              height: 32,
              semanticLabel: material.name(_spanish),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(FriendPlayer player, List<Widget> actions) => Padding(
    key: ValueKey('friend-${player.userId}'),
    padding: const EdgeInsets.only(bottom: 6),
    child: _sign(
      child: Row(
        children: [
          Expanded(
            child: Text(
              player.username,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: FactoryPalette.plaqueText,
                fontWeight: FontWeight.w800,
                shadows: _shadows,
              ),
            ),
          ),
          ...actions,
        ],
      ),
    ),
  );

  Widget _action(
    Object icon,
    String tooltip,
    VoidCallback onPressed, {
    bool always = false,
  }) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: SizedBox.square(
      dimension: 40,
      child: WoodPlaqueButton(
        tooltip: tooltip,
        onPressed: _acting && !always ? null : onPressed,
        size: WoodPlaqueSize.small,
        variant: WoodPlaqueConfig.communityActionButton,
        dimensions: const Size.square(40),
        child: icon is IconData
            ? Icon(icon, size: 20, color: FactoryPalette.plaqueText)
            : GameIcon(icon as String, size: 28),
      ),
    ),
  );
}

class _FriendCodeDialog extends StatefulWidget {
  const _FriendCodeDialog();

  @override
  State<_FriendCodeDialog> createState() => _FriendCodeDialogState();
}

class _FriendCodeDialogState extends State<_FriendCodeDialog> {
  final _controller = TextEditingController();

  bool get _spanish => Localizations.localeOf(context).languageCode == 'es';
  String get _code =>
      _controller.text.replaceAll(RegExp('[^A-Za-z0-9]'), '').toUpperCase();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_code.length == 8) Navigator.pop(context, _code);
  }

  @override
  Widget build(BuildContext context) => BounceAlertDialog(
    maxWidth: 430,
    scrollable: true,
    title: Text(_spanish ? 'Agregar amigo' : 'Add friend'),
    // El plaque mide 320 px fijos: se escala para caber en pantallas chicas.
    content: FittedBox(
      fit: BoxFit.scaleDown,
      child: WoodPlaqueTextFormField(
        fieldKey: const ValueKey('friend-code-field'),
        controller: _controller,
        textInputAction: TextInputAction.done,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9 -]')),
          LengthLimitingTextInputFormatter(11),
        ],
        style: Theme.of(context).textTheme.titleLarge?.copyWith(
          color: FactoryPalette.plaqueText,
          fontWeight: FontWeight.w800,
          letterSpacing: 2,
        ),
        onChanged: (_) => setState(() {}),
        onEditingComplete: _submit,
        decoration: InputDecoration(
          hintText: 'XXXX-XXXX',
          helperText: _spanish
              ? 'Escribe el código de la otra persona.'
              : 'Type the other player\'s code.',
          helperStyle: const TextStyle(color: FactoryPalette.plaqueMuted),
        ),
      ),
    ),
    actions: [
      WoodPlaqueDialogButton(
        label: _spanish ? 'Enviar solicitud' : 'Send request',
        icon: Icons.person_add_alt_1_rounded,
        onPressed: _code.length == 8 ? _submit : null,
      ),
    ],
  );
}
