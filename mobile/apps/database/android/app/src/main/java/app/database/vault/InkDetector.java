package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.util.*;
import java.util.regex.Pattern;

/** Analyse a small rendering first. Only local pixels reach the classifier. */
final class InkDetector {
    // Match a labelled channel line, never an ordinary sentence that
    // happens to cite a video. PDF producers often split labels and URLs.
    private static final Pattern SOCIAL=Pattern.compile(
        "^(?:(?:join|follow|subscribe)(?:us)?(?:on|to)?)?"+
        "(?:telegram[:|–—·-]*(?:https?://)?(?:www\\.)?(?:t\\.me|telegram\\.me)/"+
        "|youtube[:|–—·-]*(?:https?://)?(?:www\\.|m\\.)?(?:youtube\\.com|youtu\\.be)/)"+
        "[a-z0-9@_+./?=&%#-]{2,160}$");
    static boolean social(String s){
        if(s.length()>220)return false;
        String label=s.trim().toLowerCase(Locale.ROOT);
        if(label.contains("://")&&(OverlayIndex.channel(label)||OverlayIndex.invite(label)))return true;
        if(label.startsWith("t.me/")||label.startsWith("telegram.me/")){
            String url="https://"+label;
            if(OverlayIndex.channel(url)||OverlayIndex.invite(url))return true;
        }
        return SOCIAL.matcher(label.replaceAll("[\\s\\u00a0\\u200b]+","")).matches();
    }

    static final class Fragment {
        final float l,t,r,b;
        final String text;
        Fragment(float l,float t,float r,float b,String text){
            this.l=l;this.t=t;this.r=r;this.b=b;this.text=text;
        }
    }

    static void socialMargins(int page,List<Fragment> lines,List<List<Number>> out){
        lines.sort(Comparator.comparingDouble(a->a.l));
        BitSet joined=new BitSet();
        for(int i=0;i<lines.size();i++){
            if(joined.get(i))continue;
            Fragment a=lines.get(i);
            if(a.b-a.t>.04f || (a.t>.12f && a.b<.88f) || a.text.length()>220)continue;
            float right=a.r,top=a.t,bottom=a.b;
            String text=a.text;
            // Only join short gaps on one baseline. Leave adjacent columns
            // and page numbers alone, even if they share a line.
            for(int j=i+1;j<lines.size() && text.length()<220;j++){
                Fragment b=lines.get(j);
                if(b.l-right>.045f)break;
                if(b.l<right-.003f || b.b-b.t>.04f ||
                    Math.abs((a.t+a.b)-(b.t+b.b))>.7f*(a.b-a.t))continue;
                if(social(text) && b.l-right>.008f)break;
                // A URL joined to a label or citation isn't a second standalone ad.
                joined.set(j);
                text+=b.text;
                right=b.r;top=Math.min(top,b.t);bottom=Math.max(bottom,b.b);
            }
            if(right-a.l<.98f && social(text))
                out.add(Arrays.<Number>asList(page,2,a.l-.003,top-.001,right+.003,bottom+.003));
        }
    }

