package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.io.*;
import java.util.*;

final class PageReader {
    private static boolean raster(PDFObject res,int depth){
        PDFObject xs=res.get("XObject");
        if(!xs.isDictionary())return false;
        for(PDFObject k:xs){
            PDFObject item=xs.get(k);
            if(item.get("Width").asInteger()>=250 && item.get("Height").asInteger()>=120)return true;
            if(depth<2&&item.get("Resources").isDictionary()&&raster(item.get("Resources"),depth+1))return true;
        }
        return false;
    }
    static void read(PDFDocument pdf,Map<?,?> args) throws IOException{
        int from=((Number)args.get("from")).intValue(),count=pdf.countPages();
        try(Writer w=new BufferedWriter(new OutputStreamWriter(
            new FileOutputStream((String)args.get("report")),"UTF-8"))){
            w.write(Integer.toString(count));
            for(int i=from;i<Math.min(count,from+(from==0?6:40));i++){
                String content="";boolean image=false;
                try{
                    Page page=pdf.loadPage(i);
                    try{
                        StructuredText text=page.toStructuredText("dehyphenate");
                        try{content=text.asText().replace((char)0,' ').trim();}
                        finally{text.destroy();}
                        image=raster(pdf.findPage(i).getInheritable("Resources"),0);
                    }finally{page.destroy();}
                }catch(RuntimeException unreadable){ /* fall through to OCR */ }
                w.write(0);w.write(image?'1':'0');w.write(content);
            }
        }
    }
    static void images(PDFDocument pdf,Map<?,?> args){
        for(Object value:(List<?>)args.get("pages")){
            int n=((Number)value).intValue();
            try{
                Page page=pdf.loadPage(n);
                try{
                    Rect box=page.getBounds();
                    float scale=Math.min(3.5f,1750f/Math.max(box.x1-box.x0,box.y1-box.y0));
                    Pixmap image=page.toPixmap(new Matrix(scale),ColorSpace.DeviceRGB,false,false);
                    try{image.saveAsPNG(new File((String)args.get("folder"),n+".png").getPath());}
                    finally{image.destroy();}
                }finally{page.destroy();}
            }catch(RuntimeException cannotRender){ /* missing pages are counted by Dart */ }
        }
    }
}
