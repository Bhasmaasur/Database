package app.database.vault;
import java.util.Arrays;

/** Local white estimate for camera scans. Interpolate the correction across
 * sample centres so text crossing a tile boundary does not develop a seam. */
final class PaperLight {
    final int w,h,step,cols,rows;
    final float[] lifts;
    PaperLight(int width,int height) {
        w=width;h=height;
        step=Math.max(32,Math.min(w,h)/34);
        cols=(w+step-1)/step;rows=(h+step-1)/step;
        lifts=new float[cols*rows];
    }
    static int lum(int c){return (77*((c>>16)&255)+150*((c>>8)&255)+29*(c&255))>>8;}
    static int sat(int c){
        int r=(c>>16)&255,g=(c>>8)&255,b=c&255;
        return Math.max(r,Math.max(g,b))-Math.min(r,Math.min(g,b));
    }
    void sample(int row,int[] pixels,int height){
        int[] hist=new int[256];
        for(int j=0;j<cols;j++){
            Arrays.fill(hist,0);
            int n=0,color=0;
            for(int y=0;y<height;y+=2)for(int x=j*step;x<Math.min(w,(j+1)*step);x+=2){
                int c=pixels[y*w+x];
                hist[lum(c)]++;n++;
                if(sat(c)>42)color++;
            }
            int high=255,above=0;
            while(high>0 && (above+=hist[high])<.14*n)high--;
            int smooth=0,dark=0;
            for(int t=0;t<256;t++){
                if(Math.abs(t-high)<19)smooth+=hist[t];
                if(t<high*.55)dark+=hist[t];
            }
            float prob=PaperModel.predict(high/255f,smooth/(float)n,color/(float)n,dark/(float)n);
            lifts[row*cols+j]=high<112?0:Math.max(0,Math.min(80,246-high))*prob;
        }
    }
    private float level(int x,int y){return lifts[Math.max(0,Math.min(rows-1,y))*cols+Math.max(0,Math.min(cols-1,x))];}
    private float along(int x,int y,float t){return level(x,y)*(1-t)+level(x+1,y)*t;}
    void correct(int y,int[] line){
        float b=(y+.5f)/step-.5f;
        int iy=(int)Math.floor(b);b-=iy;
        for(int x=0;x<w;x++){
            float a=(x+.5f)/step-.5f;
            int ix=(int)Math.floor(a);a-=ix;
            float lift=(1-b)*along(ix,iy,a)+b*along(ix,iy+1,a);
            int c=line[x],v=lum(c);
            // Anchor black ink and preserve saturated illustrations.
            int delta=Math.round(lift*Math.max(0,Math.min(1,(v-40)/105f))*Math.max(0,Math.min(1,(88-sat(c))/54f)));
            if(delta>0)line[x]=0xff000000|Math.min(255,((c>>16)&255)+delta)<<16|
               Math.min(255,((c>>8)&255)+delta)<<8|Math.min(255,(c&255)+delta);
        }
    }
}
