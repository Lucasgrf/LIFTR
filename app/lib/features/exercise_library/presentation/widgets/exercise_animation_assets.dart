import 'package:personal_fitness_os/features/exercise_library/domain/entities/exercise.dart';

/// Default bundled GIF used only when neither name nor metadata match a more
/// specific exercise, ensuring no exercise ever falls back to an SVG diagram.
const String defaultExerciseAnimationAsset =
    'assets/exercise_gifs/peito/01_supino_reto_barra.gif';

/// Maps the curated Portuguese exercise catalog to bundled demonstrations.
///
/// Names are used instead of database IDs because some installations may
/// already have equivalent global exercises with IDs created before the seed.
const Map<String, String> exerciseAnimationAssetsByName = {
  'supino reto com barra':
      'assets/exercise_gifs/peito/01_supino_reto_barra.gif',
  'supino inclinado com halteres':
      'assets/exercise_gifs/peito/02_supino_inclinado_halteres.gif',
  'supino reto com halteres':
      'assets/exercise_gifs/peito/03_supino_reto_halteres.gif',
  'supino em máquina': 'assets/exercise_gifs/peito/04_supino_maquina.gif',
  'peck deck': 'assets/exercise_gifs/peito/05_peck_deck.gif',
  'flexão de braço': 'assets/exercise_gifs/peito/06_flexao_de_braco.gif',
  'remada curvada com barra':
      'assets/exercise_gifs/costas/07_remada_curvada_barra.gif',
  'remada baixa no cabo':
      'assets/exercise_gifs/costas/08_remada_baixa_cabo.gif',
  'remada unilateral com halter':
      'assets/exercise_gifs/costas/09_remada_unilateral_halter.gif',
  'remada em máquina': 'assets/exercise_gifs/costas/10_remada_maquina.gif',
  'puxada frontal no cabo':
      'assets/exercise_gifs/costas/11_puxada_frontal_cabo.gif',
  'barra fixa': 'assets/exercise_gifs/costas/12_barra_fixa.gif',
  'puxada em máquina': 'assets/exercise_gifs/costas/13_puxada_maquina.gif',
  'puxada triângulo no cabo':
      'assets/exercise_gifs/costas/14_puxada_triangulo_cabo.gif',
  'agachamento livre com barra':
      'assets/exercise_gifs/pernas_gluteos/15_agachamento_livre_barra.gif',
  'leg press 45°': 'assets/exercise_gifs/pernas_gluteos/16_leg_press_45.gif',
  'hack squat': 'assets/exercise_gifs/pernas_gluteos/17_hack_squat.gif',
  'agachamento búlgaro com halteres':
      'assets/exercise_gifs/pernas_gluteos/18_agachamento_bulgaro_halteres.gif',
  'levantamento terra':
      'assets/exercise_gifs/pernas_gluteos/19_levantamento_terra.gif',
  'stiff com barra': 'assets/exercise_gifs/pernas_gluteos/20_stiff_barra.gif',
  'elevação pélvica com barra':
      'assets/exercise_gifs/pernas_gluteos/21_elevacao_pelvica_barra.gif',
  'cadeira extensora':
      'assets/exercise_gifs/pernas_gluteos/22_cadeira_extensora.gif',
  'cadeira flexora':
      'assets/exercise_gifs/pernas_gluteos/23_cadeira_flexora.gif',
  'mesa flexora': 'assets/exercise_gifs/pernas_gluteos/24_mesa_flexora.gif',
  'panturrilha em pé na máquina':
      'assets/exercise_gifs/pernas_gluteos/25_panturrilha_em_pe_maquina.gif',
  'cadeira abdutora':
      'assets/exercise_gifs/pernas_gluteos/26_cadeira_abdutora.gif',
  'cadeira adutora':
      'assets/exercise_gifs/pernas_gluteos/27_cadeira_adutora.gif',
  'glúteo no cabo (coice)':
      'assets/exercise_gifs/pernas_gluteos/28_gluteo_no_cabo_coice.gif',
  'passada / afundo com halteres':
      'assets/exercise_gifs/pernas_gluteos/29_passada_afundo_halteres.gif',
  'panturrilha sentado na máquina':
      'assets/exercise_gifs/pernas_gluteos/30_panturrilha_sentado_maquina.gif',
  'desenvolvimento com halteres':
      'assets/exercise_gifs/ombros/31_desenvolvimento_halteres.gif',
  'desenvolvimento militar com barra':
      'assets/exercise_gifs/ombros/32_desenvolvimento_militar_barra.gif',
  'elevação lateral com halteres':
      'assets/exercise_gifs/ombros/33_elevacao_lateral_halteres.gif',
  'face pull no cabo': 'assets/exercise_gifs/ombros/34_face_pull_cabo.gif',
  'crucifixo inverso na máquina':
      'assets/exercise_gifs/ombros/35_crucifixo_inverso_maquina.gif',
  'rosca direta com barra':
      'assets/exercise_gifs/bracos/36_rosca_direta_barra.gif',
  'rosca alternada com halteres':
      'assets/exercise_gifs/bracos/37_rosca_alternada_halteres.gif',
  'tríceps na polia com corda':
      'assets/exercise_gifs/bracos/38_triceps_polia_corda.gif',
  'tríceps testa com barra':
      'assets/exercise_gifs/bracos/39_triceps_testa_barra.gif',
  'rosca martelo com halteres':
      'assets/exercise_gifs/bracos/40_rosca_martelo_halteres.gif',
  'abdominal crunch no cabo':
      'assets/exercise_gifs/core/41_abdominal_crunch_cabo.gif',
  'prancha abdominal isométrica':
      'assets/exercise_gifs/core/42_prancha_isometrica.gif',
  'esteira / cardio': 'assets/exercise_gifs/cardio_opcional/43_esteira.gif',
  'bicicleta ergométrica':
      'assets/exercise_gifs/cardio_opcional/44_bicicleta_ergometrica.gif',
  'escada / elíptico': 'assets/exercise_gifs/cardio_opcional/45_eliptico.gif',
  'caminhada inclinada': 'assets/exercise_gifs/cardio_opcional/43_esteira.gif',
  'escada': 'assets/exercise_gifs/cardio_opcional/46_escada.gif',
  'elíptico': 'assets/exercise_gifs/cardio_opcional/45_eliptico.gif',
};

