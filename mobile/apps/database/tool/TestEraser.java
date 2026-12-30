package app.database.vault;

import java.util.*;
import java.nio.file.*;
import static app.database.vault.InkDetector.Fragment;
import static app.database.vault.ScanEraser.Area;

/** Desktop checks for the same pixel filter and margin detector used by Android.
 * Run with assertions enabled, with the Java app classes and MuPDF on the classpath.
 */
public final class TestEraser {
    private static boolean apply(byte[] data,int w,List<?> row)throws Exception{
        return ScanEraser.filter(data,w,data.length/(3*w),new Area(row),new BitSet());
    }
    private static void angle(double degrees,int mode)throws Exception{
        final int w=400,h=600;
        byte[] rgb=new byte[3*w*h];
        Arrays.fill(rgb,(byte)255);
        double a=Math.toRadians(degrees);
        int checked=0;
        for(int y=0;y<h;y+=4)for(int x=0;x<w;x+=4){
            int offset=(y*w+x)*3;
            rgb[offset]=(byte) (mode==0?235:mode==1?190:0);
            rgb[offset+1]=(byte)(mode==0?180:mode==1?190:72);
            rgb[offset+2]=(byte)(mode==1?190:255);
        }
        byte[] before=rgb.clone();
        assert apply(rgb,w,Arrays.asList(-1,mode,.5,.5,.6,.05,degrees));
        for(int y=0;y<h;y++)for(int x=0;x<w;x++){
            double dx=x+.5-200,dy=y+.5-300;
            double u=Math.abs(Math.cos(a)*dx+Math.sin(a)*dy);
            double v=Math.abs(Math.cos(a)*dy-Math.sin(a)*dx);
            if(Math.abs(u-120)<.001||Math.abs(v-15)<.001)continue;
            int k=(y*w+x)*3;
            for(int j=k;j<k+3;j++){
                if(u<120 && v<15){assert (rgb[j]&255)==255;checked++;}
                else assert rgb[j]==before[j] : "erased outside tilted box";
            }
        }
        assert checked>10000;
    }
    public static void main(String[] args)throws Exception{
        BitSet guard=new BitSet();
        byte[] dark=new byte[5*5*3];
        Arrays.fill(dark,(byte)255);
        dark[36]=dark[37]=dark[38]=12;
        ScanEraser.protectInk(dark,5,5,guard);
        assert guard.cardinality()==9 && guard.get(12) && !guard.get(0);
        byte[] edited=dark.clone();
        Arrays.fill(edited,(byte)255);
        assert ScanEraser.mask(dark,edited,guard)==null;
        assert PageText.retained(Collections.singletonMap("Receipt",2),Collections.singletonMap("Receipt",2));
        assert !PageText.retained(Collections.singletonMap("Receipt",2),Collections.singletonMap("Receipt",1));
        for(double a:new double[]{0,30,-45,91.5,90,180,-160.2})
            for(int mode=0;mode<3;mode++)angle(a,mode);
        assert InkDetector.social("Telegram - https://t.me/iaspcspathshala");
        assert InkDetector.social("YouTube – https://www.youtube.com/c/IASPCSPathshala");
        assert !InkDetector.social("Read the Telegram - https://t.me/study");
        assert !InkDetector.social("https://youtu.be/chapter1");
        assert !InkDetector.social("Telegram - https://t.me.example.com/ad");
        List<Fragment> lines=new ArrayList<>(Arrays.asList(
            new Fragment(.2f,.3f,.6f,.32f,"YouTube - https://youtube.com/c/text"),
            new Fragment(.2f,.93f,.34f,.95f,"Telegram - "),
            new Fragment(.35f,.93f,.64f,.95f,"https://t.me/Example"),
            new Fragment(.2f,.96f,.8f,.98f,"YouTube - https://www.youtube.com/c/Example"),
            new Fragment(.91f,.96f,.96f,.98f,"24")));
        List<List<Number>> out=new ArrayList<>();
        InkDetector.socialMargins(23,lines,out);
        assert out.size()==2;
        for(List<Number> row:out)assert row.get(4).doubleValue()<.81 && row.get(0).intValue()==23;
        List<List<Number>> citations=new ArrayList<>();
        InkDetector.socialMargins(23,new ArrayList<>(Arrays.asList(
            new Fragment(.2f,.93f,.34f,.95f,"See the source "),
            new Fragment(.35f,.93f,.64f,.95f,"https://t.me/Example"))),citations);
        assert citations.isEmpty();
        byte[] pixels=new byte[300*400*3];
        Arrays.fill(pixels,(byte)255);
        for(int y:new int[]{376,388})for(int x=63;x<185;x++){
            int k=3*(y*300+x);
            pixels[k]=0;pixels[k+1]=0;pixels[k+2]=(byte)(x<94?0:255);
        }
        pixels[0]=0;
        for(List<Number> row:out)assert apply(pixels,300,row);
        assert pixels[0]==0;
        for(int i=1;i<pixels.length;i++)assert (pixels[i]&255)==255;
        // Optional rendered PDF sample, followed by normalized text-line bounds.
        if(args.length>0){
            Path file=Paths.get(args[0]);
            byte[] page=Files.readAllBytes(file);
            int width=Integer.parseInt(args[1]);
            lines.clear();
            for(String line:Files.readAllLines(Paths.get(args[2]))){
                String[] parts=line.split(" ",5);
                lines.add(new Fragment(Float.parseFloat(parts[0]),Float.parseFloat(parts[1]),
                    Float.parseFloat(parts[2]),Float.parseFloat(parts[3]),parts[4]));
            }
            out.clear();
            InkDetector.socialMargins(23,lines,out);
            assert out.size()==2:out;
            byte[] manual=page.clone();
            for(List<Number> row:out)assert apply(page,width,row);
            assert apply(manual,width,Arrays.asList(-1,2,.5,.94,.90,.09,0));
            Files.write(Paths.get(args[0]+".auto"),page);
            Files.write(Paths.get(args[0]+".manual"),manual);
        }
        System.out.println("OK: 21 angle/mode combinations, social footer fragments, black and blue ink, outside pixels.");
    }
}
