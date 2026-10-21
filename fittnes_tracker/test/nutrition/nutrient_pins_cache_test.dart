import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ForgeForm/core/network/api_client.dart';
import 'package:ForgeForm/core/nutrition/nutrient_pins_api.dart';

/// The Food tab shows the pins an account last saw while the request is in
/// flight, so what is remembered must belong to that account alone.
class _FakeClient extends ApiClient {
  _FakeClient() : super(baseUrl: 'http://localhost');

  List<String> served = ['fiber', 'sodium'];

  @override
  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async => Response(
    requestOptions: RequestOptions(path: path),
    data: served,
  );

  @override
  Future<Response> put(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async => Response(requestOptions: RequestOptions(path: path));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a fetch is remembered for that account only', () async {
    final api = NutrientPinsApi(client: _FakeClient());

    expect(await NutrientPinsApi.cachedPins('ann'), isNull);
    await api.fetchMyPins(userId: 'ann');

    expect(await NutrientPinsApi.cachedPins('ann'), ['fiber', 'sodium']);
    expect(await NutrientPinsApi.cachedPins('ben'), isNull);
  });

  test('a saved selection replaces what was remembered', () async {
    final api = NutrientPinsApi(client: _FakeClient());
    await api.fetchMyPins(userId: 'ann');

    await api.setMyPins(['iron'], userId: 'ann');

    expect(await NutrientPinsApi.cachedPins('ann'), ['iron']);
  });
}
