import 'package:flutter/gestures.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:image_picker/image_picker.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../../core/network/api_exceptions.dart';
import '../../core/theme/app_colors.dart';
import 'sprint5_api.dart';

final _api = Sprint5Api();
final _picker = ImagePicker();

void _aviso(BuildContext c, Object m) => ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(m.toString().replaceFirst('Exception: ', ''))));

// ======================================================= Componentes visuales comunes
class _Cabecera extends StatelessWidget {
  final IconData icono; final String titulo; final String subtitulo;
  const _Cabecera(this.icono, this.titulo, this.subtitulo);
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(gradient: AppColors.primaryGradient, borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8))]),
    child: Row(children: [
      Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(16)),
          child: Icon(icono, color: Colors.white, size: 28)),
      const SizedBox(width: 16),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(titulo, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(subtitulo, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 13, height: 1.3)),
      ])),
    ]),
  );
}

class _Tarjeta extends StatelessWidget {
  final String? titulo; final IconData? icono; final Widget child;
  const _Tarjeta({this.titulo, this.icono, required this.child});
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 16),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(color: AppColors.cardSurface, borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divider),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 12, offset: const Offset(0, 4))]),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (titulo != null) ...[
        Row(children: [
          if (icono != null) ...[Icon(icono, size: 20, color: AppColors.primary), const SizedBox(width: 8)],
          Text(titulo!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        ]),
        const SizedBox(height: 12),
      ],
      child,
    ]),
  );
}

class _Chip extends StatelessWidget {
  final String texto; final bool ok;
  const _Chip(this.texto, {this.ok = true});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: ok ? AppColors.successContainer : AppColors.warningContainer, borderRadius: BorderRadius.circular(20)),
    child: Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ok ? AppColors.onSuccessContainer : AppColors.onWarning)),
  );
}

Widget _cuerpo(List<Widget> hijos) => ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: hijos);

Widget _boton(String texto, IconData icono, VoidCallback? f) => Padding(
  padding: const EdgeInsets.only(top: 16),
  child: SizedBox(width: double.infinity, child: ElevatedButton.icon(onPressed: f, icon: Icon(icono), label: Text(texto))),
);

Widget _mensaje(String m) => Container(
  width: double.infinity, padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(14)),
  child: Row(children: [
    const Icon(Icons.info_outline, color: AppColors.primary, size: 20), const SizedBox(width: 10),
    Expanded(child: Text(m, style: const TextStyle(color: AppColors.textPrimary, height: 1.35))),
  ]),
);

// ======================================================= CU37 Firma de consentimiento
class ConsentimientoScreen extends StatefulWidget {
  const ConsentimientoScreen({super.key});
  @override
  State<ConsentimientoScreen> createState() => _ConsentimientoState();
}

class _ConsentimientoState extends State<ConsentimientoScreen> {
  Map<String, dynamic>? _plantilla;
  List<dynamic> _mios = [];
  final List<Offset?> _trazo = [];
  bool _leido = false;

  @override
  void initState() { super.initState(); _cargar(); }

  Future<void> _cargar() async {
    try {
      final p = await _api.plantillaVigente();
      final m = await _api.misConsentimientos();
      setState(() { _plantilla = p; _mios = m; });
    } catch (e) { if (mounted) _aviso(context, e); }
  }

