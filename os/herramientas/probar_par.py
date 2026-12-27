#!/usr/bin/env python3
"""probar_par.py [-j N] [--solo TEXTO] [--igual-que LOG] probar_ss.py|probar_os.py -- <sus argumentos> (con --trabajo DIR)

Corre las secciones de una prueba del OS en paralelo, con las mismas comprobaciones. GPL-3.0-or-later, código propio.
Las secciones son las que separan los comentarios «# =====» / «# -----» del archivo. Cada una es un proceso con su carpeta de
trabajo; lleva entero el principio del archivo (hasta la primera sección con comprobaciones) y, de las secciones anteriores,
solo las sentencias que definen lo que usa (se sacan del árbol sintáctico: constantes, funciones, imágenes de la SD). Si una
sección usa la máquina `m` que dejó la anterior, va en el mismo proceso que ella.
N8_TROZO=k/n (lo pone este programa para las secciones que lo usan) reparte los bucles largos por mappers.
--igual-que LOG: además, exige que estén todas las líneas «ok» de una pasada en serie. Salida 1 si algo falla o se corta."""
import argparse, ast, concurrent.futures as cf, dis, os, pathlib, re, subprocess, sys, time, types

p = argparse.ArgumentParser()
p.add_argument('-j', type=int, default=min(6, max(1, (os.cpu_count() or 2) - 2)))
p.add_argument('--solo', help='solo las secciones cuyo título contiene este texto')
p.add_argument('--igual-que')
p.add_argument('prueba')
p.add_argument('args', nargs=argparse.REMAINDER)
a = p.parse_args()
args = a.args[1:] if a.args[:1] == ['--'] else a.args
it = args.index('--trabajo')
trabajo = pathlib.Path(args[it + 1]).resolve()
ruta = pathlib.Path(a.prueba).resolve()
fuente = ruta.read_text()
lineas = fuente.split('\n')
arbol = ast.parse(fuente)
marcas = [i + 1 for i, l in enumerate(lineas) if re.match(r'# (=|-){20,}', l)]
titulo = lambda s: lineas[marcas[s - 1] - 1].strip('# =-') if s else 'principio'


def nombres(n):
    """(leídos antes de escribirse, escritos) por la sentencia en el nivel del módulo; con lo global de sus funciones."""
    lee, escribe = set(), set()

    def ver(c, dentro):
        for i in dis.get_instructions(c):
            if i.opname.startswith(('LOAD_NAME', 'LOAD_GLOBAL')) and i.argval not in escribe:
                lee.add(i.argval)
            elif i.opname in ('STORE_NAME', 'STORE_GLOBAL'):
                escribe.add(i.argval)
        for k in c.co_consts:
            if isinstance(k, types.CodeType):
                ver(k, True)
    ver(compile(ast.Module([n], []), 'x', 'exec'), False)
    return lee, escribe


def muta(n):
    """Variables que la sentencia cambia sin asignarlas: X[...] = , X.append(...), X.write_bytes(...)..."""
    r = set()
    for x in ast.walk(n):
        for d in (x.targets if isinstance(x, ast.Assign) else [x.target] if isinstance(x, ast.AugAssign) else []):
            while isinstance(d, (ast.Subscript, ast.Attribute)):
                d = d.value
                if isinstance(d, ast.Name):
                    r.add(d.id)
    if isinstance(n, ast.Expr) and isinstance(n.value, ast.Call) and isinstance(n.value.func, ast.Attribute):
        d = n.value.func.value
        while isinstance(d, (ast.Subscript, ast.Attribute, ast.BinOp)):
            d = d.left if isinstance(d, ast.BinOp) else d.value
        if isinstance(d, ast.Name):
            r.add(d.id)
    lee, escribe = nombres(n)
    r -= escribe - lee                     # lo que ella misma crea antes de cambiarlo
    if isinstance(n, ast.FunctionDef):     # sus parámetros y variables locales no son los globales del mismo nombre
        c = next(k for k in compile(ast.Module([n], []), 'x', 'exec').co_consts if isinstance(k, types.CodeType) and k.co_name == n.name)
        r -= set(c.co_varnames) | set(c.co_cellvars)
    return r


sent = []                                  # (sección, sentencia, lee, escribe, muta)
for n in arbol.body:
    sent.append((sum(1 for m in marcas if m <= n.lineno), n) + nombres(n) + (muta(n),))
# una orden externa (mmd, mcopy...) cambia los archivos que nombra, también por otro nombre (dest = f'{img}@@...')
asig = {}
for i, (s, n, lee, escribe, _) in enumerate(sent):
    if isinstance(n, ast.Expr) and isinstance(n.value, ast.Call) and ast.unparse(n.value.func).startswith(('subprocess.', 'shutil.')):
        nom = {x for x in lee if x in asig}
        sent[i][4].update(nom | {y for x in nom for y in asig[x] if y in asig})
    if isinstance(n, ast.Assign):
        asig.update({x: lee for x in escribe})
con_pruebas = [s for s, n, *_ in sent if s and not isinstance(n, (ast.FunctionDef, ast.ClassDef))
               and any(isinstance(x, ast.Name) and x.id == 'comprobar' for x in ast.walk(n))]
primera = min(con_pruebas)                 # todo lo de antes va en cada proceso
ultima = max(s for s, *_ in sent)
# el final del archivo (resumen y sys.exit) también: las sentencias que nombran `fallos` en la última sección
final = [i for i, (s, n, *_) in enumerate(sent) if s == ultima and any(isinstance(x, ast.Name) and x.id == 'fallos' for x in ast.walk(n))]


