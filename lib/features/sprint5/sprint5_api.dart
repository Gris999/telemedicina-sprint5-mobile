import '../../core/config/api_config.dart';
import '../../core/network/api_client.dart';

/// Cliente de los endpoints del Sprint 5 (CU37-CU48) para el paciente.
class Sprint5Api {
  final ApiClient _c = ApiClient();
  String get _b => '${ApiConfig.baseUrl}/api/v1';

  Future<dynamic> plantillaVigente([String tipo = 'TELECONSULTA']) => _c.get('$_b/consentimientos/plantilla-vigente?tipo=$tipo');
  Future<dynamic> firmar(int idPlantilla, String firmaPng, String dispositivo, {required String metodo, String? password}) =>
      _c.post('$_b/consentimientos', body: {'id_plantilla': idPlantilla, 'firma_png': firmaPng, 'biometria_ok': password == null,
        'dispositivo': dispositivo, 'metodo': metodo, if (password != null) 'password': password});
  Future<dynamic> misConsentimientos() => _c.get('$_b/consentimientos/mios');
  Future<dynamic> revocar(int id, String motivo) => _c.post('$_b/consentimientos/$id/revocar', body: {'motivo': motivo});

  Future<dynamic> ingresarSala(Map<String, dynamic> prueba) => _c.post('$_b/sala-espera/ingresar', body: prueba);
  Future<dynamic> estadoSala(int id) => _c.get('$_b/sala-espera/$id/estado');
  Future<dynamic> misMovilidades() => _c.get('$_b/exploracion/movilidad/0');
  Future<dynamic> misTos() => _c.get('$_b/analisis-tos/mios');
  Future<dynamic> salaMedico() => _c.get('$_b/sala-espera');
  Future<dynamic> admitirPaciente(int id) => _c.post('$_b/sala-espera/$id/admitir', body: {});
  Future<dynamic> salirSala(int id) => _c.post('$_b/sala-espera/$id/salir', body: {});

  Future<dynamic> verificarIdentidad(List<double> doc, List<double> selfie) => _c.post('$_b/identidad/verificar',
      body: {'vector_documento': doc, 'vector_selfie': selfie, 'prueba_vida_ok': true});

  Future<dynamic> miVerificacion() => _c.get('$_b/identidad/mia');
  /// CU39: envía el carnet y la selfie (base64) para que DeepFace compare los rostros en el servidor.
  Future<dynamic> verificarIdentidadFotos(String carnet, String selfie) => _c.post('$_b/identidad/verificar-fotos',
      body: {'foto_documento': carnet, 'selfie': selfie, 'prueba_vida_ok': true});
  Future<dynamic> movilidad(String articulacion, List<double> angulos) =>
      _c.post('$_b/exploracion/movilidad', body: {'articulacion': articulacion, 'angulos': angulos});

  Future<dynamic> crearAsincrona(String descripcion, List<String> fotos) =>
      _c.post('$_b/consultas-asincronas', body: {'descripcion': descripcion, 'fotos': fotos});
  Future<dynamic> misAsincronas() => _c.get('$_b/consultas-asincronas');

  Future<dynamic> analizarTos(int fs, List<double> muestras) => _c.post('$_b/analisis-tos', body: {'fs': fs, 'muestras': muestras});

  Future<dynamic> registrarToma(Map<String, dynamic> datos) => _c.post('$_b/tomas-medicamento', body: datos);
  /// CU45: el servidor reconoce la pastilla con el modelo YOLO entrenado y registra la toma.
  Future<dynamic> registrarTomaFoto(Map<String, dynamic> datos) => _c.post('$_b/tomas-medicamento/foto', body: datos);
}
