package app.database.vault;

import com.artifex.mupdf.fitz.*;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.zip.CRC32;

/** Classify detached, transparent image draws. No page bitmap or native PDF
 * object survives between pages. Stream slots remain stable across checkpoints. */
final class OverlayIndex {
    private static final int LIMIT=2_000_000;
    static final class Mask {
        final float peak,coverage,density,aspect;
        final long key;
        Mask(float peak,float coverage,float density,float aspect,long key){
            this.peak=peak;this.coverage=coverage;this.density=density;this.aspect=aspect;this.key=key;
        }
        static Mask read(byte[] pixels,int w,int h){
            if(w<=0||h<=0||(long)w*h>LIMIT||pixels.length!=w*h)return null;
            int left=w,right=0,bottom=0,top=h,peak=0,n=0;
            for(int i=0;i<pixels.length;i++){
                int a=pixels[i]&255;
                if(a<=5)continue;
                if(a>210)return null; // opaque logos and photographs
                peak=Math.max(peak,a);
                int x=i%w,y=i/w;
                left=Math.min(left,x);right=Math.max(right,x);
                top=Math.min(top,y);bottom=Math.max(bottom,y);
                n++;
            }
            if(n<24||n>pixels.length*.58||peak<13)return null;
            float dx=right-left+1,dy=bottom-top+1;
            CRC32 crc=new CRC32();
            crc.update(pixels);
            long id=(crc.getValue()<<32)^((long)w<<16)^h;
            return new Mask(peak/255f,n/(float)pixels.length,n/(dx*dy),
                Math.min(1f,Math.max(dx/dy,dy/dx)/16f),id);
        }
    }

    static final class Placement {
        final int page,slot;
        final String resource;
        final float x,y,width,height,scale,pageWidth,pageHeight;
        final boolean tilted;
        boolean promo;
        Placement(int p,int k,String name,float[] m,float w,float h){
            page=p;slot=k;resource=name;pageWidth=w;pageHeight=h;
            width=Math.abs(m[0])+Math.abs(m[2]);height=Math.abs(m[1])+Math.abs(m[3]);
            x=m[4]+(m[0]+m[2])/2;y=m[5]+(m[1]+m[3])/2;
            scale=Math.max(width/w,height/h);
            tilted=OverlayCleaner.tilted(m[0],m[1],m[2],m[3]);
        }
        boolean covers(float l,float b,float r,float t){
            float dx=Math.min(r,x+width/2)-Math.max(l,x-width/2);
            float dy=Math.min(t,y+height/2)-Math.max(b,y-height/2);
            return r>l && t>b && dx>0 && dy>0 && dx*dy>=.8f*(r-l)*(t-b)
                && dx*dy>=.025f*width*height;
        }
        boolean covers(PDFObject item){
            PDFObject box=item.get("Rect");
            return box.isArray() && box.size()==4 && covers(box.get(0).asFloat(),box.get(1).asFloat(),
                box.get(2).asFloat(),box.get(3).asFloat());
        }
    }

    // Accept a complete, self-contained image draw only. Refuse mixed text,
    // inline images, clipping commands and unbalanced graphics state.
    static Placement parse(String s,int page,int slot,float w,float h){
        if(!(w>=72 && h>=72)||s.length()>2048)return null;
        WatermarkContent lexer=new WatermarkContent(s,null);
        if(!"q".equals(lexer.token()))return null;
        float[] m=new float[6];
        for(int i=0;i<6;i++){
            String token=lexer.token();
            if(token==null||token.length()>24)return null;
            try {m[i]=Float.parseFloat(token);}catch(NumberFormatException malformed){return null;}
            if(!Float.isFinite(m[i]))return null;
        }
        if(!"cm".equals(lexer.token()))return null;
        String name=lexer.token();
        if(name==null||name.length()<2||name.charAt(0)!='/'||!"Do".equals(lexer.token())||
            !"Q".equals(lexer.token())||lexer.token()!=null)return null;
        Placement p=new Placement(page,slot,name.substring(1),m,w,h);
        if(!(p.x>=0&&p.x<=w&&p.y>=0&&p.y<=h&&p.scale>=.075f&&p.scale<=1.35f&&
            Math.abs(m[0]*m[3]-m[1]*m[2])>=64))return null;
        return p;
    }

    static final class Group {
        final List<Placement> rows=new ArrayList<>();
        final Mask mask;
        int pages,last=-1;
        float spread;
        Group(Mask mask){this.mask=mask;}
        void add(Placement p,float w,float h){
            if(p.page!=last){pages++;last=p.page;}
            else {
                Placement first=rows.get(rows.size()-1);
                spread=Math.max(spread,Math.max(Math.abs(first.x-p.x)/w,Math.abs(first.y-p.y)/h));
            }
            rows.add(p);
        }
    }
    private final Map<Long,Group> groups=new HashMap<>();
    private final Map<Integer,Mask> masks=new HashMap<>();
    private final Map<Integer,List<Placement>> accepted=new HashMap<>();
    private final int count;
    private final CleanupModel model;
    OverlayIndex(int count){this(count,null);}
    OverlayIndex(int count,CleanupModel model){this.count=count;this.model=model;}
    void observe(Placement draw,Mask mask,float w,float h){
        if(mask==null||draw==null)return;
        groups.computeIfAbsent(mask.key,k->new Group(mask)).add(draw,w,h);
    }

