package app.database.vault;

import java.util.Arrays;
import java.util.List;

/** A second pass for a faint neutral line crossing dark print on light paper.
 * Fit the baseline on the preview, then classify a deskewed 64 x 12 ink map.
 * No page-sized training tensors or document data leave the device. */
final class GrayStamp {
    private static final int W=64, H=12;

    // Reject antialiasing at the edges of printed characters.
    private static int tone(byte[] rgb,int i,int w,boolean extended){
        int p=3*i, r=rgb[p]&255, g=rgb[p+1]&255, b=rgb[p+2]&255;
        int shade=g;
        if(extended){
            shade=Math.min(r,Math.min(g,b));
            int spread=Math.max(r,Math.max(g,b))-shade;
            if(shade<138||shade>232||spread>=110||(shade>=160&&spread<9))return 0;
        }else if(g<160||g>239||Math.abs(r-g)>4||Math.abs(b-g)>4)return 0;
        if((rgb[p-2]&255)<136 || (rgb[p+4]&255)<136 ||
           (rgb[p+1-3*w]&255)<136 || (rgb[p+1+3*w]&255)<136)return 0;
        return shade;
    }

    static List<Number> find(byte[] rgb,int w,int h,int page){
        if(w<400||h<400||rgb.length!=3L*w*h)return null;
        List<Number> neutral=locate(rgb,w,h,page,false);
        return neutral!=null?neutral:locate(rgb,w,h,page,true);
    }

    private static List<Number> locate(byte[] rgb,int w,int h,int page,boolean extended){
        int left=w/12, top=h/8;
        int[] hist=new int[256];
        for(int y=top;y<h-top;y++)for(int x=left;x<w-left;x++)
            hist[tone(rgb,y*w+x,w,extended)]++;
        int shade=extended?138:160;
        for(int i=shade+1;i<=239;i++)if(hist[i]>hist[shade])shade=i;
        int n=0;
        for(int i=shade-6;i<=shade+6;i++)n+=hist[i];
        if(n<.0018*w*h || n>.046*w*h)return null;

        int[] points=new int[n];
        long sx=0,sy=0,xx=0,yy=0,xy=0;
        int at=0;
        for(int y=top;y<h-top;y++)for(int x=left;x<w-left;x++){
            if(Math.abs(tone(rgb,y*w+x,w,extended)-shade)>6)continue;
            // Single antialiased pixels far from the stamp can dominate the
            // covariance on dense pages. Require a small cluster of like ink.
            int neighbors=0;
            for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++)
                if(Math.abs(tone(rgb,(y+j)*w+x+i,w,extended)-shade)<=6)neighbors++;
            if(neighbors<5)continue;
            points[at++]=y*w+x;
            sx+=x; sy+=y; xx+=x*x; yy+=y*y; xy+=x*y;
        }
        if(at<.001*w*h)return null;
        n=at;
        points=Arrays.copyOf(points,n);
        double cx=(double)sx/n,cy=(double)sy/n;
        if(Math.abs(cx/w-.5)>.15 || Math.abs(cy/h-.5)>.16)return null;
        double a=(double)xx/n-cx*cx,b=(double)yy/n-cy*cy,c=(double)xy/n-cx*cy;
        double angle=.5*Math.atan2(2*c,a-b),dx=Math.cos(angle),dy=Math.sin(angle);
        double delta=Math.hypot(a-b,2*c);
        if(a+b-delta<30 || a+b-delta>.09*(a+b+delta))return null;

        // Trim isolated specks at either end before sampling the grid.
        int mid=w+h;
        int[] along=new int[2*mid+1],across=new int[2*mid+1];
        for(int i:points){
            double x=i%w-cx,y=i/w-cy;
            along[mid+(int)Math.round(x*dx+y*dy)]++;
            across[mid+(int)Math.round(y*dx-x*dy)]++;
        }
        int u0=edge(along,n,1)-mid,u1=edge(along,n,-1)-mid;
        int v0=edge(across,n,1)-mid,v1=edge(across,n,-1)-mid;
        int length=u1-u0+1,height=v1-v0+1;
        if(length<w*.21 || length>w*1.15 || height<17 || height>length*.31)return null;
        int[] cells=new int[W*H];
        for(int i:points){
            double x=i%w-cx,y=i/w-cy;
            int u=(int)Math.round(x*dx+y*dy)-u0,v=(int)Math.round(y*dx-x*dy)-v0;
            if(u>=0 && v>=0 && u<length && v<height)cells[(v*H/height)*W+u*W/length]++;
        }
        // Also sample a lighter stroke threshold for thin or broken letters.
        double pixelsPerCell=(double)length*height/(W*H);
        if(!GrayModel.accepts(features(cells,Math.max(1,(int)Math.round(.38*pixelsPerCell)))) &&
           !GrayModel.accepts(features(cells,Math.max(1,(int)Math.round(.25*pixelsPerCell)))) &&
           !GrayModel.accepts(features(cells,Math.max(1,(int)Math.round(.50*pixelsPerCell)))))return null;

        // Require dark foreground in separate parts of the line. A pale
        // standalone heading must not cause the page to be rasterized.
        int zones=0,dark=0;
        for(int y=top;y<h-top;y++)for(int x=left;x<w-left;x++){
            if((rgb[3*(y*w+x)+1]&255)>90)continue;
            double u=(x-cx)*dx+(y-cy)*dy,v=(y-cy)*dx-(x-cx)*dy;
            if(u<u0 || u>u1 || v<v0 || v>v1)continue;
            zones|=1<<(int)(6*(u-u0)/length);
            dark++;
        }
        if(Integer.bitCount(zones)<3 || dark<.005*length*height)return null;
        double x=cx+dx*(u0+u1)/2-dy*(v0+v1)/2;
        double y=cy+dy*(u0+u1)/2+dx*(v0+v1)/2;
        double half=length*.5+6,band=height*.5+5;
        // Use the U-Net on darker and tinted ink, never on the whole page.
        if(extended)return Arrays.<Number>asList(page,WatermarkRestore.MODE,
            x/w,y/h,2*half/w,2*band/h,Math.toDegrees(angle));
        double ex=Math.abs(dx)*half+Math.abs(dy)*band,ey=Math.abs(dy)*half+Math.abs(dx)*band;
        return Arrays.<Number>asList(page,9,(x-ex)/w,(y-ey)/h,(x+ex)/w,(y+ey)/h,
            x/w,y/h,dx,dy,band/w,half/w,shade);
    }

    private static int edge(int[] bins,int n,int step){
        int i=step>0?0:bins.length-1;
        for(int skip=n/250;skip>=bins[i];i+=step)skip-=bins[i];
        return i;
    }

    static int[] features(int[] cells,int threshold){
        int area=0,dx=0,dy=0,empty=0,dense=0,tallest=0,widest=0,multi=0;
        int[] rows=new int[H];
        for(int x=0;x<W;x++){
            int col=0,runs=0;
            for(int y=0;y<H;y++){
                int i=y*W+x;
                if(cells[i]<threshold)continue;
                area++;col++;rows[y]++;
                if(x==0 || cells[i-1]<threshold)dx++;
                if(y==0 || cells[i-W]<threshold){dy++;runs++;}
            }
            if(col==0)empty++;
            if(col>=9)dense++;
            if(runs>=2)multi++;
            tallest=Math.max(tallest,col);
        }
        for(int row:rows)widest=Math.max(widest,row);
        return new int[]{area,dx,dy,empty,dense,tallest,widest,multi};
    }
}