def necesita(ids):
    """Los índices de las sentencias anteriores que hacen falta para correr `ids`, o None si hace falta una máquina en marcha."""
    ids, pend = set(ids), sorted(ids)
    maquina = False
    while pend:
        i = pend.pop()
        for x in sent[i][2] | sent[i][4]:
            # la última definición antes de i, si no está ya
            d = next((j for j in range(i - 1, -1, -1) if x in sent[j][3]), None)
            if d is None and isinstance(sent[i][1], ast.FunctionDef):      # una función usa otra definida más abajo
                d = next((j for j in range(i + 1, len(sent)) if x in sent[j][3] and isinstance(sent[j][1], ast.FunctionDef)), None)
                if d is not None and d not in ids and sent[d][0] >= primera:
                    ids.add(d)
                    pend.append(d)
                continue
            if d is None:
                continue
            if x == 'm' and d not in ids and sent[d][0] >= primera:
                maquina = True
            for j in [d] + [j for j in range(d + 1, i) if x in sent[j][4]]:
                if j not in ids and sent[j][0] >= primera:
                    if j != d and sent[j][0] != sent[d][0] and (x in ('m', 'subprocess', 'shutil') or any(
                            isinstance(y, ast.Name) and y.id == 'comprobar' for y in ast.walk(sent[j][1]))):
                        continue               # las pruebas de otra sección (lo demás, como MAPROUT.BIN, sí hace falta)
                    ids.add(j)
                    pend.append(j)
    return ids, maquina


grupos = []                                # [secciones]
for s in range(primera, ultima + 1):
    propias = [i for i, e in enumerate(sent) if e[0] == s]
    if not propias:
        continue
    _, maquina = necesita(propias)
    if maquina and grupos:
        grupos[-1].append(s)
    else:
        grupos.append([s])
tareas = []
for g in grupos:
    if a.solo and not any(a.solo in titulo(s) for s in g):
        continue
    texto = '\n'.join(lineas[marcas[s - 1] - 1:(marcas[s] - 1 if s < len(marcas) else None)] and
                      '\n'.join(lineas[marcas[s - 1] - 1:(marcas[s] - 1 if s < len(marcas) else None)]) for s in g)
    n = int(m.group(1)) if (m := re.search(r'^TROZOS = (\d+)', texto, re.M)) else 1
    tareas += [(g, k, n) for k in range(n)]


def correr(t):
    g, k, n = t
    ids, _ = necesita([i for i, e in enumerate(sent) if e[0] in g])
    ids |= {i for i, e in enumerate(sent) if e[0] < primera} | set(final)
    ids |= {i for i, e in enumerate(sent) if e[0] <= g[-1] and ast.unparse(e[1]).startswith('sys.path.insert(')}
    nombre = f's{g[0]:02d}' + (f'_{k}' if n > 1 else '')
    d = trabajo / nombre
    d.mkdir(parents=True, exist_ok=True)
    guion = d / 'parte.py'
    # mismas sentencias, mismo número de línea (los errores señalan el archivo original)
    trozos = [''] * len(lineas)
    for i in sorted(ids):
        x = sent[i][1]
        ini = min([x.lineno] + [y.lineno for y in getattr(x, 'decorator_list', [])])
        for l in range(ini - 1, x.end_lineno):
            trozos[l] = lineas[l]
    guion.write_text('\n'.join(trozos).replace('__file__', repr(str(ruta))) + '\n')
    ar = list(args)
    ar[it + 1] = str(d)
    t0 = time.monotonic()
    r = subprocess.run([sys.executable, '-I', '-u', str(guion)] + ar, capture_output=True, text=True, errors='replace',
                       env=dict(os.environ, N8_TROZO=f'{k}/{n}'))
    (d / 'salida.log').write_text(r.stdout + r.stderr)
    for f in d.glob('*.img'):              # las imágenes de la SD (80 MB cada una) no hacen falta después
        f.unlink()
    return t, nombre, r.returncode, r.stdout, r.stderr, time.monotonic() - t0


t0 = time.monotonic()
oks, malas = [], []
with cf.ThreadPoolExecutor(a.j) as ex:
    for (g, k, n), nombre, cod, sal, err, seg in ex.map(correr, tareas):
        o = [l for l in sal.split('\n') if l.startswith('ok ')]
        f = [l for l in sal.split('\n') if l.startswith('FALLO ')]
        oks += o
        print(f'== {nombre} {titulo(g[0])[:70]}' + (f' (+{len(g) - 1})' if len(g) > 1 else '') + f': {len(o)} ok, {len(f)} fallos, {seg:.0f} s', flush=True)
        for l in f:
            print(l)
        if cod or f or err.strip():
            malas.append(nombre)
            if not f or err.strip():
                print(f'   salida {cod}: ' + '\n   '.join(err.strip().split('\n')[-6:]))
print(f'{len(oks)} comprobaciones bien, {time.monotonic() - t0:.0f} s' + (f'; FALLAN: {", ".join(malas)}' if malas else ''))
if a.igual_que:
    ref = {l.strip() for l in open(a.igual_que, errors='replace') if l.startswith('ok ')}
    faltan = ref - {l.strip() for l in oks}
    print(f'de las {len(ref)} líneas «ok» de la pasada en serie faltan {len(faltan)}')
    for l in sorted(faltan)[:20]:
        print('   ' + l)
    if faltan:
        malas.append('comparación')
sys.exit(1 if malas else 0)
