package app.database.vault;
import com.artifex.mupdf.fitz.*;
import java.util.Locale;
import java.io.IOException;

/** Confirm both the empty margins and a promotional call to action. */
final class BannerReader {
    // Detect a dark strip at a paper edge. Read only this small region,
    // after inverting the text and adding a clear OCR border. Never clear
    // an ordinary heading, or a strip abutting another dark section.
    static int edge(byte[] rgb,int w,int h,boolean bottom) {
        if(w<240||h<300)return 0;
        int end=0;
        for(int row=0;row<h*.085;row++){
            int offset=3*w*(bottom?h-1-row:row),dark=0;
            for(int x=0;x<w;x++){
                int i=offset+3*x;
                int y=((rgb[i]&255)+2*(rgb[i+1]&255)+(rgb[i+2]&255))/4;
                if(y<121)dark++;
            }
            if(dark<w*.82)break;
            end++;
        }
        if(end<10||end>=h*.083)return 0;
        int white=0;
        for(int row=end+1;row<=end+4;row++){
            int offset=3*w*(bottom?h-1-row:row);
            for(int x=0;x<w;x++){
                int i=offset+3*x;
                if((rgb[i]&255)>215&&(rgb[i+1]&255)>215&&(rgb[i+2]&255)>215)white++;
            }
        }
        if(white<3*w)return 0;
        int scale=3,pad=18,tw=w*scale+2*pad,th=end*scale+2*pad;
        int[] pixels=new int[tw*th];
        java.util.Arrays.fill(pixels,0xffffffff);
        int ink=0;
        for(int y=0;y<end;y++)for(int x=0;x<w;x++){
            int index=3*((bottom?h-end+y:y)*w+x);
            int light=((rgb[index]&255)+2*(rgb[index+1]&255)+(rgb[index+2]&255))/4;
            if(light>=155)ink++;
            int grey=Math.max(0,Math.min(255,(235-light)*3/2));
            int color=0xff000000|grey*0x010101;
            for(int sub=0;sub<scale;sub++){
                int j=(pad+y*scale+sub)*tw+pad+x*scale;
                java.util.Arrays.fill(pixels,j,j+scale,color);
            }
        }
        if(ink<25||ink>w*end*.15)return 0;
        try{
            String label=NeuralReader.banner(pixels,tw,th);
            if(MarginAd.promotion(label,false))return end;
        }catch(RuntimeException|IOException|LinkageError ignored){}
        return 0;
    }

    // A flattened print credit has no text stream. Crop only an isolated
    // line on white paper and require an exact OCR match before covering it.
    static void labels(byte[] rgb,int w,int h,int page,java.util.List<java.util.List<Number>> out,CleanupModel model){
        if(w<400||h<400)return;
        for(boolean red:new boolean[]{false,true}){
            int l=w,r=-1,t=h,b=-1;
            int start=red?(int)(w*.68):0;
            for(int y=0;y<Math.min(h*.09,w*.14);y++){
                int first=w,last=-1;
                for(int x=start;x<w;x++){
                    int k=3*(y*w+x),a=rgb[k]&255,g=rgb[k+1]&255,c=rgb[k+2]&255;
                    if(red ? a>160 && a-Math.max(g,c)>85 : Math.max(a,Math.max(g,c))<195){
                        first=Math.min(first,x);last=x;
                    }
                }
                if(last<0){
                    if(b>=0)break;
                    continue;
                }
                l=Math.min(l,first);r=Math.max(r,last);t=Math.min(t,y);b=y;
            }
            int width=r-l+1,height=b-t+1;
            if(height<7||height>h*.05||t>h*.05||l<2||r>=w-2||t<1)continue;
            if(red ? width<w*.14||r<w*.91 : width<w*.27||width>w*.64||Math.abs(l+r-w)>w*.1)continue;
            int pad=15,scale=3,tw=width*scale+pad*2,th=height*scale+pad*2;
            int[] pixels=new int[tw*th];
            java.util.Arrays.fill(pixels,0xffffffff);
            boolean isolated=true;
            for(int y=t-1;y<=b+1&&isolated;y++)for(int x=l-1;x<=r+1;x++){
                int k=3*(y*w+x),a=rgb[k]&255,g=rgb[k+1]&255,c=rgb[k+2]&255;
                int light=Math.min(a,Math.min(g,c));
                if(light>=225)continue;
                if(y<t||y>b||x<l||x>r){
                    if(light<180)isolated=false;
                    continue;
                }
                if(red ? a<145||a<Math.max(g,c)+15 : Math.max(a,Math.max(g,c))-light>40){
                    isolated=false;break;
                }
                for(int row=0;row<scale;row++){
                    int j=((y-t)*scale+pad+row)*tw+(x-l)*scale+pad;
                    java.util.Arrays.fill(pixels,j,j+scale,0xff000000|light*0x010101);
                }
            }
            if(!isolated)continue;
            try{
                String s=NeuralReader.banner(pixels,tw,th);
                if(s!=null && (red?MarginAd.cornerLabel(s):MarginAd.credit(s)||model.margin(s,false)))
                    out.add(java.util.Arrays.<Number>asList(page,8,(l-1.0)/w,(t-1.0)/h,
                        (r+2.0)/w,(b+2.0)/h));
            }catch(RuntimeException|IOException|LinkageError unavailable){ /* Leave unverified ink intact. */ }
        }
    }

    static boolean matches(PDFDocument pdf,int index){
        Page page=pdf.loadPage(index);
        try{
            Rect r=page.getBounds();
            float w=r.x1-r.x0,h=r.y1-r.y0;
            if(w<=0||h<=w||h/w>2.2f)return false;
            PDFObject annots=pdf.findPage(index).get("Annots");
            if(annots.isArray()&&annots.size()>0)return false;
            Pixmap pix=page.toPixmap(new Matrix(1071f/w),ColorSpace.DeviceRGB,false,false);
            try{return check(pix.getSamples(),pix.getWidth(),pix.getHeight());}
            finally{pix.destroy();}
        }catch(RuntimeException|IOException|LinkageError error){return false;}
        finally{page.destroy();}
    }
    static boolean check(byte[] rgb,int w,int h) throws IOException {
        int top=h,bottom=-1,left=w,right=-1;
        long ink=0;
        for(int y=0;y<h;y++){
            for(int x=0;x<w;x++){
                int j=(y*w+x)*3;
                if((rgb[j]&255)>238&&(rgb[j+1]&255)>238&&(rgb[j+2]&255)>238)continue;
                ink++;top=Math.min(top,y);bottom=Math.max(bottom,y);
                left=Math.min(left,x);right=Math.max(right,x);
            }
        }
        int rows=bottom-top+1;
        if(rows<h*.07||rows>h*.34||top<h*.17||bottom>h*.83||
            right-left<w*.78||ink<w*rows*.48)return false;
        int[] pixels=new int[w*rows];
        for(int i=0;i<pixels.length;i++){
            int j=3*(w*top+i);
            pixels[i]=0xff000000|((rgb[j]&255)<<16)|((rgb[j+1]&255)<<8)|(rgb[j+2]&255);
        }
        String raw=NeuralReader.banner(pixels,w,rows);
        if(raw==null)return false;
        String text=raw.toLowerCase(Locale.ROOT).replaceAll("[^a-z]","");
        return (text.contains("telegram")||text.contains("whatsapp"))&&
            (text.contains("join")||text.contains("subscribe")||text.contains("clickhere"));
    }
}
