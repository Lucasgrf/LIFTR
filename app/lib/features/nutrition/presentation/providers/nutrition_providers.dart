import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:personal_fitness_os/core/constants/app_config.dart';
import 'package:personal_fitness_os/core/constants/supabase_config.dart';
import 'package:personal_fitness_os/features/nutrition/data/datasources/nutrition_remote_datasource.dart';
import 'package:personal_fitness_os/features/nutrition/data/models/daily_nutrition_model.dart';
import 'package:personal_fitness_os/features/nutrition/data/models/food_model.dart';
import 'package:personal_fitness_os/features/nutrition/data/models/meal_food_model.dart';
import 'package:personal_fitness_os/features/nutrition/data/models/nutrition_goal_model.dart';
import 'package:personal_fitness_os/features/nutrition/data/repositories/nutrition_repository_impl.dart';
import 'package:personal_fitness_os/features/nutrition/domain/repositories/nutrition_repository.dart';
import 'package:personal_fitness_os/features/progression/presentation/providers/progression_providers.dart';

class _OfflineNutritionRemoteDataSource implements NutritionRemoteDataSource {
  const _OfflineNutritionRemoteDataSource();

  static const _err = SocketException('Supabase não configurado neste ambiente.');

  @override
  Future<DailyNutritionModel> fetchDailyNutrition(DateTime date) =>
      Future.error(_err);

  @override
  Future<NutritionGoalModel?> fetchActiveNutritionGoal() => Future.error(_err);

  @override
  Future<NutritionGoalModel> insertNutritionGoal(Map<String, dynamic> data) =>
      Future.error(_err);

  @override
  Future<List<FoodModel>> searchFoods(String query) => Future.error(_err);

  @override
  Future<FoodModel> insertFood(Map<String, dynamic> data) => Future.error(_err);

  @override
  Future<MealFoodModel> insertMealFood({
    required DateTime date,
    required String mealType,
    required String foodId,
    required double quantityGrams,
  }) => Future.error(_err);

  @override
  Future<void> deleteMealFood(String mealFoodId) => Future.error(_err);
}

final nutritionRemoteDataSourceProvider =
    Provider<NutritionRemoteDataSource>((ref) {
  if (AppConfig.isDemoMode || !SupabaseConfig.isConfigured) {
    return const _OfflineNutritionRemoteDataSource();
  }
  try {
    return SupabaseNutritionRemoteDataSource(ref.watch(supabaseClientProvider));
  } catch (_) {
    return const _OfflineNutritionRemoteDataSource();
  }
});

final nutritionRepositoryProvider = Provider<NutritionRepository>((ref) {
  return NutritionRepositoryImpl(ref.watch(nutritionRemoteDataSourceProvider));
});
