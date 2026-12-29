package app.database.vault;

import java.awt.*;
import java.awt.image.BufferedImage;
import java.util.List;

/** Desktop regression check for the shipping model. Run with assertions enabled.
 * Compile together with InkDetector.java, DiagonalInk.java and InkModel.java with MuPDF on the
 * class path. No Android emulator, downloaded model or document is needed.
 */
public final class TestInk {
    private static List<List<Number>> check(boolean tilted) {
        int w=680,h=940;
        BufferedImage im=new BufferedImage(w,h,BufferedImage.TYPE_INT_RGB);
        Graphics2D g=im.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING,RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        g.setColor(Color.WHITE);g.fillRect(0,0,w,h);
        g.setFont(new Font("Serif",Font.PLAIN,16));
        g.setColor(Color.GRAY);
        g.drawString("Click here - @example",255,55);
        g.setColor(Color.BLACK);g.drawString("Ordinary text stays",100,210);
        g.setColor(new Color(191,187,231));g.fillRect(402,597,124,83);
        g.setColor(new Color(240,165,177));
        g.setFont(new Font("Serif",Font.PLAIN,25));
        g.rotate(tilted?-Math.PI/4:0,153,486);
        g.drawString("Sample proof",153,486);
        g.dispose();
        byte[] rgb=new byte[w*h*3];
        for(int i=0;i<w*h;i++){
            int pixel=im.getRGB(i%w,i/w);
            rgb[3*i]=(byte)(pixel>>16);rgb[3*i+1]=(byte)(pixel>>8);rgb[3*i+2]=(byte)pixel;
        }
        return InkDetector.analyse(rgb,w,h,0);
    }
    private static void large(boolean tilted){
        int w=680,h=880;
        BufferedImage im=new BufferedImage(w,h,BufferedImage.TYPE_INT_RGB);
        Graphics2D g=im.createGraphics();
        g.setColor(Color.WHITE);g.fillRect(0,0,w,h);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING,RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        g.setColor(new Color(222,181,230));
        g.setFont(new Font("SansSerif",Font.BOLD,84));
        if(tilted)g.rotate(-Math.PI/4,340,440);
        g.drawString("COPY",210,460);
        g.dispose();
        byte[] rgb=new byte[w*h*3];
        for(int i=0;i<w*h;i++){
            int pixel=im.getRGB(i%w,i/w);
            rgb[3*i]=(byte)(pixel>>16);rgb[3*i+1]=(byte)(pixel>>8);rgb[3*i+2]=(byte)pixel;
        }
        assert (DiagonalInk.find(rgb,w,h,0)!=null)==tilted;
    }
    public static void main(String[] args){
        large(true);
        large(false);
        assert check(false).isEmpty();
        List<List<Number>> rows=check(true);
        assert rows.stream().anyMatch(r->r.get(1).intValue()==3);
        assert rows.stream().anyMatch(r->r.get(1).intValue()==2);
        assert rows.stream().anyMatch(r->r.get(1).intValue()==5);
        System.out.println("Diagonal text, isolated header and solid artwork checks passed.");
    }
}