    static float confidence(Mask m,Placement p,float w,float h,float spread,float frequency){
        float center=1-2*Math.max(Math.abs(p.x/w-.5f),Math.abs(p.y/h-.5f));
        return OverlayModel.score(m.peak,m.coverage,m.density,m.aspect,p.scale,spread,
                frequency,center,p.tilted?1f:0f,p.promo?1f:0f);
    }
    void finish(){
        for(Group g:groups.values()){
            float freq=(float)g.pages/count;
            for(Placement p:g.rows){
                // A repeating corner logo alone is ambiguous. Require a
                // distributed pattern, a central seal or a linked invitation.
                boolean repeated=g.pages>=Math.min(3,count)&&count>=2&&freq>=.20f;
                float cx=p.x/p.pageWidth,cy=p.y/p.pageHeight;
                boolean center=Math.abs(cx-.5f)<.14f&&Math.abs(cy-.5f)<.14f&&p.scale>.25f;
                if(!p.promo && !(repeated&&(g.spread>.24f||center||p.tilted)))continue;
                if(!p.promo && g.mask.peak>.71f)continue;
                float score=confidence(g.mask,p,p.pageWidth,p.pageHeight,g.spread,freq);
                if(score>=.83f)accepted.computeIfAbsent(p.page,k->new ArrayList<>()).add(p);
            }
        }
        groups.clear();masks.clear();
    }

    private Mask mask(PDFObject image){
        if(!image.isStream()||!"Image".equals(image.get("Subtype").asName()))return null;
        PDFObject a=image.get("SMask");
        if(!a.isStream())return null;
        int id=a.asIndirect();
        if(id>0&&masks.containsKey(id))return masks.get(id);
        int w=a.get("Width").asInteger(),h=a.get("Height").asInteger();
        Mask result=null;
        if(w>0&&h>0&&(long)w*h<=LIMIT&&a.get("BitsPerComponent").asInteger()==8&&
           !a.get("Decode").isArray()&&a.get("Length").asInteger()<=LIMIT*2){
            result=Mask.read(a.readStream(),w,h);
        }
        if(id>0)masks.put(id,result);
        return result;
    }

    static boolean socialLink(PDFObject item){
        if(!"Link".equals(item.get("Subtype").asName()))return false;
        PDFObject a=item.get("A");
        if(!a.isDictionary()||!a.get("URI").isString())return false;
        String uri=a.get("URI").asString();
        if(invite(uri))return true;
        if(uri.length()>2048)return false;
        String u=uri.trim().toLowerCase(Locale.ROOT);
        return u.matches("https?://(?:www\\.)?(?:t\\.me|telegram\\.me|telegram\\.dog|chat\\.whatsapp\\.com|wa\\.me|youtube\\.com|youtu\\.be)/[^\\s]+");
    }
    void inspect(PDFObject page,int index){
        PDFObject c=page.get("Contents"),box=page.getInheritable("MediaBox");
        if(!box.isArray()||box.size()!=4)return;
        PDFObject crop=page.getInheritable("CropBox");
        PDFObject visible=crop.isArray()&&crop.size()==4?crop:box;
        if(page.get("Annots").isArray())pageSizes.put(index,new float[]{
            visible.get(1).asFloat(),visible.get(3).asFloat()});
        if(box.get(0).asFloat()!=0||box.get(1).asFloat()!=0)return;
        float w=box.get(2).asFloat(),h=box.get(3).asFloat();
        if(!c.isArray()||c.size()<2)return;
        PDFObject res=page.getInheritable("Resources");
        if(!res.isDictionary())return;
        PDFObject objects=res.get("XObject"),notes=page.get("Annots");
        if(!objects.isDictionary())return;
        // Only appended layers, never the base artwork.
        for(int k=1;k<c.size();k++){
            PDFObject stream=c.get(k);
            if(!stream.isStream()||stream.get("Length").asInteger()>4096)continue;
            String s=new String(stream.readStream(),StandardCharsets.ISO_8859_1);
            Placement p=parse(s,index,k,w,h);
            if(p==null)continue;
            Mask mask=mask(objects.get(p.resource));
            if(mask==null)continue;
            if(notes.isArray())for(int j=0;j<notes.size();j++){
                PDFObject item=notes.get(j);
                if(socialLink(item)&&p.covers(item)){p.promo=true;break;}
            }
            observe(p,mask,w,h);
        }
    }

