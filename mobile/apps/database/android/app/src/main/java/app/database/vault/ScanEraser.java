package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.io.IOException;
import java.io.PrintWriter;
import java.util.*;
import java.util.zip.Deflater;

/** Visual edits to the page artwork, including image-only documents.
 * Positions are normalized in displayed (cropped and rotated) coordinates. */
final class ScanEraser {
    private static final int COLOUR=0, FAINT=1, FILL=2;
    static final class Area {
        final int page,mode;
        final float l,t,r,b;
        final double angle;
        int anchor=-1;
        String label;
        boolean containsLabel(Rect line,Rect bounds){
            float w=bounds.x1-bounds.x0,h=bounds.y1-bounds.y0;
            float x0=(line.x0-bounds.x0)/w,x1=(line.x1-bounds.x0)/w;
            float y0=(line.y0-bounds.y0)/h,y1=(line.y1-bounds.y0)/h;
            return x0>=l-.003f && x1<=r+.003f && y0>=t-.004f && y1<=b+.004f &&
                x1-x0>=(r-l)*.42f && y1-y0>=(b-t)*.24f;
        }
        float cx,cy,dx,dy,band,red,green,blue,shade,half;
        Area(List<?> a) throws IOException {
            page=((Number)a.get(0)).intValue();
            mode=((Number)a.get(1)).intValue();
            // Interactive regions use centre, dimensions, clockwise degrees.
            // Automatic and legacy boxes retain their four edge coordinates.
            if ((a.size()==7 || (a.size()==8 && mode==FILL)) && ((mode>=0 && mode<=FILL)||mode==WatermarkRestore.MODE)) {
                if(mode==FILL)anchor=page>=0?page:a.size()==8?((Number)a.get(7)).intValue():-1;
                float x=coord(a,2),y=coord(a,3);
                float hw=((Number)a.get(4)).floatValue()/2;
                float hh=((Number)a.get(5)).floatValue()/2;
                angle=Math.toRadians(((Number)a.get(6)).doubleValue()%360);
                if (!Double.isFinite(angle)||!Float.isFinite(hw)||!Float.isFinite(hh))
                    throw new IOException("Invalid box geometry");
                l=x-hw; t=y-hh; r=x+hw; b=y+hh;
            } else {
                angle=0;
                l=coord(a,2); t=coord(a,3); r=coord(a,4); b=coord(a,5);
            }
            if(mode==6 || mode==7 || mode==9){
                cx=coord(a,6);cy=coord(a,7);dx=((Number)a.get(8)).floatValue();
                dy=((Number)a.get(9)).floatValue();band=coord(a,10);
            }
            if(mode==9){
                half=coord(a,11);
                shade=((Number)a.get(12)).floatValue();
            }
            if(mode==7){
                red=coord(a,11);green=coord(a,12);blue=coord(a,13);
                shade=((Number)a.get(14)).floatValue();
            }
            if(page < -1 || mode<0 || mode>WatermarkRestore.MODE || !(l<r && t<b))
                throw new IOException("Invalid selection");
        }
        static float coord(List<?> a,int i) {
            return Math.max(0,Math.min(1,((Number)a.get(i)).floatValue()));
        }
    }

    static void run(LocalPdf owner,PDFDocument pdf, Map<?,?> args,BitSet changed,int links,int marks,BitSet layers,BitSet wide,long bytes) throws IOException {
        try(WatermarkRestore restore=new WatermarkRestore((String)args.get("restoreModel"))){
            run(owner,pdf,args,changed,links,marks,layers,wide,bytes,restore);
        }
    }

