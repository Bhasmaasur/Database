package app.database.vault;

import java.util.Arrays;
import java.util.List;

/** Look beyond individual letter windows for large, faint diagonal lettering
 * on otherwise neutral paper. Require a consistent hue and separated strokes. */
final class DiagonalInk {
    static List<Number> find(byte[] rgb,int w,int h,int page){
        int minX=w/12,maxX=w-minX,minY=h/7,maxY=h-minY;
        long x=0,y=0,xx=0,xy=0,yy=0;
        int n=0,dr=0,dg=0,db=0;
        int[] shade=new int[256];
        for(int j=minY;j<maxY;j++)for(int i=minX;i<maxX;i++){
            int k=3*(j*w+i),r=rgb[k]&255,g=rgb[k+1]&255,b=rgb[k+2]&255;
            int hi=Math.max(r,Math.max(g,b)),lo=Math.min(r,Math.min(g,b));
            if(hi-lo<14||lo<135||hi<180||hi-lo>112)continue;
            n++;x+=i;y+=j;xx+=i*i;xy+=i*j;yy+=j*j;
            dr+=r-lo;dg+=g-lo;db+=b-lo;shade[lo]++;
        }
        if(n<w*h*.0015||n>w*h*.068)return null;
        double cx=x/(double)n,cy=y/(double)n;
        if(Math.abs(cx-w*.5)>w*.16||Math.abs(cy-h*.5)>h*.18)return null;
        double a=xx/(double)n-cx*cx,b=yy/(double)n-cy*cy,c=xy/(double)n-cx*cy;
        if(a<1||b<1||Math.abs(c)<.74*Math.sqrt(a*b))return null;
        double delta=Math.hypot(a-b,2*c);
        double length=Math.sqrt((a+b+delta)*.5),thickness=Math.sqrt(Math.max(0,(a+b-delta)*.5));
        if(length<w*.079||thickness<3||thickness>length*.36)return null;
        double angle=Math.atan2(2*c,a-b)/2,dx=Math.cos(angle),dy=Math.sin(angle);
        if(Math.min(Math.abs(dx),Math.abs(dy))<.28)return null;
        double band=Math.max(10,thickness*2.55);
        int hits=0,edges=0;
        int[] bins=new int[12];
        double norm=Math.sqrt((double)dr*dr+(double)dg*dg+(double)db*db);
        if(norm<1)return null;
        float red=(float)(dr/norm),green=(float)(dg/norm),blue=(float)(db/norm);
        for(int j=minY;j<maxY;j++){
            boolean prev=false;
            for(int i=minX;i<maxX;i++){
                int k=3*(j*w+i),r=rgb[k]&255,g=rgb[k+1]&255,bl=rgb[k+2]&255;
                int lo=Math.min(r,Math.min(g,bl)),hi=Math.max(r,Math.max(g,bl));
                boolean same=hi-lo>=14&&lo>=135&&hi>=180&&hi-lo<=112&&
                    Math.abs((i-cx)*dy-(j-cy)*dx)<band&&sameHue(r-lo,g-lo,bl-lo,red,green,blue);
                if(same!=prev)edges++;
                prev=same;
                if(!same)continue;
                hits++;
                int bin=(int)(6+3*((i-cx)*dx+(j-cy)*dy)/length);
                if(bin>=0&&bin<bins.length)bins[bin]++;
            }
        }
        if(hits<n*.9||edges<hits*.062||edges>hits*.85)return null;
        int filled=0;
        for(int bin:bins)if(bin>hits/90)filled++;
        if(filled<8)return null;
        int paper=0;
        for(int i=0;i<256;i++)if(shade[i]>shade[paper])paper=i;
        double halfX=Math.abs(dx)*length*2.75+Math.abs(dy)*band;
        double halfY=Math.abs(dy)*length*2.75+Math.abs(dx)*band;
        return Arrays.<Number>asList(page,7,(cx-halfX)/w,(cy-halfY)/h,
            (cx+halfX)/w,(cy+halfY)/h,cx/w,cy/h,dx,dy,band/w,red,green,blue,paper);
    }
    static boolean sameHue(int r,int g,int b,float red,float green,float blue){
        return r*red+g*green+b*blue>.976*Math.sqrt(r*r+g*g+b*b);
    }
}
