package app.database.vault;

import com.artifex.mupdf.fitz.PDFObject;
import java.util.ArrayList;

/** Strip only balanced, explicitly marked content. Never scan inside a PDF
 * string, comment, hex literal or inline image for apparent drawing operators. */
final class WatermarkContent {
    private final String content;
    private final PDFObject resources;
    private int cursor;
    private int start;
    private final ArrayList<int[]> ranges = new ArrayList<>();
    WatermarkContent(String content, PDFObject resources) {
        this.content=content;
        this.resources=resources;
    }

    private static boolean space(char c) {
        return c==0 || c==9 || c==10 || c==12 || c==13 || c==32;
    }
    private static boolean punctuation(char c) {
        return "()<>[]{}/%".indexOf(c)>=0;
    }
    int offset(){return start;}
    int end(){return cursor;}
    String token() {
        while(cursor<content.length()){
            start=cursor;
            char c=content.charAt(cursor++);
            if(space(c))continue;
            if(c=='%'){
                while(cursor<content.length()&&"\r\n".indexOf(content.charAt(cursor))<0)cursor++;
                continue;
            }
            if(c=='('){
                int level=1;
                while(cursor<content.length()&&level>0){
                    char b=content.charAt(cursor++);
                    if(b=='\\')cursor++;
                    else if(b=='(')level++;
                    else if(b==')')level--;
                }
                return "literal";
            }
            if(c=='<'||c=='>'){
                if(cursor<content.length()&&content.charAt(cursor)==c){
                    cursor++;
                    return c=='<'?"<<":">>";
                }
                if(c=='<'){
                    int end=content.indexOf('>',cursor);
                    cursor=end<0?content.length():end+1;
                }
                return "literal";
            }
            if(c=='/'||!punctuation(c)){
                while(cursor<content.length()){
                    char next=content.charAt(cursor);
                    if(space(next)||punctuation(next))break;
                    cursor++;
                }
            }
            return content.substring(start,cursor);
        }
        return null;
    }

    private boolean markedProperty(String ref) {
        if(!ref.startsWith("/")||!resources.isDictionary())return false;
        PDFObject props=resources.get("Properties");
        if(!props.isDictionary())return false;
        PDFObject prop=props.get(ref.substring(1));
        if(!prop.isDictionary())return false;
        PDFObject name=prop.get("Name"), type=prop.get("Subtype");
        return (name.isString()&&"Watermark".equalsIgnoreCase(name.asString().trim()))
                ||(type.isName()&&"Watermark".equals(type.asName()));
    }

    int scan() {
        int depth=0,begin=-1,group=-1,dict=0,level=0,graphics=0,text=0;
        boolean artifact=false,property=false,explicit=false;
        String previous="",t;
        while((t=token())!=null){
            if(t.equals("BI"))return 0;
            if(t.equals("<<"))dict++;
            if(t.equals(">>"))dict--;
            if(dict<0)return 0;
            if(dict==0&&(t.equals("/Artifact")||t.equals("/OC")||t.equals("/Watermark"))){
                group=start;
                artifact=t.equals("/Artifact");
                property=!artifact;
                explicit=t.equals("/Watermark");
            }else if(artifact&&dict==1&&previous.equals("/Subtype")&&t.equals("/Watermark")){
                explicit=true;
            }else if(dict==0&&(t.equals("BDC")||t.equals("BMC"))){
                depth++;
                if(begin<0&&group>=0&&(explicit||((artifact||property)&&markedProperty(previous)))){
                    begin=group;level=depth;graphics=0;text=0;
                }
                group=-1;artifact=false;property=false;explicit=false;
            }else if(dict==0&&t.equals("EMC")){
                if(depth<=0)return 0;
                if(begin>=0&&depth==level){
                    if(graphics!=0||text!=0)return 0;
                    ranges.add(new int[]{begin,cursor});
                    begin=-1;
                }
                depth--;
            }else if(dict==0&&begin>=0){
                if(t.equals("q"))graphics++;
                if(t.equals("Q"))graphics--;
                if(t.equals("BT"))text++;
                if(t.equals("ET"))text--;
                if(graphics<0||text<0)return 0;
            }else if(group>=0&&dict==0&&!t.startsWith("/")&&!t.equals(">>")){
                group=-1;artifact=false;property=false;explicit=false;
            }
            previous=t;
        }
        return depth==0&&dict==0?ranges.size():0;
    }
    String cleaned() {
        StringBuilder result=new StringBuilder(content.length());
        int from=0;
        for(int[] range:ranges){
            result.append(content,from,range[0]).append('\n');
            from=range[1];
        }
        return result.append(content,from,content.length()).toString();
    }
}
