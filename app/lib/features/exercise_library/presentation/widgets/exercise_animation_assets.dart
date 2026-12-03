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
  'escada / elíptico':
      'assets/exercise_gifs/cardio_opcional/45_eliptico.gif',
  'caminhada inclinada':
      'assets/exercise_gifs/cardio_opcional/43_esteira.gif',
  'escada': 'assets/exercise_gifs/cardio_opcional/46_escada.gif',
  'elíptico': 'assets/exercise_gifs/cardio_opcional/45_eliptico.gif',
};

String? exerciseAnimationAssetForName(
  String exerciseName, {
  bool isCustom = false,
}) {
  if (isCustom) return null;
  return exerciseAnimationAssetsByName[exerciseName.trim().toLowerCase()];
}

String? exercisePreviewAssetForName(
  String exerciseName, {
  bool isCustom = false,
}) {
  final animationPath = exerciseAnimationAssetForName(
    exerciseName,
    isCustom: isCustom,
  );
  if (animationPath == null) return null;
  return animationPath
      .replaceFirst('assets/exercise_gifs/', 'assets/exercise_gifs/previews/')
      .replaceFirst(RegExp(r'\.gif$'), '.webp');
}
