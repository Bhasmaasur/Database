package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.regex.*;

/** Recognize a recurring, pale centre logo, sometimes printed as dozens of
 * contiguous image strips. Remove only the placements, never the resources. */
final class Backdrop {
    private static final String N="([-+.0-9]{1,18})\\s+";
    private static final String MATRIX=N+"0\\s+0\\s+"+N+N+N+"cm\\s+";
    private static final Pattern BASE=Pattern.compile("^\\s*"+MATRIX);
    private static final Pattern PAINT=Pattern.compile("(?:^|\\s)"+MATRIX+"(/([A-Za-z0-9_.-]+)\\s+Do)$");
    private static final int LIMIT=4*1024*1024;
    private final ArrayList<int[]> cuts=new ArrayList<>();
    private final StringBuilder key=new StringBuilder();
    private final ArrayList<PDFObject> images=new ArrayList<>();
    private static float get(Matcher m,int i){return Float.parseFloat(m.group(i));}

    // Only consider the first image run, on simple unrotated page grids.
    static Backdrop inspect(String s,PDFObject resources,float w,float h){
        if(w<100||h<100||!resources.isDictionary())return null;
        int at=s.indexOf(" Do");
        if(at<0 || at>196608)return null;
        PDFObject objects=resources.get("XObject");
        if(!objects.isDictionary())return null;
        Matcher base=BASE.matcher(s);
        float sx=1,sy=1,dx=0,dy=0;
        if(base.find()){
            sx=get(base,1);sy=get(base,2);dx=get(base,3);dy=get(base,4);
        }
        Backdrop found=new Backdrop();
        float first=0,edge=0,left=0,width=0;
        boolean slices=false;
        while(at>0 && found.cuts.size()<128){
            Matcher m=PAINT.matcher(s.substring(Math.max(0,at-160),at+3));
            if(!m.find())break;
            float x=get(m,3)*sx+dx, y=get(m,4)*sy+dy;
            float a=get(m,1)*sx,b=get(m,2)*sy;
            if(!(a>w*.42f && a<w*.86f && Math.abs(x+a/2-w/2)<w*.1f && b>0))break;
            if(found.cuts.isEmpty()){
                slices=b<h*.024f;
                first=y+b;
                left=x;width=a;
            }else if(!slices || b>=h*.024f || Math.abs(a-width)>1 ||
                Math.abs(left-x)>1 || Math.abs((y+b)-edge)>Math.min(1.5f,b*.45f) || y>=edge)break;
            PDFObject image=objects.get(m.group(6));
            if(!image.isStream() || !"Image".equals(image.get("Subtype").asName()) ||
               image.asIndirect()<=0)break;
            edge=y;
            found.images.add(image);
            found.key.append(image.asIndirect()).append('/');
            found.cuts.add(new int[]{at+3-m.group(5).length(),at+3});
            if(!slices)break;
            int next=s.indexOf(" Do",at+3);
            if(next-at>500)break;
            at=next;
        }
        float height=first-edge;
        if(found.cuts.isEmpty() || (slices && found.cuts.size()<8) ||
            !(height>h*.08f && height<h*.36f && Math.abs((first+edge)/2-h/2)<h*.10f &&
            width/height>1.5f && width/height<5.5f))return null;
        if(!slices && !found.images.get(0).get("SMask").isStream())return null;
        found.key.append(Math.round(left)).append('/').append(Math.round(edge)).append('/').append(Math.round(width));
        return found;
    }

