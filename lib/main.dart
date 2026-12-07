import 'dart:async';
import 'mapa.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import 'firebase_options.dart'; // gerado por: flutterfire configure
import 'torcida.dart';

// ----- Configuração (troque pelos dados reais da arena) -----
const arenaId = 'arena_demo'; // todos os aparelhos da mesma arena usam o mesmo valor
const arenaNome = '[NOME DA ARENA]';
const portao = '[N]';

const roxo = Color(0xFF5B2A9A);
const vermelho = Color(0xFFC8102E);
const fundo = Color(0xFFF4F1FB);

const canalSos = AndroidNotificationChannel(
  'sos_alta',
  'Alertas SOS',
  description: 'Pedidos de ajuda de outras torcedoras',
  importance: Importance.max,
);
final notificacoes = FlutterLocalNotificationsPlugin();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  if (FirebaseAuth.instance.currentUser == null) {
    await FirebaseAuth.instance.signInAnonymously();
  }

  await notificacoes.initialize(const InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    iOS: DarwinInitializationSettings(),
  ));
  final android = notificacoes.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.createNotificationChannel(canalSos);
  await android?.requestNotificationsPermission();

  escutarAlertas();
  runApp(const TorcidaSeguraApp());
}

/// Fica "escutando" a coleção de alertas. Quando outro aparelho grava um
/// SOS novo, mostra a notificação neste aparelho.
void escutarAlertas() {
  final meuUid = FirebaseAuth.instance.currentUser!.uid;
  final desde = Timestamp.fromDate(
      DateTime.now().subtract(const Duration(minutes: 1)));
  var primeiro = true;

  FirebaseFirestore.instance
      .collection('alertas')
      .where('criadoEm', isGreaterThan: desde)
      .snapshots()
      .listen((snap) {
    if (snap.metadata.isFromCache) return;
    if (primeiro) {
      primeiro = false; // ignora alertas que já existiam ao abrir o app
      return;
    }
    for (final c in snap.docChanges) {
      if (c.type != DocumentChangeType.added) continue;
      final d = c.doc.data();
      if (d == null || d['uid'] == meuUid || d['arena'] != arenaId) continue;
      HapticFeedback.heavyImpact();
      notificacoes.show(
        c.doc.id.hashCode,
        'Alerta SOS',
        'Alguém pediu ajuda perto do Portão ${d['portao'] ?? '?'}.',
        NotificationDetails(
          android: AndroidNotificationDetails(canalSos.id, canalSos.name,
              importance: Importance.max, priority: Priority.high),
          iOS: const DarwinNotificationDetails(presentSound: true),
        ),
      );
    }
  });
}

class TorcidaSeguraApp extends StatelessWidget {
  const TorcidaSeguraApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Torcida Segura',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorSchemeSeed: roxo,
          scaffoldBackgroundColor: fundo,
        ),
        home: const Raiz(),
      );
}

// ----- Envio do SOS -----
Future<void> enviarSos() async {
  double? lat, lng;
  try {
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) {
      p = await Geolocator.requestPermission();
    }
    if (p == LocationPermission.always || p == LocationPermission.whileInUse) {
      final pos = await Geolocator.getCurrentPosition(
          timeLimit: const Duration(seconds: 5));
      lat = pos.latitude;
      lng = pos.longitude;
    }
  } catch (_) {/* envia mesmo sem localização */}

  final db = FirebaseFirestore.instance;
  final uid = FirebaseAuth.instance.currentUser!.uid;
  final batch = db.batch();
  batch.set(db.collection('alertas').doc(), {
    'arena': arenaId,
    'portao': portao,
    'uid': uid,
    'lat': lat,
    'lng': lng,
    'criadoEm': FieldValue.serverTimestamp(),
  });
  // Marca a hora do último SOS (as regras do Firestore usam isso para limitar 1 por minuto)
  batch.set(db.collection('limites').doc(uid),
      {'ultimo': FieldValue.serverTimestamp()});
  await batch.commit().timeout(const Duration(seconds: 8));
}

/// Estrutura com a barra de navegação inferior.
class Raiz extends StatefulWidget {
  const Raiz({super.key});
  @override
  State<Raiz> createState() => _RaizState();
}

class _RaizState extends State<Raiz> {
  int aba = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: aba, children: const [
        Inicio(),
        MapaPage(arenaNome: arenaNome),
        TorcidaPage(arenaId: arenaId),
        _EmBreve('Ajuda'),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: aba,
        onDestinationSelected: (i) => setState(() => aba = i),
        backgroundColor: Colors.white,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Início'),
          NavigationDestination(icon: Icon(Icons.place_outlined), label: 'Mapa'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Torcida'),
          NavigationDestination(icon: Icon(Icons.shield_outlined), label: 'Ajuda'),
        ],
      ),
    );
  }
}

