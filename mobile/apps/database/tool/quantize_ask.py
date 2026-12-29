"""Convert local minishlab/potion-base-8M assets to the mobile format."""
import json,sys,struct
from pathlib import Path
import numpy as np
d=Path(sys.argv[1])
v=json.loads((d/'tokenizer.json').read_text())['model']['vocab']
raw=(d/'model.safetensors').read_bytes()
offset=8+int.from_bytes(raw[:8],'little')
assert json.loads(raw[8:offset])['embeddings']['shape']==[len(v),256]
x=np.frombuffer(raw,offset=offset,dtype='<f4').reshape(-1,256)
scale=np.maximum(np.max(abs(x),axis=1),1e-12)/127
weights=np.rint(x/scale[:,None]).astype('i1')
text='\n'.join(sorted(v,key=v.get)).encode()
with open('assets/models/potion.bin','wb') as f:
 f.write(struct.pack('<II',len(text),len(v)))
 f.write(text+bytes((-len(text))%4))
 f.write(scale.astype('<f4').tobytes()+weights.tobytes())
