package app.database.vault;

import java.util.regex.Pattern;

/** Recognize one isolated, large, pale text draw. No change to the surrounding
 * graphics state, other text objects, font resources or page images. */
final class TextStamp {
    private static final Pattern LABEL=Pattern.compile(
        "(?i)(?:draft|sample|confidential|internal(?: use only)?|do not copy|preview|proof|specimen|not for distribution)");

    static boolean label(String s){
        return s.length()<=128 && LABEL.matcher(s).matches();
    }

    static boolean matches(String source,boolean transparent){
        WatermarkContent lexer=new WatermarkContent(source,null);
        if(!"q".equals(lexer.token()))return false;
        float[] values=new float[6];
        int numbers=0;
        boolean inText=false,done=false,array=false,shown=false,light=false;
        float size=0,scale=1;
        String previous="",token;
        StringBuilder label=new StringBuilder();
        while((token=lexer.token())!=null){
            if(done)return "Q".equals(token)&&lexer.token()==null;
            if(token.equals("literal")){
                if(!inText||shown||lexer.end()>source.length())return false;
                String raw=source.substring(lexer.offset(),lexer.end());
                if(!raw.startsWith("(")&&!raw.startsWith("<"))return false;
                String part=MarginAd.decode(raw);
                if(part.isEmpty()||label.length()+part.length()>128)return false;
                label.append(part);
            }else if(token.startsWith("/")){
                if(array||shown)return false;
            }else if("0123456789.+-".indexOf(token.charAt(0))>=0){
                if(array)continue;
                if(numbers>=6||token.length()>24)return false;
                try{values[numbers]=Float.parseFloat(token);}
                catch(NumberFormatException invalid){return false;}
                if(!Float.isFinite(values[numbers++]))return false;
                continue;
            }else{
                if(array&&!token.equals("]"))return false;
                switch(token){
                    case "BT":if(inText)return false;inText=true;break;
                    case "ET":if(!inText||!shown)return false;done=true;break;
                    case "gs":if(!previous.startsWith("/")||shown)return false;break;
                    case "G":if(numbers!=1||shown)return false;break;
                    case "RG":if(numbers!=3||shown)return false;break;
                    case "K":if(numbers!=4||shown)return false;break;
                    case "g":if(numbers!=1||shown)return false;light=values[0]>=.65f;break;
                    case "rg":
                        if(numbers!=3||shown)return false;
                        light=Math.min(values[0],Math.min(values[1],values[2]))>=.65f;
                        break;
                    case "Tf":
                        if(!inText||numbers!=1||shown)return false;
                        size=Math.abs(values[0]);break;
                    case "TL":case "Tc":case "Tw":if(numbers!=1)return false;break;
                    case "Td":if(!inText||numbers!=2||shown)return false;break;
                    case "Tm":case "cm":
                        if(numbers!=6||shown||inText!=token.equals("Tm"))return false;
                        scale*=(float)Math.hypot(values[2],values[3]);
                        break;
                    case "[":if(!inText||shown)return false;array=true;break;
                    case "]":if(!array)return false;array=false;break;
                    case "Tj":case "TJ":
                        if(!inText||shown||!(light||transparent)||size*scale<26||
                           !(token.equals("Tj")?previous.equals("literal"):previous.equals("]")))return false;
                        String s=label.toString().trim().replaceAll("\\s+"," ");
                        if(!LABEL.matcher(s).matches()&&!InkDetector.social(s))return false;
                        shown=true;
                        break;
                    case "T*":if(!inText||!shown)return false;break;
                    default:return false;
                }
            }
            numbers=0;
            previous=token;
        }
        return false;
    }
}