    private static void run(LocalPdf owner,PDFDocument pdf,Map<?,?> args,BitSet changed,
            int links,int marks,BitSet layers,BitSet wide,long bytes,WatermarkRestore restore) throws IOException {
        List<Area> repeat=new ArrayList<>();
        Map<Integer,List<Area>> singles=new HashMap<>();
        for(Object row:(List<?>)args.get("regions")){
            Area area=new Area((List<?>)row);
            if(area.anchor>=0)area.label=StampLabels.selected(pdf,area.anchor,area);
            if(area.page==-1) repeat.add(area);
            else singles.computeIfAbsent(area.page,k->new ArrayList<>()).add(area);
        }
        boolean auto=Boolean.TRUE.equals(args.get("auto"));
        int visual=0;
        boolean banners=auto&&!Boolean.FALSE.equals(args.get("banners"));
        List<String> cleared=new ArrayList<>();

        int pages=pdf.countPages();
        for(int i=0;i<pages;i++){
            owner.progress(60+(int)(34L*i/pages));
            if(i>0 && i%32==0)Context.emptyStore();
            if(bytes>=LocalPdf.BATCH){
                pdf=owner.checkpoint(pages);
                bytes=0;
            }
            // A separate banner can be removed without changing page order.
            // Only clear when the rest of the page is empty and OCR confirms an ad.
            if(banners&&wide.get(i)&&pages>1&&BannerReader.matches(pdf,i)&&PageText.read(pdf,i).isEmpty()){
                PDFObject sheet=pdf.findPage(i);
                sheet.put("Contents",pdf.addStream("q Q\n"));
                sheet.put("Resources",pdf.newDictionary());
                sheet.delete("Thumb");
                cleared.add(Integer.toString(i+1));
                changed.set(i);
                continue;
            }
            if(auto && (!layers.get(i) || banners)){
                Page page=pdf.loadPage(i);
                try{
                    for(List<Number> row:InkDetector.detect(page,i,banners,layers.get(i),owner.promotions.get(i),owner.stamps.model))
                        singles.computeIfAbsent(i,k->new ArrayList<>()).add(new Area(row));
                }finally{page.destroy();}
            }
            if(repeat.isEmpty()&&!singles.containsKey(i))continue;
            List<Area> regions=new ArrayList<>();
            for(Area area:repeat){
                if(area.label==null||area.label.equals(StampLabels.selected(pdf,i,area)))regions.add(area);
            }
            if(singles.containsKey(i))regions.addAll(singles.get(i));
            if(regions.isEmpty())continue;
            int added=edit(pdf,i,regions,restore,owner.promotions.get(i),banners?owner.stamps:null);
            if(added>0){visual++;changed.set(i);}
            singles.remove(i);
            bytes+=added;

        }
        owner.progress(95);
        if(!changed.isEmpty())pdf.save((String)args.get("out"),"garbage=compact,compress");
        try(PrintWriter w=new PrintWriter((String)args.get("report"),"UTF-8")){
            w.println(changed.cardinality());w.println(changed.nextSetBit(0));
            w.println(links);w.println(marks);w.println(visual);
            w.println(String.join(", ",cleared.subList(0,Math.min(8,cleared.size())))+
                    (cleared.size()>8?" …":""));
            List<String> protectedPages=new ArrayList<>();
            for(int i=owner.preserved.nextSetBit(0);i>=0;i=owner.preserved.nextSetBit(i+1)){
                if(protectedPages.size()==8){protectedPages.add("…");break;}
                protectedPages.add(Integer.toString(i+1));
            }
            w.println(String.join(", ",protectedPages));
        }
    }

