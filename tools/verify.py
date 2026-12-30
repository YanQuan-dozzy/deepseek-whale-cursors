# SPDX-License-Identifier: GPL-3.0-only
"""Validate the built files with Windows. Does not apply or set any cursors."""
from ctypes import *
from ctypes.wintypes import BOOL, UINT, DWORD, HBITMAP, HANDLE, HINSTANCE, LPCWSTR
import json, struct, sys
from pathlib import Path

base = Path(__file__).resolve().parent
dest = Path(sys.argv[1]).resolve() if len(sys.argv)>1 else base.parent / 'DeepSeek-WhaleMaid'
themes = json.loads((base.parent / 'themes.json').read_text(encoding='utf8'))
profiles = {name: t['profile'] for name, t in themes.items()}
profile = profiles.get(dest.name, dest.name)
if profile not in profiles.values():
    raise SystemExit(f'Unknown theme or build profile: {dest.name}')
roles = json.loads((base.parent / 'profiles' / (profile+'.json')).read_text(encoding='utf8'))
for role in roles:
    role['sizes']=[32,40,48,56,64,80,96,128]
    role['motionSizes']=[32,40,48,56,64,96]
    role['ext']='ani' if len(role['rates'])>1 else 'cur'
    role['hotspots']=[[int(role[axis]*n/64) for axis in ('x','y')] for n in role['sizes']]
user = WinDLL('user32', use_last_error=True)
gdi = WinDLL('gdi32', use_last_error=True)
class ICONINFO(Structure):
    _fields_ = [('fIcon',BOOL),('x',DWORD),('y',DWORD),('mask',HBITMAP),('color',HBITMAP)]
class BITMAP(Structure):
    _fields_ = [('type',c_long),('w',c_long),('h',c_long),('stride',c_long),
                ('planes',c_ushort),('bits',c_ushort),('data',c_void_p)]
def api(module,name,ret,*args):
    f = getattr(module,name)
    f.argtypes,f.restype = args,ret
    return f
load=api(user,'LoadImageW',HANDLE,HINSTANCE,LPCWSTR,UINT,c_int,c_int,UINT)
info=api(user,'GetIconInfo',BOOL,HANDLE,POINTER(ICONINFO))
bitmap=api(gdi,'GetObjectW',c_int,HANDLE,c_int,POINTER(BITMAP))
delete=api(gdi,'DeleteObject',BOOL,HANDLE)
destroy=api(user,'DestroyCursor',BOOL,HANDLE)
def native(file,n):
    h=load(None,str(file),2,n,n,0x10)
    if not h: raise WinError(get_last_error())
    icon=ICONINFO()
    b=BITMAP()
    try:
        assert info(h,byref(icon)) and not icon.fIcon
        assert bitmap(icon.color,sizeof(b),byref(b))
        return [b.w,b.h,b.bits,icon.x,icon.y]
    finally:
        if icon.mask: delete(icon.mask)
        if icon.color: delete(icon.color)
        destroy(h)

def u32(buf,off=0): return struct.unpack_from('<I',buf,off)[0]
def chunks(buf):
    off=0
    while off<len(buf):
        n=u32(buf,off+4)
        yield buf[off:off+4],buf[off+8:off+8+n]
        off+=8+n+(n&1)
    assert off==len(buf)
def unpack_ani(buf,r):
    assert buf[:4]==b'RIFF' and len(buf)==8+u32(buf,4) and buf[8:12]==b'ACON'
    chunks_by_name=dict(chunks(buf[12:]))
    hdr=struct.unpack('<9I',chunks_by_name[b'anih'])
    n=len(r['rates'])
    assert hdr==(36,n,n,0,0,32,1,r['rates'][0],1)
    assert list(struct.unpack(f'<{n}I',chunks_by_name[b'rate']))==r['rates']
    data=chunks_by_name[b'LIST']
    assert data[:4]==b'fram'
    frames=[v for k,v in chunks(data[4:]) if k==b'icon']
    assert len(frames)==n and len(set(frames))>1
    return frames
def check_frame(buf,r):
    count=len(r['sizes'])
    assert struct.unpack_from('<HHH',buf)==(0,2,count)
    offset=6+count*16
    for k,n in enumerate(r['sizes']):
        w,h,_,_,x,y,length,off=struct.unpack_from('<4B2H2I',buf,6+16*k)
        assert (w,h,off)==(n,n,offset) and [x,y]==r['hotspots'][k]
        assert struct.unpack_from('<3I2HI',buf,off)==(40,n,2*n,1,32,0)
        stride=((n+31)//32)*4
        assert length==40+(4*n+stride)*n
        plane=buf[off+40:off+40+n*n*4]
        alpha=plane[3::4]
        assert max(alpha)>245 and min(alpha)==0
        if r['id'] not in ('No','Wait'):
            assert max(alpha[a*n+b] for a in range(max(n-y-2,0),min(n,n-y+1))
                       for b in range(max(0,x-1),min(n,x+2)))>90, (r['id'],n,x,y)
        offset+=length
    assert offset==len(buf)
loads=checks=0
problems=[]
for root in roles:
    r=root
    name=r['id']
    files=[dest / 'Cursors' / (name+'.cur')]
    if r['ext']=='ani': files.append(dest/'Motion'/(name+'.ani'))
    for file in files:
        if file.suffix=='.ani':
            subset=root['motionSizes']
            r=dict(root,sizes=subset,hotspots=[root['hotspots'][root['sizes'].index(n)] for n in subset])
        raw=file.read_bytes()
        frames=[raw] if file.suffix=='.cur' else unpack_ani(raw,r)
        if file.suffix=='.ani':
            for i,n in enumerate(r['sizes']):
                static=files[0].read_bytes()
                length,off=struct.unpack_from('<II',static,14+16*root['sizes'].index(n))
                size,pos=struct.unpack_from('<II',frames[0],14+16*i)
                assert static[off:off+length]==frames[0][pos:pos+size]
        for frame in frames:
            check_frame(frame,r)
            checks+=len(r['sizes'])
        for k,n in enumerate(r['sizes']):
            actual=native(file,n)
            expected=[n,n,32,*r['hotspots'][k]]
            if actual!=expected:problems.append((file.name,n,actual,expected))
            loads+=1
print(f'Validated {checks} embedded bitmaps, {loads} Windows loads. Mismatches: {len(problems)}')
if problems: print(*problems[:20],sep='\n')
assert not problems
