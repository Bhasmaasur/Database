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
