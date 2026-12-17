"""Auditoría de imágenes, sin mover, convertir ni borrar archivos. Python 3.10+."""
import argparse, csv, hashlib, os, re
from pathlib import Path
from collections import defaultdict, Counter

ap=argparse.ArgumentParser(description=__doc__)
ap.add_argument('--root',type=Path,default=Path(__file__).resolve().parents[2])
a=ap.parse_args(); root=a.root.resolve()
if not (root/'pubspec.yaml').is_file(): ap.error('No se encontró pubspec.yaml en '+str(root))
out=root/'tool'/'reports'/'asset-audit'; out.mkdir(parents=True,exist_ok=True)
exts={'.png','.webp','.jpg','.jpeg','.gif','.svg','.apng','.bmp','.ico','.tif','.tiff','.avif','.heic','.psd','.aseprite','.icns'}
text_ext={'.dart','.json','.yaml','.yml','.xml','.html','.css','.js','.ts','.kt','.java','.swift','.plist','.rc','.md','.txt','.arb','.gradle','.py','.toml'}
ignore={'.git','.dart_tool','build','.gradle','node_modules','Pods','.symlinks','ephemeral','__pycache__','_asset_audit','asset-audit','.local','.venv','venv'}
files={}; sources=[]; errors=[]
for folder, dirs, names in os.walk(root,followlinks=False):
    dirs[:]=[d for d in dirs if d not in ignore and not (Path(folder)/d).is_symlink()]
    for n in names:
        p=Path(folder)/n
        if p.is_symlink(): continue
        rel=p.relative_to(root).as_posix()
        if p.suffix.lower() in exts: files[rel]=p
        elif p.suffix.lower() in text_ext and p.name!=Path(__file__).name: sources.append(p)
byname=defaultdict(list); byhash=defaultdict(list); evidence=defaultdict(set); possible=defaultdict(set); missing=[]; sizes={}
for rel,p in files.items():
    byname[p.name.casefold()].append(rel)
    try:
        h=hashlib.sha256()
        with p.open('rb') as f:
            for chunk in iter(lambda:f.read(1024*1024),b''): h.update(chunk)
        byhash[h.hexdigest()].append(rel); sizes[rel]=p.stat().st_size
    except OSError as e: errors.append(f'{rel}: {e}'); sizes[rel]=0
# YAML: solo bloque flutter/assets, sintaxis de lista habitual de Flutter.
yaml=(root/'pubspec.yaml').read_text(encoding='utf-8-sig'); declarations=[]; flutter=False; assets_indent=None
for line in yaml.splitlines():
    s=line.strip(); indent=len(line)-len(line.lstrip())
    if not s or s.startswith('#'): continue
    if indent==0: flutter=s=='flutter:'; assets_indent=None
    if not flutter: continue
    if s=='assets:': assets_indent=indent; continue
    if assets_indent is not None:
        if indent<=assets_indent and not s.startswith('- '): assets_indent=None; continue
        m=re.match(r'-\s+(?:path:\s*)?([^#]+)',s)
        if m: declarations.append(m[1].strip().strip('\"\'' ).replace('\\','/'))
def bundled(rel):
    return any(rel==d or (d.endswith('/') and rel.rsplit('/',1)[0]==d.rstrip('/')) for d in declarations)
