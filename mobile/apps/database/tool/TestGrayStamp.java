package app.database.vault;

import java.awt.Color;
import java.awt.Font;
import java.awt.Graphics2D;
import java.awt.RenderingHints;
import java.awt.image.BufferedImage;
import java.util.List;

/** Desktop integration check using the same preview size as InkDetector. */
public final class TestGrayStamp {
    private static List<Number> detect(String label,int degrees,boolean body,boolean grid){
        int w=680,h=940;
        BufferedImage image=new BufferedImage(w,h,BufferedImage.TYPE_INT_RGB);
        Graphics2D g=image.createGraphics();
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING,RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        g.setColor(Color.WHITE);
        g.fillRect(0,0,w,h);
        g.setColor(new Color(212,212,212));
        g.rotate(Math.toRadians(degrees),340,470);
        g.setFont(new Font("SansSerif",Font.BOLD,52));
        g.drawString(label,340-g.getFontMetrics().stringWidth(label)/2,490);
        if(grid){
            for(int x=130;x<=550;x+=20)g.fillRect(x,440,3,60);
            for(int y=440;y<=500;y+=15)g.fillRect(130,y,420,3);
        }
        g.rotate(Math.toRadians(-degrees),340,470);
        if(body){
            g.setColor(Color.BLACK);
            g.setFont(new Font("Serif",Font.PLAIN,14));
            for(int y=90;y<h-60;y+=24)
                g.drawString("The museum opens on Monday. Entry is free for students with a campus card.",74,y);
        }
        g.dispose();
        byte[] rgb=new byte[w*h*3];
        for(int i=0;i<w*h;i++){
            byte p=(byte)image.getRGB(i%w,i/w);
            rgb[3*i]=rgb[3*i+1]=rgb[3*i+2]=p;
        }
        return GrayStamp.find(rgb,w,h,4);
    }

    public static void main(String[] args){
        assert detect("",0,true,false)==null;
        assert detect("DRAFT",0,false,false)==null;
        assert detect("",0,true,true)==null;
        int hits=0;
        for(String label:new String[]{"DRAFT","SAMPLE","CONFIDENTIAL","INTERNAL"})
            for(int angle:new int[]{0,12,-25,40}){
                List<Number> row=detect(label,angle,true,false);
                System.out.println(label+" "+angle+" "+row);
                if(row==null)continue;
                assert row.get(1).intValue()==9;
                assert Math.abs(row.get(12).intValue()-212)<5;
                hits++;
            }
        System.out.println("Rendered stamp hits: "+hits+"/16");
        assert hits>=8 : hits;
    }
}
