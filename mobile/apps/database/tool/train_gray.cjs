// Node 18+, no network or dependencies. Run from mobile/apps/database.
// Train a small boosted classifier on synthetic, deskewed occupancy maps.
// Withheld glyphs and a separate random stream are used for validation.
const W = 64, H = 12;
let seed = 82703;
function random() {
    seed = (Math.imul(1664525, seed) + 1013904223) >>> 0;
    return seed / 4294967296;
}
const int = n => Math.floor(random() * n);
const glyphs = [
    [30,5,5,30], [31,21,21,10], [14,17,17,17], [31,17,17,14],
    [31,21,21,17], [31,5,5,1], [31,4,4,31], [17,31,17],
    [31,16,16,16], [31,2,4,31], [14,17,17,14], [31,5,5,2],
    [31,5,13,18], [18,21,21,9], [1,1,31,1,1], [15,16,16,15],
    [31,2,4,2,31], [17,10,4,10,17], [31,4,10,17], [17,25,21,19],
    [7,8,16,8,7], [3,4,24,4,3], [9,21,21,18], [17,17,31,17,17]
];
function sample(kind, test) {
    const mask = new Uint8Array(W * H);
    const letters = Array.from({length: 4 + int(8)}, () =>
        glyphs[test ? 20 + int(4) : int(20)]);
    const pitch = W / letters.length, gap = .04 + .26 * random();
    const skew = random() * 4 - 2, thick = 1 + int(5);
    const spacing = 4 + int(11), slope = .25 + random();
    const noise = .08 + random() * .8;
    const dots = Array.from({length: 4 + int(32)}, () => [int(W), int(H), 1 + int(5)]);
    const cut = int(H + 20);
    for (let x = 0; x < W; x++) for (let y = 0; y < H; y++) {
        const v = y - 5.5 - skew * (x / W - .5);
        const u = (x + .5) / pitch;
        const letter = letters[Math.floor(u)];
        const column = Math.floor((u % 1) * letter.length / (1 - gap));
        const row = Math.floor(v * .45 + 2.5);
        let ink;
        switch (kind) {
            case 0: ink = row >= 0 && row < 5 && ((letter[column] >> row) & 1); break;
            case 1: ink = Math.abs(v) < thick || Math.abs(v) > 5; break;
            case 2: ink = x % spacing < thick || y % spacing < thick; break;
            case 3: ink = Math.abs(v - 4 * Math.sin(slope * x)) < thick; break;
            case 4: ink = random() < noise; break;
            case 5: ink = dots.some(([a,b,r]) => (a-x)**2 + (b-y)**2 <= r*r); break;
            case 6: ink = (x + Math.floor(y * slope)) % spacing < thick; break;
            case 7: ink = x % spacing > 0 && y > 5 + 4 * Math.sin(Math.floor(x / spacing)); break;
            case 8: ink = Math.abs(v) < thick && Math.floor(x / spacing) % 2; break;
        }
        if (y !== cut && (ink ? random() > .06 : random() < .009)) mask[y*W+x] = 1;
    }
    return features(mask);
}

// Keep in sync with GrayStamp.features. All counters are integers.
function features(mask) {
    let area=0, dx=0, dy=0, empty=0, dense=0, tallest=0, widest=0, multi=0;
    const rows = new Int32Array(H);
    for (let x=0; x<W; x++) {
        let col=0, runs=0;
        for (let y=0; y<H; y++) {
            const i=y*W+x;
            if (!mask[i]) continue;
            area++; col++; rows[y]++;
            if (!x || !mask[i-1]) dx++;
            if (!y || !mask[i-W]) { dy++; runs++; }
        }
        if (!col) empty++;
        if (col>=9) dense++;
        if (runs>=2) multi++;
        tallest=Math.max(tallest,col);
    }
    for (const row of rows) widest=Math.max(widest,row);
    return [area,dx,dy,empty,dense,tallest,widest,multi];
}

function dataset(n, test) {
    return Array.from({length:n}, (_,i) => {
        const kind = i%4===0 ? 0 : 1+int(8);
        return {x:sample(kind,test), y:+(kind===0), logit:0};
    });
}

const probability = s => 1/(1+Math.exp(-s));
function fit(rows, depth) {
    let g=0, h=0;
    for (const r of rows) { g+=r.g; h+=r.h; }
    let gain=0, feature=-1, cut=0;
    if (depth && rows.length>=64) for (let j=0; j<8; j++) {
        const gs=new Float64Array(769), hs=new Float64Array(769);
        for (const r of rows) { gs[r.x[j]]+=r.g; hs[r.x[j]]+=r.h; }
        let l=0, w=0;
        for (let t=0; t<768; t++) {
            l+=gs[t]; w+=hs[t];
            if (w<4 || h-w<4) continue;
            const delta=l*l/(w+2)+(g-l)**2/(h-w+2)-g*g/(h+2);
            if (delta>gain) { gain=delta; feature=j; cut=t; }
        }
    }
    if (feature<0) return Math.round(270*g/(h+2));
    const left=[], right=[];
    for (const r of rows) (r.x[feature]<=cut ? left : right).push(r);
    return [feature,cut,fit(left,depth-1),fit(right,depth-1)];
}
function predict(t,x) {
    while (Array.isArray(t)) t=t[x[t[0]]<=t[1]?2:3];
    return t;
}
const train=dataset(16000,false), trees=[];
for (let i=0; i<32; i++) {
    for (const r of train) {
        const p=probability(r.logit);
        r.g=r.y-p; r.h=p*(1-p);
    }
    const t=fit(train,3);
    trees.push(t);
    for (const r of train) r.logit+=predict(t,r.x)/1000;
}
seed=177991;
const confusion=[[0,0],[0,0]];
for (const r of dataset(4800,true)) {
    const score=trees.reduce((sum,t)=>sum+predict(t,r.x),0);
    confusion[r.y][+(score>=2600)]++;
}
console.log('Synthetic masks only, rows actual, columns predicted', confusion);

function java(t) {
    if (!Array.isArray(t)) return String(t);
    return '(f['+t[0]+']<='+t[1]+'?'+java(t[2])+':'+java(t[3])+')';
}
const code = [
    '// Generated by tool/train_gray.cjs. Log odds in thousandths.',
    'package app.database.vault;',
    '',
    'final class GrayModel {',
    '    static boolean accepts(int[] f) {',
    '        int score=0;',
    ...trees.map(t=>'        score+='+java(t)+';'),
    '        return score>=2600;',
    '    }',
    '}',
    ''
].join('\n');
require('node:fs').writeFileSync('android/app/src/main/java/app/database/vault/GrayModel.java', code);
