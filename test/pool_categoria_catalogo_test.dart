import 'package:flutter_test/flutter_test.dart';
import 'package:flygo_nuevo/utils/pool_categoria_catalogo.dart';

void main() {
  test('viaje grupal con badge consular aparece en CONSULAR y GRUPAL', () {
    final pool = <String, dynamic>{
      'tipo': 'grupal',
      'servicioBadge': 'consular',
    };
    expect(PoolCategoriaCatalogo.matchesFiltro(pool, 'consular'), isTrue);
    expect(PoolCategoriaCatalogo.matchesFiltro(pool, 'grupal'), isTrue);
    expect(PoolCategoriaCatalogo.matchesFiltro(pool, 'tour'), isFalse);
    expect(PoolCategoriaCatalogo.matchesFiltro(pool, 'todos'), isTrue);
  });

  test('tipo consular clásico', () {
    final pool = <String, dynamic>{
      'tipo': 'consular',
      'servicioBadge': 'CAS Santo Domingo',
    };
    expect(PoolCategoriaCatalogo.matchesFiltro(pool, 'consular'), isTrue);
  });

  test('tour por tipo', () {
    final pool = <String, dynamic>{
      'tipo': 'tour',
      'servicioBadge': '27 Charcos',
    };
    expect(PoolCategoriaCatalogo.matchesFiltro(pool, 'tour'), isTrue);
    expect(PoolCategoriaCatalogo.matchesFiltro(pool, 'consular'), isFalse);
  });
}