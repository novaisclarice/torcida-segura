import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

const _roxo = Color(0xFF5B2A9A);
const _lilas = Color(0xFFEBDDFB);
const _fundo = Color(0xFFF4F1FB);
const _maxMembros = 10; // tamanho máximo de cada grupo de saída

FirebaseFirestore get _db => FirebaseFirestore.instance;
String get _uid => FirebaseAuth.instance.currentUser!.uid;

void _aviso(BuildContext c, String t) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(t)));

DateTime _quando(Map<String, dynamic> d) =>
    (d['criadoEm'] as Timestamp?)?.toDate() ?? DateTime.now();

// ---------------------------------------------------------------
// Tela principal da aba Torcida
// ---------------------------------------------------------------
class TorcidaPage extends StatelessWidget {
  final String arenaId;
  const TorcidaPage({super.key, required this.arenaId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fundo,
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _db.collection('perfis').doc(_uid).snapshots(),
          builder: (context, snap) {
            if (snap.hasError) {
              return const Center(
                  child: Text('Não foi possível carregar. Verifique a conexão.'));
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final d = snap.data!.data();
            if (d == null) return const _Cadastro();
            return _Abas(
                arenaId: arenaId,
                apelido: d['apelido'] as String,
                setor: d['setor'] as String);
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------
// Primeiro acesso: escolher apelido e setor
// ---------------------------------------------------------------
class _Cadastro extends StatefulWidget {
  const _Cadastro();
  @override
  State<_Cadastro> createState() => _CadastroState();
}

class _CadastroState extends State<_Cadastro> {
  final _ctl = TextEditingController();
  String _setor = 'Norte';
  bool _salvando = false;

  Future<void> _salvar() async {
    final nome = _ctl.text.trim();
    if (nome.length < 2) {
      _aviso(context, 'Escolha um apelido com pelo menos 2 letras.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await _db
          .collection('perfis')
          .doc(_uid)
          .set({'apelido': nome, 'setor': _setor}).timeout(const Duration(seconds: 8));
    } catch (_) {
      if (mounted) {
        setState(() => _salvando = false);
        _aviso(context, 'Não foi possível salvar. Tente de novo.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(20), children: [
      const SizedBox(height: 12),
      const Text('Torcida',
          style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
      const SizedBox(height: 8),
      const Text(
          'Escolha como você aparece para as outras torcedoras. Use um apelido, não o seu nome completo.',
          style: TextStyle(color: Colors.black54)),
      const SizedBox(height: 20),
      TextField(
        controller: _ctl,
        maxLength: 20,
        decoration: const InputDecoration(
            labelText: 'Apelido',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder()),
      ),
      const SizedBox(height: 12),
      const Text('Setor do estádio', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        for (final s in ['Norte', 'Sul', 'Leste', 'Oeste'])
          ChoiceChip(
              label: Text(s),
              selected: _setor == s,
              onSelected: (_) => setState(() => _setor = s)),
      ]),
      const SizedBox(height: 24),
      FilledButton(
        style: FilledButton.styleFrom(
            backgroundColor: _roxo, minimumSize: const Size.fromHeight(50)),
        onPressed: _salvando ? null : _salvar,
        child: const Text('Continuar'),
      ),
    ]);
  }
}

// ---------------------------------------------------------------
// Abas: Mural | Palpites | Saídas
// ---------------------------------------------------------------
class _Abas extends StatefulWidget {
  final String arenaId, apelido, setor;
  const _Abas({required this.arenaId, required this.apelido, required this.setor});
  @override
  State<_Abas> createState() => _AbasState();
}

class _AbasState extends State<_Abas> {
  int sub = 0;

  Widget _pill(String t, int i) => Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Material(
          color: sub == i ? _roxo : Colors.white,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => setState(() => sub = i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
              child: Text(t,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: sub == i ? Colors.white : Colors.black87)),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Text('Torcida',
            style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(children: [_pill('Mural', 0), _pill('Palpites', 1), _pill('Saídas', 2)]),
      ),
      const SizedBox(height: 12),
      Expanded(
        child: sub == 0
            ? _Mural(arenaId: widget.arenaId, apelido: widget.apelido, setor: widget.setor)
            : sub == 1
                ? const Center(child: Text('Palpites chegam na próxima etapa.'))
                : _Saidas(arenaId: widget.arenaId, apelido: widget.apelido),
      ),
    ]);
  }
}

// ---------------------------------------------------------------
// Mural: convites para grupos de saída
// ---------------------------------------------------------------
class _Mural extends StatelessWidget {
  final String arenaId, apelido, setor;
  const _Mural({required this.arenaId, required this.apelido, required this.setor});

  Future<void> _novo(BuildContext context) async {
    final c = TextEditingController();
    final texto = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Chamar para um grupo de saída',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            maxLength: 140,
            maxLines: 3,
            autofocus: true,
            decoration: const InputDecoration(
                hintText: 'Ex.: Alguém indo para a Estação [NOME] depois do apito?',
                border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: _roxo, minimumSize: const Size.fromHeight(48)),
            onPressed: () {
              final t = c.text.trim();
              if (t.length >= 3) Navigator.pop(ctx, t);
            },
            child: const Text('Publicar'),
          ),
        ]),
      ),
    );
    if (texto == null || !context.mounted) return;
    try {
      final ref = _db.collection('grupos').doc();
      await ref.set({
        'arena': arenaId,
        'texto': texto,
        'autorUid': _uid,
        'autorApelido': apelido,
        'autorSetor': setor,
        'membros': [_uid],
        'criadoEm': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 8));
      if (!context.mounted) return;
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => ChatPage(grupoId: ref.id, titulo: texto, apelido: apelido)));
    } catch (_) {
      if (context.mounted) _aviso(context, 'Não foi possível publicar. Tente de novo.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db.collection('grupos').where('arena', isEqualTo: arenaId).snapshots(),
      builder: (context, snap) {
        final limite = DateTime.now().subtract(const Duration(hours: 12));
        final docs = (snap.data?.docs ?? [])
            .where((d) => _quando(d.data()).isAfter(limite))
            .toList()
          ..sort((a, b) => _quando(b.data()).compareTo(_quando(a.data())));
        return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          OutlinedButton.icon(
            onPressed: () => _novo(context),
            icon: const Icon(Icons.add),
            label: const Text('Chamar para um grupo de saída'),
            style: OutlinedButton.styleFrom(
                foregroundColor: _roxo, minimumSize: const Size.fromHeight(48)),
          ),
          if (snap.hasError)
            const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Não foi possível carregar o mural.')),
          if (snap.hasData && docs.isEmpty)
            const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Ainda não há grupos de saída. Seja a primeira a chamar.',
                    style: TextStyle(color: Colors.black54))),
          for (final d in docs) _CartaoPost(id: d.id, d: d.data(), apelido: apelido),
          const _CartoesEstaticos(),
        ]);
      },
    );
  }
}

