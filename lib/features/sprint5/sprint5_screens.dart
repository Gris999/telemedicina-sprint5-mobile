import 'package:flutter/gestures.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:async';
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

/// Abre la cámara o la galería; si el teléfono lo impide (permiso negado, sin cámara) avisa en vez de no hacer nada.
Future<XFile?> _abrirCamara(BuildContext context, ImageSource origen, {CameraDevice camara = CameraDevice.rear, double maxWidth = 1280, int calidad = 85}) async {
  try {
    return await _picker.pickImage(source: origen, preferredCameraDevice: camara, maxWidth: maxWidth, imageQuality: calidad);
  } catch (e) {
    if (context.mounted) {
      _aviso(context, 'No se pudo abrir la ${origen == ImageSource.camera ? 'cámara' : 'galería'}. '
          'Revise en Ajustes del teléfono que la app tenga permiso de cámara y fotos.');
    }
    return null;
  }
}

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



// ======================================================= Ayudas de experiencia de uso
/// Texto de error entendible para el paciente (sin códigos técnicos).
String textoError(Object e) {
  if (e is ApiException) {
    final d = e.details is Map ? (e.details as Map)['detail'] : null;
    if (d is String) return d;
    if (d is Map && d['mensaje'] != null) return d['mensaje'].toString();
    if (e.statusCode == null) return 'Sin conexión con el servidor. Revise su internet e intente de nuevo.';
    return e.message;
  }
  final t = e.toString().replaceFirst('Exception: ', '');
  return t.contains('SocketException') || t.contains('TimeoutException')
      ? 'Sin conexión con el servidor. Revise su internet e intente de nuevo.' : t;
}

String fechaCorta(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(d.day)}/${dos(d.month)}/${d.year} · ${dos(d.hour)}:${dos(d.minute)}';
}

Future<bool> _confirmar(BuildContext c, String titulo, String texto, {String si = 'Sí, continuar'}) async =>
    await showDialog<bool>(context: c, builder: (c) => AlertDialog(title: Text(titulo), content: Text(texto), actions: [
      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
      FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(si)),
    ])) ?? false;

/// Botón principal que muestra "cargando" mientras trabaja y no se puede tocar dos veces.
class _BotonCarga extends StatefulWidget {
  final String texto; final IconData icono; final Future<void> Function()? accion; final String cargando;
  const _BotonCarga(this.texto, this.icono, this.accion, {this.cargando = 'Enviando…'});
  @override
  State<_BotonCarga> createState() => _BotonCargaState();
}

class _BotonCargaState extends State<_BotonCarga> {
  bool _ocupado = false;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: SizedBox(width: double.infinity, height: 52, child: ElevatedButton.icon(
      onPressed: widget.accion == null || _ocupado ? null : () async {
        setState(() => _ocupado = true);
        try { await widget.accion!(); } finally { if (mounted) setState(() => _ocupado = false); }
      },
      icon: _ocupado ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)) : Icon(widget.icono),
      label: Text(_ocupado ? widget.cargando : widget.texto, style: const TextStyle(fontSize: 16)),
    )),
  );
}

enum _Tono { exito, alerta, error, info }

/// Tarjeta de resultado: un ícono grande, un título claro y una explicación simple.
class _Resultado extends StatelessWidget {
  final _Tono tono; final String titulo; final String detalle; final Widget? extra;
  const _Resultado(this.tono, this.titulo, this.detalle, {this.extra});
  @override
  Widget build(BuildContext context) {
    final (color, fondo, icono) = switch (tono) {
      _Tono.exito => (AppColors.success, AppColors.successContainer, Icons.check_circle_rounded),
      _Tono.alerta => (AppColors.onWarning, AppColors.warningContainer, Icons.warning_amber_rounded),
      _Tono.error => (AppColors.error, AppColors.errorContainer, Icons.cancel_rounded),
      _Tono.info => (AppColors.primary, AppColors.primaryLight, Icons.info_rounded),
    };
    return Container(
      margin: const EdgeInsets.only(top: 16), padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(20), border: Border.all(color: color.withValues(alpha: 0.35))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icono, color: color, size: 32), const SizedBox(width: 12),
          Expanded(child: Text(titulo, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color))),
        ]),
        const SizedBox(height: 10),
        Text(detalle, style: const TextStyle(fontSize: 15, height: 1.45, color: AppColors.textPrimary)),
        if (extra != null) ...[const SizedBox(height: 12), extra!],
      ]),
    );
  }
}

/// Paso numerado que se marca con un visto cuando está hecho.
Widget _paso(int n, String t, bool hecho, {bool activo = false}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: Row(children: [
    CircleAvatar(radius: 15, backgroundColor: hecho ? AppColors.success : (activo ? AppColors.primary : AppColors.outline),
        child: hecho ? const Icon(Icons.check, size: 17, color: Colors.white) : Text('$n', style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700))),
    const SizedBox(width: 12),
    Expanded(child: Text(t, style: TextStyle(fontSize: 15, fontWeight: activo ? FontWeight.w700 : FontWeight.w400,
        color: hecho ? AppColors.textSecondary : AppColors.textPrimary, decoration: hecho ? TextDecoration.lineThrough : null))),
  ]),
);

/// Fila de historial: ícono, título, fecha y una etiqueta.
Widget _filaHistorial(IconData icono, String titulo, String fecha, Widget? etiqueta, {String? detalle}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 7),
  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
        child: Icon(icono, color: AppColors.primary, size: 20)),
    const SizedBox(width: 12),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
      if (detalle != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(detalle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.35))),
      if (fecha.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(fecha, style: const TextStyle(color: AppColors.textMuted, fontSize: 12))),
    ])),
    if (etiqueta != null) etiqueta,
  ]),
);

Widget _vacio(String t) => Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(t, style: const TextStyle(color: AppColors.textMuted)));

// ======================================================= CU37 Firma de consentimiento
const _tiposConsentimiento = {'TELECONSULTA': 'Teleconsulta', 'DATOS': 'Uso y envío de mis datos'};

class ConsentimientoScreen extends StatefulWidget {
  const ConsentimientoScreen({super.key});
  @override
  State<ConsentimientoScreen> createState() => _ConsentimientoState();
}

class _ConsentimientoState extends State<ConsentimientoScreen> {
  String _tipo = 'TELECONSULTA';
  Map<String, dynamic>? _plantilla;
  List<dynamic> _mios = [];
  final List<Offset?> _trazo = [];
  bool _leido = false, _cargando = true;
  String? _error;

  @override
  void initState() { super.initState(); _cargar(); _detectarMetodo(); }

