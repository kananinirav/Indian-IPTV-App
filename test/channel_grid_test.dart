import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ip_tv/main.dart';

/// The size of the Indian playlist when a TV with 1 GB of memory stopped responding on it.
const channelCount = 1828;

String playlist({String Function(int)? attributes}) {
  final lines = StringBuffer('#EXTM3U\n');
  for (var i = 0; i < channelCount; i++) {
    lines
      ..writeln('#EXTINF:-1 ${attributes?.call(i) ?? 'tvg-id=""'},Channel $i')
      ..writeln('https://example.com/$i.m3u8');
  }
  return lines.toString();
}

/// Opens the app on a 720p TV and enters the "Indian TV" category.
Future<void> openChannels(
    WidgetTester tester, String m3u, Future<void> Function() check) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 213 / 160;
  addTearDown(tester.view.reset);
  final client = MockClient((request) async => http.Response(
      request.url.path.endsWith('streams.csv')
          ? 'name,stream\nIndian TV,https://example.com/in.m3u\n'
          : m3u,
      200));
  await http.runWithClient(() async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indian TV'));
    await tester.pumpAndSettle();
    await check();
  }, () => client);
}

Iterable<ImageProvider> imagesOnScreen(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image, skipOffstage: false))
    .map((image) => image.image)
    .map((image) => image is ResizeImage ? image.imageProvider : image);

void main() {
  testWidgets('only builds the channels near the screen', (tester) async {
    await openChannels(tester, playlist(), () async {
      expect(find.text('Channel 0'), findsOneWidget);
      final built = find
          .textContaining('Channel ', skipOffstage: false)
          .evaluate()
          .length;
      expect(built, lessThan(60));
    });
  });

  testWidgets('a channel without a logo never tries the network',
      (tester) async {
    await openChannels(tester, playlist(), () async {
      expect(imagesOnScreen(tester), isNotEmpty);
      expect(imagesOnScreen(tester).whereType<NetworkImage>(), isEmpty);
    });
  });

  testWidgets('a channel with a logo still loads it', (tester) async {
    await openChannels(tester,
        playlist(attributes: (i) => 'tvg-logo="https://example.com/$i.png"'),
        () async {
      final urls = imagesOnScreen(tester)
          .whereType<NetworkImage>()
          .map((image) => image.url);
      expect(urls, contains('https://example.com/0.png'));
      tester.takeException();
    });
  });

  testWidgets('the remote still scrolls down through the list', (tester) async {
    await openChannels(tester, playlist(), () async {
      expect(find.text('Channel 40'), findsNothing);
      for (var press = 0; press < 10; press++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
      }
      expect(find.text('Channel 40'), findsOneWidget);
    });
  });
}