class _CartaoPost extends StatelessWidget {
  final String id, apelido;
  final Map<String, dynamic> d;
  const _CartaoPost({required this.id, required this.d, required this.apelido});

  Future<void> _abrir(BuildContext context, bool sou) async {
    if (!sou) {
      try {
        await _db.collection('grupos').doc(id).update({
          'membros': FieldValue.arrayUnion([_uid])
        }).timeout(const Duration(seconds: 8));
      } catch (_) {
        if (context.mounted) _aviso(context, 'Não foi possível entrar. Tente de novo.');
        return;
      }
    }
    if (!context.mounted) return;
    Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                ChatPage(grupoId: id, titulo: d['texto'] as String, apelido: apelido)));
  }

  @override
  Widget build(BuildContext context) {
    final membros = List<String>.from(d['membros'] ?? []);
    final sou = membros.contains(_uid);
    final cheio = membros.length >= _maxMembros;
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${d['autorApelido']} · Setor ${d['autorSetor']}',
            style: const TextStyle(color: _roxo, fontWeight: FontWeight.w700, fontSize: 13)),
        const SizedBox(height: 6),
        Text(d['texto'] as String, style: const TextStyle(fontSize: 15)),
        const SizedBox(height: 12),
        Row(children: [
          FilledButton.tonal(
            style: FilledButton.styleFrom(
                backgroundColor: _lilas, foregroundColor: _roxo),
            onPressed: (cheio && !sou) ? null : () => _abrir(context, sou),
            child: Text(sou
                ? 'Abrir conversa'
                : cheio
                    ? 'Grupo cheio'
                    : 'Entrar no grupo de saída'),
          ),
          const SizedBox(width: 12),
          Text('${membros.length}/$_maxMembros',
              style: const TextStyle(color: Colors.black54)),
        ]),
      ]),
    );
  }
}