  Future<void> _cargar() async {
    setState(() { _cargando = true; _error = null; });
    try {
      final p = await _api.plantillaVigente(_tipo);
      final m = await _api.misConsentimientos();
      if (m is List) {
        m.sort((a, b) {
          final va = a['estado'] == 'VIGENTE' ? 0 : 1, vb = b['estado'] == 'VIGENTE' ? 0 : 1;
          if (va != vb) return va - vb;
          return '${b['firmado_en'] ?? ''}'.compareTo('${a['firmado_en'] ?? ''}');
        });
      }
      if (mounted) setState(() { _plantilla = p; _mios = m; _cargando = false; });
    } catch (e) {
      if (mounted) setState(() { _error = textoError(e); _cargando = false; });
    }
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

  // Qué puede usar este teléfono para confirmar: rostro, huella, PIN/patrón o (si no tiene nada) la contraseña de la cuenta.
  String _metodo = 'BUSCANDO';

  Future<void> _detectarMetodo() async {
    final auth = LocalAuthentication();
    String m = 'CONTRASENA';
    try {
      final tipos = await auth.getAvailableBiometrics();
      if (tipos.contains(BiometricType.face)) {
        m = 'ROSTRO';
      } else if (tipos.contains(BiometricType.fingerprint)) {
        m = 'HUELLA';
      } else if (tipos.isNotEmpty) {
        m = 'HUELLA_O_ROSTRO'; // Android suele informar solo "strong"/"weak"
      } else if (await auth.isDeviceSupported()) {
        m = 'PIN';
      }
    } catch (_) {}
    if (mounted) setState(() => _metodo = m);
  }

  String get _textoMetodo => switch (_metodo) {
        'ROSTRO' => Platform.isIOS ? 'Face ID' : 'reconocimiento facial',
        'HUELLA' => Platform.isIOS ? 'Touch ID' : 'su huella digital',
        'HUELLA_O_ROSTRO' => 'su huella o rostro',
        'PIN' => 'el PIN o patrón de su teléfono',
        'CONTRASENA' => 'la contraseña de su cuenta (su teléfono no tiene huella ni bloqueo)',
        _ => 'la seguridad de su teléfono',
      };

  IconData get _iconoMetodo => switch (_metodo) {
        'ROSTRO' => Icons.face_retouching_natural,
        'HUELLA' || 'HUELLA_O_ROSTRO' => Icons.fingerprint,
        'PIN' => Icons.pin_outlined,
        _ => Icons.password,
      };

  Future<String?> _pedirContrasena() async {
    final ctrl = TextEditingController();
    return showDialog<String>(context: context, builder: (c) => AlertDialog(
      title: const Text('Confirme que es usted'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Su teléfono no tiene huella, rostro ni bloqueo de pantalla. Escriba la contraseña con la que inicia sesión.'),
        const SizedBox(height: 12),
        TextField(controller: ctrl, obscureText: true, autofocus: true, decoration: const InputDecoration(labelText: 'Contraseña', border: OutlineInputBorder())),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Confirmar')),
      ],
    ));
  }

  Future<void> _firmar() async {
    String? password;
    if (_metodo == 'CONTRASENA') {
      password = await _pedirContrasena();
      if (password == null || password.isEmpty) return;
    } else {
      bool ok = false;
      String? error;
      try {
        ok = await LocalAuthentication().authenticate(localizedReason: 'Confirme que es usted para firmar el consentimiento');
      } catch (e) { error = '$e'; }
      if (!ok) {
        if (error != null && mounted) {
          // el teléfono no pudo usar la biometría: se ofrece la contraseña en su lugar
          setState(() => _metodo = 'CONTRASENA');
          _aviso(context, 'No se pudo usar la seguridad del teléfono. Confirme con su contraseña.');
        } else if (mounted) {
          _aviso(context, 'Firma cancelada: debe confirmar con ${_textoMetodo.split(' (').first}.');
        }
        return;
      }
    }
    try {
      await _api.firmar(_plantilla!['id'], await _firmaPng(), '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
          metodo: _metodo, password: password);
      _trazo.clear(); _leido = false;
      await _cargar();
    } catch (e) { if (mounted) _aviso(context, textoError(e)); }
  }

  Future<void> _revocar(Map c) async {
    final si = await _confirmar(context, '¿Revocar consentimiento?',
        'Si lo revoca, no podrá entrar a teleconsultas${c['tipo'] == 'DATOS' ? ' ni compartir su historia clínica' : ''} hasta que vuelva a firmar.', si: 'Revocar');
    if (!si) return;
    try { await _api.revocar(c['id'], 'Revocado por el paciente'); await _cargar(); } catch (e) { if (mounted) _aviso(context, textoError(e)); }
  }

  @override
  Widget build(BuildContext context) {
    final vigente = _mios.cast<Map>().where((c) => c['estado'] == 'VIGENTE' && c['tipo'] == _plantilla?['tipo'] && c['version'] == _plantilla?['version']).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: const Text('Consentimiento informado')),
      body: _cuerpo([
        const _Cabecera(Icons.verified_user_outlined, 'Consentimiento informado', 'Antes de atenderle a distancia, lea el documento y fírmelo con su dedo.'),
        const SizedBox(height: 16),
        SegmentedButton<String>(
          segments: [for (final e in _tiposConsentimiento.entries) ButtonSegment(value: e.key, label: Text(e.value, textAlign: TextAlign.center))],
          selected: {_tipo}, showSelectedIcon: false,
          onSelectionChanged: (v) { setState(() { _tipo = v.first; _trazo.clear(); _leido = false; }); _cargar(); },
        ),
        if (_cargando) const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
        else if (_error != null) ...[
          _Resultado(_Tono.error, 'No se pudo cargar el documento', _error!),
          _boton('Reintentar', Icons.refresh, _cargar),
        ] else ...[
          if (vigente != null)
            _Resultado(_Tono.exito, 'Ya está firmado', 'Firmó este consentimiento el ${fechaCorta(vigente['firmado_en'])}. No necesita hacer nada más.'),
          _Tarjeta(titulo: 'Documento (versión ${_plantilla!['version']})', icono: Icons.description_outlined,
            child: Text(_plantilla!['texto'], style: const TextStyle(color: AppColors.textSecondary, height: 1.5, fontSize: 14.5))),
          if (vigente == null) _Tarjeta(titulo: 'Firmar', icono: Icons.draw_outlined, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _paso(1, 'Lea el documento de arriba', _leido, activo: !_leido),
            CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
                value: _leido, onChanged: (v) => setState(() => _leido = v ?? false), title: const Text('He leído y acepto el consentimiento')),
            _paso(2, 'Firme con su dedo dentro del recuadro', _trazo.length > 10, activo: _leido && _trazo.length <= 10),
            const SizedBox(height: 8),
            Container(height: 170, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _trazo.isEmpty ? AppColors.outline : AppColors.primary, width: 1.5)),
              child: Stack(children: [
                if (_trazo.isEmpty) const Center(child: Text('✍️  Firme aquí', style: TextStyle(color: AppColors.textMuted, fontSize: 16))),
                Positioned(left: 20, right: 20, bottom: 38, child: Container(height: 1, color: AppColors.divider)),
                RawGestureDetector(
                  gestures: {
                    _FirmaGesto: GestureRecognizerFactoryWithHandlers<_FirmaGesto>(() => _FirmaGesto(), (g) {
                      g.onStart = (d) => setState(() => _trazo.add(d.localPosition));
                      g.onUpdate = (d) => setState(() => _trazo.add(d.localPosition));
                      g.onEnd = (_) => _trazo.add(null);
                    }),
                  },
                  child: CustomPaint(painter: _FirmaPainter(_trazo), size: Size.infinite)),
              ])),
            Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _trazo.isEmpty ? null : () => setState(_trazo.clear),
                icon: const Icon(Icons.refresh), label: const Text('Borrar firma'))),
            _paso(3, 'Confirme con $_textoMetodo', false, activo: _leido && _trazo.length > 10),
            _BotonCarga('Firmar', _iconoMetodo, _leido && _trazo.length > 10 ? _firmar : null, cargando: 'Firmando…'),
          ])),
        ],
        _Tarjeta(titulo: 'Mis consentimientos', icono: Icons.history, child: Column(children: [
          for (final c in _mios) _filaHistorial(Icons.assignment_turned_in_outlined,
              _tiposConsentimiento[c['tipo']] ?? '${c['tipo']}', fechaCorta(c['firmado_en']),
              c['estado'] == 'VIGENTE'
                  ? TextButton(onPressed: () => _revocar(c), style: TextButton.styleFrom(foregroundColor: AppColors.error), child: const Text('Revocar'))
                  : const _Chip('Revocado', ok: false),
              detalle: c['estado'] == 'VIGENTE' ? 'Vigente · versión ${c['version']}' : null),
          if (_mios.isEmpty) _vacio('Todavía no firmó ningún consentimiento.'),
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
  Map<String, dynamic> _prueba = {};
  bool _probando = true, _admitido = false;
  String? _error;
  Timer? _sondeo;
  DateTime _desde = DateTime.now();

  @override
  void initState() { super.initState(); _probar(); }
  @override
  void dispose() { _sondeo?.cancel(); super.dispose(); }

  Future<void> _probar() async {
    setState(() { _probando = true; _error = null; _prueba = {}; });
    final camara = await Permission.camera.request();
    final mic = await AudioRecorder().hasPermission();
    final t0 = DateTime.now();
    double mbps = 0, latencia = 9999;
    try {
      await _api.misConsentimientos();
      latencia = DateTime.now().difference(t0).inMilliseconds.toDouble();
      final t1 = DateTime.now();
      final bytes = utf8.encode(jsonEncode(await _api.misConsentimientos())).length + 2000;
      final s = DateTime.now().difference(t1).inMicroseconds / 1e6;
      mbps = math.max(bytes * 8 / 1e6 / s, latencia < 400 ? 2.0 : 0.6);
    } catch (_) {}
    try {
      final r = await _api.ingresarSala({'id_cita': widget.idCita, 'camara_ok': camara.isGranted || camara.isLimited, 'microfono_ok': mic,
        'velocidad_mbps': mbps, 'latencia_ms': latencia});
      _desde = DateTime.now();
      setState(() { _entrada = r; _prueba = Map<String, dynamic>.from(r['resultado'] ?? {}); _probando = false; });
      _sondeo = Timer.periodic(const Duration(seconds: 4), (_) => _consultar());
    } catch (e) {
      final d = e is ApiException && e.details is Map ? (e.details as Map)['detail'] : null;
      setState(() {
        _probando = false;
        _prueba = d is Map ? Map<String, dynamic>.from(d['resultado'] ?? {}) : {};
        _error = textoError(e);
      });
    }
  }

  Future<void> _consultar() async {
    try {
      final r = await _api.estadoSala(_entrada!['id']);
      if (r['estado'] == 'ADMITIDO' && mounted) { _sondeo?.cancel(); setState(() => _admitido = true); }
      else if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _salir() async {
    _sondeo?.cancel();
    try { await _api.salirSala(_entrada!['id']); } catch (_) {}
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    const nombres = {'camara': 'Cámara', 'microfono': 'Micrófono', 'red': 'Internet'};
    const iconos = {'camara': Icons.videocam_outlined, 'microfono': Icons.mic_none, 'red': Icons.wifi};
    const ayuda = {'camara': 'Permita la cámara en Ajustes > Telemedicina.', 'microfono': 'Permita el micrófono en Ajustes > Telemedicina.',
        'red': 'Acérquese al Wi-Fi o cambie a datos móviles.'};
    final espera = DateTime.now().difference(_desde);
    final necesitaFirma = (_error ?? '').contains('consentimiento');
    return Scaffold(
      appBar: AppBar(title: const Text('Sala de espera')),
      body: _cuerpo([
        const _Cabecera(Icons.meeting_room_outlined, 'Sala de espera virtual', 'Revisamos su cámara, micrófono e internet y le avisamos cuando el médico le haga pasar.'),
        _Tarjeta(titulo: 'Revisión de su equipo', icono: Icons.fact_check_outlined, child: Column(children: [
          for (final k in nombres.keys) _filaHistorial(iconos[k]!, nombres[k]!, '',
              _probando ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : _prueba[k] == null ? const SizedBox() : _Chip(_prueba[k] == 'CORRECTO' ? 'Funciona' : _prueba[k] == 'ADVERTENCIA' ? 'Lento' : 'No funciona',
                      ok: _prueba[k] == 'CORRECTO'),
              detalle: !_probando && _prueba[k] != null && _prueba[k] != 'CORRECTO' ? ayuda[k] : null),
        ])),
        if (_admitido) ...[
          const _Resultado(_Tono.exito, '¡El médico le hizo pasar!', 'Entre ahora a su teleconsulta. Busque un lugar tranquilo y con buena luz.'),
          _boton('Entrar a la teleconsulta', Icons.video_call, () => Navigator.of(context).pushReplacementNamed('/teleconsultas')),
        ] else if (_entrada != null) ...[
          _Resultado(_Tono.info, 'Está en la sala de espera',
              'Su equipo funciona bien. Espere aquí: esta pantalla cambiará sola cuando el médico le haga pasar.\n\nTiempo esperando: ${espera.inMinutes} min ${espera.inSeconds % 60} s',
              extra: const LinearProgressIndicator()),
          if (espera.inMinutes >= 15) const _Resultado(_Tono.alerta, 'El médico se está demorando',
              'Puede seguir esperando aquí. Si pasan más de 30 minutos, llame a recepción del hospital para confirmar su cita.'),
          Padding(padding: const EdgeInsets.only(top: 16), child: OutlinedButton.icon(onPressed: _salir, icon: const Icon(Icons.logout), label: const Text('Salir de la sala'))),
        ] else if (!_probando) ...[
          _Resultado(_Tono.error, necesitaFirma ? 'Falta firmar el consentimiento' : 'No pudo entrar a la sala',
              necesitaFirma ? 'Antes de la teleconsulta debe firmar el consentimiento informado. Es un paso de una sola vez.' : _error ?? ''),
          if (necesitaFirma) _boton('Firmar consentimiento', Icons.draw_outlined, () async {
            await Navigator.of(context).pushNamed('/consentimiento'); _probar();
          }) else _boton('Volver a probar', Icons.refresh, _probar),
        ],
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
  String? _estadoPrevio;

  @override
  void initState() {
    super.initState();
    _api.miVerificacion().then((r) { if (mounted) setState(() => _estadoPrevio = r['estado']?.toString()); }).catchError((_) {});
  }

  String? _carnet, _rutaCarnet;
  bool _analizando = false;
  Map<String, dynamic>? _res;
  String? _aviso2;

  Future<void> _documento() async {
    final x = await _abrirCamara(context, ImageSource.camera);
    if (x == null) return;
    setState(() { _analizando = true; _aviso2 = null; _res = null; });
    List<double>? v;
    try { v = await vectorFacial(x.path); } catch (e) { debugPrint('FaceDetector: $e'); }
    if (!mounted) return;
    setState(() {
      _analizando = false;
      if (v == null) { _carnet = null; _rutaCarnet = null; _aviso2 = 'No encontramos la cara en la foto del carnet. Ponga el carnet sobre una mesa, con buena luz y sin reflejos, y que la foto salga nítida.'; }
      else { _rutaCarnet = x.path; }
    });
    if (v != null) _carnet = base64Encode(await File(x.path).readAsBytes());
  }

  Future<void> _selfie() async {
    final x = await _abrirCamara(context, ImageSource.camera, camara: CameraDevice.front);
    if (x == null || _carnet == null) return;
    setState(() { _analizando = true; _aviso2 = null; });
    final det = FaceDetector(options: FaceDetectorOptions(enableClassification: true));
    List<Face> caras;
    try {
      caras = await det.processImage(InputImage.fromFilePath(x.path));
    } catch (e) {
      setState(() { _analizando = false; _aviso2 = 'Este teléfono no pudo analizar la selfie. Intente otra vez con buena luz.'; });
      return;
    } finally {
      try { await det.close(); } catch (_) {}
    }
    if (caras.length != 1) {
      setState(() { _analizando = false; _aviso2 = caras.isEmpty ? 'No se ve su cara en la selfie. Mire a la cámara con buena luz.' : 'Aparece más de una persona. Tómese la selfie solo/a.'; });
      return;
    }
    final c = caras.first;
    final vivo = (c.smilingProbability ?? 0) > 0.6 || (c.leftEyeOpenProbability ?? 1) < 0.4 || (c.rightEyeOpenProbability ?? 1) < 0.4;
    if (!vivo) {
      setState(() { _analizando = false; _aviso2 = 'Para comprobar que es una persona real (y no una foto), sonría ampliamente o cierre un ojo al tomar la selfie.'; });
      return;
    }
    try {
      final r = await _api.verificarIdentidadFotos(_carnet!, base64Encode(await File(x.path).readAsBytes()));
      setState(() { _res = Map<String, dynamic>.from(r); _analizando = false; });
    } catch (e) { setState(() { _analizando = false; _aviso2 = textoError(e); }); }
  }

  Widget _resultado() {
    final r = _res!;
    final pct = (((r['similitud'] as num?) ?? 0) * 100).round();
    return switch (r['estado']) {
      'VERIFICADO' => _Resultado(_Tono.exito, 'Identidad verificada', 'Su cara coincide con la del carnet (parecido $pct %). Ya puede usar las teleconsultas.'),
      'EN_REVISION' => const _Resultado(_Tono.alerta, 'Lo revisará una persona',
          'No logramos confirmar su identidad después de 3 intentos. Un funcionario del hospital revisará sus fotos y le avisará.'),
      'RECHAZADO' => const _Resultado(_Tono.error, 'Verificación rechazada', 'Comuníquese con recepción del hospital.'),
      _ => _Resultado(_Tono.error, 'Las caras no coinciden',
          'La selfie no se parece lo suficiente a la foto del carnet (parecido $pct %). Intente de nuevo con más luz y mirando de frente. Intento ${r['intentos']} de 3.'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final verificado = _res?['estado'] == 'VERIFICADO' || (_res == null && _estadoPrevio == 'VERIFICADO');
    return Scaffold(
      appBar: AppBar(title: const Text('Verificar identidad')),
      body: _cuerpo([
        const _Cabecera(Icons.face_retouching_natural, 'Verificar identidad', 'Comprobamos que usted es el titular comparando su carnet con una selfie. Las fotos no se guardan.'),
        _Tarjeta(titulo: 'Pasos', icono: Icons.checklist, child: Column(children: [
          _paso(1, 'Foto de la parte delantera de su carnet', _carnet != null, activo: _carnet == null),
          _paso(2, 'Selfie sonriendo ampliamente', verificado, activo: _carnet != null && !verificado),
        ])),
        if (_rutaCarnet != null) Padding(padding: const EdgeInsets.only(top: 12), child: Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(File(_rutaCarnet!), width: 90, height: 60, fit: BoxFit.cover)),
          const SizedBox(width: 12), const Expanded(child: Text('Carnet listo ✓', style: TextStyle(fontWeight: FontWeight.w600))),
        ])),
        if (_res == null && _estadoPrevio == 'VERIFICADO')
          const _Resultado(_Tono.exito, 'Identidad verificada', 'Ya comprobamos que usted es el titular. No necesita hacer nada más.'),
        if (_res == null && _estadoPrevio == 'EN_REVISION')
          const _Resultado(_Tono.info, 'En revisión', 'Recepción revisará sus fotos manualmente. Mientras tanto puede intentarlo de nuevo con mejor luz.'),
        if (_analizando) const _Resultado(_Tono.info, 'Revisando…', 'Estamos comparando las caras. Puede tardar unos segundos.', extra: LinearProgressIndicator()),
        if (_aviso2 != null) _Resultado(_Tono.alerta, 'Repita la foto', _aviso2!),
        if (_res != null) _resultado(),
        if (!verificado && !_analizando) ...[
          if (_carnet == null) _boton('Tomar foto del carnet', Icons.badge_outlined, _documento)
          else ...[
            _boton('Tomar selfie', Icons.face, _selfie),
            Padding(padding: const EdgeInsets.only(top: 8), child: TextButton(onPressed: _documento, child: const Text('Repetir foto del carnet'))),
          ],
        ],
      ]),
    );
  }
}

// ======================================================= CU42 Movilidad articular
const _articulaciones = {
  'HOMBRO': [PoseLandmarkType.rightHip, PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow],
  'CODO': [PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist],
  'RODILLA': [PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle],
  'CADERA': [PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee],
};
const _articulacionesIzq = {
  'HOMBRO': [PoseLandmarkType.leftHip, PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow],
  'CODO': [PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist],
  'RODILLA': [PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle],
  'CADERA': [PoseLandmarkType.leftShoulder, PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee],
};

double anguloEn(PoseLandmark a, PoseLandmark b, PoseLandmark c) {
  final v1 = math.atan2(a.y - b.y, a.x - b.x), v2 = math.atan2(c.y - b.y, c.x - b.x);
  var g = ((v1 - v2) * 180 / math.pi).abs();
  return g > 180 ? 360 - g : g;
}

const _nombresArt = {'HOMBRO': 'Hombro', 'CODO': 'Codo', 'RODILLA': 'Rodilla', 'CADERA': 'Cadera'};
const _comoMoverse = {
  'HOMBRO': 'Suba el brazo estirado desde el costado del cuerpo hasta arriba de la cabeza.',
  'CODO': 'Doble el codo desde el brazo estirado hasta acercar la mano a su hombro.',
  'RODILLA': 'Sentado en una silla, estire la pierna y luego dóblela lo más que pueda.',
  'CADERA': 'De pie, suba la rodilla hacia el pecho lo más que pueda.',
};
const _comoFotografiar = {
  'HOMBRO': 'Cámara a 2–3 m, a la altura del pecho, viendo a la persona DE COSTADO. Debe verse de la cadera a la mano.',
  'CODO': 'Cámara a 1,5–2 m, a la altura del codo, DE COSTADO. Debe verse del hombro a la muñeca.',
  'RODILLA': 'Cámara a 2 m, a la altura de la rodilla, DE COSTADO. Debe verse de la cadera al tobillo.',
  'CADERA': 'Cámara a 2–3 m, a la altura de la cadera, DE COSTADO. Debe verse del hombro a la rodilla.',
};

class MovilidadScreen extends StatefulWidget {
  const MovilidadScreen({super.key});
  @override
  State<MovilidadScreen> createState() => _MovilidadState();
}

class _MovilidadState extends State<MovilidadScreen> {
  String _art = 'RODILLA';
  final List<double> _angulos = [];
  final List<String> _rutas = [];
  final List<(String, String)> _rechazadas = []; // (ruta, motivo)
  Map<String, dynamic>? _res;
  String? _aviso2;
  List<dynamic> _hist = [];
  bool _procesando = false;

  @override
  void initState() { super.initState(); _cargar(); }
  Future<void> _cargar() async { try { final h = await _api.misMovilidades(); if (mounted) setState(() => _hist = List.from(h).reversed.toList()); } catch (_) {} }

  Future<void> _agregar(ImageSource origen) async {
    List<XFile> fotos;
    try {
      fotos = origen == ImageSource.camera
          ? [if (await _picker.pickImage(source: ImageSource.camera, maxWidth: 1080) case final x?) x]
          : await _picker.pickMultiImage(limit: 8, maxWidth: 1080);
    } catch (e) {
      setState(() => _aviso2 = 'No se pudo abrir la ${origen == ImageSource.camera ? 'cámara' : 'galería'}. Revise los permisos de la app. ($e)');
      return;
    }
    if (fotos.isEmpty) return;
    setState(() { _procesando = true; _aviso2 = null; _res = null; });
    final det = PoseDetector(options: PoseDetectorOptions());
    var malas = 0;
    var errores = 0;
    for (final f in fotos) {
      List<Pose> poses;
      try {
        poses = await det.processImage(InputImage.fromFilePath(f.path));
      } catch (e) {
        errores++;
        debugPrint('PoseDetector: $e');
        continue;
      }
      final l = poses.isEmpty ? null : poses.first.landmarks;
      if (l == null) { malas++; _rechazadas.add((f.path, 'No se ve a ninguna persona')); continue; }
      // se usa el lado del cuerpo (derecho o izquierdo) que se vea mejor
      double conf(List<PoseLandmarkType> t) => t.map((k) => l[k]?.likelihood ?? 0).reduce(math.min);
      final der = _articulaciones[_art]!, izq = _articulacionesIzq[_art]!;
      final t = conf(der) >= conf(izq) ? der : izq;
      if (conf(t) > 0.35) {
        final g = anguloEn(l[t[0]]!, l[t[1]]!, l[t[2]]!);
        _angulos.add(_art == 'HOMBRO' || _art == 'CADERA' ? g : 180 - g);
        _rutas.add(f.path);
      } else { malas++; _rechazadas.add((f.path, 'No se ve completo: ${_comoFotografiar[_art]!.split('Debe verse ').last}')); }
    }
    try { await det.close(); } catch (_) {}
    if (!mounted) return;
    setState(() {
      _procesando = false;
      if (errores > 0) { _aviso2 = 'No se pudieron analizar $errores foto(s) en este teléfono. Intente con otra foto.'; return; }
      if (malas > 0) _aviso2 = '${malas == 1 ? '1 foto no sirvió' : '$malas fotos no sirvieron'} (marcadas con ✘): no cuentan para las 5. '
          'Tome otra${malas == 1 ? '' : 's'} siguiendo "Cómo tomar la foto".';
    });
  }

  Future<void> _medir() async {
    try {
      final r = await _api.movilidad(_art, _angulos);
      setState(() { _res = Map<String, dynamic>.from(r); _angulos.clear(); _rutas.clear(); _rechazadas.clear(); });
      _cargar();
    } catch (e) { setState(() => _aviso2 = textoError(e)); }
  }

  Widget _miniatura(String ruta, bool ok, String etiqueta, {String? motivo}) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: GestureDetector(
          onTap: motivo == null ? null : () => _aviso(context, motivo),
          child: Column(children: [
            Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(10), child: Opacity(opacity: ok ? 1 : 0.5,
                  child: Image.file(File(ruta), width: 64, height: 64, fit: BoxFit.cover))),
              Positioned(right: 2, top: 2, child: CircleAvatar(radius: 11, backgroundColor: ok ? Colors.green : Colors.red,
                  child: Icon(ok ? Icons.check : Icons.close, size: 14, color: Colors.white))),
            ]),
            const SizedBox(height: 4),
            Text(etiqueta, style: TextStyle(fontSize: 12, color: ok ? AppColors.textPrimary : Colors.red)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final faltan = math.max(0, 5 - _angulos.length);
    return Scaffold(
      appBar: AppBar(title: const Text('Movilidad articular')),
      body: _cuerpo([
        const _Cabecera(Icons.accessibility_new, 'Movilidad articular', 'Medimos cuánto se dobla su articulación usando fotos. Su médico verá cómo avanza su rehabilitación.'),
        _Tarjeta(titulo: '1. ¿Qué articulación?', icono: Icons.back_hand_outlined, child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in _articulaciones.keys) ChoiceChip(label: Text(_nombresArt[k]!), selected: _art == k, selectedColor: AppColors.primaryLight,
              onSelected: (_) => setState(() { _art = k; _angulos.clear(); _rutas.clear(); _rechazadas.clear(); _res = null; _aviso2 = null; })),
        ])),
        _Tarjeta(titulo: '2. Tome 5 fotos del movimiento', icono: Icons.photo_camera_outlined, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Qué movimiento hacer', style: TextStyle(fontWeight: FontWeight.w700)),
          Text(_comoMoverse[_art]!, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 10),
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.videocam_outlined, color: AppColors.primary),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Cómo tomar la foto', style: TextStyle(fontWeight: FontWeight.w700)),
                Text(_comoFotografiar[_art]!, style: const TextStyle(height: 1.4)),
                const Text('Sirve el lado derecho o el izquierdo. Buena luz y ropa que deje ver la articulación.',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.35)),
              ])),
            ])),
          const SizedBox(height: 8),
          const Text('Pida a alguien que le tome 5 fotos, una en cada posición: desde la inicial hasta la de máximo esfuerzo.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13, height: 1.35)),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: math.min(1, _angulos.length / 5), minHeight: 8, borderRadius: BorderRadius.circular(8)),
          const SizedBox(height: 6),
          Text(faltan == 0 ? '¡Listo! ${_angulos.length} fotos válidas' : '${_angulos.length} de 5 fotos válidas · faltan $faltan${_rechazadas.isEmpty ? '' : ' (${_rechazadas.length} no sirvieron)'}',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          if (_rutas.isNotEmpty || _rechazadas.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: SizedBox(height: 92, child: ListView(scrollDirection: Axis.horizontal, children: [
            for (var i = 0; i < _rutas.length; i++) _miniatura(_rutas[i], true, '${_angulos[i].round()}°'),
            for (final r in _rechazadas) _miniatura(r.$1, false, 'No sirvió', motivo: r.$2),
          ]))),
          if (_procesando) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Revisando las fotos…', style: TextStyle(color: AppColors.primary))),
          Row(children: [
            Expanded(child: _boton('Tomar foto', Icons.photo_camera, _procesando ? null : () => _agregar(ImageSource.camera))),
            const SizedBox(width: 10),
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 16), child: OutlinedButton.icon(
                onPressed: _procesando ? null : () => _agregar(ImageSource.gallery), icon: const Icon(Icons.photo_library_outlined), label: const Text('Galería')))),
          ]),
        ])),
        if (_aviso2 != null) _Resultado(_Tono.alerta, 'Revise las fotos', _aviso2!),
        if (_angulos.length >= 5) _BotonCarga('Calcular movilidad', Icons.straighten, _medir, cargando: 'Calculando…'),
        if (_res != null) _Resultado((_res!['porcentaje'] as num) >= 80 ? _Tono.exito : _Tono.alerta,
            '${_nombresArt[_art]}: ${(_res!['angulo_max'] as num).round()}°',
            'Llegó al ${_res!['porcentaje']} % del movimiento normal (${_res!['rango_normal']}°). '
            '${(_res!['porcentaje'] as num) >= 80 ? 'Muy buen rango de movimiento.' : 'Todavía hay limitación; su médico verá este resultado y su evolución.'}',
            extra: LinearProgressIndicator(value: math.min(1, (_res!['porcentaje'] as num) / 100), minHeight: 10, borderRadius: BorderRadius.circular(8))),
        _Tarjeta(titulo: 'Mis mediciones', icono: Icons.timeline, child: Column(children: [
          for (final m in _hist) _filaHistorial(Icons.accessibility_new, '${_nombresArt[m['articulacion']] ?? m['articulacion']}: ${(m['angulo_max'] as num).round()}°',
              fechaCorta(m['medido_en']), null),
          if (_hist.isEmpty) _vacio('Aún no tiene mediciones.'),
        ])),
      ]),
    );
  }
}

