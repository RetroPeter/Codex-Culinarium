// Datenklassen der App. Rezepte und Wochenplan liegen auf dem Gerät; der Server gleicht ab.

typedef Json = Map<String, dynamic>;

double? _toDouble(Object? v) => v is num ? v.toDouble() : null;
int? _toInt(Object? v) => v is num ? v.toInt() : null;

class SystemInfo {
  const SystemInfo({required this.name, required this.version, required this.setupRequired});

  final String name;
  final String version;
  final bool setupRequired;

  factory SystemInfo.fromJson(Json j) => SystemInfo(
    name: j['name'] as String? ?? '',
    version: j['version'] as String? ?? '',
    setupRequired: j['setup_required'] == true,
  );
}

class User {
  const User({
    required this.id,
    required this.username,
    required this.displayName,
    required this.isAdmin,
    required this.canEdit,
    required this.canChangePassword,
    this.goodslistCode,
    this.goodslistUrl,
    this.goodslistAuthor = 'Codex Culinarium',
  });

  final int id;
  final String username;
  final String displayName;
  final bool isAdmin;
  final bool canEdit;
  final bool canChangePassword;
  final String? goodslistCode;
  final String? goodslistUrl;
  final String goodslistAuthor;

  /// Rezepte anlegen und ändern
  bool get editor => isAdmin || canEdit;

  factory User.fromJson(Json j) => User(
    id: j['id'] as int,
    username: j['username'] as String,
    displayName: j['display_name'] as String? ?? j['username'] as String,
    isAdmin: j['is_admin'] == true,
    canEdit: j['can_edit'] == true,
    canChangePassword: j['can_change_password'] != false,
    goodslistCode: j['goodslist_code'] as String?,
    goodslistUrl: j['goodslist_url'] as String?,
    goodslistAuthor: j['goodslist_author'] as String? ?? 'Codex Culinarium',
  );

  Json toJson() => {
    'id': id,
    'username': username,
    'display_name': displayName,
    'is_admin': isAdmin,
    'can_edit': canEdit,
    'can_change_password': canChangePassword,
    'goodslist_code': goodslistCode,
    'goodslist_url': goodslistUrl,
    'goodslist_author': goodslistAuthor,
  };
}

class Ingredient {
  const Ingredient({
    required this.food,
    this.section = '',
    this.amount,
    this.amountMax,
    this.unit = '',
    this.note = '',
  });

  final String section;
  final double? amount;
  final double? amountMax;
  final String unit;
  final String food;
  final String note;

  factory Ingredient.fromJson(Json j) => Ingredient(
    section: j['section'] as String? ?? '',
    amount: _toDouble(j['amount']),
    amountMax: _toDouble(j['amount_max']),
    unit: j['unit'] as String? ?? '',
    food: j['food'] as String? ?? '',
    note: j['note'] as String? ?? '',
  );

  Json toJson() => {
    'section': section,
    'amount': amount,
    'amount_max': amountMax,
    'unit': unit,
    'food': food,
    'note': note,
  };
}

class Step {
  const Step(this.text, [this.timerSeconds]);

  final String text;
  final int? timerSeconds;

  factory Step.fromJson(Json j) => Step(j['text'] as String? ?? '', _toInt(j['timer_seconds']));

  Json toJson() => {'text': text, 'timer_seconds': timerSeconds};
}

/// Rezept mit Inhalt und Persönlichem. `id` ist die Kennung (uid), die das Gerät
/// beim Anlegen vergibt und die auf allen Geräten und dem Server gleich bleibt.
/// Nährwerte je Portion; fehlende Angaben sind null.
class Nutrition {
  const Nutrition({this.kcal, this.protein, this.fat, this.carbs});

  final double? kcal;

  // Gramm
  final double? protein;
  final double? fat;
  final double? carbs;

  bool get isEmpty => kcal == null && protein == null && fat == null && carbs == null;

  /// null statt lauter leerer Felder
  Nutrition? get orNull => isEmpty ? null : this;

  Json toJson() => {'kcal': kcal, 'protein': protein, 'fat': fat, 'carbs': carbs};

  static Nutrition? fromJson(Object? j) => j is! Map
      ? null
      : Nutrition(
          kcal: _toDouble(j['kcal']),
          protein: _toDouble(j['protein']),
          fat: _toDouble(j['fat']),
          carbs: _toDouble(j['carbs']),
        ).orNull;

  @override
  bool operator ==(Object other) =>
      other is Nutrition &&
      other.kcal == kcal &&
      other.protein == protein &&
      other.fat == fat &&
      other.carbs == carbs;

  @override
  int get hashCode => Object.hash(kcal, protein, fat, carbs);
}

class Recipe {
  const Recipe({
    required this.id,
    required this.name,
    this.description = '',
    this.category,
    this.servings = 4,
    this.servingsUnit = '',
    this.prepMinutes,
    this.cookMinutes,
    this.nutrition,
    this.sourceUrl,
    this.sourceName,
    this.image,
    this.photos = const [],
    this.notes = '',
    this.tags = const [],
    this.ingredients = const [],
    this.steps = const [],
    this.createdBy,
    this.createdAt = 0,
    this.updatedAt = 0,
    this.favorite = false,
    this.wantToCook = false,
    this.rating,
    this.cookedCount = 0,
    this.lastCooked,
  });

