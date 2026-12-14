"""Minbcraft 26.4 -- prepare pinned iOS dependencies before signing."""
import hashlib, io, json, subprocess, sys, zipfile
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
root=Path(__file__).resolve().parents[1]
app=Path(sys.argv[1])
fw=app/'Frameworks'
modules=json.loads((root/'tools/26.4-lwjgl.json').read_text())
base='https://github.com/FlameLaunchers/FlameLauncher-SDL3/releases/download/'
def fetch(url,digest):
    data=subprocess.check_output(['curl','-fsSL','--retry','3','--max-time','90',url])
    if hashlib.new('sha256' if len(digest)==64 else 'sha1',data).hexdigest()!=digest:
        raise ValueError('Hash mismatch '+url)
    return data
def get(item):
    name,info=item
    assert info['url'].startswith('https://libraries.minecraft.net/org/lwjgl/')
    return name,fetch(info['url'],info['sha1'])
with ThreadPoolExecutor(5) as pool:
    jars=dict(pool.map(get,modules.items()))
native=fetch(base+'lwjgl-v3.4.3-1/lwjgl-ios-arm64.zip','817f4abbcf3385720b7de07eab25377ac9af832ec8266ec02e73843359660224')
sdl=fetch(base+'sdl3-v3.4.16-3/libSDL3-ios-arm64.dylib','0d854eb04f3e9e027c93c7ddc4d8c3f3424c1d6408a05d4aaaf33d41f86e5a82')
with zipfile.ZipFile(io.BytesIO(native)) as z:
    for n in ['liblwjgl.dylib','liblwjgl_opengl.dylib','liblwjgl_stb.dylib','liblwjgl_tinyfd.dylib']:
        (fw/n).write_bytes(z.read(n))
(fw/'libSDL3.dylib').write_bytes(sdl)
import re
symbols=set(subprocess.check_output(['nm','-gjU',str(fw/'libshaderc.dylib')]).splitlines())
with zipfile.ZipFile(io.BytesIO(jars['lwjgl-shaderc'])) as shader:
    for api in ('SPV','SPVOptimizer','Shaderc'):
        data=shader.read('org/lwjgl/util/shaderc/'+api+'$Functions.class')
        required=set(re.findall(rb'(?:spv[A-Z]|shaderc_)[A-Za-z0-9_]+',data))
        missing=sorted(name for name in required if b'_'+name not in symbols)
        if not required or missing:
            raise ValueError((api,missing))
        print(api,len(required),'exports verified')
jar=app/'libs/lwjgl.jar'
entries={}
with zipfile.ZipFile(jar) as old:
    for name in old.namelist():
        if name.startswith(('org/lwjgl/glfw/','org/lwjgl/input/','org/lwjgl/util/tinyfd/','org/lwjgl/nanovg/','org/lwjgl/util/msdfgen/')) and not name.endswith('/'):
            entries[name]=old.read(name)
for data in jars.values():
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        for n in z.namelist():
            if not n.endswith('/') and not n.startswith('META-INF/'):
                entries[n]=z.read(n)
assert 'org/lwjgl/sdl/SDL.class' in entries and 'org/lwjgl/glfw/CallbackBridge.class' in entries
with zipfile.ZipFile(jar,'w',zipfile.ZIP_DEFLATED) as z:
    for name,data in sorted(entries.items()):z.writestr(name,data)
print('26.4 modules',len(jars),'entries',len(entries))