pat=re.compile(r'''[\"']([^\"'\n]*?\.(?:'''+ '|'.join(sorted(x[1:] for x in exts))+r'''))[\"']''',re.I)
for p in sources:
    rel=p.relative_to(root).as_posix()
    if rel=='pubspec.yaml': continue
    try: t=p.read_text(encoding='utf-8-sig')
    except (OSError,UnicodeError) as e: errors.append(f'{rel}: {e}'); continue
    runtime=rel.startswith(('lib/','android/','ios/','web/','windows/','macos/','linux/','assets/')) and p.suffix.lower() not in {'.md','.txt','.py'}
    for m in pat.finditer(t):
        raw=m[1].replace('\\','/'); loc=f'{rel}:{t.count(chr(10),0,m.start())+1}'
        if '$' in raw or '{' in raw: continue
        candidates=[raw,'assets/images/'+raw,'assets/'+raw,(p.parent/ raw).resolve().as_posix()]
        hits=[x for x in candidates[:3] if x in files]
        try:
            local=(p.parent/raw).resolve().relative_to(root).as_posix()
            if local in files: hits.append(local)
        except (ValueError,OSError): pass
        if hits:
            for x in set(hits): (evidence if runtime else possible)[x].add(loc)
        else:
            for x in byname.get(raw.rsplit('/',1)[-1].casefold(),[]): possible[x].add(loc+' (nombre coincidente)')
            if runtime and raw.startswith('assets/'):
                alt=str(Path(raw).with_suffix('.webp')).replace('\\','/')
                missing.append((loc,raw,alt if alt in files else ''))
    # Directorios mencionados y rutas interpoladas: evidencia conservadora, no prueba de uso.
    if runtime:
        for x in files:
            parent=x.rsplit('/',1)[0] if '/' in x else ''
            if parent.startswith('assets/') and parent in t: possible[x].add(rel+' (directorio mencionado)')
            if re.search(r'(?<![\w.-])'+re.escape(Path(x).name)+r'(?![\w.-])',t): possible[x].add(rel+' (nombre en texto)')
# Proteger patrones dinámicos conocidos y recursos nativos.
for x in files:
    if x.startswith('assets/images/mascotas/') or re.fullmatch(r'assets/images/(?:marcos/marco_circular\d+|vehicles/cliente\d+)\.(?:webp|png)',x): possible[x].add('Patrón dinámico de Bounce Factory; verificar catálogo')
dups={x:sorted(v) for v in byhash.values() if len(v)>1 for x in v}
rows=[]
for x in sorted(files):
    native=x.split('/')[0] in {'android','ios','web','windows','macos','linux'}
    status='NATIVO_REVISAR' if native else 'REFERENCIADA' if evidence[x] else 'USO_POSIBLE' if possible[x] else 'SIN_REFERENCIA_DETECTADA'
    rows.append([x,status,'SI' if bundled(x) else 'NO','NO' if x.startswith('assets/images/') else 'SI',sizes[x],Path(x).suffix.lower(),'SI' if x.lower().endswith('.png') and not native else 'NO','; '.join(sorted(evidence[x]|possible[x])),'; '.join(y for y in dups.get(x,[]) if y!=x)])
def write(name,header,data):
    with (out/name).open('w',encoding='utf-8-sig',newline='') as f:
        w=csv.writer(f); w.writerow(header); w.writerows(data)
header=['ruta','estado','declarada_pubspec','fuera_assets_images','bytes','formato','png_candidato','evidencia','duplicados_sha256']
write('inventario.csv',header,rows)
write('posiblemente_obsoletas.csv',header,[r for r in rows if r[1]=='SIN_REFERENCIA_DETECTADA'])
write('fuera_de_assets_images.csv',header,[r for r in rows if r[3]=='SI'])
write('duplicadas.csv',header,[r for r in rows if r[-1]])
write('png_candidatos.csv',header,[r for r in rows if r[6]=='SI'])
write('referencias_rotas.csv',['origen','ruta_faltante','alternativa_webp'],sorted(set(missing)))
summary=[f'Proyecto: {root}',f'Imágenes: {len(rows)}',f'Tamaño: {sum(sizes.values())/1048576:.2f} MiB',*[f'{k}: {v}' for k,v in Counter(r[1] for r in rows).items()],f'Fuera de assets/images: {sum(r[3]=="SI" for r in rows)}',f'PNG candidatos: {sum(r[6]=="SI" for r in rows)}',f'Grupos duplicados exactos: {sum(len(v)>1 for v in byhash.values())}',f'Referencias rotas candidatas: {len(set(missing))}',f'Errores de lectura: {len(errors)}','Excluidos: '+', '.join(sorted(ignore)),'No se modificaron imágenes ni código. Las referencias dinámicas y externas requieren revisión. YAML analizado con sintaxis habitual; variantes de resolución no se expanden.']
(out/'resumen.txt').write_text('\n'.join(summary+errors),encoding='utf-8')
print('\n'.join(summary)); print('Reportes:',out)