  final String id;
  final String name;
  final String description;
  final String? category;
  final double servings;
  final String servingsUnit;
  final int? prepMinutes;
  final int? cookMinutes;
  final Nutrition? nutrition;
  final String? sourceUrl;
  final String? sourceName;
  final String? image;

  /// Weitere Fotos nach dem Titelbild
  final List<String> photos;
  final String notes;
  final List<String> tags;
  final List<Ingredient> ingredients;
  final List<Step> steps;
  final String? createdBy;
  final int createdAt;
  final int updatedAt;

  // Persönliches des angemeldeten Benutzers
  final bool favorite;
  final bool wantToCook;
  final int? rating;
  final int cookedCount;
  final int? lastCooked;

  /// Vorbereitung und Kochen zusammen
  int? get totalMinutes =>
      (prepMinutes == null && cookMinutes == null) ? null : (prepMinutes ?? 0) + (cookMinutes ?? 0);

  /// Inhalt ohne Persönliches, wie er zum Server geht
  Json contentJson() => {
    'name': name,
    'description': description,
    'category': category,
    'servings': servings,
    'servings_unit': servingsUnit,
    'prep_minutes': prepMinutes,
    'cook_minutes': cookMinutes,
    'nutrition': nutrition?.toJson(),
    'source_url': sourceUrl,
    'source_name': sourceName,
    'image': image,
    'photos': photos,
    'notes': notes,
    'tags': tags,
    'ingredients': [for (final i in ingredients) i.toJson()],
    'steps': [for (final s in steps) s.toJson()],
  };

  Json toJson() => {
    'id': id,
    ...contentJson(),
    'created_by': createdBy,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'favorite': favorite,
    'want_to_cook': wantToCook,
    'rating': rating,
    'cooked_count': cookedCount,
    'last_cooked': lastCooked,
  };

  /// Aus der eigenen Speicherung oder vom Server (dort heißt die Kennung `uid`)
  factory Recipe.fromJson(Json j) => Recipe(
    id: (j['uid'] ?? j['id']).toString(),
    name: j['name'] as String? ?? '',
    description: j['description'] as String? ?? '',
    category: j['category'] as String?,
    servings: _toDouble(j['servings']) ?? 4,
    servingsUnit: j['servings_unit'] as String? ?? '',
    prepMinutes: _toInt(j['prep_minutes']),
    cookMinutes: _toInt(j['cook_minutes']),
    nutrition: Nutrition.fromJson(j['nutrition']),
    sourceUrl: j['source_url'] as String?,
    sourceName: j['source_name'] as String?,
    image: j['image'] as String?,
    photos: [for (final p in j['photos'] as List? ?? const []) p as String],
    notes: j['notes'] as String? ?? '',
    tags: [for (final t in j['tags'] as List? ?? const []) t as String],
    ingredients: [for (final i in j['ingredients'] as List? ?? const []) Ingredient.fromJson(i as Json)],
    steps: [for (final s in j['steps'] as List? ?? const []) Step.fromJson(s as Json)],
    createdBy: j['created_by'] as String?,
    createdAt: _toInt(j['created_at']) ?? 0,
    updatedAt: _toInt(j['updated_at']) ?? 0,
    favorite: j['favorite'] == true,
    wantToCook: j['want_to_cook'] == true,
    rating: _toInt(j['rating']),
    cookedCount: _toInt(j['cooked_count']) ?? 0,
    lastCooked: _toInt(j['last_cooked']),
  );

  Recipe copyWith({
    bool? favorite,
    bool? wantToCook,
    int? Function()? rating,
    int? cookedCount,
    int? Function()? lastCooked,
    String? Function()? category,
    List<String>? tags,
    int? updatedAt,
  }) => Recipe(
    id: id,
    name: name,
    description: description,
    category: category == null ? this.category : category(),
    servings: servings,
    servingsUnit: servingsUnit,
    prepMinutes: prepMinutes,
    cookMinutes: cookMinutes,
    nutrition: nutrition,
    sourceUrl: sourceUrl,
    sourceName: sourceName,
    image: image,
    photos: photos,
    notes: notes,
    tags: tags ?? this.tags,
    ingredients: ingredients,
    steps: steps,
    createdBy: createdBy,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    favorite: favorite ?? this.favorite,
    wantToCook: wantToCook ?? this.wantToCook,
    rating: rating == null ? this.rating : rating(),
    cookedCount: cookedCount ?? this.cookedCount,
    lastCooked: lastCooked == null ? this.lastCooked : lastCooked(),
  );
}