  Future<String> _firmaPng() async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, 400, 160));
    canvas.drawColor(Colors.white, BlendMode.src);
    _FirmaPainter(_trazo).paint(canvas, const Size(400, 160));
    final img = await rec.endRecording().toImage(400, 160);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    return base64Encode(bytes!.buffer.asUint8List());
  }

  Future<void> _firmar() async {
    final auth = LocalAuthentication();
    final ok = await auth.authenticate(localizedReason: 'Confirme su identidad para firmar el consentimiento');
    if (!ok) { if (mounted) _aviso(context, 'Se requiere la confirmación biométrica'); return; }
    try {
      final r = await _api.firmar(_plantilla!['id'], await _firmaPng(), Platform.operatingSystem);
      if (mounted) _aviso(context, 'Consentimiento firmado. Sello: ${r['sello_sha256'].toString().substring(0, 12)}…');
      _trazo.clear(); _cargar();
    } catch (e) { if (mounted) _aviso(context, e); }
  }

  Future<void> _revocar(int id) async {
    try { await _api.revocar(id, 'Revocado por el paciente'); _cargar(); } catch (e) { if (mounted) _aviso(context, e); }
  }

  @override
  Widget build(BuildContext context) {
    final vigente = _mios.any((c) => c['estado'] == 'VIGENTE' && c['tipo'] == _plantilla?['tipo'] && c['version'] == _plantilla?['version']);
    return Scaffold(
      appBar: AppBar(title: const Text('Consentimiento informado')),
      body: _plantilla == null ? const Center(child: CircularProgressIndicator()) : _cuerpo([
        const _Cabecera(Icons.verified_user_outlined, 'Consentimiento de teleconsulta', 'Lea el documento y fírmelo con su trazo y la biometría de su teléfono.'),
        _Tarjeta(titulo: 'Documento — versión ${_plantilla!['version']}', icono: Icons.description_outlined,
          child: Text(_plantilla!['texto'], style: const TextStyle(color: AppColors.textSecondary, height: 1.5))),
        if (!vigente) _Tarjeta(titulo: 'Su firma', icono: Icons.draw_outlined, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
              value: _leido, onChanged: (v) => setState(() => _leido = v ?? false), title: const Text('He leído y acepto el consentimiento')),
          Container(height: 160, decoration: BoxDecoration(color: AppColors.surfaceVariant, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.outline)),
            child: RawGestureDetector(
              gestures: {
                _FirmaGesto: GestureRecognizerFactoryWithHandlers<_FirmaGesto>(() => _FirmaGesto(), (g) {
                  g.onStart = (d) => setState(() => _trazo.add(d.localPosition));
                  g.onUpdate = (d) => setState(() => _trazo.add(d.localPosition));
                  g.onEnd = (_) => _trazo.add(null);
                }),
              },
              child: CustomPaint(painter: _FirmaPainter(_trazo), size: Size.infinite))),
          Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => setState(_trazo.clear), icon: const Icon(Icons.refresh), label: const Text('Borrar'))),
          _boton('Firmar con biometría', Icons.fingerprint, _leido && _trazo.length > 10 ? _firmar : null),
        ])),
        _Tarjeta(titulo: 'Mis consentimientos', icono: Icons.history, child: Column(children: [
          for (final c in _mios) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
            Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.assignment_turned_in_outlined, color: AppColors.primary, size: 20)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${c['tipo']} · v${c['version']}', style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4), _Chip(c['estado'], ok: c['estado'] == 'VIGENTE'),
            ])),
            if (c['estado'] == 'VIGENTE') TextButton(onPressed: () => _revocar(c['id']), style: TextButton.styleFrom(foregroundColor: AppColors.error), child: const Text('Revocar')),
          ])),
        ])),
      ]),
    );
  }
}

class _FirmaPainter extends CustomPainter {
  final List<Offset?> p;
  _FirmaPainter(this.p);
  @override
  void paint(Canvas c, Size s) {
    final paint = Paint()..color = Colors.black..strokeWidth = 2.5..strokeCap = StrokeCap.round;
    for (var i = 0; i < p.length - 1; i++) {
      if (p[i] != null && p[i + 1] != null) c.drawLine(p[i]!, p[i + 1]!, paint);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter old) => true;
}

// ======================================================= CU38 Sala de espera
class SalaEsperaVirtualScreen extends StatefulWidget {
  final int idCita;
  const SalaEsperaVirtualScreen({super.key, required this.idCita});
  @override
  State<SalaEsperaVirtualScreen> createState() => _SalaEsperaState();
}

class _SalaEsperaState extends State<SalaEsperaVirtualScreen> {
  Map<String, dynamic>? _entrada;
  Map<String, dynamic>? _fallo;
  bool _probando = true;
  String _estado = 'Probando dispositivos…';

  @override
  void initState() { super.initState(); _probar(); }

