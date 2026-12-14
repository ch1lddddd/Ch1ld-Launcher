"""Fetch the unmodified client and Java dependencies into temporary CI storage."""
import hashlib
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import zipfile

def fetch(entry):
    i,line=entry
    digest,url=line.split()
    assert url.startswith(('https://piston-data.mojang.com/','https://libraries.minecraft.net/'))
    path=Path('native-build')/('%03d.jar'%i)
    subprocess.run(['curl','-fsSL','--retry','3','--max-time','100',url,'-o',str(path)],check=True)
    if hashlib.sha1(path.read_bytes()).hexdigest()!=digest: raise ValueError(url)
    # JOML 1.10.9 rewrites the bytecode version even on its package-info
    # class, whose hyphen is illegal for that old class format. Exclude
    # only this metadata entry from the ephemeral analysis classpath.
    if '/org/joml/joml/1.10.9/' in url:
        subprocess.run(['zip','-dq',str(path),'org/joml/package-info.class'],check=True)
    with zipfile.ZipFile(path) as z:
        if i==0:
            assert z.read('net/minecraft/client/main/Main.class')[6:8]==bytes([0,69])
        return sum(n.endswith('.class') for n in z.namelist())
lock=Path('tools/native/26.4.lock').read_text().splitlines()
with ThreadPoolExecutor(6) as pool: counts=list(pool.map(fetch,enumerate(lock)))
print('Verified',counts[0],'client classes,',len(lock)-1,'Java dependencies,',sum(counts),'classes total')