    List<Placement> hits(int page){return accepted.getOrDefault(page,Collections.emptyList());}
    // Require a recognized destination and invitation path. A citation
    // to a video or a specific Telegram post is not a channel invitation.
    static boolean invite(String uri){
        if(uri==null||uri.length()>2048)return false;
        try{
            java.net.URI parsed=java.net.URI.create(uri.trim());
            String host=parsed.getHost(),scheme=parsed.getScheme(),p=parsed.getPath();
            if(host==null||p==null||parsed.getUserInfo()!=null)return false;
            if("tg".equalsIgnoreCase(scheme)&&"join".equalsIgnoreCase(host)&&
               parsed.getPort()==-1&&(p.isEmpty()||p.equals("/"))&&parsed.getRawQuery()!=null){
                for(String field:parsed.getRawQuery().split("&"))
                    if(field.matches("invite=[A-Za-z0-9_-]{4,}"))return true;
                return false;
            }
            if(!("https".equalsIgnoreCase(scheme)||"http".equalsIgnoreCase(scheme)))return false;
            host=host.toLowerCase(Locale.ROOT);
            if(host.startsWith("www."))host=host.substring(4);
            if(host.equals("t.me")||host.equals("telegram.me")||host.equals("telegram.dog"))
                return p.matches("/(?:\\+[A-Za-z0-9_-]{4,}|joinchat/[A-Za-z0-9_-]{4,})/?");
            if(host.equals("chat.whatsapp.com"))return p.matches("/[A-Za-z0-9_-]{5,}/?");
            if(host.equals("whatsapp.com"))return p.matches("/channel/[A-Za-z0-9_-]{5,}/?");
            if(host.equals("discord.gg"))return p.matches("/[A-Za-z0-9_-]{3,}/?");
            if(host.equals("discord.com")||host.equals("discordapp.com"))return p.matches("/invite/[A-Za-z0-9_-]{3,}/?");
            if(host.equals("youtube.com")||host.equals("m.youtube.com"))
                return parsed.getRawQuery()!=null&&Arrays.asList(parsed.getRawQuery().split("&")).contains("sub_confirmation=1");
            return false;
        }catch(IllegalArgumentException invalid){return false;}
    }
    boolean promotional(int page,PDFObject link){
        PDFObject action=link.get("A");
        if(!action.isDictionary()||!action.get("URI").isString())return false;
        String uri=action.get("URI").asString();
        return invite(uri)||markedLink(page,link)||channelAtEdge(page,uri,link);
    }

    private final Map<Integer,float[]> pageSizes=new HashMap<>();
    private boolean channelAtEdge(int index,String uri,PDFObject link){
        float[] size=pageSizes.get(index);
        if(size==null)return false;
        PDFObject rect=link.get("Rect");
        if(!rect.isArray()||rect.size()!=4)return false;
        float bottom=rect.get(1).asFloat(),top=rect.get(3).asFloat();
        float h=size[1]-size[0];
        if(!(h>0&&top>bottom&&top>size[0]&&bottom<size[1])||top-bottom>h*.10f||
           (bottom>size[0]+.115f*h && top<size[1]-.115f*h))return false;
        return channel(uri)||(model!=null&&model.promotionUrl(uri));
    }

    static boolean channel(String uri){
        if(uri==null||uri.length()>512)return false;
        return uri.trim().toLowerCase(Locale.ROOT).matches(
            "https?://(?:www\\.)?(?:(?:t\\.me|telegram\\.me|telegram\\.dog)/[a-z0-9_]{4,}|youtube\\.com/(?:@|c/|channel/|user/)[a-z0-9_.-]{3,})/?(?:\\?.*)?");
    }

    boolean markedLink(int page,PDFObject link){
        if(hits(page).isEmpty()||!socialLink(link))return false;
        for(Placement p:hits(page))if(p.promo&&p.covers(link))return true;
        return false;
    }
    int strip(PDFDocument doc,PDFObject page,int index,boolean linksOnly)throws IOException{
        List<Placement> hits=hits(index);
        if(hits.isEmpty())return 0;
        PDFObject c=page.get("Contents"),kept=doc.newArray();
        BitSet slots=new BitSet();
        for(Placement p:hits){
            if(linksOnly&&!p.promo)continue;
            if(!c.isArray()||p.slot>=c.size())throw new IOException("Page layers changed");
            String s=new String(c.get(p.slot).readStream(),StandardCharsets.ISO_8859_1);
            Placement current=parse(s,index,p.slot,p.pageWidth,p.pageHeight);
            if(current==null||!p.resource.equals(current.resource)||p.x!=current.x||p.y!=current.y||
               p.width!=current.width||p.height!=current.height)throw new IOException("Image layer changed");
            slots.set(p.slot);
        }
        if(slots.isEmpty())return 0;
        for(int k=0;k<c.size();k++)if(!slots.get(k))kept.put(kept.size(),c.get(k));
        if(kept.size()==0)throw new IOException("Missing page artwork");
        page.put("Contents",kept);
        if(page.get("Contents").size()!=c.size()-slots.cardinality())
            throw new IOException("Failed to update page layers");
        return slots.cardinality();
    }
}
