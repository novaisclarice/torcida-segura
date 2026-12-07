import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

const _roxo = Color(0xFF5B2A9A);
const _lilas = Color(0xFFEBDDFB);
const _fundo = Color(0xFFF4F1FB);
const _verde = Color(0xFF0B6B4A);

enum TipoPonto { acolhimento, saude, seguranca, transporte }

class PontoApoio {
  final String id;
  final String nome;
  final String setor;
  final String referencia;
  final String horario;
  final TipoPonto tipo;
  final double lat;
  final double lng;

  const PontoApoio({
    required this.id,
    required this.nome,
    required this.setor,
    required this.referencia,
    required this.horario,
    required this.tipo,
    required this.lat,
    required this.lng,
  });
}

// ----- Pontos de exemplo (substitua pelas coordenadas reais da arena) -----
const _pontosDemo = <PontoApoio>[
  PontoApoio(
    id: 'p1',
    nome: 'Equipe de Acolhimento · Portão Norte',
    setor: 'Norte',
    referencia: 'Ao lado da bilheteria principal, colete roxo',
    horario: 'Até 1h30 após o apito final',
    tipo: TipoPonto.acolhimento,
    lat: -12.9788,
    lng: -38.5044,
  ),
  PontoApoio(
    id: 'p2',
    nome: 'Posto Médico · Anel Inferior Leste',
    setor: 'Leste',
    referencia: 'Próximo ao acesso E3',
    horario: 'Durante todo o evento',
    tipo: TipoPonto.saude,
    lat: -12.9793,
    lng: -38.5038,
  ),
  PontoApoio(
    id: 'p3',
    nome: 'Base Policial & Juizado · Portão Sul',
    setor: 'Sul',
    referencia: 'Esplanada Sul, em frente às catracas',
    horario: '24h / operação jogo',
    tipo: TipoPonto.seguranca,
    lat: -12.9801,
    lng: -38.5046,
  ),
  PontoApoio(
    id: 'p4',
    nome: 'Corredor Iluminado · Estação Metrô / Embarque',
    setor: 'Oeste',
    referencia: 'Passarela coberta com monitoramento',
    horario: 'Até o encerramento do metrô',
    tipo: TipoPonto.transporte,
    lat: -12.9791,
    lng: -38.5055,
  ),
];

class MapaPage extends StatefulWidget {
  final String arenaNome;
  const MapaPage({super.key, required this.arenaNome});

  @override
  State<MapaPage> createState() => _MapaPageState();
}

class _MapaPageState extends State<MapaPage> {
  Position? _posicao;
  bool _buscandoGps = true;
  String? _erroGps;
  String _setorFiltro = 'Todos';

  @override
  void initState() {
    super.initState();
    _atualizarLocalizacao();
  }