/// Cartões da interface que serão ligados nas próximas etapas.
class _CartoesEstaticos extends StatelessWidget {
  const _CartoesEstaticos();
  @override
  Widget build(BuildContext context) {
    void breve() => _aviso(context, 'Esta função chega na próxima etapa.');
    return Column(children: [
      Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(16),
        width: double.infinity,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Palpite da rodada',
              style: TextStyle(color: _roxo, fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 6),
          const Text('Brasil 2 × 1 [Adversária]. Qual é o seu?'),
          const SizedBox(height: 12),
          Wrap(spacing: 10, children: [
            for (final t in ['Brasil', 'Empate', '[Adv.]'])
              ActionChip(label: Text(t), onPressed: breve, backgroundColor: _fundo),
          ]),
        ]),
      ),
      Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(16),
        width: double.infinity,
        decoration: BoxDecoration(
            color: const Color(0xFFE3F2EA), borderRadius: BorderRadius.circular(18)),
        child: const Text.rich(TextSpan(children: [
          TextSpan(
              text: 'Torcida que cuida: ',
              style: TextStyle(color: Color(0xFF0B6B4A), fontWeight: FontWeight.w700)),
          TextSpan(text: 'complete a trilha de 3 quizzes e ganhe o selo Aliada.'),
        ])),
      ),
      Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(16),
        width: double.infinity,
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _roxo, width: 2)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Relato anônimo',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          const Text(
              'Criptografado. Só a equipe de acolhimento lê. O mapa mostra apenas dados agregados, nunca seu relato.',
              style: TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 12),
          FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: _roxo, minimumSize: const Size.fromHeight(48)),
              onPressed: breve,
              child: const Text('Relatar agora')),
        ]),
      ),
    ]);
  }
}

// ---------------------------------------------------------------
// Saídas: grupos em que a pessoa já entrou
// ---------------------------------------------------------------
class _Saidas extends StatelessWidget {
  final String arenaId, apelido;
  const _Saidas({required this.arenaId, required this.apelido});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _db.collection('grupos').where('membros', arrayContains: _uid).snapshots(),
      builder: (context, snap) {
        final docs = (snap.data?.docs ?? [])
            .where((d) => d.data()['arena'] == arenaId)
            .toList()
          ..sort((a, b) => _quando(b.data()).compareTo(_quando(a.data())));
        if (snap.hasData && docs.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
                'Você ainda não está em nenhum grupo de saída. Entre em um pelo Mural ou crie o seu.',
                style: TextStyle(color: Colors.black54)),
          );
        }
        return ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          for (final d in docs)
            Card(
              color: Colors.white,
              elevation: 0,
              margin: const EdgeInsets.only(top: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: ListTile(
                title: Text(d.data()['texto'] as String, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text('${(d.data()['membros'] as List).length} pessoas'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ChatPage(
                            grupoId: d.id,
                            titulo: d.data()['texto'] as String,
                            apelido: apelido))),
              ),
            ),
        ]);
      },
    );
  }
}

// ---------------------------------------------------------------
// Chat do grupo de saída
// ---------------------------------------------------------------
class ChatPage extends StatefulWidget {
  final String grupoId, titulo, apelido;
  const ChatPage({super.key, required this.grupoId, required this.titulo, required this.apelido});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _ctl = TextEditingController();
  DateTime _ultimo = DateTime(2000);

  DocumentReference<Map<String, dynamic>> get _grupo =>
      _db.collection('grupos').doc(widget.grupoId);