const _gifSupinoRetoBarra =
    'assets/exercise_gifs/peito/01_supino_reto_barra.gif';
const _gifSupinoInclinadoHalteres =
    'assets/exercise_gifs/peito/02_supino_inclinado_halteres.gif';
const _gifSupinoRetoHalteres =
    'assets/exercise_gifs/peito/03_supino_reto_halteres.gif';
const _gifSupinoMaquina = 'assets/exercise_gifs/peito/04_supino_maquina.gif';
const _gifPeckDeck = 'assets/exercise_gifs/peito/05_peck_deck.gif';
const _gifFlexaoBraco = 'assets/exercise_gifs/peito/06_flexao_de_braco.gif';
const _gifRemadaCurvadaBarra =
    'assets/exercise_gifs/costas/07_remada_curvada_barra.gif';
const _gifRemadaBaixaCabo =
    'assets/exercise_gifs/costas/08_remada_baixa_cabo.gif';
const _gifRemadaUnilateralHalter =
    'assets/exercise_gifs/costas/09_remada_unilateral_halter.gif';
const _gifRemadaMaquina = 'assets/exercise_gifs/costas/10_remada_maquina.gif';
const _gifPuxadaFrontalCabo =
    'assets/exercise_gifs/costas/11_puxada_frontal_cabo.gif';
const _gifBarraFixa = 'assets/exercise_gifs/costas/12_barra_fixa.gif';
const _gifPuxadaMaquina = 'assets/exercise_gifs/costas/13_puxada_maquina.gif';
const _gifPuxadaTrianguloCabo =
    'assets/exercise_gifs/costas/14_puxada_triangulo_cabo.gif';
const _gifAgachamentoLivreBarra =
    'assets/exercise_gifs/pernas_gluteos/15_agachamento_livre_barra.gif';
