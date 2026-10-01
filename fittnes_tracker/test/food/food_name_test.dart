import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/food_tracking/data/data_sources/food_api.dart';
import 'package:ForgeForm/feature/food_tracking/domain/food_search_ranking.dart';

/// Open Food Facts answers `"product_name": ""` for products nobody named.
/// `product['product_name'] ?? product['brands'] ?? 'Unknown'` only falls
/// through on null, so the food was saved with an empty name, which the API
/// refuses (`[Required]`) on every push for ever — see docs/mobile-data-usage.md.
class _Answering implements HttpClientAdapter {
  _Answering(this.body);

  final Map<String, dynamic> body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

void main() {
  group('displayFoodName', () {
    test('a real product name wins', () {
      expect(
        displayFoodName({'product_name': 'Spaghetti', 'brands': 'Barilla'}),
        'Spaghetti',
      );
    });

    test('an empty product name falls back to the brand', () {
      expect(
        displayFoodName({'product_name': '', 'brands': 'Barilla'}),
        'Barilla',
      );
    });

    test('a blank product name and no brand is "Unknown"', () {
      expect(displayFoodName({'product_name': '   '}), 'Unknown');
      expect(displayFoodName(<String, dynamic>{}), 'Unknown');
    });

    // The name is saved as the user's own data, so it is saved in their
    // language: a German user's unnamed product is "Unbekannt".
    test('the fallback is the caller\'s, in the user\'s language', () {
      expect(
        displayFoodName(<String, dynamic>{}, fallback: 'Unbekannt'),
        'Unbekannt',
      );
      expect(
        displayFoodName({'brands': 'Barilla'}, fallback: 'Unbekannt'),
        'Barilla',
      );
    });
  });

  group('FoodApi.fetchFoodByBarcode', () {
    FoodApi apiAnswering(Map<String, dynamic> product) {
      final dio = Dio()..httpClientAdapter = _Answering({'product': product});
      return FoodApi(dio: dio);
    }

    test('names a product with an empty product_name after its brand', () async {
      final result = await apiAnswering({
        'product_name': '',
        'brands': 'Barilla',
        'nutriments': <String, dynamic>{},
      }).fetchFoodByBarcode('8076800195057');

      expect(result.food.name, 'Barilla');
    });

    test('a barcode nobody has catalogued is named in the user\'s language',
        () async {
      final result = await apiAnswering(
        <String, dynamic>{},
      ).fetchFoodByBarcode('0000000000000', unknownName: 'Unbekannt');

      expect(result.food.name, 'Unbekannt');
    });

    test('a barcode nobody has catalogued is "Unknown", not empty', () async {
      final result = await apiAnswering(
        <String, dynamic>{},
      ).fetchFoodByBarcode('0000000000000');

      expect(result.food.name, 'Unknown');
      expect(result.food.calories, 0);
    });
  });
}
