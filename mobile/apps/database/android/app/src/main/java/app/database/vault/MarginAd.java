package app.database.vault;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.Locale;
import java.util.regex.Pattern;

/** Classify isolated promotional strips without redrawing the page.
 * Recognition uses the decoded PDF text, never a file name or a fixed handle. */
final class MarginAd {
    private static final Pattern DEST=Pattern.compile(
        "(?:^|[^a-z0-9_.])(?:@[a-z0-9_]{3,50}|(?:https?://)?(?:t\\.me|telegram\\.me|chat\\.whatsapp\\.com|wa\\.me)/[a-z0-9_+.-]{3,70})");
    private static final Pattern INVITE=Pattern.compile(
        "^(?:join|subscribe|follow|click here|search on tg|download|connect|visit|telegram|जुड़ें|हमसे जुड़ें)(?:[\\s:|@-]|$)");
    // Standalone printer credits and download buttons. Never match a substring
    // in the lesson, a citation or a longer instruction.
    private static final Pattern CREDIT=Pattern.compile(
        "(?i)made with xodo pdf reader (?:and|&) editor");
    private static final Pattern BUTTON=Pattern.compile(
        "(?i)click here\\s*[-–—:|]+\\s*all subjects? pdfs?\\s*[!.]?");
    static boolean credit(String s){
        return s.length()<90 && CREDIT.matcher(s.replaceAll("[\\s\\u00a0]+"," ").trim()).matches();
    }
    static boolean button(String s){
        return s.length()<80 && BUTTON.matcher(s.replaceAll("[\\s\\u00a0]+"," ").trim()).matches();
    }
    static boolean cornerLabel(String s){
        return "ExamShip".equalsIgnoreCase(s.trim());
    }
    static boolean edgeLabel(String s,float left,float top,float right,float bottom,boolean promotional){
        if(!(right>left && bottom>top && bottom-top<=.055f && right-left<=.72f))return false;
        if((top<=.045f || bottom>=.955f) && credit(s))return true;
        if(promotional && bottom>=.90f && button(s))return true;
        return left>=.68f && right>=.91f && (top<=.05f || bottom>=.95f) &&
            cornerLabel(s);
    }