const _gifLegPress45 =
    'assets/exercise_gifs/pernas_gluteos/16_leg_press_45.gif';
const _gifHackSquat = 'assets/exercise_gifs/pernas_gluteos/17_hack_squat.gif';
const _gifAgachamentoBulgaroHalteres =
    'assets/exercise_gifs/pernas_gluteos/18_agachamento_bulgaro_halteres.gif';
const _gifLevantamentoTerra =
    'assets/exercise_gifs/pernas_gluteos/19_levantamento_terra.gif';
const _gifStiffBarra = 'assets/exercise_gifs/pernas_gluteos/20_stiff_barra.gif';
const _gifElevacaoPelvicaBarra =
    'assets/exercise_gifs/pernas_gluteos/21_elevacao_pelvica_barra.gif';
const _gifCadeiraExtensora =
    'assets/exercise_gifs/pernas_gluteos/22_cadeira_extensora.gif';
const _gifCadeiraFlexora =
    'assets/exercise_gifs/pernas_gluteos/23_cadeira_flexora.gif';
const _gifMesaFlexora =
    'assets/exercise_gifs/pernas_gluteos/24_mesa_flexora.gif';
const _gifPanturrilhaEmPeMaquina =
    'assets/exercise_gifs/pernas_gluteos/25_panturrilha_em_pe_maquina.gif';
const _gifCadeiraAbdutora =
    'assets/exercise_gifs/pernas_gluteos/26_cadeira_abdutora.gif';
const _gifCadeiraAdutora =
    'assets/exercise_gifs/pernas_gluteos/27_cadeira_adutora.gif';
const _gifGluteoCaboCoice =
    'assets/exercise_gifs/pernas_gluteos/28_gluteo_no_cabo_coice.gif';
const _gifPassadaAfundoHalteres =
    'assets/exercise_gifs/pernas_gluteos/29_passada_afundo_halteres.gif';
const _gifPanturrilhaSentadoMaquina =
    'assets/exercise_gifs/pernas_gluteos/30_panturrilha_sentado_maquina.gif';
const _gifDesenvolvimentoHalteres =
    'assets/exercise_gifs/ombros/31_desenvolvimento_halteres.gif';
const _gifDesenvolvimentoMilitarBarra =
    'assets/exercise_gifs/ombros/32_desenvolvimento_militar_barra.gif';
const _gifElevacaoLateralHalteres =
    'assets/exercise_gifs/ombros/33_elevacao_lateral_halteres.gif';
const _gifFacePullCabo = 'assets/exercise_gifs/ombros/34_face_pull_cabo.gif';
const _gifCrucifixoInversoMaquina =
    'assets/exercise_gifs/ombros/35_crucifixo_inverso_maquina.gif';
const _gifRoscaDiretaBarra =
    'assets/exercise_gifs/bracos/36_rosca_direta_barra.gif';
const _gifRoscaAlternadaHalteres =
    'assets/exercise_gifs/bracos/37_rosca_alternada_halteres.gif';
const _gifTricepsPoliaCorda =
    'assets/exercise_gifs/bracos/38_triceps_polia_corda.gif';
const _gifTricepsTestaBarra =
    'assets/exercise_gifs/bracos/39_triceps_testa_barra.gif';
const _gifRoscaMarteloHalteres =
    'assets/exercise_gifs/bracos/40_rosca_martelo_halteres.gif';
const _gifAbdominalCrunchCabo =
    'assets/exercise_gifs/core/41_abdominal_crunch_cabo.gif';
const _gifPranchaIsometrica =
    'assets/exercise_gifs/core/42_prancha_isometrica.gif';
const _gifEsteira = 'assets/exercise_gifs/cardio_opcional/43_esteira.gif';
const _gifBicicletaErgometrica =
    'assets/exercise_gifs/cardio_opcional/44_bicicleta_ergometrica.gif';
const _gifEliptico = 'assets/exercise_gifs/cardio_opcional/45_eliptico.gif';
const _gifEscada = 'assets/exercise_gifs/cardio_opcional/46_escada.gif';

final Map<String, String> _normalizedExactCatalog = {
  for (final entry in exerciseAnimationAssetsByName.entries)
    _normalizeKey(entry.key): entry.value,
};