// ======================================================= CU43 Consulta asíncrona
const _prioridades = {
  'ALTA': ('Urgente', 'El médico le responderá en pocas horas. Si empeora, acuda a emergencias.'),
  'MEDIA': ('Prioridad media', 'El médico le responderá durante el día.'),
  'BAJA': ('Sin urgencia', 'El médico le responderá en las próximas 48 horas.'),
};

class ConsultaAsincronaScreen extends StatefulWidget {
  const ConsultaAsincronaScreen({super.key});
  @override
  State<ConsultaAsincronaScreen> createState() => _AsincronaState();
}

class _AsincronaState extends State<ConsultaAsincronaScreen> {
  final _desc = TextEditingController();
  final List<(String, String)> _fotos = [];
  List<dynamic> _mias = [];
  Map<String, dynamic>? _enviada;

  @override
  void initState() { super.initState(); _desc.addListener(() => setState(() {})); _cargar(); }
  Future<void> _cargar() async { try { final r = await _api.misAsincronas(); if (mounted) setState(() => _mias = List.from(r).reversed.toList()); } catch (_) {} }

  Future<void> _foto(ImageSource origen) async {
    final x = await _abrirCamara(context, origen, maxWidth: 1024, calidad: 70);
    if (x == null) return;
    final b = base64Encode(await File(x.path).readAsBytes());
    setState(() => _fotos.add((x.path, b)));
  }

