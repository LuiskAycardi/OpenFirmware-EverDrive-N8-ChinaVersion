#!/usr/bin/env python3
"""Run self-checking vvp benches; propagate fatal exits and legacy FALLO output.

Los bancos no comparten nada (cada uno es un proceso vvp), así que corren en paralelo: N8_SIM_JOBS procesos (por
defecto, los núcleos menos dos). La salida sale en el orden pedido, con lo que tardó cada uno."""
import concurrent.futures as cf
import os,re,subprocess,sys,time
from pathlib import Path


def correr(argument):
 path=Path(argument).resolve()
 t0=time.monotonic()
 result=subprocess.run(['vvp','-n',str(path)],cwd=path.parent,capture_output=True,text=True,errors='replace')
 return path.stem,result.returncode,result.stdout+result.stderr,time.monotonic()-t0


def main():
 failed=[]
 jobs=int(os.environ.get('N8_SIM_JOBS',0)) or max(1,(os.cpu_count() or 2)-2)
 with cf.ThreadPoolExecutor(jobs) as pool:
  for stem,code,output,secs in pool.map(correr,sys.argv[1:]):
   print(f'== {stem} ({secs:.0f} s)',flush=True)
   for line in output.splitlines():
    if 'VCD info' not in line and '$finish' not in line:print(line)
   if code or re.search(r'\b(?:FALLO|FALLARON|FATAL)\b',output):failed.append(stem)
 if failed:print('Failed benches: '+', '.join(failed),file=sys.stderr)
 return bool(failed)


if __name__=='__main__':raise SystemExit(main())
