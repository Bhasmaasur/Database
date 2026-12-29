"""Train a local margin-promotion classifier. Requires numpy and scikit-learn.
Run from mobile/apps/database. Synthetic copy only. Java input is lower-case
with whitespace normalized. Keep feature hashing in sync with MarginAd.java.
"""
import random, base64
from pathlib import Path
import numpy as np
from sklearn.neural_network import MLPClassifier
from sklearn.metrics import confusion_matrix
from scipy.sparse import csr_matrix
rng=random.Random(831)
choose=rng.choice
positive=['join {}','join us on {}','join now {}','follow {}','subscribe {}','subscribe to {}','telegram channel {}','click here {}','visit {}','join telegram {}','get free notes {}','for more materials join {}','download more {}','follow us {}','connect on {}','join our channel {}','join for updates {}','free pdf {}','get more at {}','{} join now','{} for updates','more papers {}','telegram {}','search on tg {}','telegram group {}','follow on telegram {}','{} free notes','जुड़ें {}','टेलीग्राम से जुड़ें {}','नोट्स के लिए जुड़ें {}','हमसे जुड़ें {}','अधिक जानकारी के लिए {}']
negative=['Chapter {}','Figure {}','Prepared by {}','Contact {}','Notes by {}','email {}','{}','Department of Finance {}','Mail to {}','Copyright {}','{} page 10','Follow the example {}','Join the dots {}','Join two tables {}','Exercise {}','Volume {}','District {}','Section {}','Answers {}','Reference {}','Solutions {}','Page {}','Author {}','Published by {}','Lecture {}','{} classroom','Source {}','{} university','{} 2025','Phone {}','Data from {}','Handle {}','Illustration {}','User {}','Support {}','Created by {}','Credits {}','Printer {}','{} answer key','Customer service {}','Write to {}','Batch {}','Bank account {}','{} Private','{} edition','{} training','{} archives','{} series','{} study notes','अध्याय {}','प्रश्न {}','लेखक {}','पृष्ठ {}','कार्यालय {}','संपर्क {}']
def feature(s):
    s=' '+(' '.join(s.lower().split()))+' '
    keys=set()
    for i in range(len(s)):
        h=0
        for j in range(i,min(len(s),i+4)):
            h=(31*h+ord(s[j]))&2047
            if j>i: keys.add(h)
    return sorted(keys)
def dataset(n):
    ix=[];ptr=[0];ys=[]
    for k in range(n):
        stem=''.join(choose('abcdefghijklmnopqrstuvwxyz_0123456789') for _ in range(rng.randint(4,18)))
        name=choose(['@','@','@','https://t.me/','t.me/','telegram.me/',''])+stem
        y=k%2
        if not y and rng.random()<.4:name=choose(['Notes','Telegram','2026','Economics','English','Exams','Revision',stem])+' '+str(rng.randrange(100))
        s=choose(positive if y else negative).replace('{}',choose(['','- ',': ','| ',''])+name)
        if rng.random()<.25:
            i=rng.randrange(len(s))
            s=s[:i]+choose(' ._-0123a')+s[i+1:]
        ix.extend(feature(s));ptr.append(len(ix));ys.append(y)
    return csr_matrix((np.ones(len(ix),np.float32),ix,ptr),shape=(n,2048)),ys
x,y=dataset(18000)
m=MLPClassifier(hidden_layer_sizes=(32,8),activation='relu',max_iter=22,random_state=162,early_stopping=True,batch_size=128)
m.fit(x,y)
out=Path('android/app/src/main/java/app/database/vault/MarginModel.java')
with out.open('w') as f:
    print('''// Generated with tool/train_margin.py using synthetic examples.
package app.database.vault;
import java.util.Base64;
final class MarginModel {''',file=f)
    for i,(mat,bias) in enumerate(zip(m.coefs_,m.intercepts_)):
        scale=np.max(np.abs(mat))/127
        q=np.round(mat/scale).astype(np.int8)
        mat[:]=q*scale
        print('    private static final byte[] W%d = load(new String[]{'%i,file=f)
        for j in range(0,q.size,6144):
            print('        "'+base64.b64encode(q.tobytes()[j:j+6144]).decode()+'",',file=f)
        print('    });',file=f)
        print('    private static final float S%d = %.10gf;'%(i,scale),file=f)
        print('    private static final float[] B%d = {'%i+','.join('%.9gf'%v for v in bias)+'};',file=f)
    print('''    private static byte[] load(String[] pieces){
        StringBuilder text=new StringBuilder();
        for(String piece:pieces)text.append(piece);
        return Base64.getDecoder().decode(text.toString());
    }
    private static float[] layer(float[] x,byte[] weights,float scale,float[] bias){
        float[] out=bias.clone();
        for(int i=0;i<x.length;i++)if(x[i]>0)
            for(int j=0;j<out.length;j++)out[j]+=x[i]*scale*weights[i*out.length+j];
        return out;
    }
    static double score(String normalized){
        String s=" "+normalized+" ";
        float[] input=new float[2048];
        for(int i=0;i<s.length();i++){
            int h=0;
            for(int j=i;j<Math.min(s.length(),i+4);j++){
                h=(31*h+s.charAt(j))&2047;
                if(j>i)input[h]=1;
            }
        }
        float[] a=layer(input,W0,S0,B0);
        float[] b=layer(a,W1,S1,B1);
        return 1/(1+Math.exp(-layer(b,W2,S2,B2)[0]));
    }
}''',file=f)
x,y=dataset(4000)
print('Synthetic holdout after 8-bit weight quantization',confusion_matrix(y,m.predict_proba(x)[:,1]>.94))
for sample in ['join @studymaterials','follow us @examples','join @exam_sheets','section @important','notes by @classroom']:
    f=np.zeros((1,2048));f[0,feature(sample)]=1
    print(sample,m.predict_proba(f)[0,1])