  void _enviar() {
    final t = _ctl.text.trim();
    if (t.isEmpty) return;
    if (DateTime.now().difference(_ultimo) < const Duration(seconds: 1)) return;
    _ultimo = DateTime.now();
    _ctl.clear();
    _grupo.collection('mensagens').add({
      'uid': _uid,
      'apelido': widget.apelido,
      'texto': t,
      'criadoEm': FieldValue.serverTimestamp(),
    }).then((_) {}, onError: (_) {
      if (mounted) _aviso(context, 'Mensagem não enviada. Verifique a conexão.');
    });
  }

  Future<void> _sair() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair do grupo?'),
        content: const Text('Você deixa de ver as mensagens deste grupo.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sair')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _grupo.update({
        'membros': FieldValue.arrayRemove([_uid])
      }).timeout(const Duration(seconds: 8));
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) _aviso(context, 'Não foi possível sair. Tente de novo.');
    }
  }

  Future<void> _denunciar(String msgId, Map<String, dynamic> m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Denunciar mensagem?'),
        content: const Text('A equipe de acolhimento vai analisar esta mensagem.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Denunciar')),
        ],
      ),
    );
    if (ok != true) return;
    _db.collection('denuncias').add({
      'grupo': widget.grupoId,
      'mensagem': msgId,
      'autorMsg': m['uid'],
      'texto': m['texto'],
      'denunciante': _uid,
      'criadoEm': FieldValue.serverTimestamp(),
    }).then((_) {
      if (mounted) _aviso(context, 'Denúncia enviada. Obrigada por cuidar da torcida.');
    }, onError: (_) {
      if (mounted) _aviso(context, 'Não foi possível enviar a denúncia.');
    });
  }

  Widget _balao(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data();
    final meu = m['uid'] == _uid;
    return Align(
      alignment: meu ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: meu ? null : () => _denunciar(doc.id, m),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .75),
          decoration: BoxDecoration(
              color: meu ? _roxo : Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!meu)
              Text(m['apelido'] as String? ?? '',
                  style: const TextStyle(color: _roxo, fontWeight: FontWeight.w700, fontSize: 12)),
            Text(m['texto'] as String? ?? '',
                style: TextStyle(color: meu ? Colors.white : Colors.black87)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _fundo,
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _grupo.snapshots(),
          builder: (context, snap) {
            final n = (snap.data?.data()?['membros'] as List?)?.length;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.titulo,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16)),
              if (n != null)
                Text('$n pessoas', style: const TextStyle(fontSize: 12, color: Colors.black54)),
            ]);
          },
        ),
        actions: [
          PopupMenuButton<String>(
            onSelected: (_) => _sair(),
            itemBuilder: (_) => const [PopupMenuItem(value: 'sair', child: Text('Sair do grupo'))],
          ),
        ],
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          color: _lilas,
          padding: const EdgeInsets.all(10),
          child: const Text(
              'Combine o encontro em local movimentado, perto da equipe de acolhimento. Não compartilhe seu endereço. Segure uma mensagem para denunciar.',
              style: TextStyle(fontSize: 12)),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _grupo
                .collection('mensagens')
                .orderBy('criadoEm', descending: true)
                .limit(100)
                .snapshots(),
            builder: (context, snap) {
              if (snap.hasError) {
                return const Center(child: Text('Não foi possível carregar as mensagens.'));
              }
              final docs = snap.data?.docs ?? [];
              if (snap.hasData && docs.isEmpty) {
                return const Center(
                    child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Ninguém escreveu ainda. Combine o horário e o ponto de encontro.',
                            textAlign: TextAlign.center)));
              }
              return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(16),
                itemCount: docs.length,
                itemBuilder: (_, i) => _balao(docs[i]),
              );
            },
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctl,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                      counterText: '',
                      hintText: 'Escreva uma mensagem',
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(24)),
                          borderSide: BorderSide.none)),
                  onSubmitted: (_) => _enviar(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: _roxo),
                onPressed: _enviar,
                icon: const Icon(Icons.send),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
