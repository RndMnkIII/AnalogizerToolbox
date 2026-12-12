"""Simbolo de Analogizer: la "A" de punta redondeada, hueco triangular y corte
diagonal, calcada del logotipo.  Las coordenadas son pixeles de la imagen de
partida; lo usan gen_art.py (bienvenida, plataforma, icono) y gen_ui.py
(cabecera)."""

_X0, _X1, _Y0, _Y1 = 66, 1127, 84, 722
ASPECT = (_Y1 - _Y0) / (_X1 - _X0)          # alto / ancho


def _bezier(p0, p1, p2, p3, n):
    return [tuple((1 - t) ** 3 * p0[i] + 3 * (1 - t) ** 2 * t * p1[i]
                  + 3 * (1 - t) * t * t * p2[i] + t ** 3 * p3[i] for i in (0, 1))
            for t in (k / n for k in range(n + 1))]


def points(x, y, w, widen=0.0):
    """Contorno (un solo poligono) con la esquina superior izquierda en (x, y) y
    ancho w.  'widen' ensancha el corte (fraccion de w) para que no se cierre en
    los tamanos pequenos."""
    d = widen * (_X1 - _X0)
    pts = ([(66, 722)]
           + _bezier((480, 137), (512, 96), (548, 84), (597, 84), 12)
           + _bezier((597, 84), (646, 84), (683, 99), (716, 139), 12)
           + [(1127, 722),                   # pie derecho
              (371 + d, 722), (498 + d, 560), (755, 560),    # corte y travesano
              (596, 337), (312, 722)])       # punta del hueco y pie izquierdo
    k = w / (_X1 - _X0)
    return [(x + (px - _X0) * k, y + (py - _Y0) * k) for px, py in pts]