    private static int edit(PDFDocument doc,int index,List<Area> regions,WatermarkRestore restore,boolean promotional,StampLabels stamps) throws IOException {
        PDFPage page=(PDFPage)doc.loadPage(index);
        Rect bounds;
        Matrix view;
        int w,h;
        byte[] data;
        BitSet protectedPixels=new BitSet();
        try{
            bounds=page.getBounds();
            view=page.getTransform();
            float width=bounds.x1-bounds.x0,height=bounds.y1-bounds.y0;
            if(!(width>0 && height>0))throw new IOException("Invalid page size");
            long heap=Runtime.getRuntime().maxMemory();
            double pixels=heap<192L*1024*1024 ? 1800000 : doc.countPages()>150 ? 2900000 : 5200000;
            float scale=Math.min(2.75f,Math.min(3000/Math.max(width,height),
                (float)Math.sqrt(pixels/(width*height))));
            // Keep existing widgets and notes separate from the rendered artwork.
            Pixmap pix=page.toPixmap(new Matrix(scale),ColorSpace.DeviceRGB,false,false);
            try{
                w=pix.getWidth(); h=pix.getHeight();
                if(pix.getStride()!=3*w)throw new IOException("Unsupported page colour format");
                data=pix.getSamples();
            }finally{pix.destroy();}
            PageText.inspect(page,protectedPixels,w,h,promotional,stamps,regions);
        }finally{page.destroy();}
        // Keep a halo around dark printed strokes to account for sampling
        // differences when an image patch is viewed at a lower resolution.
        BitSet ink=new BitSet(),solid=new BitSet();
        protectInk(data,w,h,ink);
        // Explicit fills and verified promotional strips may contain dark
        // text. Never exempt the rest of a page from the ink guard.
        for(Area a:regions)if(a.mode==FILL||a.mode==8){
            int l=Math.max(0,(int)(a.l*w)),r=Math.min(w,(int)Math.ceil(a.r*w));
            if(l>=r)continue;
            for(int y=Math.max(0,(int)(a.t*h));y<h&&y<a.b*h;y++){
                ink.clear(y*w+l,y*w+r);
                // Fill axis-aligned boxes continuously to avoid ghosts when
                // the viewer downsamples the image and mask independently.
                if(a.mode==8||(a.mode==FILL&&a.angle==0))solid.set(y*w+l,y*w+r);
            }
        }
        protectedPixels.or(ink);
        byte[] original=data.clone();
        boolean changed=false;
        BitSet keep=new BitSet();
        for(Area a:regions)if(a.mode==5){
            int left=(int)(a.l*w),right=Math.min(w,(int)Math.ceil(a.r*w));
            for(int y=(int)(a.t*h);y<h && y<a.b*h;y++)keep.set(y*w+left,y*w+right);
        }
        for(Area a:regions){
            if(a.mode==WatermarkRestore.MODE){
                changed|=restore.apply(data,w,h,(a.l+a.r)*.5*w,(a.t+a.b)*.5*h,
                    (a.r-a.l)*.5*w,(a.b-a.t)*.5*h,a.angle);
            }else if(a.mode!=5)changed|=filter(data,w,h,a,keep);
        }
        if(!changed)return 0;

        // Only paint changed pixels. Keep the original text, OCR, vector graphics,
        // fonts and page resources intact even on mixed scan/text pages.
        byte[] alpha=mask(original,data,protectedPixels,solid);
        if(alpha==null)return 0;
        int[] size={0};
        PDFObject opacity=image(doc,w,h,alpha,true,null,size);
        PDFObject patch=image(doc,w,h,data,false,opacity,size);
        PDFObject p=doc.findPage(index);
        PDFObject res=copy(doc,p.getInheritable("Resources"));
        PDFObject objects=copy(doc,res.get("XObject"));
        String name="DbRestore"+patch.asIndirect();
        while(!objects.get(name).isNull())name+="x";
        objects.put(name,patch);
        res.put("XObject",objects);
        p.put("Resources",res);
        p.delete("Thumb");
        Matrix m=new Matrix(bounds.x1-bounds.x0,0,0,bounds.y0-bounds.y1,
            bounds.x0,bounds.y1).concat(view.invert());
        String content=String.format(Locale.ROOT,
            "\nQ\nq %.6f %.6f %.6f %.6f %.6f %.6f cm /%s Do Q\n",m.a,m.b,m.c,m.d,m.e,m.f,name);
        PDFObject prior=p.get("Contents"),next=doc.newArray();
        next.put(0,doc.addStream("q\n"));
        if(prior.isArray()){
            for(int k=0;k<prior.size();k++)next.put(next.size(),prior.get(k));
        }else if(prior.isStream())next.put(next.size(),prior);
        next.put(next.size(),doc.addStream(content));
        p.put("Contents",next);
        return size[0];
    }

