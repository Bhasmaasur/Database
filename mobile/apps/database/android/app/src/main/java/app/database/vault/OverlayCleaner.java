package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.regex.*;

/** Traverse only painted Form XObjects. Retain original fonts, image data,
 * transformations and placement. All edits are made in the working document. */
final class OverlayCleaner {
    boolean wideForm, patternFound;
    long editedBytes;
    private final Set<Integer> patterned = new HashSet<>();
    private final Map<Integer,Integer> visited=new HashMap<>();
    private final Set<Integer> active=new HashSet<>();
    private static final Pattern PROMO=Pattern.compile(
        "(?i)^\\s*\\((?:click here|join (?:us on )?telegram|search on tg)[^()]{0,75}(?:@|t\\.me/)[a-z0-9_]{3,40}\\)\\s*$");
    private static final int LIMIT=4*1024*1024;
    private static final class Op {
        final int from,to;
        Op(int a,int b){from=a;to=b;}
    }
    private static final class Paint {
        String state="";
        boolean diagonal;
        float fontSize;
        int group = -1;
        boolean clippedInk;
        Paint(){}
        Paint(Paint other){
            state=other.state;
            diagonal=other.diagonal;
            fontSize=other.fontSize;
            group=other.group;
            clippedInk=other.clippedInk;
        }
    }
    private static final class Draw {
        final String name,state;
        final int from,to;
        Draw(String key,String gs,int a,int b){name=key;state=gs;from=a;to=b;}
    }
    private static float opacity(PDFObject res,String key) {
        if(key.isEmpty())return 1;
        PDFObject states=res.get("ExtGState");
        if(!states.isDictionary())return 1;
        PDFObject state=states.get(key);
        if(!state.isDictionary())return 1;
        PDFObject alpha=state.get("ca");
        return alpha.isNumber()?alpha.asFloat():1;
    }
    private static boolean faded(PDFObject res,String key) {
        float alpha=opacity(res,key);
        return alpha>0 && alpha<.73f;
    }
    static boolean tilted(float a,float b,float c,float d){
        return Math.abs(a)>.01&&Math.abs(d)>.01&&Math.abs(b/a)>.18&&
            Math.abs(b/a)<5&&b*c<0&&Math.abs(c/d)>.18;
    }
    private static String strip(String source,List<Op> spans){
        spans.sort((a,b)->Integer.compare(a.from,b.from));
        StringBuilder out=new StringBuilder(source.length());
        int pos=0;
        for(Op op:spans){
            if(op.from<pos)continue;
            out.append(source,pos,op.from).append('\n');
            pos=op.to;
        }
        return out.append(source,pos,source.length()).toString();
    }
    private static boolean smallLogo(PDFObject obj){
        if(!obj.isStream())return false;
        String type=obj.get("Subtype").asName();
        if("Image".equals(type)){
            return obj.get("SMask").isStream()&&obj.get("Width").asInteger()<=1200&&
                obj.get("Height").asInteger()<=700;
        }
        if(!"Form".equals(type)||obj.get("Length").asInteger()>512)return false;
        String src=new String(obj.readStream(),StandardCharsets.ISO_8859_1).trim();
        Matcher m=Pattern.compile("q\\s+(?:[0-9.+-]+\\s+){6}cm\\s+/([A-Za-z0-9_.-]+)\\s+Do\\s+Q").matcher(src);
        if(!m.matches())return false;
        PDFObject res=obj.get("Resources");
        if(!res.isDictionary()||!res.get("XObject").isDictionary())return false;
        PDFObject im=res.get("XObject").get(m.group(1));
        if(!im.isStream())return false;
        return "Image".equals(im.get("Subtype").asName())&&im.get("SMask").isStream()
            &&im.get("Width").asInteger()<=1200&&im.get("Height").asInteger()<=700;
    }