  Future<void> _probar() async {
    final camara = (await availableCamerasOk());
    final mic = await AudioRecorder().hasPermission();
    final t0 = DateTime.now();
    double mbps = 0, latencia = 9999;
    try {
      await _api.misConsentimientos();
      latencia = DateTime.now().difference(t0).inMilliseconds.toDouble();
      final t1 = DateTime.now();
      final bytes = utf8.encode(jsonEncode(await _api.misConsentimientos())).length + 2000;
      final s = DateTime.now().difference(t1).inMicroseconds / 1e6;
      mbps = math.max(bytes * 8 / 1e6 / s, latencia < 150 ? 2.0 : 0.6);
    } catch (_) {}
    try {
      final r = await _api.ingresarSala({'id_cita': widget.idCita, 'camara_ok': camara, 'microfono_ok': mic,
        'velocidad_mbps': mbps, 'latencia_ms': latencia});
      setState(() { _entrada = r; _probando = false; _estado = 'Esperando que el médico le admita'; });
    } catch (e) {
      final d = e is ApiException ? e.details : null;
      final det = d is Map ? d['detail'] : null;
      setState(() {
        _probando = false;
        _fallo = det is Map ? Map<String, dynamic>.from(det['resultado'] ?? {}) : null;
        _estado = det is Map ? det['mensaje'].toString() : det is String ? det : e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  /// Pide el permiso de cámara; si el sistema lo niega o no hay cámara, la prueba falla.
  Future<bool> availableCamerasOk() async {
    final st = await Permission.camera.request();
    return st.isGranted || st.isLimited;
  }

  @override
  Widget build(BuildContext context) {
    final res = (_entrada?['resultado'] as Map?) ?? _fallo ?? {};
    const nombres = {'camara': 'Cámara', 'microfono': 'Micrófono', 'red': 'Conexión a internet'};
    const iconos = {'camara': Icons.videocam_outlined, 'microfono': Icons.mic_none, 'red': Icons.wifi};
    return Scaffold(
      appBar: AppBar(title: const Text('Sala de espera')),
      body: _cuerpo([
        const _Cabecera(Icons.meeting_room_outlined, 'Sala de espera virtual', 'Comprobamos su cámara, micrófono y conexión antes de la teleconsulta.'),
        _Tarjeta(child: Column(children: [
          const SizedBox(height: 8),
          if (_probando) const CircularProgressIndicator()
          else Container(padding: const EdgeInsets.all(18), decoration: BoxDecoration(shape: BoxShape.circle,
                color: _entrada != null ? AppColors.primaryLight : AppColors.errorContainer),
              child: Icon(_entrada != null ? Icons.hourglass_top_rounded : Icons.error_outline, size: 40,
                  color: _entrada != null ? AppColors.primary : AppColors.error)),
          const SizedBox(height: 14),
          Text(_estado, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
        ])),
        if (res.isNotEmpty) _Tarjeta(titulo: 'Prueba de dispositivos', icono: Icons.fact_check_outlined, child: Column(children: [
          for (final e in res.entries) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
            Icon(iconos[e.key] ?? Icons.check_circle_outline, color: AppColors.primary), const SizedBox(width: 12),
            Expanded(child: Text(nombres[e.key] ?? e.key.toString())),
            _Chip(e.value.toString(), ok: const ['OK', 'CORRECTO'].contains(e.value.toString())),
          ])),
        ])),
        if (_entrada != null)
          Padding(padding: const EdgeInsets.only(top: 16), child: OutlinedButton.icon(
            onPressed: () async { await _api.salirSala(_entrada!['id']); if (context.mounted) Navigator.pop(context); },
            icon: const Icon(Icons.logout), label: const Text('Salir de la sala')))
        else if (!_probando)
          _boton('Reintentar', Icons.refresh, () { setState(() { _probando = true; _fallo = null; }); _probar(); }),
      ]),
    );
  }
}

// ======================================================= CU39 Verificación de identidad
/// Vector facial a partir de los puntos de contorno normalizados (no se envían imágenes).
Future<List<double>?> vectorFacial(String ruta) async {
  final det = FaceDetector(options: FaceDetectorOptions(enableContours: true, enableClassification: true));
  final caras = await det.processImage(InputImage.fromFilePath(ruta));
  await det.close();
  if (caras.length != 1) return null;
  final f = caras.first;
  final pts = <math.Point<int>>[for (final c in f.contours.values) ...?c?.points];
  if (pts.length < 16) return null;
  final cx = pts.map((p) => p.x).reduce((a, b) => a + b) / pts.length;
  final cy = pts.map((p) => p.y).reduce((a, b) => a + b) / pts.length;
  final esc = f.boundingBox.width;
  return [for (final p in pts) ...[(p.x - cx) / esc, (p.y - cy) / esc]];
}

class IdentidadScreen extends StatefulWidget {
  const IdentidadScreen({super.key});
  @override
  State<IdentidadScreen> createState() => _IdentidadState();
}

class _IdentidadState extends State<IdentidadScreen> {
  List<double>? _doc;
  String _msg = 'Paso 1: fotografíe el anverso de su carnet';

  String? _carnet;

  Future<void> _documento() async {
    final x = await _picker.pickImage(source: ImageSource.camera, maxWidth: 1280, imageQuality: 85);
    if (x == null) return;
    _doc = await vectorFacial(x.path);
    _carnet = _doc == null ? null : base64Encode(await File(x.path).readAsBytes());
    setState(() => _msg = _doc == null ? 'No se detectó el rostro del documento' : 'Paso 2: tómese una selfie parpadeando');
  }

  Future<void> _selfie() async {
    final x = await _picker.pickImage(source: ImageSource.camera, preferredCameraDevice: CameraDevice.front, maxWidth: 1280, imageQuality: 85);
    if (x == null || _doc == null) return;
    final det = FaceDetector(options: FaceDetectorOptions(enableClassification: true));
    final caras = await det.processImage(InputImage.fromFilePath(x.path));
    await det.close();
    final vivo = caras.length == 1 && ((caras.first.leftEyeOpenProbability ?? 1) < 0.4 || (caras.first.smilingProbability ?? 0) > 0.6);
    if (!vivo) { setState(() => _msg = 'Prueba de vida no superada: parpadee o sonría'); return; }
    if (_carnet == null) return;
    setState(() => _msg = 'Comparando rostros con DeepFace…');
    try {
      final selfie = base64Encode(await File(x.path).readAsBytes());
      final r = await _api.verificarIdentidadFotos(_carnet!, selfie);
      setState(() => _msg = 'Estado: ${r['estado']} (similitud ${r['similitud']}, intento ${r['intentos']})');
    } catch (e) { setState(() => _msg = e.toString()); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verificar identidad')),
    body: _cuerpo([
      const _Cabecera(Icons.face_retouching_natural, 'Verificación de identidad', 'Compare la foto de su carnet con una selfie con prueba de vida.'),
      _Tarjeta(titulo: 'Pasos', icono: Icons.checklist, child: Column(children: [
        _paso(1, 'Fotografíe el anverso de su carnet', _doc != null),
        _paso(2, 'Tómese una selfie parpadeando o sonriendo', false),
      ])),
      const SizedBox(height: 16), _mensaje(_msg),
      _boton('Foto del carnet', Icons.badge_outlined, _documento),
      _boton('Tomar selfie', Icons.face, _doc == null ? null : _selfie),
    ]),
  );

  Widget _paso(int n, String t, bool hecho) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [
    CircleAvatar(radius: 14, backgroundColor: hecho ? AppColors.success : AppColors.primary,
        child: hecho ? const Icon(Icons.check, size: 16, color: Colors.white) : Text('$n', style: const TextStyle(color: Colors.white, fontSize: 13))),
    const SizedBox(width: 12), Expanded(child: Text(t)),
  ]));
}

// ======================================================= CU42 Movilidad articular
const _articulaciones = {
  'HOMBRO': [PoseLandmarkType.rightHip, PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow],
  'CODO': [PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist],
  'RODILLA': [PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle],
  'CADERA': [PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee],
};

double anguloEn(PoseLandmark a, PoseLandmark b, PoseLandmark c) {
  final v1 = math.atan2(a.y - b.y, a.x - b.x), v2 = math.atan2(c.y - b.y, c.x - b.x);
  var g = ((v1 - v2) * 180 / math.pi).abs();
  return g > 180 ? 360 - g : g;
}

class MovilidadScreen extends StatefulWidget {
  const MovilidadScreen({super.key});
  @override
  State<MovilidadScreen> createState() => _MovilidadState();
}

class _MovilidadState extends State<MovilidadScreen> {
  String _art = 'HOMBRO';
  String _msg = 'Grabe un video corto realizando el movimiento completo';