    static List<List<Number>> detect(Page page,int index,boolean banners,boolean marginsOnly,boolean promotional,CleanupModel model){
        List<List<Number>> out=marginsOnly?new ArrayList<>():detectPixels(page,index,banners,model);
        Rect rect=page.getBounds();
        List<Fragment> lines=new ArrayList<>();
        // Prefer exact bounds of promotional lines in selectable page margins.
        StructuredText text=page.toStructuredText();
        try{
            for(StructuredText.TextBlock block:text.getBlocks()){
                if(block.lines==null)continue;
                for(StructuredText.TextLine line:block.lines){
                    Rect r=line.bbox;
                    if(r==null||line.chars==null)continue;
                    float h=rect.y1-rect.y0, w=rect.x1-rect.x0;
                    float top=(r.y0-rect.y0)/h, bottom=(r.y1-rect.y0)/h;
                    float left=(r.x0-rect.x0)/w,right=(r.x1-rect.x0)/w;
                    boolean horizontal=(top<=.13||bottom>=.87)&&bottom-top<.05&&right-left<.72;
                    boolean vertical=(left<=.13||right>=.87)&&right-left<.05&&bottom-top<.72;
                    boolean edge=banners && (top<=.12 || bottom>=.88) && bottom-top<=.04;
                    if(!horizontal&&!vertical&&!edge)continue;
                    StringBuilder buf=new StringBuilder();
                    for(StructuredText.TextChar ch:line.chars)buf.appendCodePoint(ch.c);
                    String s=buf.toString().trim().toLowerCase(Locale.ROOT);
                    if(banners && (MarginAd.edgeLabel(s,left,top,right,bottom,promotional)||
                            (edge && right-left<.85f && model.margin(s,promotional)))){
                        out.add(Arrays.<Number>asList(index,2,left-.001,top,right+.001,bottom));
                        continue;
                    }
                    if(edge && !s.isEmpty())lines.add(new Fragment(left,top,right,bottom,s));
                    if((horizontal||vertical) && s.length()<80 && s.contains("@") && (s.startsWith("click here")||
                        s.startsWith("search on tg")||s.startsWith("join telegram"))){
                        out.add(Arrays.<Number>asList(index,2,(r.x0-rect.x0)/w-.003,top-.001,
                            (r.x1-rect.x0)/w+.003,bottom+.001));
                    }
                }
            }
        }finally{text.destroy();}
        // A few oblique edges on a selectable page are often a diagram.
        // Retain only page-scale stamp detections and verified banners there.
        if(!out.isEmpty()&&!PageText.inspect(page,null,0,0).isEmpty())
            out.removeIf(row->{
                int mode=row.get(1).intValue();
                return mode>=3&&mode<=6;
            });
        socialMargins(index,lines,out);
        return out;
    }

    private static List<List<Number>> detectPixels(Page page,int index,boolean banners,CleanupModel model){
        Rect rect=page.getBounds();
        float scale=Math.min(680f/(rect.x1-rect.x0),1350f/(rect.y1-rect.y0));
        Pixmap p=page.toPixmap(new Matrix(scale),ColorSpace.DeviceRGB,false,false);
        List<List<Number>> out;
        try{
            byte[] rgb=p.getSamples();
            int w=p.getWidth(),h=p.getHeight();
            out=analyse(rgb,w,h,index);
            // A gray running header alone may be a chapter title. Only clear
            // entire rectangles for confirmed invitations and OCR-checked ads.
            out.removeIf(row->row.get(1).intValue()==2);
            if(banners){
                BannerReader.labels(rgb,w,h,index,out,model);
                int top=BannerReader.edge(rgb,w,h,false),bottom=BannerReader.edge(rgb,w,h,true);
                if(top>0)out.add(Arrays.<Number>asList(index,8,0,0,1,top/(double)h));
                if(bottom>0)out.add(Arrays.<Number>asList(index,8,0,1-bottom/(double)h,1,1));
            }
        }
        finally{p.destroy();}
        return out;
    }

    static List<List<Number>> analyse(byte[] rgb,int w,int h,int page){
        boolean paper=w>=400 && h>=400 && paperScan(rgb,w,h);
        if(paper){
            List<Number> diagonal=DiagonalInk.find(rgb,w,h,page);
            if(diagonal!=null){
                List<List<Number>> focused=new ArrayList<>();
                focused.add(diagonal);
                header(rgb,w,h,page,focused);
                return focused;
            }
            List<Number> gray=GrayStamp.find(rgb,w,h,page);
            if(gray!=null)return new ArrayList<>(Collections.singletonList(gray));
        }
        List<List<Number>> out=windows(rgb,w,h,page);
        // Very large letters can fill the normal model window. Try a wider
        // field of view only after a miss. Use the original resolution for
        // the final pixel filter. Avoid expanding over busy photographs.
        if(out.isEmpty() && paper){
            int sw=w/2,sh=h/2;
            byte[] reduced=new byte[sw*sh*3];
            for(int y=0;y<sh;y++)for(int x=0;x<sw;x++)for(int c=0;c<3;c++){
                int i=6*(y*w+x)+c;
                reduced[3*(y*sw+x)+c]=(byte)(((rgb[i]&255)+(rgb[i+3]&255)+
                    (rgb[i+3*w]&255)+(rgb[i+3*w+3]&255)+2)/4);
            }
            List<List<Number>> broad=windows(reduced,sw,sh,page);
            int votes=0;
            for(List<Number> row:broad){
                int mode=row.get(1).intValue();
                if(mode==3||mode==4)votes++;
            }
            if(votes>=3)for(List<Number> row:broad){
                int mode=row.get(1).intValue();
                if(mode>=3 && mode<=5)out.add(row);
            }
        }
        return out;
    }