class _EmBreve extends StatelessWidget {
  final String nome;
  const _EmBreve(this.nome);
  @override
  Widget build(BuildContext context) =>
      Center(child: Text('$nome chega nas próximas etapas.'));
}

class Inicio extends StatefulWidget {
  const Inicio({super.key});
  @override
  State<Inicio> createState() => _InicioState();
}

class _InicioState extends State<Inicio> {
  void aviso(String t) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(t)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            const Text('Copa do Mundo Feminina · Brasil',
                style: TextStyle(
                    color: roxo, fontSize: 13, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            const Text('Torcida Segura',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            const _Placar(),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: const Row(children: [
                Icon(Icons.circle, size: 10, color: Color(0xFF0B6B4A)),
                SizedBox(width: 8),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(
                        text: 'Zona monitorada. ',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    TextSpan(text: 'Equipe de acolhimento no Portão [$portao].'),
                  ])),
                ),
              ]),
            ),
            const SizedBox(height: 28),
            Center(child: BotaoSos(onDisparo: _disparar)),
            const SizedBox(height: 12),
            const Center(
                child: Text('Segure 3 segundos para pedir ajuda',
                    style: TextStyle(color: Colors.black54))),
            Center(
              child: TextButton.icon(
                onPressed: () => launchUrl(Uri.parse('tel:190')),
                icon: const Icon(Icons.call),
                label: const Text('Emergência: ligar 190'),
              ),
            ),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.9,
              children: [
                _Atalho('Caminhar acompanhada', 'Grupos de saída pós-jogo',
                    () => aviso('Em breve')),
                _Atalho('Ponto de apoio', 'O mais próximo de você',
                    () => aviso('Em breve')),
                _Atalho('Relato anônimo', 'Só a equipe vê',
                    () => aviso('Em breve')),
                _Atalho('Palpites', 'Jogue com a torcida',
                    () => aviso('Em breve')),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _disparar() async {
    HapticFeedback.vibrate();
    try {
      await enviarSos();
      aviso('Pedido de ajuda enviado. Fique onde está, a equipe está a caminho.');
    } on FirebaseException catch (e) {
      aviso(e.code == 'permission-denied'
          ? 'Você já enviou um pedido agora há pouco. Se for urgente, ligue 190.'
          : 'Não foi possível enviar. Ligue 190 se precisar de ajuda agora.');
    } catch (_) {
      aviso('Sem conexão. Ligue 190 se precisar de ajuda agora.');
    }
  }
}

class _Placar extends StatelessWidget {
  const _Placar();
  @override
  Widget build(BuildContext context) {
    const b = TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: roxo, borderRadius: BorderRadius.circular(22)),
      child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('PLACAR AO VIVO · 2º TEMPO',
            style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Brasil', style: b),
          Text('0 × 0', style: TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800)),
          Text('[Adversária]', style: b),
        ]),
        SizedBox(height: 6),
        Text('Arena $arenaNome', style: TextStyle(color: Colors.white, fontSize: 12)),
      ]),
    );
  }
}

class _Atalho extends StatelessWidget {
  final String titulo, sub;
  final VoidCallback onTap;
  const _Atalho(this.titulo, this.sub, this.onTap);
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(titulo, style: const TextStyle(fontWeight: FontWeight.bold)),
                  Text(sub, style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ]),
          ),
        ),
      );
}

/// Botão que só dispara depois de 3 segundos segurado.
class BotaoSos extends StatefulWidget {
  final Future<void> Function() onDisparo;
  const BotaoSos({super.key, required this.onDisparo});
  @override
  State<BotaoSos> createState() => _BotaoSosState();
}

class _BotaoSosState extends State<BotaoSos> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) {
            widget.onDisparo();
            _c.value = 0;
          }
        });

  void _soltou() {
    if (_c.status != AnimationStatus.completed) _c.reverse();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'SOS. Segure 3 segundos para pedir ajuda',
      child: Listener(
        onPointerDown: (_) {
          HapticFeedback.selectionClick();
          _c.forward();
        },
        onPointerUp: (_) => _soltou(),
        onPointerCancel: (_) => _soltou(),
        child: Container(
          width: 132,
          height: 132,
          decoration: const BoxDecoration(color: Color(0xFFF4C6CE), shape: BoxShape.circle),
          alignment: Alignment.center,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => Stack(alignment: Alignment.center, children: [
              Container(
                width: 108,
                height: 108,
                decoration: const BoxDecoration(color: vermelho, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: const Text('SOS',
                    style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
              ),
              SizedBox(
                width: 120,
                height: 120,
                child: CircularProgressIndicator(
                    value: _c.value,
                    strokeWidth: 5,
                    color: Colors.white,
                    backgroundColor: Colors.transparent),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
