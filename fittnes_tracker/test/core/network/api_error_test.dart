import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/core/network/api_error.dart';

void main() {
  DioException refused(Object? body, {int status = 403}) => DioException(
    requestOptions: RequestOptions(path: 'api/x'),
    response: Response(
      requestOptions: RequestOptions(path: 'api/x'),
      statusCode: status,
      data: body,
    ),
  );

  test('reads the code from a refusal that names one', () {
    expect(
      apiErrorCode(refused({'error': 'not_a_trainer', 'message': 'Nope'})),
      'not_a_trainer',
    );
  });

  test('is null for anything that is not a refusal with a string code', () {
    expect(apiErrorCode(StateError('x')), isNull, reason: 'not a Dio error');
    expect(apiErrorCode(null), isNull);
    // No answer at all: offline, or timed out.
    expect(
      apiErrorCode(DioException(requestOptions: RequestOptions(path: 'api/x'))),
      isNull,
    );
    expect(apiErrorCode(refused('Not Found', status: 404)), isNull);
    expect(apiErrorCode(refused(null)), isNull);
    expect(apiErrorCode(refused({'message': 'no code'})), isNull);
    // A code that isn't a string must not throw where a cast once would.
    expect(apiErrorCode(refused({'error': 7})), isNull);
  });
}
