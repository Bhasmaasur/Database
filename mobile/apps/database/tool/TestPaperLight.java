package app.database.vault;

import java.io.*;
import java.util.zip.DeflaterOutputStream;
import java.awt.image.BufferedImage;
import javax.imageio.ImageIO;

/** Desktop test for a shaded spread with black type and a colour swatch. */
public final class TestPaperLight {
    public static void main(String[] args) throws Exception {
        int w=3400,h=2500;
        BufferedImage page=new BufferedImage(w,h,BufferedImage.TYPE_INT_RGB);
        int[] line=new int[w];
        for(int x=0;x<w;x++){
            int g=Math.min(243,155+Math.abs(x-w/2)/9);
            line[x]=g*0x010101;
        }
        for(int y=0;y<h;y++)page.setRGB(0,y,w,1,line,0,w);
        java.awt.Graphics2D g=page.createGraphics();
        g.setFont(new java.awt.Font("Serif",java.awt.Font.PLAIN,30));
        g.setColor(java.awt.Color.BLACK);
        for(int y=92;y<h;y+=70)for(int x:new int[]{100,1770}){
            g.drawString("Reading notes    |   A sketchbook, a blue pen and an apple on the desk.",x,y);
        }
        g.setColor(new java.awt.Color(0x2454cd));g.fillRect(250,2200,380,140);g.dispose();
        ImageIO.write(page,"jpg",new File("book.jpg"));
        PaperLight model=new PaperLight(w,h);
        int[] block=new int[model.step*w];
        for(int i=0;i<model.rows;i++){
            int y=i*model.step,n=Math.min(h-y,model.step);
            page.getRGB(0,y,w,n,block,0,w);model.sample(i,block,n);
        }
        int black=0,blue=0;
        try(OutputStream out=new DeflaterOutputStream(new BufferedOutputStream(new FileOutputStream("lit.rgbz")))){
            byte[] data=new byte[w*3];
            for(int y=0;y<h;y++){
                page.getRGB(0,y,w,1,line,0,w);
                int[] source=line.clone();
                model.correct(y,line);
                if(y==1000){
                    int v=PaperLight.lum(line[w/2]);
                    System.out.println("Gutter brightness 155 to "+v);
                    assert v>210;
                }
                for(int x=0;x<w;x++){
                    if((source[x]&0xffffff)==0){assert line[x]==source[x];black++;}
                    if((source[x]&0xffffff)==0x2454cd){assert line[x]==source[x];blue++;}
                    for(int k=0;k<3;k++)data[3*x+k]=(byte)(line[x]>>(16-k*8));
                }
                out.write(data);
            }
        }
        assert blue>0&&black>0;
        System.out.println("PASS unchanged black and blue pixels "+black+" "+blue);
    }
}
