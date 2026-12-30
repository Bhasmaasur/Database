package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.util.*;

/** Protect readable text, including invisible OCR, independently of image cleanup. */
final class PageText {
    static Map<String,Integer> read(PDFDocument doc,int page){
        return read(doc,page,false,null);
    }

    static Map<String,Integer> read(PDFDocument doc,int page,boolean promotional,StampLabels stamps){
        Page sheet=doc.loadPage(page);
        try{return inspect(sheet,null,0,0,promotional,stamps,Collections.emptyList());}
        finally{sheet.destroy();}
    }

    static Map<String,Integer> inspect(Page page,BitSet protectedPixels,int w,int h){
        return inspect(page,protectedPixels,w,h,false,null,Collections.emptyList());
    }

    static Map<String,Integer> inspect(Page page,BitSet protectedPixels,int w,int h,boolean promotional,
            StampLabels stamps,List<ScanEraser.Area> regions){
        Map<String,Integer> lines=new HashMap<>();
        Rect bounds=page.getBounds();
        float width=bounds.x1-bounds.x0,height=bounds.y1-bounds.y0;
        StructuredText text=page.toStructuredText();
        try{
            for(StructuredText.TextBlock block:text.getBlocks()){
                if(block.lines==null)continue;
                for(StructuredText.TextLine line:block.lines){
                    if(line.chars==null)continue;
                    String s=StampLabels.text(line);
                    if(s.isEmpty()||(protectedPixels==null&&stamps!=null&&stamps.confirmed(s,line,bounds)))continue;
                    Rect box=line.bbox;
                    if(box!=null){
                        float top=(box.y0-bounds.y0)/height,bottom=(box.y1-bounds.y0)/height;
                        boolean margin=top<=.13f||bottom>=.87f;
                        float left=(box.x0-bounds.x0)/width,right=(box.x1-bounds.x0)/width;
                        if(MarginAd.edgeLabel(s,left,top,right,bottom,promotional)||
                           (margin && (InkDetector.social(s)||MarginAd.promotion(s,true)))||
                           (box.y1-box.y0>=24 && TextStamp.label(s)))continue;
                    }
                    lines.merge(s,1,Integer::sum);
                    if(protectedPixels==null)continue;
                    // Only a visual cover may hide an AI-classified margin label.
                    // It remains part of the text checked after reopening the PDF.
                    if(stamps!=null&&box!=null&&(box.y1-box.y0)<=height*.04f&&
                       (box.x1-box.x0)<width*.85f&&
                       (box.y0-bounds.y0<=height*.12f||bounds.y1-box.y1<=height*.12f)&&
                       stamps.model.margin(s,promotional))continue;
                    boolean selected=false;
                    if(box!=null)for(ScanEraser.Area area:regions)
                        if(s.equals(area.label)&&area.containsLabel(box,bounds)){selected=true;break;}
                    if(selected)continue;
                    for(StructuredText.TextChar ch:line.chars){
                        if(Character.isWhitespace(ch.c))continue;
                        Rect r=ch.quad.toRect();
                        int l=Math.max(0,(int)Math.floor((r.x0-bounds.x0)*w/width)-1);
                        int t=Math.max(0,(int)Math.floor((r.y0-bounds.y0)*h/height)-1);
                        int right=Math.min(w,(int)Math.ceil((r.x1-bounds.x0)*w/width)+1);
                        int b=Math.min(h,(int)Math.ceil((r.y1-bounds.y0)*h/height)+1);
                        if(l<right)for(int y=t;y<b;y++)protectedPixels.set(y*w+l,y*w+right);
                    }
                }
            }
        }finally{text.destroy();}
        return lines;
    }

    static boolean retained(Map<String,Integer> before,Map<String,Integer> after){
        for(Map.Entry<String,Integer> line:before.entrySet())
            if(after.getOrDefault(line.getKey(),0)<line.getValue())return false;
        return true;
    }
}