  Future<void> _enviar() async {
    try {
      final r = await _api.crearAsincrona(_desc.text.trim(), [for (final f in _fotos) f.$2]);
      setState(() { _enviada = Map<String, dynamic>.from(r); _desc.clear(); _fotos.clear(); });
      FocusManager.instance.primaryFocus?.unfocus();
      _cargar();
    } catch (e) { if (mounted) _aviso(context, textoError(e)); }
  }

  @override
  Widget build(BuildContext context) {
    final largo = _desc.text.trim().length;
    return Scaffold(
      appBar: AppBar(title: const Text('Consulta asíncrona')),
      body: _cuerpo([
        const _Cabecera(Icons.forum_outlined, 'Consulta sin videollamada', 'Cuente su problema y envíe fotos. El médico le responde por escrito; la IA ayuda a atender primero los casos urgentes.'),
        if (_enviada != null) _Resultado(_Tono.exito, 'Consulta enviada',
            '${_prioridades[_enviada!['prioridad']]?.$1 ?? _enviada!['prioridad']}: ${_prioridades[_enviada!['prioridad']]?.$2 ?? ''}\n\nVerá la respuesta abajo, en "Mis consultas".'),
        _Tarjeta(titulo: 'Nueva consulta', icono: Icons.edit_note, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: _desc, maxLines: 4, textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: '¿Qué le pasa? ¿Desde cuándo?', hintText: 'Ej.: Tengo una mancha en el brazo hace 2 semanas que creció y pica',
                  helperText: largo < 10 ? 'Escriba al menos 10 letras (${10 - largo} más)' : 'Bien ✓', alignLabelWithHint: true)),
          const SizedBox(height: 14),
          const Text('Fotos (opcional, hasta 5)', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < _fotos.length; i++) Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(_fotos[i].$1), width: 76, height: 76, fit: BoxFit.cover)),
              Positioned(right: 2, top: 2, child: GestureDetector(onTap: () => setState(() => _fotos.removeAt(i)),
                  child: const CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 15, color: Colors.white)))),
            ]),
            if (_fotos.length < 5) ...[
              _botonFoto(Icons.photo_camera_outlined, 'Cámara', () => _foto(ImageSource.camera)),
              _botonFoto(Icons.photo_library_outlined, 'Galería', () => _foto(ImageSource.gallery)),
            ],
          ]),
          _BotonCarga('Enviar consulta', Icons.send, largo >= 10 ? _enviar : null),
        ])),
        _Tarjeta(titulo: 'Mis consultas', icono: Icons.inbox_outlined, child: Column(children: [
          for (final c in _mias) _filaHistorial(c['respuesta'] != null ? Icons.mark_chat_read_outlined : Icons.hourglass_top,
              c['descripcion'], '', _Chip(c['respuesta'] != null ? 'Respondida' : 'En espera', ok: c['respuesta'] != null),
              detalle: c['respuesta'] != null ? 'Médico: ${c['respuesta']}' : '${_prioridades[c['prioridad']]?.$1 ?? ''} · esperando respuesta del médico'),
          if (_mias.isEmpty) _vacio('Aún no envió consultas.'),
        ])),
      ]),
    );
  }

  Widget _botonFoto(IconData i, String t, VoidCallback f) => InkWell(onTap: f, borderRadius: BorderRadius.circular(12), child: Container(
    width: 76, height: 76, decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(12)),
    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(i, color: AppColors.primary), Text(t, style: const TextStyle(fontSize: 12, color: AppColors.primary))]),
  ));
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