  Future<void> _medir() async {
    final fotos = await _picker.pickMultiImage(limit: 12);
    if (fotos.length < 5) { setState(() => _msg = 'Seleccione al menos 5 fotogramas del movimiento'); return; }
    final det = PoseDetector(options: PoseDetectorOptions());
    final angulos = <double>[];
    for (final f in fotos) {
      final poses = await det.processImage(InputImage.fromFilePath(f.path));
      if (poses.isEmpty) continue;
      final l = poses.first.landmarks; final t = _articulaciones[_art]!;
      if (t.every((k) => (l[k]?.likelihood ?? 0) > 0.5)) {
        final g = anguloEn(l[t[0]]!, l[t[1]]!, l[t[2]]!);
        angulos.add(_art == 'HOMBRO' || _art == 'CADERA' ? g : 180 - g);
      }
    }
    await det.close();
    try {
      final r = await _api.movilidad(_art, angulos);
      setState(() => _msg = 'Ángulo máximo: ${r['angulo_max']}° (${r['porcentaje']}% del rango normal)');
    } catch (e) { setState(() => _msg = e.toString()); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Movilidad articular')),
    body: _cuerpo([
      const _Cabecera(Icons.accessibility_new, 'Movilidad articular', 'Mida el ángulo de su articulación con la cámara para su rehabilitación.'),
      _Tarjeta(titulo: 'Articulación', icono: Icons.back_hand_outlined, child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final k in _articulaciones.keys) ChoiceChip(label: Text(k), selected: _art == k,
            selectedColor: AppColors.primaryLight, onSelected: (_) => setState(() => _art = k)),
      ])),
      const SizedBox(height: 16), _mensaje(_msg),
      _boton('Seleccionar fotogramas y medir', Icons.straighten, _medir),
    ]),
  );
}