    static boolean promotion(String s,boolean linked){
        if(s==null || s.length()>200)return false;
        String label=s.toLowerCase(Locale.ROOT).replaceAll("\\s+"," ").trim();
        if(!DEST.matcher(label).find())return false;
        double score=MarginModel.score(label);
        return (score>.94 || (linked && INVITE.matcher(label).find() && score>.55));
    }
    static String decode(String s){
        ByteArrayOutputStream out=new ByteArrayOutputStream();
        if(s.length()<2 || s.length()>768)return "";
        if(s.charAt(0)=='<'){
            int first=-1;
            for(int i=1;i<s.length()-1;i++){
                char c=s.charAt(i);
                if(c<=32)continue;
                int nibble=Character.digit(c,16);
                if(nibble<0)return "";
                if(first<0)first=nibble;else {out.write(16*first+nibble);first=-1;}
            }
            if(first>=0)out.write(first*16);
        }else{
            for(int i=1;i<s.length()-1;i++){
                int c=s.charAt(i);
                if(c=='\\' && i+1<s.length()-1){
                    c=s.charAt(++i);
                    if(c>='0'&&c<='7'){
                        c-='0';
                        for(int j=0;j<2 && i+1<s.length()-1;j++){
                            char d=s.charAt(i+1);if(d<'0'||d>'7')break;
                            c=8*c+d-'0';i++;
                        }
                    }else if(c=='\r'||c=='\n'){
                        if(c=='\r' && s.charAt(i+1)=='\n')i++;
                        continue;
                    }else if(c=='n'||c=='r'||c=='t')c=' ';
                }
                out.write(c);
            }
        }
        byte[] bytes=out.toByteArray();
        return bytes.length>=2 && bytes[0]==-2 && bytes[1]==-1?
            new String(bytes,2,bytes.length-2,StandardCharsets.UTF_16BE):
            new String(bytes,StandardCharsets.ISO_8859_1);
    }
    private static boolean number(String t){
        char c=t.charAt(0);
        return (c>='0'&&c<='9') || c=='-' || c=='+' || c=='.';
    }
    private static boolean inMargin(float y,float height){
        return y>=-2 && y<=height+2 && (y<=height*.095f || y>=height*.905f);
    }
    private static boolean match(String part,float width,float height,boolean linked){
        WatermarkContent input=new WatermarkContent(part,null);
        float[] v=new float[6];
        int n=0,shown=0;
        boolean inText=false,rect=false,band=false,array=false,clip=false;
        float line=-1,x=-1,base=-1,top=-1;
        String t;
        StringBuilder label=new StringBuilder();
        while((t=input.token())!=null){
            if(t.equals("literal")){
                if(!inText)return false;
                String str=decode(part.substring(input.offset(),input.end()));
                if(str.isEmpty()||label.length()+str.length()>200)return false;
                label.append(str);
                continue;
            }
            if(number(t)){
                if(array)continue;
                if(n>=6)return false;
                try{ v[n]=Float.parseFloat(t); }catch(NumberFormatException e){return false;}
                if(!Float.isFinite(v[n++]))return false;
                continue;
            }
            if(t.startsWith("/")){n=0;continue;}
            switch(t){
                case "[": if(array||!inText)return false;array=true;break;
                case "]": if(!array)return false;array=false;break;
                case "cm":
                    if(n!=6||v[0]!=1||v[1]!=0||v[2]!=0||v[3]!=1||v[4]!=0||v[5]!=0)return false;
                    break;
                case "re":
                    if(n!=4||rect||inText)return false;
                    rect=true;base=v[1];top=base+v[3];
                    if(v[0]<-3||v[0]+v[2]>width+3||v[2]<width*.35f||v[3]<=0)return false;
                    break;
                case "W":case "W*":clip=true;break;
                case "n":rect=false;clip=false;break;
                case "f":case "F":case "f*":
                    if(!rect||clip||band||top-base>height*.09f||!inMargin(base,height)||
                        !inMargin(top,height)||shown!=0)return false;
                    band=true;rect=false;break;
                case "BT":if(inText)return false;inText=true;line=-1;break;
                case "ET":if(!inText)return false;inText=false;break;
                case "Tm":
                    if(n!=6||!inText||v[1]!=0||v[2]!=0)return false;
                    x=v[4];line=v[5];break;
                case "Tj":case "TJ":
                    if(!inText||array||++shown>1||!inMargin(line,height)||line<0||
                        (band&&(line<base-1||line>top+1)))return false;
                    break;
                case "q":case "Q":case "rg":case "RG":case "g":case "G":
                case "k":case "K":case "Tf":case "TL":case "T*":case "Tc":
                case "Tw":case "Tr":case "Tz":case "gs":break;
                default:return false; // mixed artwork, images and other content
            }
            n=0;
        }
        if(array||rect||inText||shown!=1)return false;
        String text=label.toString();
        return InkDetector.social(text)||((band||linked)&&promotion(text,linked))||
            (!band && (line>=height*.955f||line<=height*.045f) && credit(text))||
            (linked && line<=height*.095f && button(text))||
            (!band && x>=width*.68f && (line>=height*.92f||line<=height*.05f) &&
                cornerLabel(text));
    }
    static String strip(String text,float w,float h,boolean linked){
        if(w<20||h<20||(!text.contains("Tj")&&!text.contains("TJ")))return text;
        // Quickly reject ordinary body pages. Accept octal, hex and plain handles.
        if(!linked&&!text.contains("Xodo")&&!text.contains("ExamShip")&&!text.contains("@")&&!text.contains("\\100")&&!text.contains("t.me/")
                &&!text.contains("<")&&!text.contains("telegram.me/")&&!text.contains("://")&&
                !text.contains("youtube.com/"))return text;
        WatermarkContent input=new WatermarkContent(text,null);
        int[] stack=new int[128];
        int depth=0,last=0,bt=0,dict=0,array=0;
        String t;
        StringBuilder out=null;
        while((t=input.token())!=null){
            if(t.equals("BI"))return text;
            if(t.equals("<<"))dict++;
            if(t.equals(">>"))dict--;
            if(t.equals("["))array++;
            if(t.equals("]"))array--;
            if(dict<0||array<0)return text;
            if(dict>0||array>0)continue;
            if(t.equals("BT"))bt++;
            if(t.equals("ET"))bt--;
            if(bt!=0)continue;
            if(t.equals("q")){
                if(depth==stack.length)return text;
                stack[depth++]=input.offset();
            }else if(t.equals("Q")&&depth>0){
                int start=stack[--depth],end=input.end();
                if(start<last||end-start<30||end-start>3072)continue;
                String group=text.substring(start,end);
                if(!group.contains("Tm")||!match(group,w,h,linked))continue;
                if(out==null)out=new StringBuilder(text.length());
                out.append(text,last,start).append('\n');last=end;
            }
        }
        if(out==null||dict!=0||array!=0||bt!=0)return text;
        return out.append(text,last,text.length()).toString();
    }
}
