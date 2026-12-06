import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';

import '../data/firestore_backend.dart';
import '../data/pos_backend.dart';
import 'pos_store.dart';

enum SessionStatus {
  /// Checking who is signed in.
  loading,
  signedOut,

  /// Signed in, but the account isn't linked to a restaurant yet.
  needsRestaurant,
  ready,
}

/// Who is signed in and which restaurant's [PosStore] they are using.
abstract class AppSession extends ChangeNotifier {
  SessionStatus get status;
  PosStore? get store;
  String? get restaurantName;
  String? get email;

  Future<void> signIn({required String email, required String password});
  Future<void> signUp({
    required String restaurantName,
    required String email,
    required String password,
  });
  Future<void> createRestaurant(String name);
  Future<void> signOut();
}

/// Makes the [AppSession] available to the widget tree.
class SessionScope extends InheritedNotifier<AppSession> {
  const SessionScope(
      {super.key, required AppSession session, required super.child})
      : super(notifier: session);

  static AppSession of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;
}

/// A signed-in session with in-memory sample data. For tests and demos.
class LocalSession extends AppSession {
  LocalSession({PosBackend? backend})
      : store = PosStore(backend ?? MemoryBackend());

  @override
  final PosStore store;
  @override
  SessionStatus get status => SessionStatus.ready;
  @override
  String get restaurantName => 'Demo Restaurant';
  @override
  String get email => 'demo@example.com';

  @override
  Future<void> signIn(
      {required String email, required String password}) async {}
  @override
  Future<void> signUp({
    required String restaurantName,
    required String email,
    required String password,
  }) async {}
  @override
  Future<void> createRestaurant(String name) async {}
  @override
  Future<void> signOut() async {}
}

/// Firebase Auth for accounts; `users/{uid}` links an account to a restaurant.
class FirebaseSession extends AppSession {
  FirebaseSession({FirebaseAuth? auth, FirebaseFirestore? db})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance {
    _authSub = _auth.authStateChanges().listen(_onUser);
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  late final StreamSubscription<User?> _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _profileSub;

  SessionStatus _status = SessionStatus.loading;
  PosStore? _store;
  String? _restaurantId;
  String? _restaurantName;

  @override
  SessionStatus get status => _status;
  @override
  PosStore? get store => _store;
  @override
  String? get restaurantName => _restaurantName;
  @override
  String? get email => _auth.currentUser?.email;

  void _onUser(User? user) {
    _profileSub?.cancel();
    _profileSub = null;
    _setRestaurant(null, null);
    if (user == null) {
      _status = SessionStatus.signedOut;
      notifyListeners();
      return;
    }
    _status = SessionStatus.loading;
    notifyListeners();
    _profileSub = _db.collection('users').doc(user.uid).snapshots().listen(
      (snap) {
        final data = snap.data();
        final rid = data?['restaurantId'] as String?;
        if (rid == null) {
          // A brand-new account whose restaurant is still being created
          // shows as missing until that write lands.
          if (snap.metadata.isFromCache && !snap.exists) return;
          _setRestaurant(null, null);
          _status = SessionStatus.needsRestaurant;
        } else {
          _setRestaurant(rid, data?['restaurantName'] as String?);
          _status = SessionStatus.ready;
        }
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Profile listen error: $e');
        _status = SessionStatus.needsRestaurant;
        notifyListeners();
      },
    );
  }

  void _setRestaurant(String? id, String? name) {
    _restaurantName = name;
    if (id == _restaurantId) return;
    _store?.dispose();
    _restaurantId = id;
    _store = id == null ? null : PosStore(FirestoreBackend(_db, id));
  }

  @override
  Future<void> signIn({required String email, required String password}) =>
      _auth.signInWithEmailAndPassword(email: email.trim(), password: password);

  @override
  Future<void> signUp({
    required String restaurantName,
    required String email,
    required String password,
  }) async {
    await _auth.createUserWithEmailAndPassword(
        email: email.trim(), password: password);
    await createRestaurant(restaurantName);
  }

  /// Creates a restaurant owned by the signed-in user, with a starter menu
  /// and tables, and links the account to it.
  @override
  Future<void> createRestaurant(String name) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('Not signed in');
    final restaurant = _db.collection('restaurants').doc();
    final batch = _db.batch()
      ..set(restaurant, {
        'name': name.trim(),
        'ownerUid': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    FirestoreBackend.seedRestaurant(batch, restaurant);
    batch.set(_db.collection('users').doc(user.uid), {
      'restaurantId': restaurant.id,
      'restaurantName': name.trim(),
      'role': 'owner',
      'email': user.email,
    });
    await batch.commit();
  }

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  void dispose() {
    _authSub.cancel();
    _profileSub?.cancel();
    _store?.dispose();
    super.dispose();
  }
}
