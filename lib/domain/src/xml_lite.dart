/// Lecteur XML minimal pour GPX et TCX (Dart pur, sans dépendance).
///
/// Gère éléments, attributs, texte, CDATA, commentaires, instructions de traitement, DOCTYPE et
/// entités (prédéfinies et numériques). Les préfixes d'espace de noms sont retirés : on compare
/// les noms locaux (`gpxtpx:hr` → `hr`). Lève `FormatException` sur un document mal formé.
///
/// Interne au domaine : non exporté par `domain.dart`.
library;

final _padding = RegExp('[\ufeff\u0000]');

/// Un élément XML.
class XmlNode {
  /// Crée un élément de nom local [name].
  XmlNode(this.name, this.attributes);

  /// Nom local (sans préfixe).
  final String name;

  /// Attributs, par nom local.
  final Map<String, String> attributes;

  /// Éléments enfants, dans l'ordre.
  final List<XmlNode> children = [];

  final StringBuffer _text = StringBuffer();

  /// Texte directement contenu (entités décodées), sans les espaces autour.
  String get text => _text.toString().trim();

  /// Premier enfant nommé [name], ou null.
  XmlNode? child(String name) {
    for (final c in children) {
      if (c.name == name) return c;
    }
    return null;
  }

  /// Enfants nommés [name].
  Iterable<XmlNode> all(String name) => children.where((c) => c.name == name);

  /// Premier descendant nommé [name] (parcours en profondeur), ou null.
  XmlNode? descendant(String name) {
    for (final c in children) {
      if (c.name == name) return c;
      final d = c.descendant(name);
      if (d != null) return d;
    }
    return null;
  }
}

/// Lit le document [source] et rend son élément racine.
XmlNode parseXml(String source) => _XmlParser(source).parse();

/// Échappe [text] pour un contenu ou un attribut XML.
String escapeXml(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

class _XmlParser {
  _XmlParser(this.s);

  final String s;
  int pos = 0;

  Never _fail(String message) => throw FormatException('XML invalide : $message', s, pos);

  int _find(String token, String what) {
    final i = s.indexOf(token, pos);
    if (i < 0) _fail('$what non fermé (fichier tronqué ?)');
    return i;
  }

  XmlNode parse() {
    final stack = <XmlNode>[];
    XmlNode? root;
    while (pos < s.length) {
      final lt = s.indexOf('<', pos);
      final end = lt < 0 ? s.length : lt;
      if (end > pos) {
        final raw = s.substring(pos, end);
        if (stack.isEmpty) {
          // BOM et octets NUL de fin de fichier tolérés hors de la racine (relecture S4 3.9).
          if (raw.replaceAll(_padding, '').trim().isNotEmpty) _fail('texte hors de la racine');
        } else {
          stack.last._text.write(_decode(raw));
        }
        pos = end;
      } else if (s.startsWith('<?', pos)) {
        pos = _find('?>', 'instruction') + 2;
      } else if (s.startsWith('<!--', pos)) {
        pos = _find('-->', 'commentaire') + 3;
      } else if (s.startsWith('<![CDATA[', pos)) {
        final close = _find(']]>', 'CDATA');
        if (stack.isEmpty) _fail('CDATA hors de la racine');
        stack.last._text.write(s.substring(pos + 9, close));
        pos = close + 3;
      } else if (s.startsWith('<!', pos)) {
        _skipDoctype();
      } else if (s.startsWith('</', pos)) {
        final close = _find('>', 'balise fermante');
        final name = _local(s.substring(pos + 2, close).trim());
        if (stack.isEmpty || stack.last.name != name) _fail('balise </$name> inattendue');
        stack.removeLast();
        pos = close + 1;
      } else {
        if (stack.isEmpty && root != null) _fail('plusieurs racines');
        final (node, empty) = _openTag();
        if (stack.isEmpty) {
          root = node;
        } else {
          stack.last.children.add(node);
        }
        if (!empty) stack.add(node);
      }
    }
    if (root == null) _fail('aucun élément');
    if (stack.isNotEmpty) _fail('<${stack.last.name}> non fermé (fichier tronqué ?)');
    return root;
  }

  void _skipDoctype() {
    var depth = 0;
    for (var i = pos + 2; i < s.length; i++) {
      final c = s.codeUnitAt(i);
      if (c == 0x5B) depth++; // [
      if (c == 0x5D) depth--; // ]
      if (c == 0x3E && depth <= 0) {
        pos = i + 1;
        return;
      }
    }
    _fail('DOCTYPE non fermé');
  }

  void _skipSpaces() {
    while (pos < s.length && _isSpace(s.codeUnitAt(pos))) {
      pos++;
    }
  }

  /// Lit une balise ouvrante ; rend l'élément et vrai s'il est vide (`/>`).
  (XmlNode, bool) _openTag() {
    pos++;
    final nameStart = pos;
    while (pos < s.length && !_isSpace(s.codeUnitAt(pos)) && s[pos] != '/' && s[pos] != '>') {
      pos++;
    }
    if (pos == nameStart) _fail('nom de balise vide');
    final node = XmlNode(_local(s.substring(nameStart, pos)), {});
    while (true) {
      _skipSpaces();
      if (pos >= s.length) _fail('balise <${node.name}> non fermée (fichier tronqué ?)');
      if (s.startsWith('/>', pos)) {
        pos += 2;
        return (node, true);
      }
      if (s[pos] == '>') {
        pos++;
        return (node, false);
      }
      final eq = s.indexOf('=', pos);
      if (eq < 0) _fail('attribut sans valeur dans <${node.name}>');
      final attr = s.substring(pos, eq).trim();
      if (attr.isEmpty || attr.contains(_badName)) _fail('attribut mal formé dans <${node.name}>');
      pos = eq + 1;
      _skipSpaces();
      if (pos >= s.length || (s[pos] != '"' && s[pos] != "'")) _fail('valeur sans guillemets');
      final quote = s[pos];
      pos++;
      final close = _find(quote, 'valeur d\'attribut');
      node.attributes[_local(attr)] = _decode(s.substring(pos, close));
      pos = close + 1;
    }
  }

  static final RegExp _badName = RegExp(r'[\s<>"/]');

  static bool _isSpace(int c) => c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D;

  static String _local(String name) {
    final i = name.indexOf(':');
    return i < 0 ? name : name.substring(i + 1);
  }

  static final RegExp _entity = RegExp(r'&(#x[0-9a-fA-F]+|#[0-9]+|[a-zA-Z]+);');

  static String _decode(String raw) {
    if (!raw.contains('&')) return raw;
    return raw.replaceAllMapped(_entity, (m) {
      final e = m[1]!;
      if (e.startsWith('#')) {
        final code = e.startsWith('#x')
            ? int.tryParse(e.substring(2), radix: 16)
            : int.tryParse(e.substring(1));
        if (code == null || code > 0x10FFFF) return m[0]!;
        return String.fromCharCode(code);
      }
      return switch (e) {
        'lt' => '<',
        'gt' => '>',
        'amp' => '&',
        'quot' => '"',
        'apos' => "'",
        _ => m[0]!,
      };
    });
  }
}