/// Was der Editor bearbeitet (auch Entwurf aus dem Import)
class RecipeDraft {
  RecipeDraft({
    this.name = '',
    this.description = '',
    this.category,
    this.servings = 4,
    this.servingsUnit = '',
    this.prepMinutes,
    this.cookMinutes,
    this.nutrition,
    this.sourceUrl,
    this.sourceName,
    this.image,
    List<String>? photos,
    this.notes = '',
    List<String>? tags,
    List<Ingredient>? ingredients,
    List<Step>? steps,
  }) : photos = photos ?? [],
       tags = tags ?? [],
       ingredients = ingredients ?? [],
       steps = steps ?? [];

  String name;
  String description;
  String? category;
  double servings;
  String servingsUnit;
  int? prepMinutes;
  int? cookMinutes;
  Nutrition? nutrition;
  String? sourceUrl;
  String? sourceName;
  String? image;
  List<String> photos;
  String notes;
  List<String> tags;
  List<Ingredient> ingredients;
  List<Step> steps;

  factory RecipeDraft.fromRecipe(Recipe r) => RecipeDraft(
    name: r.name,
    description: r.description,
    category: r.category,
    servings: r.servings,
    servingsUnit: r.servingsUnit,
    prepMinutes: r.prepMinutes,
    cookMinutes: r.cookMinutes,
    nutrition: r.nutrition,
    sourceUrl: r.sourceUrl,
    sourceName: r.sourceName,
    image: r.image,
    photos: [...r.photos],
    notes: r.notes,
    tags: [...r.tags],
    ingredients: [...r.ingredients],
    steps: [...r.steps],
  );

  factory RecipeDraft.fromJson(Json j) => RecipeDraft.fromRecipe(Recipe.fromJson({...j, 'id': ''}));

  /// Fertiges Rezept mit Kennung; Persönliches kommt aus [base]
  Recipe toRecipe(String id, {Recipe? base, required int now}) => Recipe(
    id: id,
    name: name.trim(),
    description: description.trim(),
    category: category,
    servings: servings,
    servingsUnit: servingsUnit.trim(),
    prepMinutes: prepMinutes,
    cookMinutes: cookMinutes,
    nutrition: nutrition,
    sourceUrl: sourceUrl,
    sourceName: sourceName,
    image: image,
    photos: photos,
    notes: notes.trim(),
    tags: tags,
    ingredients: ingredients,
    steps: steps,
    createdBy: base?.createdBy,
    createdAt: base?.createdAt ?? now,
    updatedAt: now,
    favorite: base?.favorite ?? false,
    wantToCook: base?.wantToCook ?? false,
    rating: base?.rating,
    cookedCount: base?.cookedCount ?? 0,
    lastCooked: base?.lastCooked,
  );
}

/// Mahlzeiten des Wochenplans in ihrer Reihenfolge
enum Meal { breakfast, lunch, dinner, snack }

/// Längengrenzen des Servers für Eingaben, die er sonst erst beim Abgleich ablehnte
const maxCategoryLength = 60;
const maxTagLength = 40;
const maxPlanNoteLength = 300;

class PlanEntry {
  const PlanEntry({
    required this.id,
    required this.day,
    required this.meal,
    this.note = '',
    this.position = 0,
    this.recipeId,
    this.servings,
    this.updatedAt = 0,
  });

  final String id;

  /// JJJJ-MM-TT
  final String day;
  final Meal meal;
  final String? recipeId;
  final String note;
  final double? servings;
  final int position;
  final int updatedAt;

  factory PlanEntry.fromJson(Json j) => PlanEntry(
    id: (j['uid'] ?? j['id']) as String,
    day: j['day'] as String,
    meal: Meal.values.firstWhere((m) => m.name == j['meal'], orElse: () => Meal.dinner),
    recipeId: (j['recipe_uid'] ?? j['recipe_id']) as String?,
    note: j['note'] as String? ?? '',
    servings: _toDouble(j['servings']),
    position: _toInt(j['position']) ?? 0,
    updatedAt: _toInt(j['updated_at']) ?? 0,
  );

  Json toJson() => {
    'id': id,
    'day': day,
    'meal': meal.name,
    'recipe_id': recipeId,
    'note': note,
    'servings': servings,
    'position': position,
    'updated_at': updatedAt,
  };

  /// So geht der Eintrag zum Server
  Json syncJson() => {
    'day': day,
    'meal': meal.name,
    'recipe_uid': recipeId,
    'note': note,
    'servings': servings,
    'position': position,
    'updated_at': updatedAt,
  };

  PlanEntry copyWith({String? day, Meal? meal, double? servings, String? note, int? updatedAt}) => PlanEntry(
    id: id,
    day: day ?? this.day,
    meal: meal ?? this.meal,
    recipeId: recipeId,
    note: note ?? this.note,
    servings: servings ?? this.servings,
    position: position,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

class Backup {
  const Backup(this.name, this.kind, this.createdAt, this.size);

  final String name;
  final String kind;
  final int createdAt;
  final int size;

  factory Backup.fromJson(Json j) =>
      Backup(j['name'] as String, j['kind'] as String, _toInt(j['created_at']) ?? 0, _toInt(j['size']) ?? 0);
}
