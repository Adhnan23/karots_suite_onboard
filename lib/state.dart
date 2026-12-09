import 'package:flutter/widgets.dart';

import 'data/db.dart';
import 'data/models.dart';
import 'flavor.dart';
import 'settings/secrets.dart';
import 'shelf/account.dart';
import 'settings/secure.dart';
import 'suite/client.dart';
import 'sync/auto_pull.dart';
import 'sync/team.dart';
import 'sync/pull.dart';
import 'sync/push.dart';
import 'theme/mode.dart';

/// What every screen reaches: the database, the secret store, and the signed-in
/// session per shop.
const teamKeyName = 'team_key', deviceIdName = 'device_id';

class AppState extends ChangeNotifier {
  AppState(this.db, this.store, [ModeController? mode]) : mode = mode ?? ModeController(store);
  final Db db;
  final KeyStore store;

  /// Light, dark or the device's; the page heads carry the switch.
  final ModeController mode;
  final _sessions = <String, SuiteClient>{};

  /// The team sync, while this device is in a team (null otherwise).
  TeamSync? team;

  /// Joins or makes a team with this key (null leaves it) and starts syncing.
  Future<void> setTeam(String? key) async {
    await team?.stop();
    team = null;
    db.onWrite = null;
    if (key == null || key.trim().isEmpty) {
      await store.write(teamKeyName, '');
    } else {
      await store.write(teamKeyName, key.trim().toUpperCase());
      var device = await store.read(deviceIdName) ?? '';
      if (device.isEmpty) {
        device = newUid();
        await store.write(deviceIdName, device);
      }
      final t = TeamSync(db, key: key, device: device)..addListener(notifyListeners);
      await t.start();
      team = t;
      db.onWrite = t.soon;
    }
    notifyListeners();
  }

  /// At unlock: back in the team this device was in.
  Future<void> resumeTeam() async {
    final key = await store.read(teamKeyName) ?? '';
    if (key.isNotEmpty) {
      try {
        await setTeam(key);
      } catch (_) {
        // the port may be taken; the Team page shows it isn't running
      }
    }
  }

  final _pullers = <String, AutoPuller>{};

  /// The shop's background pull while connected (null when not connected).
  AutoPuller? puller(Shop s) => _pullers[s.uid];

  /// Something was pushed to the shop: pull now, so the lists show it and the
  /// team's changes come along.
  void pushed(Shop s) => _pullers[s.uid]?.kick();

  SuiteClient? session(Shop s) => _sessions[s.uid];

  /// Tests: a shop counts as connected through this client (no sign-in, no pull).
  @visibleForTesting
  void useSession(Shop s, SuiteClient c) {
    _sessions[s.uid] = c;
    notifyListeners();
  }

  /// The one copy of a connected shop that its background pull keeps fresh; pages
  /// opened for it use this, so a save never puts back an older copy.
  Shop live(Shop s) => _live[s.uid] ?? s;
  final _live = <String, Shop>{};
  bool connected(Shop s) => _sessions.containsKey(s.uid);

  /// Signs in as the system user; fills the shop's install id the first time.
  Future<SuiteClient> connect(Shop s) async {
    final c = SuiteClient(s.address)..place = s.place;
    final info = await c.loginInfo();
    if (s.installId.isEmpty || s.installId != info.installId) {
      s.installId = info.installId;
      await db.saveShop(s);
    }
    final secret = await Secrets(store).forShop(s);
    try {
      await c.signIn(secret, s.installId);
    } on SuiteError catch (e) {
      if (secret.isEmpty && e.status == 401) throw SuiteError(401, e.code, 'Add your support secret first: the key icon on Shops');
      rethrow;
    }
    _sessions[s.uid] = c;
    _live[s.uid] = s;
    _pullers.remove(s.uid)?.stop();
    // Work saved while out of reach goes first, then the pull brings the shop back.
    late final AutoPuller p;
    p = AutoPuller(() async {
      p.step.value = (text: 'Sending saved work', part: null);
      await flushPending(db, c, s);
      await pull(db, c, s, step: p.step);
    });
    _pullers[s.uid] = p
      ..addListener(notifyListeners)
      ..start();
    notifyListeners();
    return c;
  }

  /// Karots Shelf: the person signed in on this phone, and their PIN while the
  /// app is unlocked (memory only), to sign in again when the shop's session ends.
  ShelfAccount? person;
  String? personPin;

  /// Shop settings (turning on Stock-take): Onboard always; in Shelf only an
  /// admin or manager (a cashier's Shelf routes don't reach settings).
  bool get mayChangeSettings => !isShelf || person?.role == 'admin' || person?.role == 'manager';

  /// The person whose sign-in sends the queue ('' in Onboard).
  String get who => isShelf ? person?.phone ?? '' : '';

  /// Karots Shelf: why the shop refused the sign-in at unlock ('' = none).
  String connectProblem = '';

  /// Karots Shelf: this phone's own id, and what locks the app now.
  String shelfDevice = '';
  VoidCallback? lockNow;

  /// Karots Shelf: connects to the one shop as the person. Their queue goes up
  /// first, then the pull; a session that ran out signs in again once.
  Future<SuiteClient> connectPerson(Shop s) async {
    final who = person!, pin = personPin!;
    final c = SuiteClient(s.address, app: 'shelf', device: shelfDevice)..place = s.place;
    await c.signInPerson(who.phone, pin);
    _sessions[s.uid] = c;
    _live[s.uid] = s;
    _pullers.remove(s.uid)?.stop();
    late final AutoPuller p;
    Future<void> work() async {
      p.step.value = (text: 'Sending saved work', part: null);
      await flushPending(db, c, s, who: who.phone);
      await pull(db, c, s, step: p.step);
    }

    p = AutoPuller(() async {
      try {
        await work();
      } on SuiteError catch (e) {
        if (e.status != 401 || personPin == null) rethrow;
        await c.signInPerson(who.phone, personPin!);
        await work();
      }
    });
    _pullers[s.uid] = p
      ..addListener(notifyListeners)
      ..start();
    notifyListeners();
    return c;
  }

  void disconnect(Shop s) {
    _sessions.remove(s.uid);
    _live.remove(s.uid);
    _pullers.remove(s.uid)?.stop();
    notifyListeners();
  }

  void changed() => notifyListeners();
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);
  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOrThrow<AppScope>().notifier!;
}

extension on BuildContext {
  T dependOnInheritedWidgetOrThrow<T extends InheritedWidget>() => dependOnInheritedWidgetOfExactType<T>()!;
}