  Future<void> _atualizarLocalizacao() async {
    setState(() {
      _buscandoGps = true;
      _erroGps = null;
    });
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() {
          _buscandoGps = false;
          _erroGps = 'Ative a localização para ordenar pelo ponto mais próximo.';
        });
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        timeLimit: const Duration(seconds: 6),
      );
      if (!mounted) return;
      setState(() {
        _posicao = pos;
        _buscandoGps = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _buscandoGps = false;
        _erroGps = 'Não foi possível obter o GPS agora. Mostrando todos os pontos.';
      });
    }
  }

  double? _distanciaMetros(PontoApoio p) {
    if (_posicao == null) return null;
    return Geolocator.distanceBetween(
      _posicao!.latitude,
      _posicao!.longitude,
      p.lat,
      p.lng,
    );
  }

  String _formatarDistancia(double? metros) {
    if (metros == null) return '';
    if (metros < 1000) return '${metros.round()} m';
    return '${(metros / 1000).toStringAsFixed(1)} km';
  }

  Future<void> _abrirRota(PontoApoio p) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/dir/?api=1&destination=${p.lat},${p.lng}&travelmode=walking',
    );
    final abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!abriu && mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Não foi possível abrir o app de mapas.')),
        );
    }
  }

  List<PontoApoio> get _pontosOrdenados {
    final lista = _pontosDemo
        .where((p) => _setorFiltro == 'Todos' || p.setor == _setorFiltro)
        .toList();
    if (_posicao != null) {
      lista.sort((a, b) =>
          _distanciaMetros(a)!.compareTo(_distanciaMetros(b)!));
    }
    return lista;
  }

  @override
  Widget build(BuildContext context) {
    final pontos = _pontosOrdenados;
    final maisProximo = (_posicao != null && pontos.isNotEmpty) ? pontos.first : null;

    return Scaffold(
      backgroundColor: _fundo,
      body: SafeArea(
        child: RefreshIndicator(
          color: _roxo,
          onRefresh: _atualizarLocalizacao,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Mapa',
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                 IconButton(
                    style: IconButton.styleFrom(backgroundColor: _lilas),
                    onPressed: _buscandoGps ? null : _atualizarLocalizacao,
                    icon: const Icon(Icons.my_location, color: _roxo),
                    tooltip: 'Atualizar minha posição',
                  ),
                ],
              ),
              Text('Arena ${widget.arenaNome}',
                  style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 16),

              // Destaque do ponto mais próximo ou aviso de GPS
              if (_buscandoGps)
                const LinearProgressIndicator(color: _roxo, backgroundColor: _lilas)
              else if (maisProximo != null)
                _CartaoDestaque(
                  ponto: maisProximo,
                  distancia: _formatarDistancia(_distanciaMetros(maisProximo)),
                  onRota: () => _abrirRota(maisProximo),
                )
              else if (_erroGps != null)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(children: [
                    const Icon(Icons.location_off_outlined, color: _roxo),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(_erroGps!,
                          style: const TextStyle(fontSize: 13, color: Colors.black87)),
                    ),
                  ]),
                ),

              const SizedBox(height: 16),

              // Croqui interativo dos setores da arena
              _CroquiSetores(
                setorSelecionado: _setorFiltro,
                onSelecionar: (s) => setState(() => _setorFiltro = s),
              ),

              const SizedBox(height: 14),

              // Filtros rápidos por setor
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  for (final s in ['Todos', 'Norte', 'Sul', 'Leste', 'Oeste'])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(s),
                        selected: _setorFiltro == s,
                        onSelected: (_) => setState(() => _setorFiltro = s),
                      ),
                    ),
                ]),
              ),

              const SizedBox(height: 8),

              // Lista de pontos de apoio
              for (final p in pontos)
                _CartaoPonto(
                  ponto: p,
                  distancia: _formatarDistancia(_distanciaMetros(p)),
                  onRota: () => _abrirRota(p),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartaoDestaque extends StatelessWidget {
  final PontoApoio ponto;
  final String distancia;
  final VoidCallback onRota;

  const _CartaoDestaque({
    required this.ponto,
    required this.distancia,
    required this.onRota,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _roxo,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('PONTO MAIS PRÓXIMO',
              style: TextStyle(
                  color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w700)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(distancia,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(ponto.nome,
            style: const TextStyle(
                color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(ponto.referencia,
            style: const TextStyle(color: Colors.white70, fontSize: 13)),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: _roxo,
            minimumSize: const Size.fromHeight(44),
          ),
          onPressed: onRota,
          icon: const Icon(Icons.directions_walk),
          label: const Text('Traçar rota a pé'),
        ),
      ]),
    );
  }
}

class _CroquiSetores extends StatelessWidget {
  final String setorSelecionado;
  final ValueChanged<String> onSelecionar;

  const _CroquiSetores({
    required this.setorSelecionado,
    required this.onSelecionar,
  });

  Widget _botaoSetor(String nome) {
    final ativo = setorSelecionado == nome;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onSelecionar(ativo ? 'Todos' : nome),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: ativo ? _roxo : _lilas,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          nome,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 12,
            color: ativo ? Colors.white : _roxo,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(children: [
        const Text('Toque em um setor para filtrar os pontos',
            style: TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 12),
        _botaoSetor('Norte'),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          _botaoSetor('Oeste'),
          Container(
            width: 110,
            height: 64,
            decoration: BoxDecoration(
              color: const Color(0xFFE3F2EA),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _verde, width: 1.5),
            ),
            alignment: Alignment.center,
            child: const Text('GRAMADO',
                style: TextStyle(
                    color: _verde, fontWeight: FontWeight.w800, fontSize: 11)),
          ),
          _botaoSetor('Leste'),
        ]),
        const SizedBox(height: 8),
        _botaoSetor('Sul'),
      ]),
    );
  }
}

class _CartaoPonto extends StatelessWidget {
  final PontoApoio ponto;
  final String distancia;
  final VoidCallback onRota;

  const _CartaoPonto({
    required this.ponto,
    required this.distancia,
    required this.onRota,
  });

  (IconData, Color, String) get _visual => switch (ponto.tipo) {
        TipoPonto.acolhimento => (Icons.favorite_outline, _roxo, 'Acolhimento'),
        TipoPonto.saude => (Icons.local_hospital_outlined, const Color(0xFFC8102E), 'Saúde'),
        TipoPonto.seguranca => (Icons.shield_outlined, const Color(0xFF1B4D89), 'Segurança'),
        TipoPonto.transporte => (Icons.directions_transit_outlined, _verde, 'Saída segura'),
      };

  @override
  Widget build(BuildContext context) {
    final (icone, cor, etiqueta) = _visual;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icone, size: 18, color: cor),
          const SizedBox(width: 6),
          Text('$etiqueta · Setor ${ponto.setor}',
              style: TextStyle(
                  color: cor, fontWeight: FontWeight.w700, fontSize: 12)),
          const Spacer(),
          if (distancia.isNotEmpty)
            Text(distancia,
                style: const TextStyle(
                    fontWeight: FontWeight.w700, color: Colors.black54, fontSize: 12)),
        ]),
        const SizedBox(height: 6),
        Text(ponto.nome,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(ponto.referencia,
            style: const TextStyle(fontSize: 13, color: Colors.black87)),
        const SizedBox(height: 4),
        Text('Funcionamento: ${ponto.horario}',
            style: const TextStyle(fontSize: 12, color: Colors.black54)),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              backgroundColor: _lilas,
              foregroundColor: _roxo,
            ),
            onPressed: onRota,
            icon: const Icon(Icons.near_me_outlined, size: 18),
            label: const Text('Ir até lá'),
          ),
        ),
      ]),
    );
  }
}