    static void protectInk(byte[] rgb,int w,int h,BitSet keep){
        for(int y=0;y<h;y++)for(int x=0;x<w;x++){
            int k=3*(y*w+x);
            if(Math.max(rgb[k]&255,Math.max(rgb[k+1]&255,rgb[k+2]&255))>=120)continue;
            for(int j=Math.max(0,y-1);j<=Math.min(h-1,y+1);j++)
                keep.set(j*w+Math.max(0,x-1),j*w+Math.min(w,x+2));
        }
    }

    static byte[] mask(byte[] source,byte[] data,BitSet protectedPixels){
        return mask(source,data,protectedPixels,new BitSet());
    }

    private static byte[] mask(byte[] source,byte[] data,BitSet protectedPixels,BitSet solid){
        byte[] alpha=new byte[data.length/3];
        byte background=solid.isEmpty()?0:(byte)255;
        boolean any=false;
        for(int i=0;i<alpha.length;i++){
            int p=3*i;
            if(protectedPixels.get(i)||(!solid.get(i)&&source[p]==data[p]&&source[p+1]==data[p+1]&&source[p+2]==data[p+2])){
                // PDF viewers can interpolate the colour and alpha planes
                // separately. Avoid a dark border around white label fills.
                data[p]=data[p+1]=data[p+2]=background;
            }else{
                alpha[i]=(byte)255;
                any=true;
            }
        }
        return any?alpha:null;
    }

    private static PDFObject copy(PDFDocument doc,PDFObject source){
        PDFObject result=doc.newDictionary();
        if(source.isDictionary())for(PDFObject key:source)result.put(key,source.get(key));
        return result;
    }

    private static PDFObject image(PDFDocument doc,int w,int h,byte[] data,boolean grey,
                                   PDFObject mask,int[] size){
        PDFObject image=doc.newDictionary();
        image.put("Type",doc.newName("XObject"));
        image.put("Subtype",doc.newName("Image"));
        image.put("ColorSpace",doc.newName(grey?"DeviceGray":"DeviceRGB"));
        image.put("Width",w); image.put("Height",h);
        image.put("BitsPerComponent",8);
        image.put("Filter",doc.newName("FlateDecode"));
        if(mask!=null)image.put("SMask",mask);
        Buffer buffer=new Buffer();
        Deflater zip=new Deflater(3);
        try{
            zip.setInput(data);
            zip.finish();
            byte[] block=new byte[32768];
            while(!zip.finished()){
                int n=zip.deflate(block);
                buffer.writeBytesFrom(block,0,n);
                size[0]+=n;
            }
            return doc.addRawStream(buffer,image);
        }finally{zip.end();buffer.destroy();}
    }