    // Compare against white paper after compositing an optional soft mask.
    boolean pale(){
        int total=0,ink=0,dark=0;
        for(PDFObject im:images){
            int w=im.get("Width").asInteger(),h=im.get("Height").asInteger();
            if(w<=0 || h<=0 || (long)w*h>1500000-total ||
               im.get("BitsPerComponent").asInteger()!=8 ||
               !"DeviceRGB".equals(im.get("ColorSpace").asName()) || im.get("Decode").isArray())return false;
            PDFObject mask=im.get("SMask");
            byte[] alpha=null;
            boolean matte=false;
            if(mask.isStream()){
                if(mask.get("Width").asInteger()!=w||mask.get("Height").asInteger()!=h||
                   mask.get("BitsPerComponent").asInteger()!=8||mask.get("Decode").isArray())return false;
                PDFObject m=mask.get("Matte");
                if(m.isArray()){
                    if(m.size()!=3)return false;
                    for(int j=0;j<3;j++)if(m.get(j).asFloat()!=0)return false;
                    matte=true;
                }
                alpha=mask.readStream();
                if(alpha.length!=w*h)return false;
            }
            byte[] rgb=im.readStream();
            if(rgb.length!=3*w*h)return false;
            total+=w*h;
            for(int i=0;i<w*h;i++){
                int c=Math.min(rgb[3*i]&255,Math.min(rgb[3*i+1]&255,rgb[3*i+2]&255));
                if(alpha!=null){
                    int a=alpha[i]&255;
                    c=matte?255-a+c:255-(255-c)*a/255;
                }
                if(c<160)dark++;
                if(c<230)ink++;
            }
        }
        return total>1000 && dark*200L<total && ink*100L>total && ink*2<total;
    }

    // Confirm real operators with the PDF lexer before editing. This excludes
    // lookalikes inside strings, comments or inline image payloads.
    String strip(String s){
        WatermarkContent tokens=new WatermarkContent(s,null);
        StringBuilder out=new StringBuilder(s.length());
        int last=0;
        for(int[] cut:cuts){
            String t;
            do{
                t=tokens.token();
                if(t==null || t.equals("BI"))return s;
            }while(tokens.offset()<cut[0]);
            if(tokens.offset()!=cut[0]||!t.startsWith("/")||!"Do".equals(tokens.token())||tokens.end()!=cut[1])return s;
            out.append(s,last,cut[0]).append('\n');
            last=cut[1];
        }
        return out.append(s,last,s.length()).toString();
    }

    // Save page and stream numbers only. Native objects and indirect IDs
    // are invalidated at a checkpoint and must not be cached across it.
    static Map<Integer,Integer> index(LocalPdf owner,PDFDocument pdf,int pages,OverlayIndex overlays,boolean margins){
        Map<Integer,Integer> hits=new HashMap<>();
        Map<String,List<int[]>> groups=new HashMap<>();
        Set<String> rejected=new HashSet<>();
        for(int i=0;i<pages;i++){
            owner.progress((int)(12L*i/pages));
            if(i>0 && i%48==0)Context.emptyStore();
            try{
                PDFObject page=pdf.findPage(i),box=page.getInheritable("MediaBox");
                try{overlays.inspect(page,i);}catch(RuntimeException malformed){ /* ignore unsupported masks */ }
                if(!margins || pages<3 || !box.isArray()||box.size()!=4)continue;
                PDFObject c=page.get("Contents"),res=page.getInheritable("Resources");
                if(!res.isDictionary()||!res.get("XObject").isDictionary())continue;
                for(int k=0;k<Math.min(12,c.isArray()?c.size():1);k++){
                    PDFObject obj=c.isArray()?c.get(k):c;
                    if(!obj.isStream()||obj.get("Length").asInteger()>LIMIT)continue;
                    byte[] raw=obj.readStream();
                    if(raw.length>LIMIT)continue;
                    Backdrop b=inspect(new String(raw,StandardCharsets.ISO_8859_1),res,box.get(2).asFloat(),box.get(3).asFloat());
                    if(b==null)continue;
                    String key=b.key.toString();
                    if(rejected.contains(key))break;
                    List<int[]> rows=groups.computeIfAbsent(key,x->new ArrayList<>());
                    rows.add(new int[]{i,k});
                    if(rows.size()==3){
                        rejected.add(key);
                        if(!b.pale()){groups.remove(key);break;}
                        rejected.remove(key);
                        for(int[] row:rows)hits.put(row[0],row[1]);
                    }else if(rows.size()>3)hits.put(i,k);
                    break;
                }
            }catch(RuntimeException malformed){ /* Unsupported optional image. */ }
        }
        overlays.finish();
        return hits;
    }
}