    private static boolean paperScan(byte[] rgb,int w,int h){
        int paper=0, saturated=0;
        for(int i=0;i<w*h*3;i+=3){
            int r=rgb[i]&255,g=rgb[i+1]&255,b=rgb[i+2]&255;
            int lo=Math.min(r,Math.min(g,b)),hi=Math.max(r,Math.max(g,b));
            if(lo>=237)paper++;
            if(hi-lo>125)saturated++;
        }
        return paper>.62*w*h && saturated<.012*w*h;
    }

    private static List<List<Number>> windows(byte[] rgb,int w,int h,int page){
        List<List<Number>> out=new ArrayList<>();
        byte[] mask=new byte[w*h];
        int[] counts=new int[4];
        for(int i=0;i<mask.length;i++){
            int r=rgb[3*i]&255,g=rgb[3*i+1]&255,b=rgb[3*i+2]&255;
            int hi=Math.max(r,Math.max(g,b)),lo=Math.min(r,Math.min(g,b));
            if(hi>=176 && lo>=104 && hi-lo>=5 && hi-lo<=125){
                mask[i]=(byte)(r>b?1:2);counts[mask[i]]++;
            }else if(hi-lo<5 && lo>=158 && hi<=241 && i>w && i<mask.length-w-1){
                // Ignore the light antialiasing immediately beside dark print.
                if((rgb[3*(i-1)]&255)>128 && (rgb[3*(i+1)]&255)>128 &&
                   (rgb[3*(i-w)]&255)>128 && (rgb[3*(i+w)]&255)>128){
                    mask[i]=3;counts[3]++;
                }
            }
        }
        for(int kind=1;kind<=3;kind++){
            if(counts[kind]<95)continue;
            List<int[]> hits=new ArrayList<>();
            for(int y=0;y+80<=h;y+=20)for(int x=0;x+80<=w;x+=20){
                int n=0,sx=0,sy=0,xx=0,xy=0,yy=0,dx=0,dy=0;
                for(int j=0;j<80;j++){
                    int k=(y+j)*w+x;
                    for(int i=0;i<80;i++,k++){
                        if(mask[k]!=kind)continue;
                        n++;sx+=i;sy+=j;xx+=i*i;yy+=j*j;xy+=i*j;
                        if(i>0&&mask[k-1]!=kind)dx++;
                        if(i<79&&mask[k+1]!=kind)dx++;
                        if(j>0&&mask[k-w]!=kind)dy++;
                        if(j<79&&mask[k+w]!=kind)dy++;
                    }
                }
                if(n<42 || n>1980)continue;
                double u=(double)sx/n,v=(double)sy/n;
                double a=(double)xx/n-u*u,b=(double)yy/n-v*v,c=(double)xy/n-u*v;
                double delta=Math.hypot(a-b,2*c);
                if(Math.abs(c)<.49*Math.sqrt(a*b))continue;
                double score=InkModel.score(new double[]{n,(a+b+delta)/2,(a+b-delta)/2,
                    Math.abs(c)/(Math.sqrt(a*b)+.01),Math.min(a,b)/(Math.max(a,b)+.01),
                    dx*80.0/(79*n),dy*80.0/(79*n)});
                if(score>=(kind==3?.89:.75)){
                    double direction=.5*Math.atan2(2*c,a-b);
                    hits.add(new int[]{x,y,x+(int)u,y+(int)v,c<0?-1:1,
                        (int)(1000*Math.cos(direction)),(int)(1000*Math.sin(direction))});
                }
            }
            // A solitary patch might be a logo. Require a line continuing into
            // another window with a similar direction, away from that patch.
            for(int[] a:hits)for(int[] b:hits){
                int dx=b[2]-a[2],dy=b[3]-a[3];
                if(a[4]==b[4] && dx*dy*a[4]>0 && Math.abs(dx)>=21 && Math.abs(dy)>=17 &&
                    dx*dx+dy*dy>2150 && dx*dx+dy*dy<21500){
                    if(kind==3){
                        int len=dx*dx+dy*dy;
                        if(len<4600 || Math.abs(dx*a[6]-dy*a[5])>16000 ||
                            Math.abs(dx*b[6]-dy*b[5])>16000)continue;
                        out.add(Arrays.<Number>asList(page,6,(a[0]-27.0)/w,(a[1]-27.0)/h,
                            (a[0]+107.0)/w,(a[1]+107.0)/h,a[2]/(double)w,a[3]/(double)h,
                            a[5]/1000.0,a[6]/1000.0,18.0/w));
                    }else out.add(Arrays.<Number>asList(page,kind+2,(a[0]-38.0)/w,(a[1]-38.0)/h,
                        (a[0]+118.0)/w,(a[1]+118.0)/h));
                    break;
                }
            }
        }
        if(!out.isEmpty()){
            header(rgb,w,h,page,out);
            protectArtwork(mask,w,h,page,out);
        }
        return out;
    }

