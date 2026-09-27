import 'package:flutter/widgets.dart';

import 'adult/world_adult_screen.dart';
import 'city/city_screen.dart';
import 'demo/world_demo_screen.dart';
import 'dev/sprite_test_screen.dart';
import 'event/event_screen.dart';
import 'home/room_screen.dart';
import 'jobs/job_board_screen.dart';
import 'jobs/job_play_screen.dart';
import 'leisure/leisure_screen.dart';
import 'onboarding/world_onboarding_screen.dart';
import 'piggy/piggy_screen.dart';
import 'review/week_review_screen.dart';
import 'shop/pet_shop_screen.dart';
import 'shop/world_shop_screen.dart';

/// Маршруты нового мира (поток B). Номера экранов — `docs/game/`.
///
/// Каждая карточка правит только свой экран; таблица маршрутов здесь уже
/// полная, чтобы параллельные агенты не спорили за один файл.
abstract final class WorldRoutes {
  static const String onboarding = '/w/onboarding'; // S0 · B1
  static const String room = '/w/room'; // S1 · B2
  static const String city = '/w/city'; // S2 · B3
  static const String shop = '/w/shop'; // S4 · B4
  static const String petShop = '/w/pet-shop'; // S5 · B4
  static const String jobs = '/w/jobs'; // S6 · B5

  /// S7 · B6/B7. Аргумент — [JobPlayArgs].
  static const String job = '/w/job';
  static const String leisure = '/w/leisure'; // S8 · B8
  static const String piggy = '/w/piggy'; // S9 · B4
  static const String event = '/w/event'; // S10 · B8
  static const String review = '/w/review'; // S11 · B8
  static const String sprites = '/w/dev/sprites'; // B0
  static const String adult = '/w/adult'; // S14 · B9
  static const String demo = '/w/demo'; // S16 · B9
}

/// Аргумент маршрута [WorldRoutes.job]: какую смену играть.
class JobPlayArgs {
  const JobPlayArgs(this.jobId, {this.variant});

  final String jobId;
  final String? variant;
}

final Map<String, WidgetBuilder> worldRoutes = <String, WidgetBuilder>{
  WorldRoutes.onboarding: (_) => const WorldOnboardingScreen(),
  WorldRoutes.room: (_) => const RoomScreen(),
  WorldRoutes.city: (_) => const CityScreen(),
  WorldRoutes.shop: (_) => const WorldShopScreen(),
  WorldRoutes.petShop: (_) => const PetShopScreen(),
  WorldRoutes.jobs: (_) => const JobBoardScreen(),
  WorldRoutes.job: (_) => const JobPlayScreen(),
  WorldRoutes.leisure: (_) => const LeisureScreen(),
  WorldRoutes.piggy: (_) => const PiggyScreen(),
  WorldRoutes.event: (_) => const EventScreen(),
  WorldRoutes.review: (_) => const WeekReviewScreen(),
  WorldRoutes.sprites: (_) => const SpriteTestScreen(),
  WorldRoutes.adult: (_) => const WorldAdultScreen(),
  WorldRoutes.demo: (_) => const WorldDemoScreen(),
};
