// Chips del catálogo cliente (TODOS, GRUPAL, CONSULAR, TOUR, EXCURSIÓN).

/// Clasificación para filtros del listado de giras / cupos.
abstract final class PoolCategoriaCatalogo {
  PoolCategoriaCatalogo._();

  static String _norm(String raw) => raw.trim().toLowerCase();

  /// Chips que aplican a esta salida (puede ser más de uno: p. ej. grupal + consular).
  static Set<String> chipsParaPool(Map<String, dynamic> pool) {
    final tipo = _norm((pool['tipo'] ?? '').toString());
    final badge = _norm((pool['servicioBadge'] ?? '').toString());
    final out = <String>{};

    if (_esConsular(tipo, badge)) out.add('consular');
    if (_esExcursion(tipo, badge)) out.add('excursion');
    if (_esTour(tipo, badge)) out.add('tour');
    if (_esGrupal(tipo, badge)) out.add('grupal');

    if (out.isEmpty && tipo.isNotEmpty) {
      if (tipo == 'consular' || tipo == 'consulares') {
        out.add('consular');
      } else if (tipo == 'excursion' || tipo == 'excursiones') {
        out.add('excursion');
      } else if (tipo == 'tour' ||
          tipo == 'tours' ||
          tipo == 'gira' ||
          tipo == 'giras') {
        out.add('tour');
      } else if (tipo == 'grupal' ||
          tipo == 'grupales' ||
          tipo == 'viaje grupal') {
        out.add('grupal');
      }
    }

    if (out.isEmpty) out.add('tour');
    return out;
  }

  static bool matchesFiltro(Map<String, dynamic> pool, String filtro) {
    final f = _norm(filtro);
    if (f.isEmpty || f == 'todos') return true;
    return chipsParaPool(pool).contains(f);
  }

  static bool _esConsular(String tipo, String badge) {
    if (tipo == 'consular' || tipo == 'consulares') return true;
    if (badge.contains('consul')) return true;
    return _containsWord(tipo, 'consular') || _containsWord(tipo, 'consulares');
  }

  static bool _esExcursion(String tipo, String badge) {
    if (tipo == 'excursion' || tipo == 'excursiones') return true;
    if (badge.contains('excurs')) return true;
    return _containsWord(tipo, 'excursion') || _containsWord(tipo, 'excursiones');
  }

  static bool _esTour(String tipo, String badge) {
    if (tipo == 'tour' ||
        tipo == 'tours' ||
        tipo == 'gira' ||
        tipo == 'giras') {
      return true;
    }
    if (badge.contains('tour') || badge.contains('gira')) return true;
    return _containsWord(tipo, 'tour') ||
        _containsWord(tipo, 'tours') ||
        _containsWord(tipo, 'gira');
  }

  static bool _esGrupal(String tipo, String badge) {
    if (tipo == 'grupal' ||
        tipo == 'grupales' ||
        tipo == 'viaje grupal' ||
        tipo.contains('grupal') ||
        tipo.contains('grupo')) {
      return true;
    }
    if (badge.contains('grupal') || badge.contains('grupo')) return true;
    return false;
  }

  static bool _containsWord(String haystack, String word) {
    if (haystack.isEmpty || word.isEmpty) return false;
    return haystack.split(RegExp(r'\s+')).any((w) => w == word);
  }
}