String _normalizeKey(String input) {
  final lower = input.trim().toLowerCase();
  const replacements = {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ñ': 'n',
  };
  final buffer = StringBuffer();
  for (var i = 0; i < lower.length; i++) {
    final ch = lower[i];
    buffer.write(replacements[ch] ?? ch);
  }
  return buffer
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

bool _containsAny(String text, List<String> terms) {
  for (final term in terms) {
    if (text.contains(term)) return true;
  }
  return false;
}

bool _hasWord(String text, List<String> words) {
  final tokens = text.split(' ');
  for (final word in words) {
    if (tokens.contains(word)) return true;
  }
  return false;
}

/// Resolves any exercise (standard, custom, imported, AI-generated, or variant)
/// to the closest bundled animated GIF path. Always returns a valid bundled
/// `.gif` path so exercises never fall back to SVG icons.
String exerciseAnimationAssetForName(
  String exerciseName, {
  Exercise? exercise,
  String? primaryMuscleGroup,
  String? movementPattern,
  String? equipment,
  bool isCustom = false,
}) {
  final direct = exerciseAnimationAssetsByName[exerciseName.trim().toLowerCase()];
  if (direct != null) return direct;

  final norm = _normalizeKey(exerciseName);
  if (norm.isNotEmpty) {
    final exactNormalized = _normalizedExactCatalog[norm];
    if (exactNormalized != null) return exactNormalized;
  }

  final effectiveEquipment = _normalizeKey(
    equipment ?? exercise?.equipment ?? '',
  );
  final effectiveMuscle = _normalizeKey(
    primaryMuscleGroup ?? exercise?.primaryMuscleGroup ?? '',
  );
  final effectivePattern = _normalizeKey(
    movementPattern ?? exercise?.movementPattern ?? '',
  );

  final byName = _matchByNormalizedName(
    norm,
    equipment: effectiveEquipment,
    muscle: effectiveMuscle,
  );
  if (byName != null) return byName;

  final byMetadata = _matchByMetadata(
    movementPattern: effectivePattern,
    primaryMuscleGroup: effectiveMuscle,
    equipment: effectiveEquipment,
  );
  if (byMetadata != null) return byMetadata;

  return defaultExerciseAnimationAsset;
}

/// Converts a bundled `.gif` animation path to its matching `.webp` still preview.
String exercisePreviewAssetFromAnimation(String animationPath) {
  return animationPath
      .replaceFirst('assets/exercise_gifs/', 'assets/exercise_gifs/previews/')
      .replaceFirst(RegExp(r'\.gif$'), '.webp');
}

/// Resolves any exercise to its bundled `.webp` still preview path.
String exercisePreviewAssetForName(
  String exerciseName, {
  Exercise? exercise,
  String? primaryMuscleGroup,
  String? movementPattern,
  String? equipment,
  bool isCustom = false,
}) {
  final animationPath = exerciseAnimationAssetForName(
    exerciseName,
    exercise: exercise,
    primaryMuscleGroup: primaryMuscleGroup,
    movementPattern: movementPattern,
    equipment: equipment,
    isCustom: isCustom,
  );
  return exercisePreviewAssetFromAnimation(animationPath);
}

String? _matchByNormalizedName(
  String norm, {
  required String equipment,
  required String muscle,
}) {
  if (norm.isEmpty) return null;

  final isDumbbell =
      _containsAny(norm, ['halter', 'dumbbell', 'hbc']) ||
      _hasWord(norm, ['db']) ||
      equipment == 'dumbbell';
  final isMachine =
      _containsAny(norm, [
        'maquina',
        'articulad',
        'machine',
        'convergente',
        'aparelho',
      ]) ||
      equipment == 'machine';
  final isCable =
      _containsAny(norm, ['cabo', 'polia', 'cable', 'corda']) ||
      equipment == 'cable';
  final isBarbell =
      _containsAny(norm, ['barra', 'barbell', 'smith']) ||
      _hasWord(norm, ['ez', 'w']) ||
      equipment == 'barbell';

  // 1. Core / Abs / Isometric holds (checked before bicicleta/elevacao/cabo)
  if (_containsAny(norm, [
    'pegada estatica',
    'dead hang',
    'suspensao na barra',
    'suspensao',
    'bar hang',
    'pendurado',
  ])) {
    return _gifBarraFixa;
  }
  if (_containsAny(norm, [
    'wall sit',
    'cadeirinha isometrica',
    'cadeirinha',
  ])) {
    return _gifAgachamentoLivreBarra;
  }
  if (_containsAny(norm, [
    'farmer walk',
    'farmers walk',
    'passeio do fazendeiro',
    'caminhada do fazendeiro',
    'suitcase carry',
  ])) {
    return _gifPassadaAfundoHalteres;
  }
  if (_containsAny(norm, [
    'prancha',
    'plank',
    'isometria',
    'hollow',
    'dead bug',
    'bird dog',
    'vacuum',
    'pallof',
    'l sit',
    'superman',
    'ponte isometrica',
  ])) {
    return _gifPranchaIsometrica;
  }
  if (_containsAny(norm, [
    'abdominal',
    'abdomen',
    'crunch',
    'obliquo',
    'supra',
    'infra',
    'roda abdominal',
    'ab wheel',
    'sit up',
    'situp',
    'russian twist',
    'canivete',
    'elevacao de pernas',
    'elevacao de perna',
    'elevacao de joelhos',
    'elevacao de joelho',
    'leg raise',
    'knee raise',
    'abs',
  ])) {
    return _gifAbdominalCrunchCabo;
  }

  // 2. Cardio
  if (_containsAny(norm, ['eliptico', 'transport', 'elliptical'])) {
    return _gifEliptico;
  }
  if (_containsAny(norm, ['escada', 'stair', 'stepper'])) {
    return _gifEscada;
  }
  if (_containsAny(norm, [
    'bicicleta',
    'bike',
    'spinning',
    'ergometrica',
    'ciclismo',
    'cycling',
    'remo ergometrico',
  ])) {
    return _gifBicicletaErgometrica;
  }
  if (_containsAny(norm, [
    'esteira',
    'treadmill',
    'caminhada',
    'corrida',
    'trote',
    'walking',
    'running',
    'jogging',
    'hiit',
    'aerobico',
    'cardio',
    'corda naval',
    'pular corda',
    'burpee',
    'polichinelo',
  ])) {
    return _gifEsteira;
  }

  // 3. Posterior Deltoid / Face Pull (before crucifixo/peck deck/voador/puxada)
  if (_containsAny(norm, [
    'face pull',
    'facepull',
    'rotacao externa',
    'manguito',
  ])) {
    return _gifFacePullCabo;
  }
  if (_containsAny(norm, [
    'crucifixo inverso',
    'crucifixo invertido',
    'peck deck inverso',
    'pec deck inverso',
    'voador inverso',
    'voador invertido',
    'reverse fly',
    'rear delt',
    'posterior de ombro',
    'deltoide posterior',
    'ombro posterior',
  ])) {
    return _gifCrucifixoInversoMaquina;
  }

  // 4. Chest
  if (_containsAny(norm, [
    'peck deck',
    'pec deck',
    'voador',
    'crucifixo',
    'crossover',
    'cross over',
    'chest fly',
    'cable fly',
    'fly peitoral',
  ]) || _hasWord(norm, ['fly'])) {
    return _gifPeckDeck;
  }
  if (_containsAny(norm, [
    'flexao de braco',
    'flexao no solo',
    'flexao de solo',
    'push up',
    'pushup',
    'apoio no solo',
  ])) {
    return _gifFlexaoBraco;
  }
  if (_containsAny(norm, [
    'supino',
    'bench press',
    'chest press',
    'press peitoral',
    'peitoral maquina',
  ])) {
    if (_containsAny(norm, ['inclinad', 'incline'])) {
      if (isMachine) return _gifSupinoMaquina;
      if (isBarbell && !isDumbbell) return _gifSupinoRetoBarra;
      return _gifSupinoInclinadoHalteres;
    }
    if (isMachine) return _gifSupinoMaquina;
    if (isDumbbell) return _gifSupinoRetoHalteres;
    return _gifSupinoRetoBarra;
  }
  if (_containsAny(norm, ['mergulho', 'paralelas', 'dips']) ||
      _hasWord(norm, ['dip'])) {
    if (_containsAny(norm, ['peito', 'peitoral', 'chest']) ||
        muscle == 'chest') {
      return _gifFlexaoBraco;
    }
    return _gifTricepsPoliaCorda;
  }

  // 5. Arms (Triceps & Biceps before generic polia/barra/coice)
  if (_containsAny(norm, [
    'triceps',
    'tricep',
    'skull crusher',
    'skullcrusher',
    'french press',
    'pushdown',
  ])) {
    if (_containsAny(norm, ['coice', 'kickback'])) {
      return _gifTricepsPoliaCorda;
    }
    if (_containsAny(norm, [
      'testa',
      'frances',
      'skull',
      'french',
      'overhead',
      'acima da cabeca',
      'deitado',
    ])) {
      return _gifTricepsTestaBarra;
    }
    return _gifTricepsPoliaCorda;
  }
  if (_containsAny(norm, ['rosca', 'biceps', 'bicep']) ||
      (_hasWord(norm, ['curl']) &&
          !_containsAny(norm, ['leg', 'hamstring', 'nordic', 'flexora']))) {
    if (_containsAny(norm, ['punho', 'antebraco', 'wrist'])) {
      return _gifRoscaDiretaBarra;
    }
    if (_containsAny(norm, ['martelo', 'hammer', 'braquial', 'neutr'])) {
      return _gifRoscaMarteloHalteres;
    }
    if (_containsAny(norm, [
          'alternad',
          'inclinad',
          'concentrad',
          'spider',
        ]) ||
        (isDumbbell && !_containsAny(norm, ['scott', 'direta', 'barra']))) {
      return _gifRoscaAlternadaHalteres;
    }
    return _gifRoscaDiretaBarra;
  }
  if (_containsAny(norm, ['antebraco', 'punho', 'wrist curl', 'forearm'])) {
    return _gifRoscaDiretaBarra;
  }

  // 6. Shoulders
  if (_containsAny(norm, [
    'desenvolvimento',
    'shoulder press',
    'overhead press',
    'military press',
    'arnold press',
    'press militar',
    'press ombro',
  ]) || _hasWord(norm, ['ohp'])) {
    if (_containsAny(norm, [
          'militar',
          'military',
          'em pe',
          'standing',
          'smith',
        ]) ||
        (isBarbell && !isDumbbell && !isMachine)) {
      return _gifDesenvolvimentoMilitarBarra;
    }
    return _gifDesenvolvimentoHalteres;
  }
  if (_containsAny(norm, ['encolhimento', 'shrug'])) {
    return _gifLevantamentoTerra;
  }
  if (_containsAny(norm, [
    'elevacao lateral',
    'elevacao frontal',
    'lateral raise',
    'front raise',
    'abducao de ombro',
    'remada alta',
    'upright row',
    'trapezio',
  ])) {
    return _gifElevacaoLateralHalteres;
  }

  // 7. Back
  if (_containsAny(norm, [
    'barra fixa',
    'pull up',
    'pullup',
    'chin up',
    'chinup',
    'graviton',
  ])) {
    return _gifBarraFixa;
  }
  if (_containsAny(norm, [
    'puxada',
    'puxador',
    'pulldown',
    'lat pull',
    'pullover',
    'pull over',
  ])) {
    if (_containsAny(norm, [
      'triangulo',
      'fechad',
      'neutr',
      'close grip',
      'v bar',
    ])) {
      return _gifPuxadaTrianguloCabo;
    }
    if (isMachine && !isCable) return _gifPuxadaMaquina;
    return _gifPuxadaFrontalCabo;
  }
  if (_containsAny(norm, ['remada', 'serrote']) || _hasWord(norm, ['row'])) {
    if (_containsAny(norm, ['unilateral', 'serrote', 'one arm', 'kroc']) ||
        (isDumbbell && !_containsAny(norm, ['curvada', 'barra', 'baixa']))) {
      return _gifRemadaUnilateralHalter;
    }
    if (_containsAny(norm, ['baixa', 'triangulo', 'seated']) || isCable) {
      return _gifRemadaBaixaCabo;
    }
    if (isMachine || _containsAny(norm, ['apoiad', 'chest supported'])) {
      return _gifRemadaMaquina;
    }
    return _gifRemadaCurvadaBarra;
  }

  // 8. Legs & Glutes
  if (_containsAny(norm, ['bulgaro', 'bulgarian', 'split squat'])) {
    return _gifAgachamentoBulgaroHalteres;
  }
  if (_containsAny(norm, ['hack', 'pendulo', 'pendulum', 'sissy'])) {
    return _gifHackSquat;
  }
  if (_containsAny(norm, [
    'leg press',
    'legpress',
    'leg 45',
    'prensa de perna',
    'leg horizontal',
  ])) {
    return _gifLegPress45;
  }
  if (_containsAny(norm, ['agachamento', 'squat', 'goblet'])) {
    return _gifAgachamentoLivreBarra;
  }
  if (_containsAny(norm, [
    'passada',
    'afundo',
    'avanco',
    'lunge',
    'step up',
    'stepup',
    'subida no banco',
    'recuo',
  ])) {
    return _gifPassadaAfundoHalteres;
  }
  if (_containsAny(norm, [
    'elevacao pelvica',
    'hip thrust',
    'ponte de gluteo',
    'glute bridge',
    'pelvica',
    'elevacao de quadril',
  ])) {
    return _gifElevacaoPelvicaBarra;
  }
  if (_containsAny(norm, ['stiff', 'romeno', 'romanian']) ||
      _hasWord(norm, ['rdl'])) {
    return _gifStiffBarra;
  }
  if (_containsAny(norm, [
    'levantamento terra',
    'deadlift',
    'rack pull',
    'trap bar',
    'hexagonal',
    'good morning',
    'bom dia',
    'hiperextensao',
    'banco romano',
    'lombar',
  ]) || _hasWord(norm, ['terra'])) {
    return _gifLevantamentoTerra;
  }
  if (_containsAny(norm, [
    'extensora',
    'extensao de joelho',
    'leg extension',
  ])) {
    return _gifCadeiraExtensora;
  }
  if (_containsAny(norm, [
    'flexora',
    'leg curl',
    'flexao de joelho',
    'nordic',
  ])) {
    if (_containsAny(norm, [
      'mesa',
      'deitad',
      'lying',
      'em pe',
      'unilateral',
      'nordic',
    ])) {
      return _gifMesaFlexora;
    }
    return _gifCadeiraFlexora;
  }
  if (_containsAny(norm, [
    'abdutora',
    'abducao',
    'abduction',
    'gluteo medio',
    'clamshell',
    'monster walk',
  ])) {
    return _gifCadeiraAbdutora;
  }
  if (_containsAny(norm, ['adutora', 'aducao', 'adduction'])) {
    return _gifCadeiraAdutora;
  }
  if (_containsAny(norm, [
    'coice',
    'kickback',
    'gluteo',
    'glute',
    'quatro apoios',
    '4 apoios',
    'caneleira',
  ])) {
    return _gifGluteoCaboCoice;
  }
  if (_containsAny(norm, [
    'panturrilha',
    'flexao plantar',
    'gemeos',
    'soleo',
    'calf',
    'calves',
  ])) {
    if (_containsAny(norm, ['sentad', 'soleo', 'seated'])) {
      return _gifPanturrilhaSentadoMaquina;
    }
    return _gifPanturrilhaEmPeMaquina;
  }

  return null;
}

String? _matchByMetadata({
  required String movementPattern,
  required String primaryMuscleGroup,
  required String equipment,
}) {
  // 1. Movement pattern
  switch (movementPattern) {
    case 'cardio':
      return _gifEsteira;
    case 'horizontal push':
    case 'empurrar horizontal':
      if (equipment == 'dumbbell') return _gifSupinoRetoHalteres;
      if (equipment == 'machine') return _gifSupinoMaquina;
      if (equipment == 'bodyweight') return _gifFlexaoBraco;
      return _gifSupinoRetoBarra;
    case 'vertical push':
    case 'empurrar vertical':
      if (equipment == 'barbell') return _gifDesenvolvimentoMilitarBarra;
      return _gifDesenvolvimentoHalteres;
    case 'horizontal pull':
    case 'puxar horizontal':
      if (equipment == 'cable') return _gifRemadaBaixaCabo;
      if (equipment == 'dumbbell') return _gifRemadaUnilateralHalter;
      if (equipment == 'machine') return _gifRemadaMaquina;
      return _gifRemadaCurvadaBarra;
    case 'vertical pull':
    case 'puxar vertical':
      if (equipment == 'bodyweight') return _gifBarraFixa;
      if (equipment == 'machine') return _gifPuxadaMaquina;
      return _gifPuxadaFrontalCabo;
    case 'squat':
    case 'agachar':
      if (equipment == 'machine') return _gifLegPress45;
      return _gifAgachamentoLivreBarra;
    case 'lunge':
      return _gifPassadaAfundoHalteres;
    case 'hinge':
    case 'dobradica quadril':
      if (primaryMuscleGroup == 'glutes' || primaryMuscleGroup == 'gluteos') {
        return _gifElevacaoPelvicaBarra;
      }
      return _gifStiffBarra;
    case 'core':
    case 'anti rotation':
    case 'carry':
      return _gifPranchaIsometrica;
  }

  // 2. Primary muscle group
  switch (primaryMuscleGroup) {
    case 'chest':
    case 'peito':
    case 'peitoral':
      if (equipment == 'machine') return _gifSupinoMaquina;
      if (equipment == 'dumbbell') return _gifSupinoRetoHalteres;
      if (equipment == 'bodyweight') return _gifFlexaoBraco;
      return _gifSupinoRetoBarra;
    case 'back':
    case 'costas':
    case 'dorsal':
      if (equipment == 'cable') return _gifRemadaBaixaCabo;
      if (equipment == 'machine') return _gifRemadaMaquina;
      if (equipment == 'dumbbell') return _gifRemadaUnilateralHalter;
      return _gifRemadaCurvadaBarra;
    case 'quadriceps':
    case 'legs':
    case 'pernas':
      if (equipment == 'machine') return _gifCadeiraExtensora;
      return _gifAgachamentoLivreBarra;
    case 'hamstrings':
    case 'posterior':
    case 'posterior coxa':
      if (equipment == 'barbell' || equipment == 'dumbbell') {
        return _gifStiffBarra;
      }
      return _gifCadeiraFlexora;
    case 'glutes':
    case 'gluteos':
      if (equipment == 'cable') return _gifGluteoCaboCoice;
      return _gifElevacaoPelvicaBarra;
    case 'calves':
    case 'panturrilha':
      return _gifPanturrilhaEmPeMaquina;
    case 'posterior deltoid':
    case 'ombro posterior':
      return _gifCrucifixoInversoMaquina;
    case 'lateral deltoid':
    case 'ombro lateral':
      return _gifElevacaoLateralHalteres;
    case 'anterior deltoid':
    case 'shoulders':
    case 'ombros':
    case 'traps':
    case 'trapezio':
      if (equipment == 'barbell') return _gifDesenvolvimentoMilitarBarra;
      return _gifDesenvolvimentoHalteres;
    case 'biceps':
    case 'arms':
    case 'bracos':
    case 'forearms':
    case 'antebraco':
      if (equipment == 'dumbbell') return _gifRoscaAlternadaHalteres;
      return _gifRoscaDiretaBarra;
    case 'triceps':
      if (equipment == 'barbell' || equipment == 'dumbbell') {
        return _gifTricepsTestaBarra;
      }
      return _gifTricepsPoliaCorda;
    case 'abs':
    case 'obliques':
    case 'core':
      return _gifAbdominalCrunchCabo;
    case 'lower back':
    case 'lombar':
      return _gifLevantamentoTerra;
    case 'cardio':
      return _gifEsteira;
  }

  return null;
}