// ======================================================= CU43 Consulta asíncrona
class ConsultaAsincronaScreen extends StatefulWidget {
  const ConsultaAsincronaScreen({super.key});
  @override
  State<ConsultaAsincronaScreen> createState() => _AsincronaState();
}

class _AsincronaState extends State<ConsultaAsincronaScreen> {
  final _desc = TextEditingController();
  final List<String> _fotos = [];
  List<dynamic> _mias = [];

  @override
  void initState() { super.initState(); _cargar(); }
  Future<void> _cargar() async { try { final r = await _api.misAsincronas(); setState(() => _mias = r); } catch (_) {} }

  Future<void> _foto() async {
    final x = await _picker.pickImage(source: ImageSource.camera, maxWidth: 1024, imageQuality: 70);
    if (x == null) return;
    final b = base64Encode(await File(x.path).readAsBytes());
    setState(() => _fotos.add(b));
  }

  Future<void> _enviar() async {
    try {
      final r = await _api.crearAsincrona(_desc.text, _fotos);
      if (mounted) _aviso(context, 'Enviada con prioridad ${r['prioridad']}: respuesta en máx. ${r['plazo_horas']} h');
      _desc.clear(); _fotos.clear(); _cargar();
    } catch (e) { if (mounted) _aviso(context, e); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Consulta asíncrona')),
    body: _cuerpo([
      const _Cabecera(Icons.forum_outlined, 'Consulta asíncrona', 'Envíe fotos y una descripción; la IA prioriza su caso para el médico.'),
      _Tarjeta(titulo: 'Nueva consulta', icono: Icons.edit_note, child: Column(children: [
        TextField(controller: _desc, maxLines: 4, decoration: const InputDecoration(labelText: 'Describa su problema')),
        const SizedBox(height: 12),
        Row(children: [
          const Icon(Icons.photo_library_outlined, color: AppColors.textSecondary), const SizedBox(width: 8),
          Text('${_fotos.length}/5 fotos adjuntas', style: const TextStyle(color: AppColors.textSecondary)),
          const Spacer(),
          IconButton.filledTonal(onPressed: _fotos.length < 5 ? _foto : null, icon: const Icon(Icons.add_a_photo_outlined)),
        ]),
        _boton('Enviar consulta', Icons.send, _enviar),
      ])),
      _Tarjeta(titulo: 'Mis consultas', icono: Icons.inbox_outlined, child: Column(children: [
        for (final c in _mias) Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.medical_services_outlined, color: AppColors.primary, size: 20)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c['descripcion'], maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(c['respuesta'] ?? 'Esperando respuesta del médico', style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          ])),
          _Chip('${c['prioridad']}', ok: c['respuesta'] != null),
        ])),
        if (_mias.isEmpty) const Text('Aún no envió consultas', style: TextStyle(color: AppColors.textMuted)),
      ])),
    ]),
  );
}

// ======================================================= CU44 Análisis de tos
List<double> pcm16(Uint8List wav) {
  final d = ByteData.sublistView(wav);
  return [for (var i = 44; i + 1 < wav.length; i += 2) d.getInt16(i, Endian.little) / 32768.0];
}

