import 'package:cloud_functions/cloud_functions.dart';

/// Boundary around callable Functions so the production provider can be tested
/// without starting Firebase or making network requests.
abstract interface class FocusSessionCallableSource {
  Future<Object?> call(String name, Map<String, Object?> data);
}

class FirebaseFocusSessionCallableSource implements FocusSessionCallableSource {
  FirebaseFocusSessionCallableSource({FirebaseFunctions? functions})
    : _functions =
          functions ?? FirebaseFunctions.instanceFor(region: 'us-central1');

  final FirebaseFunctions _functions;

  @override
  Future<Object?> call(String name, Map<String, Object?> data) async {
    final result = await _functions.httpsCallable(name).call<Object?>(data);
    return result.data;
  }
}