    static boolean filter(byte[] data,int width,int height,Area a,BitSet keep){
        // Rotate in physical pixels. Normalized PDF space changes angles on
        // non-square pages. The bounding rectangle only limits iteration.
        double cx=(a.l+a.r)*.5*width,cy=(a.t+a.b)*.5*height;
        double hw=(a.r-a.l)*.5*width,hh=(a.b-a.t)*.5*height;
        double c=Math.cos(a.angle),s=Math.sin(a.angle);
        double ex=Math.abs(c)*hw+Math.abs(s)*hh,ey=Math.abs(s)*hw+Math.abs(c)*hh;
        int x0=(int)Math.max(0,Math.floor(cx-ex)),x1=(int)Math.min(width,Math.ceil(cx+ex));
        int y0=(int)Math.max(0,Math.floor(cy-ey)),y1=(int)Math.min(height,Math.ceil(cy+ey));
        boolean manual=a.mode<=FILL;
        int[] paper={255,255,255};
        if(a.mode==FILL){
            // Sample just outside the actual box, including when a URL or
            // underline touches its edge. A median rejects isolated dark ink.
            int[][] hist=new int[3][256];
            int total=0;
            for(int side=0;side<4;side++){
                boolean horizontal=side<2;
                double length=horizontal?hw:hh;
                double edge=(side%2==0?1:-1)*((horizontal?hh:hw)+1);
                int n=(int)Math.min(8192,Math.ceil(length*2));
                for(int i=0;i<n;i++){
                    double along=((i+.5)*2/n-1)*length;
                    double u=horizontal?along:edge,v=horizontal?edge:along;
                    int x=(int)Math.floor(cx+c*u-s*v),y=(int)Math.floor(cy+s*u+c*v);
                    if(x<0||x>=width||y<0||y>=height)continue;
                    for(int j=0;j<3;j++)hist[j][data[3*(y*width+x)+j]&255]++;
                    total++;
                }
            }
            for(int j=0;j<3;j++){
                int count=0;
                for(int v=0;v<256;v++)if((count+=hist[j][v])>total/2){paper[j]=v;break;}
            }
        }
        boolean changed=false;
        for(int y=y0;y<y1;y++)for(int x=x0;x<x1;x++){
            if(manual){
                double dx=x+.5-cx,dy=y+.5-cy;
                if(Math.abs(dx*c+dy*s)>hw||Math.abs(dy*c-dx*s)>hh)continue;
            }
            int k=3*(y*width+x);
            int red=data[k]&255, green=data[k+1]&255, blue=data[k+2]&255;
            int high=Math.max(red,Math.max(green,blue)), low=Math.min(red,Math.min(green,blue));
            int r,g,b;
            if(a.mode==FILL){
                r=paper[0];g=paper[1];b=paper[2];
            }else if(a.mode==9){
                double u=x-a.cx*width,v=y-a.cy*height;
                if(keep.get(k/3)||high-low>6||low<a.shade-9||
                   Math.abs(u*a.dy-v*a.dx)>width*a.band||
                   Math.abs(u*a.dx+v*a.dy)>width*a.half)continue;
                r=g=b=255;
            }else if(a.mode==8){
                r=g=b=255;
            }else if(a.mode==7){
                if(low<120||keep.get(k/3)||high-low<4||high-low>115||
                   Math.abs((x-a.cx*width)*a.dy-(y-a.cy*height)*a.dx)>width*a.band||
                   !DiagonalInk.sameHue(red-low,green-low,blue-low,a.red,a.green,a.blue))continue;
                // Estimate paper from the mode of the coloured strokes. Dark
                // foreground type stays dark where the watermark crosses it.
                int value=low>=a.shade-5?255:Math.min(255,Math.round(low*255f/a.shade));
                r=g=b=value;
            }else if(a.mode==6){
                if(low<156 || high-low>6 || keep.get(k/3) ||
                   Math.abs((x-a.cx*width)*a.dy-(y-a.cy*height)*a.dx)>width*a.band)continue;
                r=g=b=255;
            }else if(a.mode==COLOUR || a.mode>FILL){
                if(a.mode>FILL && (keep.get(k/3) || ((a.mode==3)!=(red>blue))))continue;
                // A translucent coloured stamp creates channel separation.
                // Keep neutral text and restore light paper; where it crosses
                // dark type use the least tinted channel as an ink estimate.
                int chroma=high-low;
                if(chroma<3 || chroma>115 || (low<92 && chroma>56))continue;
                int value=(high>=176 && low>=104)?255:low;
                r=g=b=value;
            }else if(a.mode==FAINT){
                // Brighten light gray while retaining dense black letterforms.
                if(low<105 || high-low>130)continue;
                int value=Math.min(255,105+(low-105)*150/52);
                r=g=b=value;
            }else continue;
            if(red==r && green==g && blue==b)continue;
            changed=true;
            data[k]=(byte)r;data[k+1]=(byte)g;data[k+2]=(byte)b;
        }
        return changed;
    }
}