    // Protect contiguous areas larger than individual letters. We track
    // these on the small rendering to keep memory independent of export DPI.
    private static void protectArtwork(byte[] mask,int w,int h,int page,List<List<Number>> out){
        int[] queue=new int[w*h];
        int[] offsets={-w,-1,1,w};
        for(int i=0;i<mask.length;i++){
            byte value=mask[i];
            if(value==0)continue;
            int left=w,top=h,right=0,bottom=0,tail=1;
            queue[0]=i;mask[i]=0;
            for(int head=0;head<tail;head++){
                int k=queue[head],x=k%w,y=k/w;
                left=Math.min(left,x);right=Math.max(right,x);
                top=Math.min(top,y);bottom=Math.max(bottom,y);
                for(int d:offsets){
                    int j=k+d;
                    if(j<0||j>=mask.length||(d==-1&&x==0)||(d==1&&x==w-1)||mask[j]!=value)continue;
                    queue[tail++]=j;mask[j]=0;
                }
            }
            if((tail>1100 && tail>.45*(right-left+1)*(bottom-top+1)) || (tail>375 && tail>.73*(right-left+1)*(bottom-top+1))){
                out.add(Arrays.<Number>asList(page,5,(left-2.0)/w,(top-2.0)/h,
                    (right+3.0)/w,(bottom+3.0)/h));
            }
        }
    }

    // On scans with diagonal stamps, look for a short, isolated, centred
    // grey line in the top white margin. Avoid black headings and page numbers.
    private static void header(byte[] data,int w,int h,int page,List<List<Number>> out){
        int start=-1,l=w,r=0,n=0,dark=0;
        for(int y=0;y<h*.126;y++){
            int line=0;
            for(int x=w/5;x<4*w/5;x++){
                int p=(y*w+x)*3,red=data[p]&255,g=data[p+1]&255,b=data[p+2]&255;
                if(g>211||Math.abs(red-g)>14||Math.abs(b-g)>14)continue;
                line++;n++;l=Math.min(l,x);r=Math.max(r,x);
                if(g<50)dark++;
            }
            if(line>0){if(start<0)start=y;continue;}
            if(l>=5 && r+5<w && start>=0 && start>h*.012 && y-start>=6 && y-start<h*.024 &&
                r-l>w*.14 && r-l<w*.5 && Math.abs(l+r-w)<w*.07 && n>=80 && dark*25<n){
                boolean isolated=true;
                for(int row=Math.max(0,start-5);row<=Math.min(h-1,y+4);row++){
                    for(int x=l-5;x<=r+5;x++){
                        if(row>=start&&row<y)continue;
                        if((data[3*(row*w+x)+1]&255)<190)isolated=false;
                    }
                }
                if(isolated){
                    out.add(Arrays.<Number>asList(page,2,(l-3.0)/w,(start-2.0)/h,
                        (r+4.0)/w,(y+2.0)/h));
                    return;
                }
            }
            start=-1;l=w;r=n=dark=0;
        }
    }
}
