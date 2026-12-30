package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.util.*;

/** Evidence for text overlays. Never use a repeated string alone as permission
 * to drop document text. A normal occurrence of the same words stays protected. */
final class StampLabels {
    final CleanupModel model;
    StampLabels(CleanupModel model){this.model=model;}

    private final Map<String,List<Placement>> labels=new HashMap<>();
    private static final class Placement {
        final float x,y,angle,width;
        int last=-1,hits;
        Placement(float x,float y,float angle,float width){
            this.x=x;this.y=y;this.angle=angle;this.width=width;
        }
        boolean near(Placement p){
            return Math.abs(x-p.x)<.035f&&Math.abs(y-p.y)<.035f&&
                Math.abs(angle-p.angle)<.045f&&Math.abs(width-p.width)<.05f;
        }
    }

    static String text(StructuredText.TextLine line){
        StringBuilder label=new StringBuilder();
        for(StructuredText.TextChar ch:line.chars)label.appendCodePoint(ch.c);
        return label.toString().trim();
    }

    private static Placement placement(StructuredText.TextLine line,Rect page){
        Rect box=line.bbox;
        Point dir=line.dir;
        if(box==null||dir==null||Math.abs(dir.x)<.24||Math.abs(dir.y)<.20||
           line.chars==null||line.chars.length<3||line.chars.length>96)return null;
        float w=page.x1-page.x0,h=page.y1-page.y0;
        if(!(w>0&&h>0))return null;
        float width=(box.x1-box.x0)/w;
        float x=((box.x0+box.x1)*.5f-page.x0)/w,y=((box.y0+box.y1)*.5f-page.y0)/h;
        if(width<.22f||x<.18f||x>.82f||y<.15f||y>.85f)return null;
        for(StructuredText.TextChar ch:line.chars){
            if(Character.isWhitespace(ch.c))continue;
            Quad q=ch.quad;
            int alpha=ch.argb>>>24;
            if(alpha<8||alpha>184||Math.hypot(q.ul_x-q.ll_x,q.ul_y-q.ll_y)<w*.042)return null;
        }
        return new Placement(x,y,(float)Math.atan2(dir.y,dir.x),width);
    }

    // Sample evenly across long documents and count distinct pages only.
    void index(PDFDocument pdf){
        int n=pdf.countPages(),sample=Math.min(n,12);
        if(sample<3)return;
        for(int k=0;k<sample;k++){
            int i=(int)((long)k*(n-1)/(sample-1));
            Page page=null;
            try{
                page=pdf.loadPage(i);
                Rect bounds=page.getBounds();
                StructuredText sheet=page.toStructuredText();
                try{
                    for(StructuredText.TextBlock block:sheet.getBlocks()){
                        if(block.lines==null)continue;
                        for(StructuredText.TextLine line:block.lines){
                            Placement p=placement(line,bounds);
                            if(p==null)continue;
                            String label=text(line);
                            if(label.length()<3||label.length()>96||labels.size()>=256)continue;
                            List<Placement> group=labels.computeIfAbsent(label,s->new ArrayList<>());
                            Placement match=null;
                            for(Placement item:group)if(item.near(p)){match=item;break;}
                            if(match==null){if(group.size()>=12)continue;group.add(match=p);}
                            if(match.last!=i){match.hits++;match.last=i;}
                        }
                    }
                }finally{sheet.destroy();}
            }catch(RuntimeException malformed){
                // Unreadable samples cannot supply evidence for deletion.
                labels.clear();return;
            }finally{if(page!=null)page.destroy();}
        }
        int threshold=Math.max(3,(sample+1)/2);
        for(List<Placement> items:labels.values())items.removeIf(p->p.hits<threshold);
        labels.values().removeIf(List::isEmpty);
    }

    boolean confirmed(String value,StructuredText.TextLine line,Rect bounds){
        Placement p=placement(line,bounds);
        if(p==null)return false;
        List<Placement> group=labels.get(value);
        if(group!=null)for(Placement known:group)if(known.near(p))return true;
        // A single page cannot establish repetition. Require a strong model
        // prediction as well as the geometry and transparency tests above.
        return model.angled(value);
    }

    // An explicit Erase box may hide one complete margin label in the
    // preview. It cannot waive final verification of the underlying text.
    static String selected(PDFDocument doc,int index,ScanEraser.Area box){
        if(index<0||index>=doc.countPages()||box.angle!=0||box.b-box.t>.105||
                box.r-box.l>.85||(box.b>.145&&box.t<.855))return null;
        Page page=doc.loadPage(index);
        try{
            Rect bounds=page.getBounds();
            StructuredText sheet=page.toStructuredText();
            try{
                String only=null;
                for(StructuredText.TextBlock block:sheet.getBlocks()){
                    if(block.lines==null)continue;
                    for(StructuredText.TextLine line:block.lines){
                        if(line.chars==null||line.bbox==null||!box.containsLabel(line.bbox,bounds))continue;
                        String label=text(line);
                        if(only!=null||label.length()<3||label.length()>96||
                           !label.matches(".*\\p{L}.*"))return null;
                        only=label;
                    }
                }
                return only;
            }finally{sheet.destroy();}
        }finally{page.destroy();}
    }
}