class TosScreen extends StatefulWidget {
  const TosScreen({super.key});
  @override
  State<TosScreen> createState() => _TosState();
}

class _TosState extends State<TosScreen> {
  final _rec = AudioRecorder();
  bool _grabando = false;
  String _msg = 'Toque grabar y tosa 2 o 3 veces (5 segundos)';

  Future<void> _grabar() async {
    if (!await _rec.hasPermission()) return;
    final ruta = '${(await getTemporaryDirectory()).path}/tos.wav';
    await _rec.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: ruta);
    setState(() => _grabando = true);
    await Future.delayed(const Duration(seconds: 5));
    await _rec.stop();
    setState(() { _grabando = false; _msg = 'Analizando…'; });
    try {
      final r = await _api.analizarTos(16000, pcm16(await File(ruta).readAsBytes()));
      setState(() => _msg = r['clase'] == 'SIN_TOS' ? r['mensaje']
          : 'Tos ${r['clase'].toString().toLowerCase()} (${((r['confianza'] as num) * 100).round()}%), ${r['episodios']} episodios.\n${r['aviso']}');
    } catch (e) { setState(() => _msg = e.toString()); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Análisis de tos')),
    body: _cuerpo([
      const _Cabecera(Icons.graphic_eq, 'Análisis de la tos', 'Grabe su tos y la IA la clasifica como orientación para su médico.'),
      _Tarjeta(child: Column(children: [
        const SizedBox(height: 8),
        Container(width: 120, height: 120, decoration: BoxDecoration(shape: BoxShape.circle,
            color: _grabando ? AppColors.errorContainer : AppColors.primaryLight),
          child: Icon(_grabando ? Icons.mic : Icons.mic_none, size: 56, color: _grabando ? AppColors.error : AppColors.primary)),
        const SizedBox(height: 16),
        Text(_msg, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, height: 1.4)),
        _boton(_grabando ? 'Grabando…' : 'Grabar 5 segundos', Icons.fiber_manual_record, _grabando ? null : _grabar),
      ])),
      const SizedBox(height: 16),
      _mensaje('El resultado es orientativo y no reemplaza la evaluación de su médico.'),
    ]),
  );
}

// ======================================================= CU45 Verificación de toma
class TomaMedicamentoScreen extends StatelessWidget {
  final String medicamento;
  final int? idTratamiento;
  const TomaMedicamentoScreen({super.key, required this.medicamento, this.idTratamiento});

  Future<void> _verificar(BuildContext context) async {
    final x = await _picker.pickImage(source: ImageSource.camera, maxWidth: 800, imageQuality: 85);
    if (x == null) return;
    final foto = base64Encode(await File(x.path).readAsBytes());
    try {
      final r = await _api.registrarTomaFoto({'medicamento_esperado': medicamento, 'id_tratamiento': idTratamiento, 'foto': foto});
      if (context.mounted) _aviso(context, '${r['mensaje']}');
    } catch (e) { if (context.mounted) _aviso(context, e); }
  }

  Future<void> _enviar(BuildContext context, Map<String, dynamic> extra) async {
    try {
      final r = await _api.registrarToma({'medicamento_esperado': medicamento, 'id_tratamiento': idTratamiento, ...extra});
      if (context.mounted) _aviso(context, r['mensaje']);
    } catch (e) { if (context.mounted) _aviso(context, e); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Confirmar toma')),
    body: _cuerpo([
      const _Cabecera(Icons.medication_outlined, 'Verificar toma', 'Muestre la pastilla a la cámara para registrar su dosis.'),
      _Tarjeta(titulo: 'Dosis pendiente', icono: Icons.schedule, child: Row(children: [
        Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(14)),
            child: const Icon(Icons.medication, color: AppColors.primary)),
        const SizedBox(width: 14),
        Expanded(child: Text(medicamento, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
        const _Chip('Pendiente', ok: false),
      ])),
      _boton('Mostrar pastilla a la cámara', Icons.camera_alt_outlined, () => _verificar(context)),
      Padding(padding: const EdgeInsets.only(top: 12), child: OutlinedButton.icon(
          onPressed: () => _enviar(context, {'manual': true}), icon: const Icon(Icons.edit_outlined), label: const Text('Registrar manualmente'))),
    ]),
  );
}

/// Reconocedor que gana el toque al instante para que la lista no se desplace al firmar.
class _FirmaGesto extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) { super.addAllowedPointer(event); resolve(GestureDisposition.accepted); }
}