enum _FaseTos { inicio, preparando, grabando, analizando, listo }

const _explicacionTos = {
  'SECA': ('Tos seca', 'Es una tos sin flema, que suele sentirse como picazón o irritación en la garganta. Es común en alergias, al inicio de un resfrío o por irritación.'),
  'NO_CONCLUYENTE': ('No concluyente', ''),
  'PRODUCTIVA': ('Tos con flema', 'Es una tos que mueve o expulsa mucosidad (flema). Es común en resfríos avanzados, bronquitis u otras infecciones respiratorias.'),
};

class _TosState extends State<TosScreen> {
  static const _duracion = 5;
  final _rec = AudioRecorder();
  _FaseTos _fase = _FaseTos.inicio;
  int _cuenta = 0;
  Timer? _reloj;
  String? _ruta;
  Map<String, dynamic>? _res;
  String? _error;
  List<dynamic> _hist = [];

  @override
  void initState() { super.initState(); _cargar(); }
  @override
  void dispose() { _reloj?.cancel(); _rec.dispose(); super.dispose(); }
  Future<void> _cargar() async { try { final h = await _api.misTos(); if (mounted) setState(() => _hist = h); } catch (_) {} }

  Future<void> _empezar() async {
    if (!await _rec.hasPermission()) {
      setState(() { _error = 'Necesitamos permiso para usar el micrófono. Actívelo en Ajustes > Telemedicina > Micrófono.'; _fase = _FaseTos.listo; });
      return;
    }
    setState(() { _fase = _FaseTos.preparando; _cuenta = 3; _res = null; _error = null; });
    _reloj = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (_cuenta > 1) { setState(() => _cuenta--); return; }
      t.cancel();
      _ruta = '${(await getTemporaryDirectory()).path}/tos.wav';
      try {
        await _rec.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: _ruta!);
      } catch (e) {
        if (mounted) setState(() { _error = 'No se pudo usar el micrófono de este teléfono. Cierre otras apps que lo usen e intente de nuevo.'; _fase = _FaseTos.listo; });
        return;
      }
      if (!mounted) return;
      setState(() { _fase = _FaseTos.grabando; _cuenta = _duracion; });
      _reloj = Timer.periodic(const Duration(seconds: 1), (t2) {
        if (_cuenta > 1) { setState(() => _cuenta--); } else { t2.cancel(); _terminar(); }
      });
    });
  }

  Future<void> _cancelar() async {
    _reloj?.cancel();
    if (await _rec.isRecording()) await _rec.stop();
    setState(() => _fase = _FaseTos.inicio);
  }

  Future<void> _terminar() async {
    _reloj?.cancel();
    if (_fase != _FaseTos.grabando) return;
    await _rec.stop();
    setState(() => _fase = _FaseTos.analizando);
    try {
      final r = await _api.analizarTos(16000, pcm16(await File(_ruta!).readAsBytes()));
      setState(() { _res = Map<String, dynamic>.from(r); _fase = _FaseTos.listo; });
      _cargar();
    } catch (e) { setState(() { _error = textoError(e); _fase = _FaseTos.listo; }); }
  }

  Widget _circulo() {
    final (color, fondo, icono, grande, chico) = switch (_fase) {
      _FaseTos.preparando => (AppColors.primary, AppColors.primaryLight, null, '$_cuenta', 'Prepárese…'),
      _FaseTos.grabando => (AppColors.error, AppColors.errorContainer, null, '$_cuenta', '¡Tosa ahora!'),
      _FaseTos.analizando => (AppColors.primary, AppColors.primaryLight, Icons.graphic_eq, '', 'Analizando…'),
      _ => (AppColors.primary, AppColors.primaryLight, Icons.mic_none, '', ''),
    };
    final progreso = _fase == _FaseTos.grabando ? 1 - (_cuenta - 1) / _duracion : null;
    return SizedBox(width: 170, height: 170, child: Stack(alignment: Alignment.center, children: [
      Container(width: 150, height: 150, decoration: BoxDecoration(shape: BoxShape.circle, color: fondo)),
      if (_fase == _FaseTos.grabando || _fase == _FaseTos.analizando)
        SizedBox(width: 170, height: 170, child: CircularProgressIndicator(value: progreso, strokeWidth: 8, color: color, backgroundColor: color.withValues(alpha: 0.15))),
      Column(mainAxisSize: MainAxisSize.min, children: [
        if (icono != null) Icon(icono, size: 60, color: color) else Text(grande, style: TextStyle(fontSize: 56, fontWeight: FontWeight.w800, color: color)),
        if (chico.isNotEmpty) Text(chico, style: TextStyle(fontWeight: FontWeight.w700, color: color)),
      ]),
    ]));
  }

  Widget _resultado() {
    if (_error != null) return _Resultado(_Tono.error, 'No se pudo analizar', _error!);
    final r = _res!;
    if (r['clase'] == 'SIN_TOS') {
      return const _Resultado(_Tono.alerta, 'No escuchamos tos',
          'Acerque el teléfono a unos 20 cm de su boca, en un lugar sin ruido, y tosa fuerte 2 o 3 veces mientras el círculo está en rojo.');
    }
    if (r['clase'] == 'NO_CONCLUYENTE') {
      final s2 = r['salud'];
      return _Resultado(_Tono.alerta, 'No concluyente',
          '${s2 == 'SANA' ? 'Su tos suena como la de una persona sana, pero ' : s2 == 'CON_SIGNOS' ? 'Su tos tiene rasgos de infección respiratoria, pero ' : ''}'
          'Escuchamos ${r['episodios']} ${r['episodios'] == 1 ? 'tos' : 'toses'} y la IA no está segura de si es seca o con flema. '
          'Esto pasa con ruido de fondo o toses suaves. Intente de nuevo en un lugar silencioso, tosiendo fuerte a 20 cm del teléfono.\n\n'
          'Esta herramienta solo orienta; no puede decir si usted está sano o enfermo.');
    }
    final (titulo, texto) = _explicacionTos[r['clase']] ?? ('Tos ${r['clase']}', '');
    final pct = (((r['confianza'] as num?) ?? 0) * 100).round();
    final seguridad = pct >= 80 ? 'alta' : pct >= 60 ? 'media' : 'baja';
    final salud = r['salud']?.toString();
    final pctS = (((r['confianza_salud'] as num?) ?? 0) * 100).round();
    final lineaSalud = switch (salud) {
      'SANA' => '• Suena como la tos de una persona sana ($pctS %).',
      'CON_SIGNOS' => '• Tiene rasgos de tos por infección respiratoria ($pctS %). Su médico revisará el resultado.',
      'NO_CONCLUYENTE' => '• No pudimos saber si suena a tos sana o con infección.',
      _ => null,
    };
    return _Resultado(salud == 'CON_SIGNOS' ? _Tono.alerta : _Tono.info, titulo, texto, extra: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (lineaSalud != null) Text(lineaSalud, style: const TextStyle(height: 1.5, fontWeight: FontWeight.w600)),
      Text('• Escuchamos ${r['episodios']} ${r['episodios'] == 1 ? 'tos' : 'toses'} en la grabación.', style: const TextStyle(height: 1.5)),
      Text('• Seguridad de la IA: $seguridad ($pct %).', style: const TextStyle(height: 1.5)),
      const Text('• Su médico puede ver este resultado en su historial.', style: TextStyle(height: 1.5)),
      const SizedBox(height: 8),
      const Text('Esto es solo una orientación, no un diagnóstico. Si tiene fiebre alta, falta de aire o tos con sangre, consulte de inmediato.',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final ocupado = _fase == _FaseTos.preparando || _fase == _FaseTos.grabando || _fase == _FaseTos.analizando;
    return Scaffold(
      appBar: AppBar(title: const Text('Análisis de tos')),
      body: _cuerpo([
        const _Cabecera(Icons.graphic_eq, 'Análisis de la tos', 'Grabe su tos: la IA le dice si es seca o con flema y si suena a tos sana o con signos de infección. Su médico ve la evolución.'),
        _Tarjeta(child: Column(children: [
          if (_fase == _FaseTos.inicio || _fase == _FaseTos.listo) ...[
            _paso(1, 'Busque un lugar sin ruido', false),
            _paso(2, 'Toque "Empezar": habrá una cuenta 3, 2, 1', false),
            _paso(3, 'Cuando el círculo se ponga rojo, tosa 2 o 3 veces', false),
            _paso(4, 'La grabación se detiene sola a los $_duracion segundos', false),
            const SizedBox(height: 12),
          ],
          Center(child: _circulo()),
          const SizedBox(height: 12),
          if (_fase == _FaseTos.grabando) ...[
            const Text('Grabando… tosa 2 o 3 veces', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const Text('No necesita mantener presionado nada.', style: TextStyle(color: AppColors.textSecondary)),
            Padding(padding: const EdgeInsets.only(top: 12), child: OutlinedButton.icon(onPressed: _terminar, icon: const Icon(Icons.stop_circle_outlined), label: const Text('Ya tosí, terminar'))),
          ],
          if (_fase == _FaseTos.preparando)
            TextButton(onPressed: _cancelar, child: const Text('Cancelar')),
          if (!ocupado) _boton(_fase == _FaseTos.listo ? 'Grabar otra vez' : 'Empezar', Icons.mic, _empezar),
        ])),
        if (_fase == _FaseTos.listo) _resultado(),
        _Tarjeta(titulo: 'Mis grabaciones anteriores', icono: Icons.history, child: Column(children: [
          for (final h in _hist) _filaHistorial(Icons.graphic_eq, _explicacionTos[h['clase']]?.$1 ?? '${h['clase']}', fechaCorta(h['creado_en']),
              null, detalle: '${h['salud'] == 'SANA' ? 'Suena sana · ' : h['salud'] == 'CON_SIGNOS' ? 'Con signos respiratorios · ' : ''}${h['episodios']} ${h['episodios'] == 1 ? 'tos' : 'toses'} · seguridad ${(((h['confianza'] as num?) ?? 0) * 100).round()} %'),
          if (_hist.isEmpty) _vacio('Aún no grabó su tos.'),
        ])),
      ]),
    );
  }
}

// ======================================================= CU45 Verificación de toma
class TomaMedicamentoScreen extends StatefulWidget {
  final String medicamento;
  final int? idTratamiento;
  const TomaMedicamentoScreen({super.key, required this.medicamento, this.idTratamiento});
  @override
  State<TomaMedicamentoScreen> createState() => _TomaState();
}

class _TomaState extends State<TomaMedicamentoScreen> {
  Map<String, dynamic>? _res;
  String? _rutaFoto;
  bool _enviando = false;

  Future<void> _verificar() async {
    final x = await _abrirCamara(context, ImageSource.camera, maxWidth: 800);
    if (x == null) return;
    setState(() { _rutaFoto = x.path; _res = null; _enviando = true; });
    try {
      final r = await _api.registrarTomaFoto({'medicamento_esperado': widget.medicamento, 'id_tratamiento': widget.idTratamiento,
        'foto': base64Encode(await File(x.path).readAsBytes())});
      setState(() => _res = Map<String, dynamic>.from(r));
    } catch (e) { if (mounted) _aviso(context, textoError(e)); }
    finally { if (mounted) setState(() => _enviando = false); }
  }

  Future<void> _manual() async {
    final si = await _confirmar(context, '¿Registrar sin foto?', '¿Confirma que ya tomó ${widget.medicamento}?', si: 'Sí, ya la tomé');
    if (!si) return;
    try {
      final r = await _api.registrarToma({'medicamento_esperado': widget.medicamento, 'id_tratamiento': widget.idTratamiento, 'manual': true});
      setState(() => _res = Map<String, dynamic>.from(r));
    } catch (e) { if (mounted) _aviso(context, textoError(e)); }
  }

  Widget _resultado() {
    final r = _res!;
    final det = r['detectado']?.toString();
    final pct = (((r['confianza'] as num?) ?? 0) * 100).round();
    return switch (r['tipo']) {
      'ALERTA' => _Resultado(_Tono.error, '¡Cuidado! No parece ser su medicamento',
          'En la foto reconocimos ${det ?? 'otra pastilla'}${det != null ? ' ($pct %)' : ''}, pero su tratamiento indica ${widget.medicamento}. '
          'No la tome todavía: revise la caja o consulte a su médico. Avisamos a su médico de esta alerta.'),
      'MANUAL' => const _Resultado(_Tono.exito, 'Toma registrada', 'Anotamos su dosis de hoy. La próxima vez puede usar la cámara para mayor seguridad.'),
      'VERIFICADA' => _Resultado(_Tono.exito, 'Toma registrada', 'Reconocimos ${det ?? widget.medicamento}${det != null ? ' ($pct %)' : ''}: es el medicamento correcto. Su dosis quedó registrada.'),
      _ => _Resultado(_Tono.alerta, 'No pudimos reconocer la pastilla',
          'Tome la foto de cerca, con la pastilla sobre una superficie lisa y con buena luz. También puede registrar la toma manualmente.'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final registrada = _res != null && (_res!['tipo'] == 'VERIFICADA' || _res!['tipo'] == 'MANUAL');
    return Scaffold(
      appBar: AppBar(title: const Text('Confirmar toma')),
      body: _cuerpo([
        const _Cabecera(Icons.medication_outlined, 'Verificar toma', 'Tome una foto de la pastilla antes de tomarla: comprobamos que sea la correcta y registramos su dosis.'),
        _Tarjeta(titulo: 'Su dosis', icono: Icons.schedule, child: Row(children: [
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(14)),
              child: const Icon(Icons.medication, color: AppColors.primary)),
          const SizedBox(width: 14),
          Expanded(child: Text(widget.medicamento, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
          _Chip(registrada ? 'Tomada' : 'Pendiente', ok: registrada),
        ])),
        if (_rutaFoto != null) Padding(padding: const EdgeInsets.only(top: 16), child: ClipRRect(borderRadius: BorderRadius.circular(16),
            child: Image.file(File(_rutaFoto!), height: 180, width: double.infinity, fit: BoxFit.cover))),
        if (_enviando) const Padding(padding: EdgeInsets.only(top: 12), child: Text(
            'Reconociendo la pastilla… si es la primera vez del día puede tardar hasta 1 minuto.',
            style: TextStyle(color: AppColors.primary))),
        if (_res != null) _resultado(),
        if (!registrada) ...[
          _BotonCarga('Tomar foto de la pastilla', Icons.camera_alt_outlined, _verificar, cargando: 'Reconociendo la pastilla…'),
          Padding(padding: const EdgeInsets.only(top: 12), child: SizedBox(width: double.infinity, child: OutlinedButton.icon(
              onPressed: _manual, icon: const Icon(Icons.edit_outlined), label: const Text('Ya la tomé, registrar sin foto')))),
        ] else _boton('Volver', Icons.arrow_back, () => Navigator.pop(context)),
      ]),
    );
  }
}

/// Reconocedor que gana el toque al instante para que la lista no se desplace al firmar.
class _FirmaGesto extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) { super.addAllowedPointer(event); resolve(GestureDisposition.accepted); }
}


// ============================================================ CU38 (médico): pacientes en la sala de espera
class SalaMedicoScreen extends StatefulWidget {
  const SalaMedicoScreen({super.key});
  @override
  State<SalaMedicoScreen> createState() => _SalaMedicoState();
}

class _SalaMedicoState extends State<SalaMedicoScreen> {
  List _lista = [];
  bool _cargando = true;
  String? _error;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _cargar();
    _t = Timer.periodic(const Duration(seconds: 6), (_) => _cargar());
  }

  @override
  void dispose() { _t?.cancel(); super.dispose(); }

  Future<void> _cargar() async {
    try {
      final r = await _api.salaMedico();
      if (mounted) setState(() { _lista = r is List ? r : []; _cargando = false; _error = null; });
    } catch (e) {
      if (mounted) setState(() { _error = textoError(e); _cargando = false; });
    }
  }

  Future<void> _admitir(Map e) async {
    try {
      await _api.admitirPaciente(e['id'] as int);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${e['paciente'] ?? 'El paciente'} ya puede entrar a la teleconsulta')));
      _cargar();
    } catch (err) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(textoError(err))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final esperando = _lista.where((e) => (e['estado'] ?? 'EN_ESPERA') == 'EN_ESPERA').toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Sala de espera')),
      body: RefreshIndicator(onRefresh: _cargar, child: _cuerpo([
        const _Cabecera(Icons.meeting_room_outlined, 'Pacientes esperando', 'Vea quién ya probó su cámara, micrófono e internet, y hágalo pasar a la teleconsulta.'),
        if (_cargando) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (_error != null) _Resultado(_Tono.error, 'No se pudo cargar la sala', _error!)
        else if (esperando.isEmpty) const _Resultado(_Tono.info, 'Nadie esperando', 'Cuando un paciente entre a la sala aparecerá aquí. La lista se actualiza sola.')
        else _Tarjeta(titulo: 'En espera (${esperando.length})', icono: Icons.people_alt_outlined, child: Column(children: [
          for (final e in esperando) ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text('${e['paciente'] ?? 'Paciente'}', style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('Cita ${e['hora'] ?? ''} · ${_equipo(e['resultado'])}'),
            trailing: FilledButton(onPressed: () => _admitir(e), child: const Text('Hacer pasar')),
          ),
        ])),
      ])),
    );
  }

  String _equipo(dynamic r) {
    if (r is! Map) return 'equipo sin revisar';
    final malos = r.entries.where((x) => x.value != 'CORRECTO').map((x) => x.key).toList();
    return malos.isEmpty ? 'equipo listo' : 'revisar: ${malos.join(', ')}';
  }
}
