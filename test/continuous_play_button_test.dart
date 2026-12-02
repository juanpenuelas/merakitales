import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:merakitales/backend/backend.dart';
import 'package:merakitales/components/continuous_play_button.dart';
import 'package:merakitales/pages/continuous_player/continuous_player_page.dart';
import 'package:merakitales/pages/subscription_page/subscription_page_widget.dart';
import 'package:merakitales/services/subscription_service.dart';
import 'package:provider/provider.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

class MockPremiumProvider extends ChangeNotifier implements PremiumProvider {
  @override
  int? trialDaysFor(Package package) => null;
  @override
  Future<void> presentCodeRedemptionSheet() async {}
  @override
  Future<SubscriptionOption?> optionForInviteCode(String typed) async => null;
  @override
  Future<bool> purchaseOption(SubscriptionOption option) async => false;

  MockPremiumProvider(this.isPremium);
  @override
  bool isPremium;
  @override
  bool get isLoadingOfferings => false;
  @override
  Offerings? get offerings => null;
  @override
  CustomerInfo? get customerInfo => null;
  @override
  Future<void> init() async {}
  @override
  Future<void> loadOfferings() async {}
  @override
  Future<bool> purchasePackage(Package package) async => false;
  @override
  Future<bool> restorePurchases() async => false;
  @override
  Future<void> updatePremiumStatus(bool isPremiumStatus) async {}
}

class FakeController extends ValueNotifier<VideoPlayerValue>
    implements VideoPlayerController {
  FakeController() : super(const VideoPlayerValue(duration: Duration.zero));
  @override
  int get playerId => -1;
  @override
  Future<void> initialize() async => value = value.copyWith(
      duration: const Duration(minutes: 3),
      size: const Size(1280, 720),
      isInitialized: true);
  @override
  Future<void> play() async => value = value.copyWith(isPlaying: true);
  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);
  @override
  Future<void> dispose() async => super.dispose();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('merakitales/screen'), (_) async => null);
  });

  List<TalesRecord> cuentos(List<bool> conVideo) {
    final col = FakeFirebaseFirestore().collection('tales');
    return [
      for (var i = 0; i < conVideo.length; i++)
        TalesRecord.getDocumentFromData({
          'name': 'Cuento $i',
          if (conVideo[i]) 'video_url': 'https://v/$i.mp4',
        }, col.doc('t$i')),
    ];
  }

  Future<void> monta(WidgetTester tester, List<TalesRecord> tales,
      {bool premium = true, double? ancho, double escala = 1}) {
    return tester.pumpWidget(ChangeNotifierProvider<PremiumProvider>.value(
      value: MockPremiumProvider(premium),
      child: MaterialApp(
        locale: const Locale('es'),
        supportedLocales: const [Locale('en'), Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: ThemeData(useMaterial3: false),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: ancho,
              child: ContinuousPlayButton(
                tales: tales,
                compact: true,
                createController: (_) => FakeController(),
              ),
            ),
          ),
        ),
      ),
    ));
  }

  bool marcada(WidgetTester tester, String texto) => tester
      .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, texto))
      .selected;

  testWidgets('menos de 2 con vídeo, sin botón', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await monta(tester, cuentos([true, false, false]));
    expect(find.text('Ver seguidos'), findsNothing);
  });

  testWidgets('compacto con texto grande y poco ancho no se desborda',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await monta(tester, cuentos([true, true]),
        premium: false, ancho: 90, escala: 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no Premium va a la suscripción', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await monta(tester, cuentos([true, true]), premium: false);
    expect(find.text('👑'), findsOneWidget);
    await tester.tap(find.text('Ver seguidos'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SubscriptionPageWidget), findsOneWidget);
    expect(find.text('¿Cuánto tiempo?'), findsNothing);
  });

  testWidgets('Premium: 1 hora marcada la primera vez', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await monta(tester, cuentos([true, true]));
    await tester.tap(find.text('Ver seguidos'));
    await tester.pumpAndSettle();
    expect(find.text('¿Cuánto tiempo?'), findsOneWidget);
    expect(marcada(tester, '1 hora'), isTrue);
  });

  testWidgets('recuerda la última elección', (tester) async {
    SharedPreferences.setMockInitialValues({'continuous_play_minutes': 120});
    await monta(tester, cuentos([true, true]));
    await tester.tap(find.text('Ver seguidos'));
    await tester.pumpAndSettle();
    expect(marcada(tester, '2 horas'), isTrue);
  });

  testWidgets('Empezar abre el reproductor con el tiempo elegido',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await monta(tester, cuentos([true, false, true]));
    await tester.tap(find.text('Ver seguidos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 min'));
    await tester.pump();
    await tester.tap(find.text('Empezar'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final page = tester
        .widget<ContinuousPlayerPage>(find.byType(ContinuousPlayerPage));
    expect(page.limit, const Duration(minutes: 30));
    expect(page.tales.length, 2);
    expect((await SharedPreferences.getInstance()).getInt('continuous_play_minutes'),
        30);
    await tester.pumpWidget(const SizedBox());
  });
}
