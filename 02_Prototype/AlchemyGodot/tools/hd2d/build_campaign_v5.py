"""Bake campaign_v5 models deterministically from offline integer voxel recipes.
Usage from a checkout: python tools/hd2d/build_campaign_v5.py [--project PROJECT] [--stage DIR] [--godot godot]
Default export is compressed ArrayMesh. GLB interchange contains core geometry+vertex RGB.
"""
import argparse,sys,json,struct,subprocess,tempfile,os
from pathlib import Path
import numpy as np
ROOT=Path(__file__).resolve().parents[2]
def glb(stream,path):
    with stream.open('rb') as f:
        n,_=struct.unpack('<II',f.read(8));pts=np.frombuffer(f.read(48*n),'<f4').reshape(-1,3);norm=f.read(48*n)
        col=np.frombuffer(f.read(64*n),'<f4').reshape(-1,4)[:,:3]; f.read(64*n)
        idx=np.frombuffer(f.read(24*n),'<u4').reshape(-1,3)[:,[0,2,1]].copy()
    # Convert the sRGB-tagged voxel palette to linear vertex colors for glTF.
    col=np.where(col<=.04045,col/12.92,((col+.055)/1.055)**2.4).astype('<f4')
    blobs=[pts.tobytes(),norm,col.tobytes(),idx.tobytes()]
    d={'asset':{'version':'2.0','generator':'MPLJSS campaign_v5'},'scene':0,'scenes':[{'nodes':[0]}],'nodes':[{'mesh':0,'name':path.stem}],'meshes':[{'primitives':[{'attributes':{'POSITION':0,'NORMAL':1,'COLOR_0':2},'indices':3,'material':0}]}],'materials':[{'pbrMetallicRoughness':{'baseColorFactor':[1,1,1,1],'metallicFactor':0,'roughnessFactor':.88}}],'accessors':[],'bufferViews':[],'buffers':[{'byteLength':sum(map(len,blobs))}]}
    offset=0
    for i,b in enumerate(blobs):
        d['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':len(b),'target':34963 if i==3 else 34962}); offset+=len(b)
        d['accessors'].append({'bufferView':i,'componentType':5125 if i==3 else 5126,'count':n*(6 if i==3 else 4),'type':'SCALAR' if i==3 else 'VEC3'})
    d['accessors'][0].update(min=pts.min(axis=0).tolist(),max=pts.max(axis=0).tolist())
    j=json.dumps(d,separators=(',',':')).encode();j+=b' '*(-len(j)%4);b=b''.join(blobs)
    path.parent.mkdir(exist_ok=True,parents=True);path.write_bytes(struct.pack('<4sII',b'glTF',2,28+len(j)+len(b))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(b),b'BIN\x00')+b)
def main():
    p=argparse.ArgumentParser();p.add_argument('--project',type=Path,default=ROOT);p.add_argument('--stage',type=Path);p.add_argument('--godot',default='godot');p.add_argument('--interchange',type=Path);p.add_argument('--region');a=p.parse_args()
    project=a.project.resolve();sys.path.insert(1,str(project/'tools/hd2d'))
    from voxel import bake
    from campaign_v5_scenery import KITS,ROLES
    with tempfile.TemporaryDirectory(prefix='campaign-v5-') as tmp:
        stage=(a.stage or Path(tmp)).resolve();stage.mkdir(parents=True,exist_ok=True);catalog={}
        for k,fns in KITS.items():
            if a.region and a.region!=k:continue
            for role,fn in zip(ROLES,fns):
                ident='campaign_v5/'+k+'/'+role;m=fn();spec=bake(m,ident,stage);catalog[ident]=spec
                dims=np.array(spec['bounds'])*spec['unit']
                assert dims[1]>0 and spec['grid_origin'][1]==0,ident
                if role=='landmark':assert dims[[0,2]].max()<=1.101 and 1.3<=dims[1]<=2.3,(ident,dims)
                if role=='verge':assert dims.max()<=.221,(ident,dims)
                if a.interchange:glb((stage/ident).with_suffix('.meshdata'),(a.interchange/k/(role+'.glb')))
        assert catalog
        (stage/'catalog.json').write_text(json.dumps(catalog,indent=2))
        subprocess.run([a.godot,'--headless','--path',str(project),'--script','res://tools/hd2d/bake.gd','--',str(stage)],check=True)
if __name__=='__main__':main()