    int clean(PDFObject stream,PDFObject res,boolean promotion,boolean auto,PDFObject box){
        float w=0,h=0;
        if(box!=null&&box.isArray()&&box.size()==4){
            w=box.get(2).asFloat()-box.get(0).asFloat();
            h=box.get(3).asFloat()-box.get(1).asFloat();
        }
        return visit(stream,res,promotion,auto,0,w,h);
    }
    private int visit(PDFObject stream,PDFObject res,boolean promo,boolean auto,int depth,float width,float height){
        if(depth>16||!res.isDictionary()||!stream.isStream()||stream.get("Length").asInteger()>LIMIT)return 0;
        int id=stream.asIndirect();
        if(id>0&&visited.containsKey(id)){
            if(patterned.contains(id))patternFound=true;
            return visited.get(id);
        }
        if(id>0&&!active.add(id))return 0;
        int count=0;
        try{
            byte[] bytes=stream.readStream();
            if(bytes.length>LIMIT)return 0;
            String source=new String(bytes,StandardCharsets.ISO_8859_1);
            String text=source;
            if(depth>0&&(text.contains("/Artifact")||text.contains("/OC")||text.contains("/Watermark"))){
                WatermarkContent blocks=new WatermarkContent(text,res);
                int n=blocks.scan();
                if(n>0){text=blocks.cleaned();count+=n;}
            }
            WatermarkContent tokens=new WatermarkContent(text,res);
            List<Op> remove=new ArrayList<>();
            List<Draw> draws=new ArrayList<>();
            Deque<Paint> stack=new ArrayDeque<>();
            Paint paint=new Paint();
            String prev="",token;
            int last=0,bt=-1,numbers=0,dict=0,arr=0;
            float[] values=new float[6];
            boolean diagonal=false,shown=false,margin=false,smallPrint=false;
            while((token=tokens.token())!=null){
                int start=tokens.offset(),end=tokens.end();
                if(token.equals("BI"))return 0;
                if(token.equals("<<"))dict++;
                if(token.equals(">>"))dict--;
                if(token.equals("["))arr++;
                if(token.equals("]"))arr--;
                if(dict<0||arr<0)return 0;
                if(dict>0||arr>0)continue;
                char first=token.charAt(0);
                if((first>='0'&&first<='9')||first=='.'||first=='-'||first=='+'){
                    try{if(numbers<6)values[numbers++]=Float.parseFloat(token);}
                    catch(NumberFormatException ex){numbers=0;}
                    prev=token;last=start;continue;
                }
                if(token.equals("q")){
                    if(stack.size()>256)return 0;
                    stack.push(new Paint(paint));
                    paint.group=start;
                    paint.clippedInk=false;
                }else if(token.equals("Q")){
                    if(paint.clippedInk && (prev.equals("f")||prev.equals("f*")) &&
                       end-paint.group<524288 && OutlineStamp.matches(text.substring(paint.group,end),width,height)){
                        remove.add(new Op(paint.group,end));
                        patternFound=true;
                        if(id>0)patterned.add(id);
                    }
                    if(auto && bt<0 && paint.group>=0 && end-paint.group<=1536 && prev.equals("ET") &&
                       TextStamp.matches(text.substring(paint.group,end),faded(res,paint.state))){
                        remove.add(new Op(paint.group,end));
                        patternFound=true;
                        if(id>0)patterned.add(id);
                    }
                    if(!stack.isEmpty())paint=stack.pop();
                }else if(token.equals("gs")&&prev.startsWith("/")){
                    paint.state=prev.substring(1);
                    if(auto && bt<0 && width>0 && paint.group>=0 && end-paint.group<512 &&
                       text.substring(paint.group,end).contains("W")){
                        float alpha=opacity(res,paint.state);
                        paint.clippedInk=alpha>0 && alpha<=.50f;
                    }
                }else if(token.equals("cm")&&numbers==6){
                    paint.diagonal=tilted(values[0],values[1],values[2],values[3]);
                }else if(token.equals("BT")){
                    bt=start;diagonal=paint.diagonal;shown=false;margin=false;smallPrint=false;
                }else if(token.equals("Tf")&&bt>=0&&numbers==1){
                    paint.fontSize=Math.abs(values[0]);
                }else if(token.equals("Tm")&&numbers==6&&bt>=0){
                    diagonal=paint.diagonal||tilted(values[0],values[1],values[2],values[3]);
                    margin=values[5]>600||values[5]<95;
                }else if(bt>=0&&(token.equals("Tj")||token.equals("TJ"))){
                    shown=true;
                    // A tilted note often shares the same transparency as a
                    // large stamp. Never cut the whole BT/ET for small print.
                    if(paint.fontSize<18)smallPrint=true;
                    if(auto&&promo&&margin&&prev.equals("literal")&&start-last<160&&
                        (PROMO.matcher(text.substring(last,start)).matches() ||
                         MarginAd.promotion(MarginAd.decode(text.substring(last,start).trim()),true)))
                        remove.add(new Op(last,end));
                }else if(token.equals("ET")){
                    if(auto&&bt>=0&&shown&&!smallPrint&&diagonal&&end-bt<1200&&faded(res,paint.state))
                        remove.add(new Op(bt,end));
                    bt=-1;
                }else if(token.equals("Do")&&prev.startsWith("/")){
                    if(draws.size()>4096)return 0;
                    draws.add(new Draw(prev.substring(1),paint.state,last,end));
                }
                numbers=0;prev=token;last=start;
            }
            if(arr!=0||dict!=0||bt>=0)return 0;
            PDFObject objects=res.get("XObject");
            boolean angled=!remove.isEmpty();
            int painted=0;
            for(Draw draw:draws){
                if(!objects.isDictionary())break;
                PDFObject child=objects.get(draw.name);
                if(!child.isStream())continue;
                boolean form="Form".equals(child.get("Subtype").asName());
                boolean identified=false;
                if(form&&child.get("PieceInfo").isDictionary()){
                    PDFObject info=child.get("PieceInfo").get("ADBE_CompoundType");
                    identified=info.isDictionary()&&"Watermark".equals(info.get("Private").asName());
                }
                // Transparent badges are eligible only as trailing overlays in
                // a promotional wrapper with pre-existing page artwork.
                boolean badge=auto&&promo&&depth>0&&(painted>0||draw.from>1000)&&
                    (faded(res,draw.state)||(angled&&text.length()<2048&&draw.state.isEmpty()))
                    &&smallLogo(child);
                if(form && auto && PatternStamp.matches(child)){
                    patternFound=true;
                    if(id>0)patterned.add(id);
                    remove.add(new Op(draw.from,draw.to));
                    continue;
                }
                if(identified||badge||PatternStamp.tagged(child)){
                    remove.add(new Op(draw.from,draw.to));continue;
                }
                if(form){
                    PDFObject box=child.get("BBox");
                    if(box.isArray()&&box.size()==4){
                        float w=box.get(2).asFloat()-box.get(0).asFloat();
                        float h=box.get(3).asFloat()-box.get(1).asFloat();
                        if(w>300&&h>0&&w/h>2.5f&&w/h<8f)wideForm=true;
                    }
                    PDFObject local=child.get("Resources");
                    count+=visit(child,local.isDictionary()?local:res,promo,auto,depth+1,0,0);
                }
                if(!form&&"Image".equals(child.get("Subtype").asName())){
                    int w=child.get("Width").asInteger(),h=child.get("Height").asInteger();
                    if(w>400&&h>0&&w>2.5*h&&w<8.0*h)wideForm=true;
                }
                painted++;
            }
            if(!remove.isEmpty()){text=strip(text,remove);count+=remove.size();}
            if(!source.equals(text)){
                editedBytes+=text.length();
                Buffer buf=new Buffer();
                try{buf.writeBytes(text.getBytes(StandardCharsets.ISO_8859_1));stream.writeStream(buf);}
                finally{buf.destroy();}
            }
            if(id>0)visited.put(id,count);
            return count;
        }finally{if(id>0)active.remove(id);}
    }
}
