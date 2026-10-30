import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ForgeForm/feature/gym_tracking/data/catalogue_images.dart';
import 'package:ForgeForm/feature/gym_tracking/presentation/widgets/exercise_images.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// A 3 × 2 JPEG, so a picture that loads can really be drawn.
final _jpeg = base64Decode(
  '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABALDA4MChAODQ4SERATGCgaGBYWGDEjJR0oOjM9PDkzODdASFxOQERXRTc4UG1RV19iZ2hnPk1xeXBkeFxlZ2P/2wBDARESEhgVGC8aGi9jQjhCY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2NjY2P/wAARCAACAAMDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwCCiiiuE90//9k=',
);

class _Bucket implements HttpClientAdapter {
  _Bucket(this.body);
  Uint8List body;
  final requests = <Uri>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    return ResponseBody.fromBytes(body, 200);
  }

  @override
  void close({bool force = false}) {}
}

/// Answers every load at once, so a widget test needs no real time: waiting
/// a fixed time for the fake download is what made these flaky.
class _Answering extends CatalogueImages {
  _Answering(this._answer) : super(baseUrl: 'https://media.example');
  final Future<Uint8List> Function() _answer;

  @override
  Future<Uint8List> load(Uri url) => _answer();
}

void main() {
  group('urlsFor', () {
    final images = CatalogueImages(baseUrl: 'https://media.example');

    test('turns a picture key into its two frames on the picture host', () {
      expect(images.urlsFor('catalogue/Barbell_Squat'), [
        Uri.parse('https://media.example/catalogue/Barbell_Squat/0.jpg'),
        Uri.parse('https://media.example/catalogue/Barbell_Squat/1.jpg'),
      ]);
    });

    test('never fetches what is not a picture key', () {
      // A custom exercise can carry any string the API stored: an address
      // there must not become a request to someone else's host.
      for (final key in [
        null,
        '',
        'https://tracker.example/pixel.gif',
        '//tracker.example/x',
        'catalogue/../chat/secret',
        'catalogue/Squat?x=1',
        'progress/abc',
      ]) {
        expect(images.urlsFor(key), isNull, reason: '$key');
      }
    });

    test('a build without a picture host shows none', () {
      expect(CatalogueImages(baseUrl: '').urlsFor('catalogue/Squat'), isNull);
    });
  });

  group('load', () {
    late Directory dir;
    late _Bucket bucket;
    late CatalogueImages images;
    final url = Uri.parse(
      'https://media.example/catalogue/Barbell_Squat/0.jpg',
    );

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('catalogue_images_test');
      bucket = _Bucket(_jpeg);
      images = CatalogueImages(
        baseUrl: 'https://media.example',
        baseDir: () async => dir.path,
        dio: Dio()..httpClientAdapter = bucket,
      );
    });
    tearDown(() => dir.delete(recursive: true));

    test(
      'downloads a picture once and reads it from the device after',
      () async {
        expect(await images.load(url), _jpeg);
        expect(await images.load(url), _jpeg);
        expect(bucket.requests, [url]);
      },
    );

    test('a copy cut short by the app dying is fetched again', () async {
      await File(
        '${dir.path}/Barbell_Squat_0.jpg',
      ).writeAsBytes(_jpeg.sublist(0, 100));

      expect(await images.load(url), _jpeg);
      expect(bucket.requests, [url]);
    });

    test('an answer that is not a whole picture is not kept', () async {
      bucket.body = Uint8List.fromList(utf8.encode('<html>oops</html>'));
      await images.load(url);
      expect(File('${dir.path}/Barbell_Squat_0.jpg').existsSync(), isFalse);
    });
  });

  group('ExerciseImages', () {
    Widget host(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

    CatalogueImages images(_Bucket bucket) => CatalogueImages(
      baseUrl: 'https://media.example',
      baseDir: () async => null,
      dio: Dio()..httpClientAdapter = bucket,
    );

    testWidgets('shows both positions, each labelled', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        host(
          ExerciseImages(
            imageKey: 'catalogue/Barbell_Squat',
            images: _Answering(() async => _jpeg),
          ),
        ),
      );
      await tester.pump();

      expect(find.bySemanticsLabel('Start position'), findsOneWidget);
      expect(find.bySemanticsLabel('End position'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a picture that cannot load leaves nothing behind', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          ExerciseImages(
            imageKey: 'catalogue/Barbell_Squat',
            images: _Answering(() async => throw Exception('offline')),
          ),
        ),
      );
      await tester.pump(); // the failed load reaches the builder
      await tester.pump(); // and the collapse it scheduled is drawn

      expect(find.byType(Image), findsNothing);
      expect(tester.getSize(find.byType(ExerciseImages)), Size.zero);
    });

    testWidgets('a custom exercise shows nothing and asks nobody', (
      tester,
    ) async {
      final bucket = _Bucket(_jpeg);
      await tester.pumpWidget(
        host(ExerciseImages(imageKey: '', images: images(bucket))),
      );

      expect(tester.getSize(find.byType(ExerciseImages)), Size.zero);
      expect(bucket.requests, isEmpty);
    });
  });
}
